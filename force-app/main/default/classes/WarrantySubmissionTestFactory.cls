@IsTest
public class WarrantySubmissionTestFactory {
    public static Case createCase() {
        Account account = new Account(Name = 'Warranty Test Account');
        Database.insert(account, AccessLevel.SYSTEM_MODE);

        Contact contact = new Contact(
            LastName = 'Warranty Test Contact',
            AccountId = account.Id,
            Email = 'warranty-test@example.com'
        );
        Database.insert(contact, AccessLevel.SYSTEM_MODE);

        Case claim = new Case(
            AccountId = account.Id,
            ContactId = contact.Id,
            Origin = 'Web',
            Status = 'New',
            Subject = 'Warranty test claim',
            Warranty_Claim_Status__c = 'Submitted',
            Description = 'Leak, "urgent"',
            Warranty_Manufacturer__c = 'Test Manufacturer'
        );
        Database.insert(claim, AccessLevel.SYSTEM_MODE);
        return claim;
    }

    public static User getCurrentUser() {
        return [SELECT Id FROM User WHERE Id = :UserInfo.getUserId()];
    }
}
