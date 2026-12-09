@isTest
private class PinewickMockSubmissionTest {
    private static String username() { return 'pw16-' + String.valueOf(Crypto.getRandomLong()) + '@example.invalid'; }
    @TestSetup static void setup() {
        User demo = new User(Username=username(), Email='pw16@example.invalid', Alias='pw16', LastName='Mock Tester', ProfileId=UserInfo.getProfileId(), TimeZoneSidKey='America/Los_Angeles', LocaleSidKey='en_US', EmailEncodingKey='UTF-8', LanguageLocaleKey='en_US');
        insert as system demo;
        PermissionSet access = [SELECT Id FROM PermissionSet WHERE Name = 'Pinewick_Mock_Prototype' WITH SYSTEM_MODE LIMIT 1];
        insert as system new PermissionSetAssignment(AssigneeId=demo.Id, PermissionSetId=access.Id);
        System.runAs(demo) { insert as system PinewickMockTestFactory.build('lookup-key'); }
    }
    private static User demoUser() {
        return [SELECT Id FROM User WHERE Alias = 'pw16' AND Email = 'pw16@example.invalid' WITH SYSTEM_MODE ORDER BY CreatedDate DESC LIMIT 1];
    }
    @isTest static void submitAndIssue() {
        System.runAs(demoUser()) {
            Test.startTest();
            Pinewick_Mock_Request__c request = PinewickMockSubmission.submit('issue-key','Synthetic Account','Synthetic Order','L1',2,'L2',1,'other');
            System.assertEquals('Processing',request.Status__c);
            System.assertEquals(null,request.Mock_RMA__c);
            Pinewick_Mock_Request__c issued = PinewickMockSubmission.simulateResponse(request.Id,'issued');
            Test.stopTest();
            System.assertEquals('Issued',issued.Status__c);
            System.assertEquals('SIMULATED-' + String.valueOf(request.Id).substring(0,15),issued.Mock_RMA__c);
            System.assertEquals('L2',issued.Line_Two__c);
            System.assertEquals(1,issued.Quantity_Two__c);
        }
    }
    @isTest static void duplicateIsBlocked() {
        System.runAs(demoUser()) {
            Test.startTest();
            try { PinewickMockSubmission.submit('lookup-key','Synthetic Account','Synthetic Order','L1',2,'L2',1,'other'); System.assert(false,'A duplicate key must not be submitted'); }
            catch (AuraHandledException expected) { System.assertNotEquals(null,expected); }
            Test.stopTest();
            System.assertEquals(1,[SELECT count() FROM Pinewick_Mock_Request__c WHERE Correlation_Key__c='lookup-key' WITH USER_MODE]);
        }
    }
    @isTest static void timeoutNeverRetriesOrProducesRma() {
        System.runAs(demoUser()) {
            Test.startTest();
            Pinewick_Mock_Request__c request = PinewickMockSubmission.findByKey('lookup-key');
            Pinewick_Mock_Request__c result = PinewickMockSubmission.simulateResponse(request.Id,'timeout');
            System.assertEquals('Reconciliation', result.Status__c);
            System.assertEquals(null,result.Mock_RMA__c);
            try { PinewickMockSubmission.simulateResponse(request.Id,'issued'); System.assert(false,'Reconciliation must not be reissued'); }
            catch (AuraHandledException expected) { System.assertNotEquals(null,expected); }
            Test.stopTest();
            System.assertEquals('Reconciliation',PinewickMockSubmission.findByKey('lookup-key').Status__c);
        }
    }
    @isTest static void rejectionAndValidation() {
        System.runAs(demoUser()) {
            Test.startTest();
            Pinewick_Mock_Request__c request = PinewickMockSubmission.findByKey('lookup-key');
            Pinewick_Mock_Request__c result = PinewickMockSubmission.simulateResponse(request.Id,'rejected');
            System.assertEquals('Rejected',result.Status__c); System.assertEquals(null,result.Mock_RMA__c);
            try { PinewickMockSubmission.submit('bad','A','O','L1',0,'L2',1,'other'); System.assert(false,'Zero quantity must fail'); } catch (AuraHandledException expected) { System.assertNotEquals(null,expected); }
            try { PinewickMockSubmission.submit('bad','A','O','L1',1,'l1',1,'other'); System.assert(false,'Duplicate lines must fail'); } catch (AuraHandledException expected) { System.assertNotEquals(null,expected); }
            try { PinewickMockSubmission.submit('bad','A','O','L1',1,'L2',1,'unknown'); System.assert(false,'Unknown reason must fail'); } catch (AuraHandledException expected) { System.assertNotEquals(null,expected); }
            try { PinewickMockSubmission.findByKey('missing'); System.assert(false,'Unknown key must fail'); } catch (AuraHandledException expected) { System.assertNotEquals(null,expected); }
            try { PinewickMockSubmission.simulateResponse(request.Id,'bogus'); System.assert(false,'Invalid outcome must fail'); } catch (AuraHandledException expected) { System.assertNotEquals(null,expected); }
            Test.stopTest();
        }
    }
}
