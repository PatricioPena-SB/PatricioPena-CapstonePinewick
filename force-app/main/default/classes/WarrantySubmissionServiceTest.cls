@IsTest
private class WarrantySubmissionServiceTest {
    @TestSetup
    static void assignStaffFieldAccess() {
        Set<Id> permissionSetIds = new Set<Id>();
        for (FieldPermissions grant : [
            SELECT ParentId
            FROM FieldPermissions
            WHERE SObjectType = 'Case'
              AND Field = 'Case.Warranty_Claim_Status__c'
              AND PermissionsEdit = true
        ]) {
            permissionSetIds.add(grant.ParentId);
        }
        List<PermissionSet> staffPermissionSets = [
            SELECT Id
            FROM PermissionSet
            WHERE Id IN :permissionSetIds
              AND IsOwnedByProfile = false
        ];
        System.assert(!staffPermissionSets.isEmpty(), 'The staff warranty field grant must be present for tests.');
        Database.insert(
            new PermissionSetAssignment(
                AssigneeId = UserInfo.getUserId(),
                PermissionSetId = staffPermissionSets[0].Id
            ),
            AccessLevel.SYSTEM_MODE
        );
    }

    @IsTest
    static void testCsvUsesConfiguredOrderAndEscapesValues() {
        WarrantySubmissionService.CsvColumn caseNumber = new WarrantySubmissionService.CsvColumn();
        caseNumber.header = 'Case Number';
        caseNumber.fieldApiName = 'CaseNumber';
        WarrantySubmissionService.CsvColumn details = new WarrantySubmissionService.CsvColumn();
        details.header = 'Details';
        details.fieldApiName = 'Description';

        String csv = WarrantySubmissionService.buildCsv(
            new List<WarrantySubmissionService.CsvColumn>{caseNumber, details},
            new Map<String, Object>{'CaseNumber' => '00001234', 'Description' => 'Leak, "urgent"'}
        );

        System.assertEquals('Case Number,Details\r\n00001234,"Leak, ""urgent"""\r\n', csv);
    }

    @IsTest
    static void testGenerateCsvSavesPrivateFileAndSubmitsClaim() {
        Case claim = WarrantySubmissionTestFactory.createCase();
        WarrantySubmissionService.csvMappingOverride = '[{"header":"Case Number","fieldApiName":"CaseNumber"},{"header":"Details","fieldApiName":"Description"}]';
        User staffUser = WarrantySubmissionTestFactory.getCurrentUser();

        Test.startTest();
        Id contentDocumentId;
        System.runAs(staffUser) {
            contentDocumentId = WarrantySubmissionController.generateCsv(claim.Id);
        }
        Test.stopTest();
        WarrantySubmissionService.csvMappingOverride = null;

        Case saved;
        System.runAs(staffUser) {
            saved = [
                SELECT CaseNumber, Warranty_Claim_Status__c, Warranty_Submitted_Date__c
                FROM Case
                WHERE Id = :claim.Id
            ];
        }
        List<SObject> fileLinks = Database.queryWithBinds(
            'SELECT Id FROM ContentDocumentLink WHERE ContentDocumentId = :documentId AND LinkedEntityId = :caseId',
            new Map<String, Object>{'documentId' => contentDocumentId, 'caseId' => claim.Id},
            AccessLevel.SYSTEM_MODE
        );
        List<SObject> savedFiles = Database.queryWithBinds(
            'SELECT VersionData, SharingPrivacy FROM ContentVersion WHERE ContentDocumentId = :documentId ORDER BY VersionNumber DESC LIMIT 1',
            new Map<String, Object>{'documentId' => contentDocumentId},
            AccessLevel.SYSTEM_MODE
        );
        System.assertEquals('Submitted', saved.Warranty_Claim_Status__c);
        System.assertEquals(Date.today(), saved.Warranty_Submitted_Date__c);
        System.assertEquals(1, fileLinks.size());
        System.assertEquals('P', (String) savedFiles[0].get('SharingPrivacy'));
        System.assertEquals(
            'Case Number,Details\r\n' + saved.CaseNumber + ',"Leak, ""urgent"""\r\n',
            ((Blob) savedFiles[0].get('VersionData')).toString()
        );
    }

    @IsTest
    static void testGenerateCsvWithoutManufacturerMappingStopsGeneration() {
        Case claim = WarrantySubmissionTestFactory.createCase();
        WarrantySubmissionService.csvMappingOverride = null;
        User staffUser = WarrantySubmissionTestFactory.getCurrentUser();
        Boolean errorWasHandled = false;

        Test.startTest();
        System.runAs(staffUser) {
            try {
                WarrantySubmissionController.generateCsv(claim.Id);
            } catch (AuraHandledException error) {
                errorWasHandled = true;
            }
        }
        Test.stopTest();

        Case unchanged;
        System.runAs(staffUser) {
            unchanged = [
                SELECT Warranty_Claim_Status__c, Warranty_Submitted_Date__c
                FROM Case
                WHERE Id = :claim.Id
            ];
        }
        List<SObject> fileLinks = Database.queryWithBinds(
            'SELECT Id FROM ContentDocumentLink WHERE LinkedEntityId = :caseId',
            new Map<String, Object>{'caseId' => claim.Id},
            AccessLevel.SYSTEM_MODE
        );
        System.assert(errorWasHandled, 'Missing manufacturer mapping must return a handled error.');
        System.assertEquals('Submitted', unchanged.Warranty_Claim_Status__c);
        System.assertEquals(null, unchanged.Warranty_Submitted_Date__c);
        System.assertEquals(0, fileLinks.size());
    }

    @IsTest
    static void testManualSubmissionMovesClaimToSubmitted() {
        Case claim = WarrantySubmissionTestFactory.createCase();
        User staffUser = WarrantySubmissionTestFactory.getCurrentUser();

        Test.startTest();
        System.runAs(staffUser) {
            WarrantySubmissionController.recordManualSubmission(claim.Id, 'Email subject 123');
        }
        Test.stopTest();

        Case saved;
        System.runAs(staffUser) {
            saved = [
                SELECT Warranty_Claim_Status__c, Warranty_Submitted_Date__c, Manufacturer_Submission_Reference__c
                FROM Case
                WHERE Id = :claim.Id
            ];
        }
        System.assertEquals('Submitted', saved.Warranty_Claim_Status__c);
        System.assertEquals(Date.today(), saved.Warranty_Submitted_Date__c);
        System.assertEquals('Email subject 123', saved.Manufacturer_Submission_Reference__c);
    }

    @IsTest
    static void testMarkSentRecordsDateAndReference() {
        Case claim = WarrantySubmissionTestFactory.createCase();
        User staffUser = WarrantySubmissionTestFactory.getCurrentUser();

        Test.startTest();
        System.runAs(staffUser) {
            WarrantySubmissionController.markSent(claim.Id, 'Manufacturer ticket 456');
        }
        Test.stopTest();

        Case saved;
        System.runAs(staffUser) {
            saved = [
                SELECT Warranty_Claim_Status__c, Warranty_Submitted_Date__c, Manufacturer_Sent_Date__c,
                       Manufacturer_Submission_Reference__c
                FROM Case
                WHERE Id = :claim.Id
            ];
        }
        System.assertEquals('Sent to Manufacturer', saved.Warranty_Claim_Status__c);
        System.assertEquals(Date.today(), saved.Warranty_Submitted_Date__c);
        System.assertEquals(Date.today(), saved.Manufacturer_Sent_Date__c);
        System.assertEquals('Manufacturer ticket 456', saved.Manufacturer_Submission_Reference__c);
    }

    @IsTest
    static void testRecordDecisionSetsDecisionAndStatus() {
        Case claim = WarrantySubmissionTestFactory.createCase();
        User staffUser = WarrantySubmissionTestFactory.getCurrentUser();

        Test.startTest();
        System.runAs(staffUser) {
            WarrantySubmissionController.recordDecision(claim.Id, 'Repair', 'Replace seal');
        }
        Test.stopTest();

        Case saved;
        System.runAs(staffUser) {
            saved = [
                SELECT Warranty_Claim_Status__c, Manufacturer_Decision__c, Manufacturer_Decision_Detail__c
                FROM Case
                WHERE Id = :claim.Id
            ];
        }
        System.assertEquals('Decision Recorded', saved.Warranty_Claim_Status__c);
        System.assertEquals('Repair', saved.Manufacturer_Decision__c);
        System.assertEquals('Replace seal', saved.Manufacturer_Decision_Detail__c);
    }

    @IsTest
    static void testStaffStateLoadsCaseData() {
        Case claim = WarrantySubmissionTestFactory.createCase();
        User staffUser = WarrantySubmissionTestFactory.getCurrentUser();

        Test.startTest();
        Case state;
        System.runAs(staffUser) {
            state = WarrantySubmissionController.getCaseState(claim.Id);
        }
        Test.stopTest();

        System.assertEquals(claim.Id, state.Id);
        System.assertEquals('Test Manufacturer', state.Warranty_Manufacturer__c);
    }

    @IsTest
    static void testBuyerClaimsAreContactScoped() {
        Case claim = WarrantySubmissionTestFactory.createCase();
        User staffUser = WarrantySubmissionTestFactory.getCurrentUser();

        Test.startTest();
        List<Case> claims;
        System.runAs(staffUser) {
            claims = WarrantyClaimStatusController.getClaimsForContact(claim.ContactId);
        }
        Test.stopTest();

        System.assertEquals(1, claims.size());
        System.assertEquals(claim.Id, claims[0].Id);
    }

    @IsTest
    static void testBuyerClaimsForCurrentUserCanLoad() {
        User staffUser = WarrantySubmissionTestFactory.getCurrentUser();

        Test.startTest();
        List<Case> claims;
        System.runAs(staffUser) {
            claims = WarrantyClaimStatusController.getMyClaims();
        }
        Test.stopTest();

        System.assertNotEquals(null, claims);
    }
}
