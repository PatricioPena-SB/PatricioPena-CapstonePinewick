@IsTest
public class PinewickReturnOrderTestFactory {
    // S1-STANDARD-EXCEPTION apex.extend-before-build: PinewickMockTestFactory
    // builds synthetic mock requests, not standard OMS return orders. Keep real
    // ReturnOrder test setup independent of the training mock implementation.
    public static final String REVIEW_DECIDER_PERMISSION = 'Pinewick_Return_Review_Decider';
    public static ReturnOrder buildReturnOrder(String submissionKey) {
        return new ReturnOrder(Status = 'Submitted', Pinewick_Submission_Key__c = submissionKey);
    }
    public static User buildUser(String suffix) {
        String uniqueName = UserInfo.getOrganizationId() + '.' + System.now().getTime() + '.' + suffix;
        return new User(Alias = suffix, Email = uniqueName + '@example.invalid', EmailEncodingKey = 'UTF-8',
            LastName = suffix, LanguageLocaleKey = 'en_US', LocaleSidKey = 'en_US', TimeZoneSidKey = 'America/Los_Angeles',
            ProfileId = UserInfo.getProfileId(), UserName = uniqueName + '@example.invalid');
    }
    public static Pinewick_Return_Review__c buildReview(Id returnOrderId) {
        return new Pinewick_Return_Review__c(Return_Order__c = returnOrderId, Decision_Status__c = 'Pending');
    }
}
