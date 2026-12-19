public with sharing class MediCoreFEFOReallocation {

    public static void processLines(Set<Id> lineIds) {

        if (lineIds == null || lineIds.isEmpty()) {
            return;
        }

        // First release excess stock when order quantity is reduced.
        releaseExcessAllocations(lineIds);

        List<Sales_Order_Line__c> lines = [
            SELECT Id, Sales_Order__c, Medicine__c,
                   Ordered_Quantity__c, Allocation_Status__c,
                   Sales_Order__r.Order_Status__c
            FROM Sales_Order_Line__c
            WHERE Id IN :lineIds
            FOR UPDATE
        ];

        Set<Id> medicineIds = new Set<Id>();

        for (Sales_Order_Line__c line : lines) {
            if (line.Sales_Order__r.Order_Status__c == 'Confirmed'
                && line.Medicine__c != null) {
                medicineIds.add(line.Medicine__c);
            }
        }

        if (medicineIds.isEmpty()) {
            return;
        }

        Map<Id, Decimal> allocatedByLine = new Map<Id, Decimal>();

        for (AggregateResult result : [
            SELECT Sales_Order_Line__c lineId,
                   SUM(Allocated_Quantity__c) total
            FROM Batch_Allocation__c
            WHERE Sales_Order_Line__c IN :lineIds
            AND Allocation_Status__c != 'Cancelled'
            AND Allocation_Status__c != 'Released'
            GROUP BY Sales_Order_Line__c
        ]) {
            allocatedByLine.put(
                (Id) result.get('lineId'),
                (Decimal) result.get('total')
            );
        }

        Map<Id, List<Batch__c>> batchesByMedicine =
            new Map<Id, List<Batch__c>>();

        Map<Id, Decimal> remainingStock =
            new Map<Id, Decimal>();

        for (Batch__c batch : [
            SELECT Id, Medicine__c, Expiry_Date__c,
                   Free_Stock__c, Batch_Purchase_Price__c,
                   Reserved_Quantity__c
            FROM Batch__c
            WHERE Medicine__c IN :medicineIds
            AND Batch_Status__c = 'Available'
            AND Quality_Status__c = 'Passed'
            AND Expiry_Date__c >= TODAY
            AND Free_Stock__c > 0
            FOR UPDATE
        ]) {
            if (!batchesByMedicine.containsKey(batch.Medicine__c)) {
                batchesByMedicine.put(
                    batch.Medicine__c,
                    new List<Batch__c>()
                );
            }

            batchesByMedicine.get(batch.Medicine__c).add(batch);
            remainingStock.put(batch.Id, batch.Free_Stock__c);
        }

        for (Id medicineId : batchesByMedicine.keySet()) {
            batchesByMedicine.get(medicineId).sort(
                new MediCoreFEFOAllocation.BatchExpiryComparator()
            );
        }

        List<Batch_Allocation__c> newAllocations =
            new List<Batch_Allocation__c>();

        Map<Id, Batch__c> batchesToUpdate =
            new Map<Id, Batch__c>();

        List<Sales_Order_Line__c> linesToUpdate =
            new List<Sales_Order_Line__c>();

        for (Sales_Order_Line__c line : lines) {

            if (line.Sales_Order__r.Order_Status__c != 'Confirmed'
                || line.Medicine__c == null
                || line.Ordered_Quantity__c == null
                || line.Ordered_Quantity__c <= 0) {
                continue;
            }

            Decimal alreadyAllocated =
                allocatedByLine.containsKey(line.Id)
                ? allocatedByLine.get(line.Id) : 0;

            Decimal required =
                line.Ordered_Quantity__c - alreadyAllocated;

            // FIX: Update status even when no additional allocation is needed.
            if (required <= 0) {

                if (alreadyAllocated >= line.Ordered_Quantity__c) {
                    line.Allocation_Status__c = 'Fully Allocated';
                } else if (alreadyAllocated > 0) {
                    line.Allocation_Status__c = 'Partially Allocated';
                } else {
                    line.Allocation_Status__c = 'Not Allocated';
                }

                linesToUpdate.add(line);
                continue;
            }

            List<Batch__c> medicineBatches =
                batchesByMedicine.get(line.Medicine__c);

            if (medicineBatches == null ||
                medicineBatches.isEmpty()) {

                line.Allocation_Status__c = 'Allocation Failed';
                linesToUpdate.add(line);
                continue;
            }

            Decimal totalAvailable = 0;

            for (Batch__c batch : medicineBatches) {
                totalAvailable += remainingStock.get(batch.Id);
            }

            if (totalAvailable < required) {
                line.Allocation_Status__c = 'Allocation Failed';
                linesToUpdate.add(line);
                continue;
            }

            for (Batch__c batch : medicineBatches) {

                if (required <= 0) {
                    break;
                }

                Decimal available = remainingStock.get(batch.Id);

                if (available <= 0) {
                    continue;
                }

                Decimal quantity = available < required
                    ? available : required;

                newAllocations.add(new Batch_Allocation__c(
                    Sales_Order_Line__c = line.Id,
                    Batch__c = batch.Id,
                    Allocated_Quantity__c = quantity,
                    Allocation_Date__c = Date.today(),
                    Allocation_Status__c = 'Allocated',
                    Dispatched_Quantity__c = 0,
                    Unit_Cost__c = batch.Batch_Purchase_Price__c,
                    Expiry_Date_at_Allocation__c = batch.Expiry_Date__c
                ));

                batch.Reserved_Quantity__c =
                    (batch.Reserved_Quantity__c == null
                    ? 0 : batch.Reserved_Quantity__c) + quantity;

                remainingStock.put(
                    batch.Id,
                    available - quantity
                );

                batchesToUpdate.put(batch.Id, batch);

                required -= quantity;
            }

            line.Allocation_Status__c = 'Fully Allocated';
            linesToUpdate.add(line);
        }

        if (!newAllocations.isEmpty()) {
            insert newAllocations;
        }

        if (!batchesToUpdate.isEmpty()) {
            update batchesToUpdate.values();
        }

        if (!linesToUpdate.isEmpty()) {
            update linesToUpdate;
        }
    }

    private static void releaseExcessAllocations(Set<Id> lineIds) {

        Map<Id, Sales_Order_Line__c> lineMap =
            new Map<Id, Sales_Order_Line__c>([
                SELECT Id, Ordered_Quantity__c,
                       Sales_Order__r.Order_Status__c
                FROM Sales_Order_Line__c
                WHERE Id IN :lineIds
            ]);

        List<Batch_Allocation__c> allocations = [
            SELECT Id, Sales_Order_Line__c, Batch__c,
                   Allocated_Quantity__c, Dispatched_Quantity__c,
                   Allocation_Status__c,
                   Batch__r.Expiry_Date__c
            FROM Batch_Allocation__c
            WHERE Sales_Order_Line__c IN :lineIds
            AND Allocation_Status__c != 'Cancelled'
            AND Allocation_Status__c != 'Released'
            FOR UPDATE
        ];

        allocations.sort(new AllocationExpiryDescendingComparator());

        Map<Id, Decimal> totalAllocated = new Map<Id, Decimal>();

        Map<Id, List<Batch_Allocation__c>> allocationsByLine =
            new Map<Id, List<Batch_Allocation__c>>();

        Set<Id> batchIds = new Set<Id>();

        for (Batch_Allocation__c allocation : allocations) {

            Id lineId = allocation.Sales_Order_Line__c;

            if (!lineMap.containsKey(lineId) ||
                lineMap.get(lineId).Sales_Order__r.Order_Status__c
                    != 'Confirmed') {
                continue;
            }

            if (!allocationsByLine.containsKey(lineId)) {
                allocationsByLine.put(
                    lineId,
                    new List<Batch_Allocation__c>()
                );
            }

            allocationsByLine.get(lineId).add(allocation);

            Decimal amount = allocation.Allocated_Quantity__c == null
                ? 0 : allocation.Allocated_Quantity__c;

            totalAllocated.put(
                lineId,
                (totalAllocated.containsKey(lineId)
                    ? totalAllocated.get(lineId) : 0) + amount
            );

            if (allocation.Batch__c != null) {
                batchIds.add(allocation.Batch__c);
            }
        }

        if (batchIds.isEmpty()) {
            return;
        }

        Map<Id, Batch__c> batchMap =
            new Map<Id, Batch__c>([
                SELECT Id, Reserved_Quantity__c
                FROM Batch__c
                WHERE Id IN :batchIds
                FOR UPDATE
            ]);

        List<Batch_Allocation__c> allocationsToUpdate =
            new List<Batch_Allocation__c>();

        Map<Id, Batch__c> batchesToUpdate =
            new Map<Id, Batch__c>();

        for (Id lineId : allocationsByLine.keySet()) {

            Decimal orderedQuantity =
                lineMap.get(lineId).Ordered_Quantity__c == null
                ? 0 : lineMap.get(lineId).Ordered_Quantity__c;

            Decimal excess =
                totalAllocated.get(lineId) - orderedQuantity;

            if (excess <= 0) {
                continue;
            }

            for (Batch_Allocation__c allocation :
                allocationsByLine.get(lineId)) {

                if (excess <= 0) {
                    break;
                }

                Decimal allocated =
                    allocation.Allocated_Quantity__c == null
                    ? 0 : allocation.Allocated_Quantity__c;

                Decimal dispatched =
                    allocation.Dispatched_Quantity__c == null
                    ? 0 : allocation.Dispatched_Quantity__c;

                Decimal releasable = allocated - dispatched;

                if (releasable <= 0) {
                    continue;
                }

                Decimal releaseQuantity =
                    releasable < excess ? releasable : excess;

                allocation.Allocated_Quantity__c =
                    allocated - releaseQuantity;

                if (allocation.Allocated_Quantity__c <= dispatched) {
                    allocation.Allocation_Status__c = 'Released';
                } else if (dispatched > 0) {
                    allocation.Allocation_Status__c =
                        'Partially Dispatched';
                } else {
                    allocation.Allocation_Status__c = 'Allocated';
                }

                allocationsToUpdate.add(allocation);

                Batch__c batch = batchMap.get(allocation.Batch__c);

                if (batch != null) {
                    Decimal reserved =
                        batch.Reserved_Quantity__c == null
                        ? 0 : batch.Reserved_Quantity__c;

                    batch.Reserved_Quantity__c =
                        Math.max(0, reserved - releaseQuantity);

                    batchesToUpdate.put(batch.Id, batch);
                }

                excess -= releaseQuantity;
            }
        }

        if (!allocationsToUpdate.isEmpty()) {
            update allocationsToUpdate;
        }

        if (!batchesToUpdate.isEmpty()) {
            update batchesToUpdate.values();
        }
    }

    private class AllocationExpiryDescendingComparator
        implements Comparator<Batch_Allocation__c> {

        public Integer compare(
            Batch_Allocation__c a,
            Batch_Allocation__c b
        ) {
            Date expiryA = a.Batch__r.Expiry_Date__c;
            Date expiryB = b.Batch__r.Expiry_Date__c;

            if (expiryA == expiryB) return 0;
            if (expiryA == null) return 1;
            if (expiryB == null) return -1;

            return expiryA < expiryB ? 1 : -1;
        }
    }
}