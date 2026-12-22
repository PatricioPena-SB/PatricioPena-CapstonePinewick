@isTest
public with sharing class PinewickMockTestFactory {
    public static Pinewick_Mock_Request__c build(String key) {
        return new Pinewick_Mock_Request__c(Correlation_Key__c=key, Account_Reference__c='SYNTHETIC-ACCOUNT-001', Order_Reference__c='SYNTHETIC-ORDER-001', Line_One__c='SYNTHETIC-LINE-001', Quantity_One__c=2, Line_Two__c='SYNTHETIC-LINE-002', Quantity_Two__c=1, Reason__c='other', Status__c='Processing');
    }
}