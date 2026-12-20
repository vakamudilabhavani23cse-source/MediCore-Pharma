trigger MediCoreSalesOrderTrigger on Sales_Order__c (after update) {

    Set<Id> confirmedOrderIds = new Set<Id>();

    for (Sales_Order__c orderRecord : Trigger.new) {

        Sales_Order__c oldRecord =
            Trigger.oldMap.get(orderRecord.Id);

        if (
            orderRecord.Order_Status__c == 'Confirmed' &&
            oldRecord.Order_Status__c != 'Confirmed'
        ) {
            confirmedOrderIds.add(orderRecord.Id);
        }
    }

    if (!confirmedOrderIds.isEmpty()) {
        MediCoreFEFOAllocation.allocateOrders(confirmedOrderIds);
    }
}