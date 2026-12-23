@IsTest
private class ReturnOrderBranchSharingServiceTest {
    @TestSetup
    static void createUsersAndAccess() {
        Profile standardProfile = [SELECT Id FROM Profile WHERE Name = 'Standard User' LIMIT 1];
        Profile adminProfile = [SELECT Id FROM Profile WHERE Name = 'System Administrator' LIMIT 1];
        String suffix = String.valueOf(DateTime.now().getTime());
        insert new List<User>{
            testUser(standardProfile.Id, 'brncha', suffix),
            testUser(standardProfile.Id, 'brnchb', suffix),
            testUser(standardProfile.Id, 'gabemgr', suffix),
            testUser(adminProfile.Id, 'sysadmin', suffix)
        };
        PermissionSet operationsAccess = [SELECT Id FROM PermissionSet WHERE Name = 'Returns_Operations_Fields' LIMIT 1];
        List<PermissionSetAssignment> assignments = new List<PermissionSetAssignment>();
        for (User testUserRecord : [SELECT Id, Alias FROM User WHERE Alias IN ('brncha', 'brnchb', 'gabemgr')]) {
            assignments.add(new PermissionSetAssignment(AssigneeId = testUserRecord.Id, PermissionSetId = operationsAccess.Id));
        }
        insert assignments;
    }

    private static User testUser(Id profileId, String aliasValue, String suffix) {
        return new User(
            Alias = aliasValue,
            Email = aliasValue + '@example.invalid',
            EmailEncodingKey = 'UTF-8',
            LastName = aliasValue,
            LanguageLocaleKey = 'en_US',
            LocaleSidKey = 'en_US',
            ProfileId = profileId,
            TimeZoneSidKey = 'America/Los_Angeles',
            Username = aliasValue + '.' + suffix + '@example.invalid'
        );
    }

    private static User userByAlias(String aliasValue) {
        return [SELECT Id FROM User WHERE Alias = :aliasValue LIMIT 1];
    }

    private static Boolean hasReturnShare(Id parentId, Id userId) {
        return ![SELECT Id FROM ReturnOrderShare WHERE ParentId = :parentId AND UserOrGroupId = :userId AND RowCause = 'Branch_Staff__c' LIMIT 1].isEmpty();
    }

    private static Boolean hasBranchShare(Id parentId, Id userId) {
        return ![SELECT Id FROM Branch__Share WHERE ParentId = :parentId AND UserOrGroupId = :userId AND RowCause = 'Branch_Staff__c' LIMIT 1].isEmpty();
    }

    private static Boolean canRead(Id userId, Id recordId) {
        List<UserRecordAccess> accessRows = [SELECT RecordId, HasReadAccess FROM UserRecordAccess WHERE UserId = :userId AND RecordId = :recordId];
        return !accessRows.isEmpty() && accessRows[0].HasReadAccess;
    }

    private static Set<Id> visibleReturnsAs(Id userId) {
        User runUser = [SELECT Id FROM User WHERE Id = :userId LIMIT 1];
        Set<Id> visibleIds = new Set<Id>();
        System.runAs(runUser) {
            for (ReturnOrder row : [SELECT Id FROM ReturnOrder WITH USER_MODE]) visibleIds.add(row.Id);
        }
        return visibleIds;
    }

    @IsTest
    static void sharesAssignedBranchesAndAllBranchAccessThenRevokes() {
        User adminUser = userByAlias('sysadmin');
        User northStaff = userByAlias('brncha');
        User southStaff = userByAlias('brnchb');
        User allBranchManager = userByAlias('gabemgr');
        Branch__c north = new Branch__c(Name = 'North');
        Branch__c south = new Branch__c(Name = 'South');
        Branch__c west = new Branch__c(Name = 'West');
        ReturnOrder northReturn = new ReturnOrder(Status = 'Draft');
        ReturnOrder southReturn = new ReturnOrder(Status = 'Draft');
        ReturnOrder westReturn = new ReturnOrder(Status = 'Draft');
        Branch_User_Assignment__c northAssignment = new Branch_User_Assignment__c(User__c = northStaff.Id, Is_Active__c = true);
        Branch_User_Assignment__c southAssignment = new Branch_User_Assignment__c(User__c = southStaff.Id, Is_Active__c = true);
        Branch_User_Assignment__c managerAssignment = new Branch_User_Assignment__c(User__c = allBranchManager.Id, All_Branches__c = true, Is_Active__c = true);

        System.runAs(adminUser) {
            Database.insert(new List<Branch__c>{ north, south }, true, AccessLevel.SYSTEM_MODE);
            northAssignment.Branch__c = north.Id;
            southAssignment.Branch__c = south.Id;
            northReturn.Return_Branch__c = north.Id;
            southReturn.Return_Branch__c = south.Id;
            Database.insert(new List<ReturnOrder>{ northReturn, southReturn }, true, AccessLevel.SYSTEM_MODE);
            Database.insert(new List<Branch_User_Assignment__c>{ northAssignment, southAssignment, managerAssignment }, true, AccessLevel.SYSTEM_MODE);

            System.assertEquals(true, hasReturnShare(northReturn.Id, northStaff.Id));
            System.assertEquals(false, hasReturnShare(northReturn.Id, southStaff.Id));
            System.assertEquals(true, hasReturnShare(northReturn.Id, allBranchManager.Id));
            System.assertEquals(true, hasReturnShare(southReturn.Id, southStaff.Id));
            System.assertEquals(false, hasReturnShare(southReturn.Id, northStaff.Id));
            System.assertEquals(true, hasReturnShare(southReturn.Id, allBranchManager.Id));
            System.assertEquals(true, hasBranchShare(north.Id, northStaff.Id));
            System.assertEquals(false, hasBranchShare(north.Id, southStaff.Id));
            System.assertEquals(true, canRead(northStaff.Id, northReturn.Id));
            System.assertEquals(false, canRead(northStaff.Id, southReturn.Id));
            System.assertEquals(true, canRead(allBranchManager.Id, northReturn.Id));
            System.assertEquals(true, canRead(allBranchManager.Id, southReturn.Id));

            Database.insert(west, true, AccessLevel.SYSTEM_MODE);
            westReturn.Return_Branch__c = west.Id;
            Database.insert(westReturn, true, AccessLevel.SYSTEM_MODE);
            System.assertEquals(true, hasBranchShare(west.Id, allBranchManager.Id));
            System.assertEquals(true, hasReturnShare(westReturn.Id, allBranchManager.Id));
            System.assertEquals(false, hasReturnShare(westReturn.Id, northStaff.Id));

            Database.delete(westReturn, true, AccessLevel.SYSTEM_MODE);
            System.assertEquals(false, hasReturnShare(westReturn.Id, allBranchManager.Id));
            Database.undelete(westReturn, true, AccessLevel.SYSTEM_MODE);
            System.assertEquals(true, hasReturnShare(westReturn.Id, allBranchManager.Id));
            System.assertEquals(true, canRead(allBranchManager.Id, westReturn.Id));
        }

        Set<Id> northVisible = visibleReturnsAs(northStaff.Id);
        System.assertEquals(true, northVisible.contains(northReturn.Id));
        System.assertEquals(false, northVisible.contains(southReturn.Id));
        System.assertEquals(false, northVisible.contains(westReturn.Id));
        Set<Id> southVisible = visibleReturnsAs(southStaff.Id);
        System.assertEquals(true, southVisible.contains(southReturn.Id));
        System.assertEquals(false, southVisible.contains(northReturn.Id));
        System.assertEquals(false, southVisible.contains(westReturn.Id));
        Set<Id> managerVisible = visibleReturnsAs(allBranchManager.Id);
        System.assertEquals(true, managerVisible.contains(northReturn.Id));
        System.assertEquals(true, managerVisible.contains(southReturn.Id));
        System.assertEquals(true, managerVisible.contains(westReturn.Id));

        System.runAs(adminUser) {
            northReturn.Return_Branch__c = south.Id;
            Database.update(northReturn, true, AccessLevel.SYSTEM_MODE);
            System.assertEquals(false, hasReturnShare(northReturn.Id, northStaff.Id));
            System.assertEquals(true, hasReturnShare(northReturn.Id, southStaff.Id));
            System.assertEquals(true, canRead(southStaff.Id, northReturn.Id));
            System.assertEquals(true, hasReturnShare(northReturn.Id, allBranchManager.Id));

            southAssignment.Is_Active__c = false;
            Database.update(southAssignment, true, AccessLevel.SYSTEM_MODE);
            System.assertEquals(false, hasReturnShare(northReturn.Id, southStaff.Id));
            System.assertEquals(false, hasReturnShare(southReturn.Id, southStaff.Id));
            System.assertEquals(false, hasBranchShare(south.Id, southStaff.Id));
            System.assertEquals(false, canRead(southStaff.Id, northReturn.Id));
            System.assertEquals(false, canRead(southStaff.Id, southReturn.Id));
            System.assertEquals(true, canRead(allBranchManager.Id, northReturn.Id));
        }

        System.assertEquals(false, visibleReturnsAs(southStaff.Id).contains(northReturn.Id));
        System.assertEquals(false, visibleReturnsAs(southStaff.Id).contains(southReturn.Id));
        System.assertEquals(true, visibleReturnsAs(allBranchManager.Id).contains(westReturn.Id));
    }
}
