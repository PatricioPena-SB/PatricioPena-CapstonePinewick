public with sharing class PinewickMockSubmission {
    private static final Set<String> REASONS = new Set<String>{'over-ordered','wrong item ordered','wrong item shipped','damaged in transit','defective','changed mind','duplicate order','quality issue','other'};
    @AuraEnabled
    public static Pinewick_Mock_Request__c submit(String correlationKey, String accountRef, String orderRef, String lineOne, Decimal quantityOne, String lineTwo, Decimal quantityTwo, String reason) {
        if (String.isBlank(correlationKey) || correlationKey.trim().length() > 64 || String.isBlank(accountRef) || accountRef.trim().length() > 80 || String.isBlank(orderRef) || orderRef.trim().length() > 80 || String.isBlank(lineOne) || lineOne.trim().length() > 80 || String.isBlank(lineTwo) || lineTwo.trim().length() > 80 || lineOne.trim().equalsIgnoreCase(lineTwo.trim()) || !validQuantity(quantityOne) || !validQuantity(quantityTwo) || !REASONS.contains(reason)) {
            throw new AuraHandledException(Label.PW16_Invalid);
        }
        Pinewick_Mock_Request__c request = new Pinewick_Mock_Request__c(Correlation_Key__c=correlationKey.trim(), Account_Reference__c=accountRef.trim(), Order_Reference__c=orderRef.trim(), Line_One__c=lineOne.trim(), Quantity_One__c=quantityOne, Line_Two__c=lineTwo.trim(), Quantity_Two__c=quantityTwo, Reason__c=reason, Status__c='Processing');
        try {
            insert as user request;
        } catch (DmlException e) {
            for (Integer i=0; i<e.getNumDml(); i++) {
                if (e.getDmlStatusCode(i) == 'DUPLICATE_VALUE') throw new AuraHandledException(Label.PW16_Duplicate);
            }
            throw new AuraHandledException(Label.PW16_Error);
        }
        return findByKey(correlationKey.trim());
    }
    private static Boolean validQuantity(Decimal q) {
        return q != null && q > 0 && q <= 999999999 && q.setScale(0) == q;
    }
    @AuraEnabled
    public static Pinewick_Mock_Request__c findByKey(String correlationKey) {
        if (String.isBlank(correlationKey) || correlationKey.trim().length() > 64) throw new AuraHandledException(Label.PW16_Invalid);
        String normalizedKey = correlationKey.trim();
        List<Pinewick_Mock_Request__c> matches = [SELECT Id, Name, Correlation_Key__c, Account_Reference__c, Order_Reference__c, Line_One__c, Quantity_One__c, Line_Two__c, Quantity_Two__c, Reason__c, Status__c, Mock_RMA__c FROM Pinewick_Mock_Request__c WHERE Correlation_Key__c = :normalizedKey WITH USER_MODE LIMIT 1];
        if (matches.isEmpty()) throw new AuraHandledException(Label.PW16_NotFound);
        return matches[0];
    }
    @AuraEnabled
    public static Pinewick_Mock_Request__c simulateResponse(Id requestId, String outcome) {
        if (requestId == null || !new Set<String>{'issued','rejected','timeout'}.contains(outcome)) throw new AuraHandledException(Label.PW16_Invalid);
        List<Pinewick_Mock_Request__c> matches = [SELECT Id, Correlation_Key__c, Status__c, Mock_RMA__c FROM Pinewick_Mock_Request__c WHERE Id = :requestId WITH USER_MODE FOR UPDATE];
        if (matches.isEmpty()) throw new AuraHandledException(Label.PW16_NotFound);
        Pinewick_Mock_Request__c request = matches[0];
        if (request.Status__c != 'Processing') throw new AuraHandledException(Label.PW16_Transition);
        if (outcome == 'issued') {
            request.Status__c='Issued';
            request.Mock_RMA__c='SIMULATED-' + String.valueOf(request.Id).substring(0, 15);
        } else if (outcome == 'rejected') {
            request.Status__c='Rejected';
        } else {
            request.Status__c='Reconciliation';
        }
        try { update as user request; } catch (DmlException e) { throw new AuraHandledException(Label.PW16_Error); }
        return findByKey(request.Correlation_Key__c);
    }
}