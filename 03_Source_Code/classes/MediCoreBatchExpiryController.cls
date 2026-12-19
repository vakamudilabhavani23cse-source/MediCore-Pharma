public with sharing class MediCoreBatchExpiryController {

    public class BatchInfo {
        @AuraEnabled public String id;
        @AuraEnabled public String name;
        @AuraEnabled public String warehouse;
        @AuraEnabled public Date expiryDate;
        @AuraEnabled public Decimal daysUntilExpiry;
        @AuraEnabled public Decimal availableQuantity;
        @AuraEnabled public Decimal reservedQuantity;
    }

    @AuraEnabled(cacheable=true)
    public static List<BatchInfo> getBatches(Id medicineId) {

        List<BatchInfo> results = new List<BatchInfo>();

        if (medicineId == null) {
            return results;
        }

        for (Batch__c batch : [
            SELECT Id, Name, Warehouse__r.Name,
                   Expiry_Date__c, Days_Until_Expiry__c,
                   Available_Quantity__c, Reserved_Quantity__c
            FROM Batch__c
            WHERE Medicine__c = :medicineId
            ORDER BY Expiry_Date__c ASC
        ]) {
            BatchInfo item = new BatchInfo();
            item.id = batch.Id;
            item.name = batch.Name;
            item.warehouse = batch.Warehouse__r.Name;
            item.expiryDate = batch.Expiry_Date__c;
            item.daysUntilExpiry = batch.Days_Until_Expiry__c;
            item.availableQuantity = batch.Available_Quantity__c;
            item.reservedQuantity = batch.Reserved_Quantity__c;

            results.add(item);
        }

        return results;
    }
}