public class MediCoreFEFOAllocation {

    public class BatchExpiryComparator
        implements Comparator<Batch__c> {

        public Integer compare(Batch__c a, Batch__c b) {
            if (a.Expiry_Date__c == b.Expiry_Date__c) {
                return 0;
            }
            return a.Expiry_Date__c < b.Expiry_Date__c ? -1 : 1;
        }
    }

    // Single-order method retained for compatibility
    public static void allocateOrder(Id salesOrderId) {
        if (salesOrderId == null) {
            return;
        }

        allocateOrders(new Set<Id>{salesOrderId});
    }

    // Bulk allocation method
    public static void allocateOrders(Set<Id> salesOrderIds) {

        if (salesOrderIds == null || salesOrderIds.isEmpty()) {
            return;
        }

        Savepoint sp = Database.setSavepoint();

        try {

            List<Sales_Order_Line__c> orderLines = [
                SELECT Id, Sales_Order__c, Medicine__c,
                       Ordered_Quantity__c, Allocation_Status__c
                FROM Sales_Order_Line__c
                WHERE Sales_Order__c IN :salesOrderIds
                FOR UPDATE
            ];

            if (orderLines.isEmpty()) {
                return;
            }

            Set<Id> lineIds = new Set<Id>();
            Set<Id> medicineIds = new Set<Id>();

            for (Sales_Order_Line__c line : orderLines) {
                lineIds.add(line.Id);

                if (line.Medicine__c != null) {
                    medicineIds.add(line.Medicine__c);
                }
            }

            // Find existing allocations in one query
            Set<Id> alreadyAllocatedLines = new Set<Id>();

            for (Batch_Allocation__c existing : [
                SELECT Sales_Order_Line__c
                FROM Batch_Allocation__c
                WHERE Sales_Order_Line__c IN :lineIds
                AND Allocation_Status__c != 'Cancelled'
                AND Allocation_Status__c != 'Released'
            ]) {
                alreadyAllocatedLines.add(existing.Sales_Order_Line__c);
            }

            // Retrieve all eligible batches in one query
            Map<Id, List<Batch__c>> batchesByMedicine =
                new Map<Id, List<Batch__c>>();

            Map<Id, Batch__c> batchesToUpdate =
                new Map<Id, Batch__c>();

            Map<Id, Decimal> remainingStockByBatch =
                new Map<Id, Decimal>();

            if (!medicineIds.isEmpty()) {

                List<Batch__c> batches = [
                    SELECT Id, Medicine__c, Expiry_Date__c,
                           Free_Stock__c, Reserved_Quantity__c,
                           Batch_Purchase_Price__c
                    FROM Batch__c
                    WHERE Medicine__c IN :medicineIds
                    AND Batch_Status__c = 'Available'
                    AND Quality_Status__c = 'Passed'
                    AND Expiry_Date__c >= TODAY
                    AND Free_Stock__c > 0
                    FOR UPDATE
                ];

                for (Batch__c batch : batches) {

                    if (!batchesByMedicine.containsKey(batch.Medicine__c)) {
                        batchesByMedicine.put(
                            batch.Medicine__c,
                            new List<Batch__c>()
                        );
                    }

                    batchesByMedicine.get(batch.Medicine__c).add(batch);

                    remainingStockByBatch.put(
                        batch.Id,
                        batch.Free_Stock__c
                    );
                }

                // Sort batches by earliest expiry date
                for (Id medicineId : batchesByMedicine.keySet()) {
                    batchesByMedicine.get(medicineId).sort(
                        new BatchExpiryComparator()
                    );
                }
            }

            List<Batch_Allocation__c> newAllocations =
                new List<Batch_Allocation__c>();

            Map<Id, Sales_Order_Line__c> linesToUpdate =
                new Map<Id, Sales_Order_Line__c>();

            for (Sales_Order_Line__c line : orderLines) {

                if (alreadyAllocatedLines.contains(line.Id)) {
                    continue;
                }

                if (line.Medicine__c == null ||
                    line.Ordered_Quantity__c == null ||
                    line.Ordered_Quantity__c <= 0) {

                    line.Allocation_Status__c = 'Allocation Failed';
                    linesToUpdate.put(line.Id, line);
                    continue;
                }

                List<Batch__c> medicineBatches =
                    batchesByMedicine.get(line.Medicine__c);

                Decimal totalAvailable = 0;

                if (medicineBatches != null) {
                    for (Batch__c batch : medicineBatches) {
                        totalAvailable += remainingStockByBatch.get(batch.Id);
                    }
                }

                Decimal remainingQty = line.Ordered_Quantity__c;

                // Do not create partial allocations
                if (totalAvailable < remainingQty) {
                    line.Allocation_Status__c = 'Allocation Failed';
                    linesToUpdate.put(line.Id, line);
                    continue;
                }

                // Allocate using FEFO
                for (Batch__c batch : medicineBatches) {

                    if (remainingQty <= 0) {
                        break;
                    }

                    Decimal availableQty =
                        remainingStockByBatch.get(batch.Id);

                    if (availableQty <= 0) {
                        continue;
                    }

                    Decimal allocateQty =
                        availableQty < remainingQty
                        ? availableQty
                        : remainingQty;

                    newAllocations.add(new Batch_Allocation__c(
                        Sales_Order_Line__c = line.Id,
                        Batch__c = batch.Id,
                        Allocated_Quantity__c = allocateQty,
                        Allocation_Date__c = Date.today(),
                        Allocation_Status__c = 'Allocated',
                        Dispatched_Quantity__c = 0,
                        Unit_Cost__c = batch.Batch_Purchase_Price__c,
                        Expiry_Date_at_Allocation__c = batch.Expiry_Date__c
                    ));

                    Decimal reserved =
                        batch.Reserved_Quantity__c == null
                        ? 0
                        : batch.Reserved_Quantity__c;

                    batch.Reserved_Quantity__c = reserved + allocateQty;

                    remainingStockByBatch.put(
                        batch.Id,
                        availableQty - allocateQty
                    );

                    batchesToUpdate.put(batch.Id, batch);

                    remainingQty -= allocateQty;
                }

                line.Allocation_Status__c = 'Fully Allocated';
                linesToUpdate.put(line.Id, line);
            }

            if (!newAllocations.isEmpty()) {
                insert newAllocations;
            }

            if (!batchesToUpdate.isEmpty()) {
                update batchesToUpdate.values();
            }

            if (!linesToUpdate.isEmpty()) {
                update linesToUpdate.values();
            }

        } catch (Exception e) {
            Database.rollback(sp);
            throw e;
        }
    }
}