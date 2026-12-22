public with sharing class WarrantyClaimStatusController {
    @AuraEnabled(cacheable=true)
    public static List<Case> getMyClaims() {
        // Read only the running user's Contact pointer in system mode; the Id is server-derived and not caller-controlled.
        // All Case rows and fields remain constrained by sharing and USER_MODE in getClaimsForContact.
        User currentUser = [SELECT ContactId FROM User WHERE Id = :UserInfo.getUserId()];
        return getClaimsForContact(currentUser.ContactId);
    }

    @TestVisible
    private static List<Case> getClaimsForContact(Id contactId) {
        if (contactId == null) {
            return new List<Case>();
        }
        return [
            SELECT Id, CaseNumber, Warranty_Claim_Status__c, Warranty_Submitted_Date__c,
                   Manufacturer_Sent_Date__c, Manufacturer_Decision__c, Manufacturer_Decision_Detail__c
            FROM Case
            WHERE ContactId = :contactId
              AND Warranty_Claim_Status__c != null
            WITH USER_MODE
            ORDER BY LastModifiedDate DESC
        ];
    }
}
