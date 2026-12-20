trigger MediCoreSalesOrderLineTrigger on Sales_Order_Line__c (
    after insert,
    after update
) {
    Set<Id> lineIds = new Set<Id>();

    for (Sales_Order_Line__c line : Trigger.new) {
        if (Trigger.isInsert) {
            lineIds.add(line.Id);
        } else if (Trigger.isUpdate) {
            Sales_Order_Line__c oldLine =
                Trigger.oldMap.get(line.Id);

            if (
                line.Ordered_Quantity__c != oldLine.Ordered_Quantity__c
            ) {
                lineIds.add(line.Id);
            }
        }
    }

    if (!lineIds.isEmpty()) {
        MediCoreFEFOReallocation.processLines(lineIds);
    }
}