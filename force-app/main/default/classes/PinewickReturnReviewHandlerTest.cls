@IsTest
private class PinewickReturnReviewHandlerTest {
    @TestSetup
    static void setupUsers() {
        User approver = PinewickReturnOrderTestFactory.buildUser('decider');
        User branch = PinewickReturnOrderTestFactory.buildUser('branch');
        insert new List<User>{approver, branch};
        PermissionSet permission = [SELECT Id FROM PermissionSet WHERE Name = :PinewickReturnOrderTestFactory.REVIEW_DECIDER_PERMISSION LIMIT 1];
        insert new PermissionSetAssignment(AssigneeId = approver.Id, PermissionSetId = permission.Id);
    }
    private static User userFor(String suffix) {
        return [SELECT Id FROM User WHERE Alias = :suffix LIMIT 1];
    }
    private static ReturnOrder createReturnOrder(String key) {
        ReturnOrder record = PinewickReturnOrderTestFactory.buildReturnOrder(key);
        insert as system record;
        return record;
    }
    @IsTest
    static void decisionRequiresPermissionAndReasonAndRecordsAudit() {
        User approver = userFor('decider');
        User branch = userFor('branch');
        ReturnOrder order = createReturnOrder('review-decision');
        Pinewick_Return_Review__c request = PinewickReturnOrderTestFactory.buildReview(order.Id);
        insert as system request;
        System.runAs(branch) {
            System.assertEquals(false, FeatureManagement.checkPermission('Pinewick_Decide_Return_Review'));
            request.Decision_Status__c = 'Approved';
            request.Decision_Reason__c = 'Unauthorized';
            Database.SaveResult result = Database.update(request, false, AccessLevel.SYSTEM_MODE);
            System.assertEquals(false, result.isSuccess());
            System.assertEquals(System.Label.PW15_Review_Not_Authorized, result.getErrors()[0].getMessage());
        }
        System.runAs(approver) {
            System.assertEquals(true, FeatureManagement.checkPermission('Pinewick_Decide_Return_Review'));
            request.Decision_Reason__c = '   ';
            Database.SaveResult missingReason = Database.update(request, false, AccessLevel.SYSTEM_MODE);
            System.assertEquals(false, missingReason.isSuccess());
            System.assertEquals(System.Label.PW15_Review_Reason_Required, missingReason.getErrors()[0].getMessage());
            request.Decision_Reason__c = '  Reviewed documentation  ';
            Test.startTest();
            update as system request;
            Test.stopTest();
        }
        Pinewick_Return_Review__c saved = [SELECT Decision_Status__c, Decision_Reason__c, Decided_By__c, Decided_At__c FROM Pinewick_Return_Review__c WHERE Id = :request.Id WITH SYSTEM_MODE];
        System.assertEquals('Approved', saved.Decision_Status__c);
        System.assertEquals('Reviewed documentation', saved.Decision_Reason__c);
        System.assertEquals(approver.Id, saved.Decided_By__c);
        System.assertNotEquals(null, saved.Decided_At__c);
    }
    @IsTest
    static void rejectionAndAuditAreImmutable() {
        User approver = userFor('decider');
        ReturnOrder order = createReturnOrder('review-rejection');
        Pinewick_Return_Review__c request = PinewickReturnOrderTestFactory.buildReview(order.Id);
        insert as system request;
        System.runAs(approver) {
            request.Decision_Status__c = 'Rejected';
            request.Decision_Reason__c = 'Not eligible';
            Test.startTest();
            update as system request;
            Test.stopTest();
            request.Decision_Status__c = 'Approved';
            Database.SaveResult changeResult = Database.update(request, false, AccessLevel.SYSTEM_MODE);
            System.assertEquals(false, changeResult.isSuccess());
            System.assertEquals(System.Label.PW15_Review_Invalid, changeResult.getErrors()[0].getMessage());
            Database.DeleteResult deleteResult = Database.delete(request, false, AccessLevel.SYSTEM_MODE);
            System.assertEquals(false, deleteResult.isSuccess());
        }
        Pinewick_Return_Review__c saved = [SELECT Decision_Status__c, Decision_Reason__c, Decided_By__c, Decided_At__c FROM Pinewick_Return_Review__c WHERE Id = :request.Id WITH SYSTEM_MODE];
        System.assertEquals('Rejected', saved.Decision_Status__c);
        System.assertEquals('Not eligible', saved.Decision_Reason__c);
        System.assertEquals(approver.Id, saved.Decided_By__c);
        System.assertNotEquals(null, saved.Decided_At__c);
    }
    @IsTest
    static void cannotSpoofOrChangeAuditFields() {
        ReturnOrder order = createReturnOrder('review-spoof');
        Pinewick_Return_Review__c spoof = PinewickReturnOrderTestFactory.buildReview(order.Id);
        spoof.Decision_Status__c = 'Approved';
        spoof.Decision_Reason__c = 'Spoof';
        Database.SaveResult result = Database.insert(spoof, false, AccessLevel.SYSTEM_MODE);
        System.assertEquals(false, result.isSuccess());
        Pinewick_Return_Review__c pending = PinewickReturnOrderTestFactory.buildReview(order.Id);
        insert as system pending;
        pending.Decided_By__c = UserInfo.getUserId();
        result = Database.update(pending, false, AccessLevel.SYSTEM_MODE);
        System.assertEquals(false, result.isSuccess());
        pending.Decided_By__c = null;
        pending.Decision_Reason__c = 'Premature reason';
        result = Database.update(pending, false, AccessLevel.SYSTEM_MODE);
        System.assertEquals(false, result.isSuccess());
    }
    @IsTest
    static void rejectsTimestampParentAndReasonTampering() {
        User approver = userFor('decider');
        ReturnOrder first = createReturnOrder('review-parent-one');
        ReturnOrder second = createReturnOrder('review-parent-two');
        Pinewick_Return_Review__c request = PinewickReturnOrderTestFactory.buildReview(first.Id);
        insert as system request;
        Database.SaveResult changedTime = Database.update(new Pinewick_Return_Review__c(Id = request.Id, Decided_At__c = System.now()), false, AccessLevel.SYSTEM_MODE);
        System.assertEquals(false, changedTime.isSuccess());
        System.assertEquals(System.Label.PW15_Review_Invalid, changedTime.getErrors()[0].getMessage());
        Database.SaveResult changedParent = Database.update(new Pinewick_Return_Review__c(Id = request.Id, Return_Order__c = second.Id), false, AccessLevel.SYSTEM_MODE);
        System.assertEquals(false, changedParent.isSuccess());
        System.assertEquals(System.Label.PW15_Review_Invalid, changedParent.getErrors()[0].getMessage());
        System.runAs(approver) {
            request.Decision_Status__c = 'Approved';
            request.Decision_Reason__c = 'Original reason';
            Test.startTest();
            update as system request;
            Test.stopTest();
            Database.SaveResult changedReason = Database.update(new Pinewick_Return_Review__c(Id = request.Id, Decision_Reason__c = 'Altered'), false, AccessLevel.SYSTEM_MODE);
            System.assertEquals(false, changedReason.isSuccess());
            System.assertEquals(System.Label.PW15_Review_Invalid, changedReason.getErrors()[0].getMessage());
        }
        Pinewick_Return_Review__c saved = [SELECT Return_Order__c, Decision_Reason__c FROM Pinewick_Return_Review__c WHERE Id = :request.Id WITH SYSTEM_MODE];
        System.assertEquals(first.Id, saved.Return_Order__c);
        System.assertEquals('Original reason', saved.Decision_Reason__c);
    }
    @IsTest
    static void bulkDecisionStampsEveryReview() {
        User approver = userFor('decider');
        ReturnOrder order = createReturnOrder('review-bulk');
        List<Pinewick_Return_Review__c> reviews = new List<Pinewick_Return_Review__c>();
        for (Integer i = 0; i < 200; i++) reviews.add(PinewickReturnOrderTestFactory.buildReview(order.Id));
        insert as system reviews;
        System.runAs(approver) {
            for (Pinewick_Return_Review__c review : reviews) {
                review.Decision_Status__c = 'Approved';
                review.Decision_Reason__c = 'Checked';
            }
            Test.startTest();
            update as system reviews;
            Test.stopTest();
        }
        for (Pinewick_Return_Review__c review : [SELECT Decision_Status__c, Decided_By__c, Decided_At__c FROM Pinewick_Return_Review__c WHERE Id IN :reviews WITH SYSTEM_MODE]) {
            System.assertEquals('Approved', review.Decision_Status__c);
            System.assertEquals(approver.Id, review.Decided_By__c);
            System.assertNotEquals(null, review.Decided_At__c);
        }
    }
}
