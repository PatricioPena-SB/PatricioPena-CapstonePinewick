@IsTest
private class PinewickReturnIntegrationHoldTest {
    @IsTest
    static void blocksFalseProcessingAndIssuedOnCreate() {
        List<ReturnOrder> requests = new List<ReturnOrder>{
            PinewickReturnOrderTestFactory.buildReturnOrder('hold-create-1'),
            PinewickReturnOrderTestFactory.buildReturnOrder('hold-create-2'),
            PinewickReturnOrderTestFactory.buildReturnOrder('hold-create-3'),
            PinewickReturnOrderTestFactory.buildReturnOrder('hold-create-4')
        };
        requests[0].Pinewick_Processing_State__c = 'Processing';
        requests[1].Pinewick_Processing_State__c = 'RMA Issued';
        requests[2].Pinewick_ERP_RMA_Number__c = 'untrusted-value';
        requests[3].Pinewick_Processing_State__c = 'Held';
        Test.startTest();
        Database.SaveResult[] results = Database.insert(requests, false, AccessLevel.SYSTEM_MODE);
        Test.stopTest();
        for (Integer i = 0; i < 3; i++) {
            System.assertEquals(false, results[i].isSuccess(), 'Unavailable integration must be held.');
            System.assertEquals(StatusCode.FIELD_CUSTOM_VALIDATION_EXCEPTION, results[i].getErrors()[0].getStatusCode());
            System.assertEquals(System.Label.PW16_ERP_Not_Available, results[i].getErrors()[0].getMessage());
        }
        System.assertEquals(true, results[3].isSuccess(), 'A held return remains possible.');
    }

    @IsTest
    static void blocksDirectUpdatesButPermitsOtherStates() {
        List<ReturnOrder> requests = new List<ReturnOrder>{
            PinewickReturnOrderTestFactory.buildReturnOrder('hold-update-1'),
            PinewickReturnOrderTestFactory.buildReturnOrder('hold-update-2'),
            PinewickReturnOrderTestFactory.buildReturnOrder('hold-update-3'),
            PinewickReturnOrderTestFactory.buildReturnOrder('hold-update-4'),
            PinewickReturnOrderTestFactory.buildReturnOrder('hold-update-5')
        };
        insert as system requests;
        requests[0].Pinewick_Processing_State__c = 'Processing';
        requests[1].Pinewick_Processing_State__c = 'RMA Issued';
        requests[2].Pinewick_ERP_RMA_Number__c = 'untrusted-value';
        requests[3].Pinewick_Processing_State__c = 'Awaiting Approval';
        requests[4].Pinewick_Processing_State__c = 'Reconciliation';
        Test.startTest();
        Database.SaveResult[] results = Database.update(requests, false, AccessLevel.SYSTEM_MODE);
        Test.stopTest();
        for (Integer i = 0; i < 3; i++) {
            System.assertEquals(false, results[i].isSuccess());
            System.assertEquals(StatusCode.FIELD_CUSTOM_VALIDATION_EXCEPTION, results[i].getErrors()[0].getStatusCode());
            System.assertEquals(System.Label.PW16_ERP_Not_Available, results[i].getErrors()[0].getMessage());
        }
        System.assertEquals(true, results[3].isSuccess());
        System.assertEquals(true, results[4].isSuccess());
        Map<Id, ReturnOrder> saved = new Map<Id, ReturnOrder>([
            SELECT Pinewick_Processing_State__c, Pinewick_ERP_RMA_Number__c FROM ReturnOrder
            WHERE Id IN :requests WITH SYSTEM_MODE
        ]);
        for (Integer i = 0; i < 3; i++) {
            System.assertEquals(null, saved.get(requests[i].Id).Pinewick_Processing_State__c);
            System.assertEquals(null, saved.get(requests[i].Id).Pinewick_ERP_RMA_Number__c);
        }
        System.assertEquals('Awaiting Approval', saved.get(requests[3].Id).Pinewick_Processing_State__c);
        System.assertEquals('Reconciliation', saved.get(requests[4].Id).Pinewick_Processing_State__c);
    }

    @IsTest
    static void handlerComparisonAllowsUnchangedGuardedValues() {
        ReturnOrder inserted = PinewickReturnOrderTestFactory.buildReturnOrder('preexisting-state');
        insert as system inserted;
        ReturnOrder oldRecord = new ReturnOrder(Id = inserted.Id, Pinewick_Processing_State__c = 'RMA Issued',
            Pinewick_ERP_RMA_Number__c = 'previous-number');
        Map<Id, ReturnOrder> oldRecords = new Map<Id, ReturnOrder>{inserted.Id => oldRecord};
        ReturnOrder unchanged = new ReturnOrder(Id = inserted.Id, Pinewick_Processing_State__c = 'RMA Issued',
            Pinewick_ERP_RMA_Number__c = 'previous-number', Description = 'Unrelated correction');
        ReturnOrder cleared = new ReturnOrder(Id = inserted.Id, Pinewick_Processing_State__c = 'Held',
            Pinewick_ERP_RMA_Number__c = null);
        ReturnOrder changed = new ReturnOrder(Id = inserted.Id, Pinewick_Processing_State__c = 'RMA Issued',
            Pinewick_ERP_RMA_Number__c = 'different-number');
        Test.startTest();
        PinewickReturnOrderHandler.preventUnverifiedErpStates(new List<ReturnOrder>{unchanged, cleared, changed}, oldRecords);
        Test.stopTest();
        System.assertEquals(false, unchanged.hasErrors(), 'The handler accepts unchanged guarded values.');
        System.assertEquals(false, cleared.hasErrors(), 'Clearing old values remains possible.');
        System.assertEquals(true, changed.hasErrors(), 'Changing to an unverified RMA is blocked.');
        System.assertEquals(System.Label.PW16_ERP_Not_Available, changed.getErrors()[0].getMessage());
    }

    @IsTest
    static void bulkInsertHoldsOnlyGuardedRecords() {
        List<ReturnOrder> batch = new List<ReturnOrder>();
        for (Integer i = 0; i < 200; i++) {
            ReturnOrder request = PinewickReturnOrderTestFactory.buildReturnOrder('bulk-' + i);
            request.Pinewick_Processing_State__c = Math.mod(i, 2) == 0 ? 'RMA Issued' : 'Held';
            batch.add(request);
        }
        Test.startTest();
        Database.SaveResult[] results = Database.insert(batch, false, AccessLevel.SYSTEM_MODE);
        Test.stopTest();
        for (Integer i = 0; i < results.size(); i++) {
            System.assertEquals(Math.mod(i, 2) != 0, results[i].isSuccess(), 'Each row must be checked.');
        }
    }
}
