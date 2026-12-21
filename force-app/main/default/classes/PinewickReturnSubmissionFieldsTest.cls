@IsTest
private class PinewickReturnSubmissionFieldsTest {
    @TestSetup
    static void createRequest() {
        ReturnOrder request = PinewickReturnOrderTestFactory.buildReturnOrder('example-submission-key');
        request.Pinewick_Processing_State__c = 'Held';
        // Metadata behavior only: these tests do not establish user permissions.
        insert as system request;
    }

    @IsTest
    static void requestKeyIsUniqueAndCaseInsensitive() {
        Test.startTest();
        Database.SaveResult result = Database.insert(
            PinewickReturnOrderTestFactory.buildReturnOrder('EXAMPLE-SUBMISSION-KEY'), false, AccessLevel.SYSTEM_MODE
        );
        Test.stopTest();
        System.assertEquals(false, result.isSuccess(), 'A repeated submission key must not create a second request.');
        System.assertEquals(StatusCode.DUPLICATE_VALUE, result.getErrors()[0].getStatusCode());
    }

    @IsTest
    static void differentKeyCanBeStoredWithoutRma() {
        ReturnOrder request = PinewickReturnOrderTestFactory.buildReturnOrder('another-submission-key');
        request.Pinewick_Processing_State__c = 'Held';
        Test.startTest();
        insert as system request;
        ReturnOrder actual = [SELECT Pinewick_Submission_Key__c, Pinewick_Processing_State__c,
            Pinewick_ERP_RMA_Number__c FROM ReturnOrder WHERE Id = :request.Id WITH SYSTEM_MODE];
        Test.stopTest();
        System.assertEquals('another-submission-key', actual.Pinewick_Submission_Key__c);
        System.assertEquals('Held', actual.Pinewick_Processing_State__c);
        System.assertEquals(null, actual.Pinewick_ERP_RMA_Number__c,
            'The test did not supply an RMA number; this field does not enforce a submission gate.');
    }

    @IsTest
    static void reasonPicklistIncludesAllWorkshopReasons() {
        Set<String> actual = new Set<String>();
        for (Schema.PicklistEntry entry : ReturnOrderLineItem.Pinewick_Return_Reason__c.getDescribe().getPicklistValues()) {
            if (entry.isActive()) actual.add(entry.getValue());
        }
        Set<String> expected = new Set<String>{'Over-ordered', 'Wrong item ordered', 'Wrong item shipped',
            'Damaged in transit', 'Defective', 'Changed mind', 'Duplicate order', 'Quality issue', 'Other'};
        System.assertEquals(expected, actual);
    }
}
