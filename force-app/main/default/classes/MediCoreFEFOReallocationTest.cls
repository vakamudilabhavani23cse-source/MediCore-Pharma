@IsTest
private class MediCoreFEFOReallocationTest {

    private static String pickValue(Schema.SObjectField fieldRef) {
        for (Schema.PicklistEntry p :
             fieldRef.getDescribe().getPicklistValues()) {
            if (p.isActive()) {
                return p.getValue();
            }
        }
        return null;
    }

    @TestSetup
    static void createTestData() {

        Account supplier = new Account(
            Name = 'Reallocation Test Supplier',
            Account_Role__c = 'Supplier'
        );
        insert supplier;

        Product2 medicine = new Product2(
            Name = 'Reallocation Test Medicine',
            IsActive = true,
            Manufacturer__c = supplier.Id
        );
        insert medicine;

        Warehouse__c warehouse = new Warehouse__c(
            Name = 'Reallocation Test Warehouse',
            Warehouse_Code__c = 'REALLOC-WH-01',
            Warehouse_Type__c = 'Central Warehouse',
            City__c = 'Visakhapatnam',
            State__c = 'Andhra Pradesh',
            Pin_Code__c = '530001',
            Warehouse_Status__c = 'Active'
        );
        insert warehouse;

        Account chemist = new Account(
            Name = 'Reallocation Test Chemist',
            Account_Role__c = 'Chemist'
        );
        insert chemist;

        Sales_Order__c orderRecord = new Sales_Order__c(
            Chemist__c = chemist.Id,
            Order_Date__c = Date.today(),
            Expected_Delivery_Date__c = Date.today().addDays(5),
            Order_Priority__c =
                pickValue(Sales_Order__c.Order_Priority__c),
            Order_Status__c = 'Draft',
            Payment_Status__c =
                pickValue(Sales_Order__c.Payment_Status__c),
            Order_Source__c =
                pickValue(Sales_Order__c.Order_Source__c)
        );
        insert orderRecord;

        List<Batch__c> batches = new List<Batch__c>();

        batches.add(new Batch__c(
            Manufacturer_Batch_Number__c = 'REALLOC-BATCH-01',
            Medicine__c = medicine.Id,
            Warehouse__c = warehouse.Id,
            Manufacturing_Date__c = Date.today().addMonths(-3),
            Expiry_Date__c = Date.today().addDays(60),
            Available_Quantity__c = 40,
            Reserved_Quantity__c = 0,
            Batch_Status__c = 'Available',
            Batch_Purchase_Price__c = 90,
            Quality_Status__c = 'Passed',
            Batch_Received_Date__c = Date.today(),
            Batch_Source__c =
                pickValue(Batch__c.Batch_Source__c)
        ));

        batches.add(new Batch__c(
            Manufacturer_Batch_Number__c = 'REALLOC-BATCH-02',
            Medicine__c = medicine.Id,
            Warehouse__c = warehouse.Id,
            Manufacturing_Date__c = Date.today().addMonths(-2),
            Expiry_Date__c = Date.today().addDays(90),
            Available_Quantity__c = 60,
            Reserved_Quantity__c = 0,
            Batch_Status__c = 'Available',
            Batch_Purchase_Price__c = 100,
            Quality_Status__c = 'Passed',
            Batch_Received_Date__c = Date.today(),
            Batch_Source__c =
                pickValue(Batch__c.Batch_Source__c)
        ));

        insert batches;
    }

    private static Sales_Order__c getTestOrder() {
        return [
            SELECT Id, Order_Status__c
            FROM Sales_Order__c
            LIMIT 1
        ];
    }

    private static Product2 getTestMedicine() {
        return [
            SELECT Id
            FROM Product2
            WHERE Name = 'Reallocation Test Medicine'
            LIMIT 1
        ];
    }

    private static Sales_Order_Line__c createLine(
        Id orderId,
        Id medicineId,
        Decimal quantity
    ) {
        Sales_Order_Line__c line = new Sales_Order_Line__c(
            Sales_Order__c = orderId,
            Medicine__c = medicineId,
            Ordered_Quantity__c = quantity,
            Unit_Selling_Price__c = 120,
            Allocation_Status__c = 'Not Allocated'
        );
        insert line;
        return line;
    }

    @IsTest
    static void testNewLineOnConfirmedOrder() {

        Sales_Order__c orderRecord = getTestOrder();
        orderRecord.Order_Status__c = 'Confirmed';
        update orderRecord;

        Product2 medicine = getTestMedicine();

        Test.startTest();

        Sales_Order_Line__c line =
            createLine(orderRecord.Id, medicine.Id, 100);

        Test.stopTest();

        List<Batch_Allocation__c> allocations = [
            SELECT Allocated_Quantity__c
            FROM Batch_Allocation__c
            WHERE Sales_Order_Line__c = :line.Id
        ];

        Decimal totalAllocated = 0;
        for (Batch_Allocation__c allocation : allocations) {
            totalAllocated += allocation.Allocated_Quantity__c;
        }

        System.assertEquals(2, allocations.size());
        System.assertEquals(100, totalAllocated);

        Sales_Order_Line__c updatedLine = [
            SELECT Allocation_Status__c
            FROM Sales_Order_Line__c
            WHERE Id = :line.Id
        ];

        System.assertEquals(
            'Fully Allocated',
            updatedLine.Allocation_Status__c
        );
    }

    @IsTest
    static void testIncreaseOrderQuantity() {

        Sales_Order__c orderRecord = getTestOrder();
        Product2 medicine = getTestMedicine();

        Sales_Order_Line__c line =
            createLine(orderRecord.Id, medicine.Id, 40);

        orderRecord.Order_Status__c = 'Confirmed';
        update orderRecord;

        Test.startTest();

        line.Ordered_Quantity__c = 70;
        update line;

        Test.stopTest();

        List<Batch_Allocation__c> allocations = [
            SELECT Allocated_Quantity__c
            FROM Batch_Allocation__c
            WHERE Sales_Order_Line__c = :line.Id
        ];

        Decimal totalAllocated = 0;
        for (Batch_Allocation__c allocation : allocations) {
            totalAllocated += allocation.Allocated_Quantity__c;
        }

        System.assertEquals(2, allocations.size());
        System.assertEquals(70, totalAllocated);

        Sales_Order_Line__c updatedLine = [
            SELECT Allocation_Status__c
            FROM Sales_Order_Line__c
            WHERE Id = :line.Id
        ];

        System.assertEquals(
            'Fully Allocated',
            updatedLine.Allocation_Status__c
        );
    }

    @IsTest
    static void testReduceOrderQuantityAndReleaseStock() {

        Sales_Order__c orderRecord = getTestOrder();
        Product2 medicine = getTestMedicine();

        Sales_Order_Line__c line =
            createLine(orderRecord.Id, medicine.Id, 100);

        // Confirming the order allocates 100 units.
        orderRecord.Order_Status__c = 'Confirmed';
        update orderRecord;

        Test.startTest();

        // Reduce quantity from 100 to 60.
        line.Ordered_Quantity__c = 60;
        update line;

        Test.stopTest();

        List<Batch_Allocation__c> allocations = [
            SELECT Allocated_Quantity__c,
                   Dispatched_Quantity__c,
                   Allocation_Status__c,
                   Batch__r.Manufacturer_Batch_Number__c
            FROM Batch_Allocation__c
            WHERE Sales_Order_Line__c = :line.Id
        ];

        Decimal totalAllocated = 0;
        Decimal totalDispatched = 0;

        for (Batch_Allocation__c allocation : allocations) {
            totalAllocated += allocation.Allocated_Quantity__c;
            totalDispatched += allocation.Dispatched_Quantity__c == null
                ? 0 : allocation.Dispatched_Quantity__c;
        }

        System.assertEquals(
            60,
            totalAllocated,
            'Only 60 units should remain allocated.'
        );

        System.assertEquals(
            0,
            totalDispatched,
            'Dispatched quantity should remain unchanged.'
        );

        // The later-expiring batch should release 40 units first.
        Batch__c firstBatch = [
            SELECT Reserved_Quantity__c
            FROM Batch__c
            WHERE Manufacturer_Batch_Number__c =
                'REALLOC-BATCH-01'
            LIMIT 1
        ];

        Batch__c secondBatch = [
            SELECT Reserved_Quantity__c
            FROM Batch__c
            WHERE Manufacturer_Batch_Number__c =
                'REALLOC-BATCH-02'
            LIMIT 1
        ];

        System.assertEquals(
            40,
            firstBatch.Reserved_Quantity__c,
            'The earliest-expiring batch should retain 40 reserved units.'
        );

        System.assertEquals(
            20,
            secondBatch.Reserved_Quantity__c,
            'The later-expiring batch should retain only 20 reserved units.'
        );

        Sales_Order_Line__c updatedLine = [
            SELECT Allocation_Status__c
            FROM Sales_Order_Line__c
            WHERE Id = :line.Id
        ];

        System.assertEquals(
            'Fully Allocated',
            updatedLine.Allocation_Status__c
        );
    }
}