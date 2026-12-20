@IsTest
private class MediCoreFEFOAllocationTest {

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

        // 1. Create supplier
        Account supplier = new Account(
            Name = 'Test Medicine Supplier',
            Account_Role__c = 'Supplier'
        );
        insert supplier;

        // 2. Create medicine and link its manufacturer
        Product2 medicine = new Product2(
            Name = 'Test Paracetamol',
            IsActive = true,
            Manufacturer__c = supplier.Id
        );
        insert medicine;

        // 3. Create warehouse
        Warehouse__c warehouse = new Warehouse__c(
            Name = 'Test Central Warehouse',
            Warehouse_Code__c = 'TEST-WH-01',
            Warehouse_Type__c = 'Central Warehouse',
            City__c = 'Visakhapatnam',
            State__c = 'Andhra Pradesh',
            Pin_Code__c = '530001',
            Warehouse_Status__c = 'Active'
        );
        insert warehouse;

        // 4. Create chemist
        Account chemist = new Account(
            Name = 'Test Chemist'
        );
        insert chemist;

        // 5. Create sales order
        Sales_Order__c salesOrder = new Sales_Order__c(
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
        insert salesOrder;

        // 6. Create sales order line
        Sales_Order_Line__c line = new Sales_Order_Line__c(
            Sales_Order__c = salesOrder.Id,
            Medicine__c = medicine.Id,
            Ordered_Quantity__c = 100,
            Unit_Selling_Price__c = 120,
            Allocation_Status__c = 'Not Allocated'
        );
        insert line;

        // 7. Create first FEFO batch
        Batch__c earlyBatch = new Batch__c(
            Manufacturer_Batch_Number__c = 'TEST-BATCH-01',
            Medicine__c = medicine.Id,
            Warehouse__c = warehouse.Id,
            Manufacturing_Date__c = Date.today().addMonths(-3),
            Expiry_Date__c = Date.today().addDays(10),
            Available_Quantity__c = 40,
            Reserved_Quantity__c = 0,
            Batch_Status__c = 'Available',
            Batch_Purchase_Price__c = 90,
            Quality_Status__c = 'Passed',
            Batch_Received_Date__c = Date.today(),
            Batch_Source__c =
                pickValue(Batch__c.Batch_Source__c)
        );

        // 8. Create second FEFO batch
        Batch__c laterBatch = new Batch__c(
            Manufacturer_Batch_Number__c = 'TEST-BATCH-02',
            Medicine__c = medicine.Id,
            Warehouse__c = warehouse.Id,
            Manufacturing_Date__c = Date.today().addMonths(-2),
            Expiry_Date__c = Date.today().addDays(30),
            Available_Quantity__c = 60,
            Reserved_Quantity__c = 0,
            Batch_Status__c = 'Available',
            Batch_Purchase_Price__c = 100,
            Quality_Status__c = 'Passed',
            Batch_Received_Date__c = Date.today(),
            Batch_Source__c =
                pickValue(Batch__c.Batch_Source__c)
        );

        insert new List<Batch__c>{ earlyBatch, laterBatch };
    }

    // TEST 1: FEFO allocation and duplicate prevention
    @IsTest
    static void testFEFOAllocationAndDuplicatePrevention() {

        Sales_Order__c orderRecord = [
            SELECT Id
            FROM Sales_Order__c
            LIMIT 1
        ];

        Test.startTest();

        orderRecord.Order_Status__c = 'Confirmed';
        update orderRecord;

        Test.stopTest();

        List<Batch_Allocation__c> allocations = [
            SELECT Id,
                   Batch__r.Manufacturer_Batch_Number__c,
                   Allocated_Quantity__c
            FROM Batch_Allocation__c
            ORDER BY Batch__r.Expiry_Date__c ASC
        ];

        System.assertEquals(
            2,
            allocations.size(),
            'Two batches should be used.'
        );

        System.assertEquals(
            40,
            allocations[0].Allocated_Quantity__c,
            'The earliest-expiring batch should be allocated first.'
        );

        System.assertEquals(
            60,
            allocations[1].Allocated_Quantity__c,
            'The second batch should supply the remaining quantity.'
        );

        // Run allocation again to check duplicate prevention
        MediCoreFEFOAllocation.allocateOrder(orderRecord.Id);

        System.assertEquals(
            2,
            [SELECT COUNT() FROM Batch_Allocation__c],
            'Duplicate allocations must not be created.'
        );
    }

    // TEST 2: Insufficient stock
    @IsTest
    static void testInsufficientStock() {

        Sales_Order__c originalOrder = [
            SELECT Id, Chemist__c
            FROM Sales_Order__c
            LIMIT 1
        ];

        Sales_Order__c newOrder = new Sales_Order__c(
            Chemist__c = originalOrder.Chemist__c,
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
        insert newOrder;

        Product2 medicine = [
            SELECT Id
            FROM Product2
            WHERE Name = 'Test Paracetamol'
            LIMIT 1
        ];

        Sales_Order_Line__c line = new Sales_Order_Line__c(
            Sales_Order__c = newOrder.Id,
            Medicine__c = medicine.Id,
            Ordered_Quantity__c = 101,
            Unit_Selling_Price__c = 120,
            Allocation_Status__c = 'Not Allocated'
        );
        insert line;

        Test.startTest();

        newOrder.Order_Status__c = 'Confirmed';
        update newOrder;

        Test.stopTest();

        line = [
            SELECT Allocation_Status__c
            FROM Sales_Order_Line__c
            WHERE Id = :line.Id
        ];

        System.assertEquals(
            'Allocation Failed',
            line.Allocation_Status__c,
            'Order line should fail when available stock is insufficient.'
        );
    }
}