public with sharing class WarrantySubmissionService {
    @TestVisible private static String csvMappingOverride;

    public class CsvColumn {
        @AuraEnabled public String header { get; set; }
        @AuraEnabled public String fieldApiName { get; set; }
    }

    public static Case getCaseState(Id caseId) {
        if (caseId == null) {
            throw handled(System.Label.Warranty_Submission_Invalid_Case);
        }
        List<Case> claims = [
            SELECT Id, CaseNumber, Warranty_Manufacturer__c, Warranty_Claim_Status__c,
                   Warranty_Submitted_Date__c, Manufacturer_Sent_Date__c,
                   Manufacturer_Decision__c, Manufacturer_Decision_Detail__c,
                   Manufacturer_Submission_Reference__c
            FROM Case
            WHERE Id = :caseId
            WITH USER_MODE
        ];
        if (claims.isEmpty()) {
            throw handled(System.Label.Warranty_Submission_Invalid_Case);
        }
        return claims[0];
    }

    public static void recordManualSubmission(Id caseId, String submissionReference) {
        Case claim = getCaseState(caseId);
        requireManufacturer(claim);
        Case updateClaim = new Case(
            Id = claim.Id,
            Warranty_Claim_Status__c = 'Submitted',
            Warranty_Submitted_Date__c = claim.Warranty_Submitted_Date__c == null ? Date.today() : claim.Warranty_Submitted_Date__c,
            Manufacturer_Submission_Reference__c = submissionReference
        );
        Database.update(new List<Case>{updateClaim}, AccessLevel.USER_MODE);
    }

    public static void markSent(Id caseId, String submissionReference) {
        Case claim = getCaseState(caseId);
        requireManufacturer(claim);
        Case updateClaim = new Case(
            Id = claim.Id,
            Warranty_Claim_Status__c = 'Sent to Manufacturer',
            Warranty_Submitted_Date__c = claim.Warranty_Submitted_Date__c == null ? Date.today() : claim.Warranty_Submitted_Date__c,
            Manufacturer_Sent_Date__c = Date.today(),
            Manufacturer_Submission_Reference__c = String.isBlank(submissionReference)
                ? claim.Manufacturer_Submission_Reference__c
                : submissionReference
        );
        Database.update(new List<Case>{updateClaim}, AccessLevel.USER_MODE);
    }

    public static void recordDecision(Id caseId, String decision, String decisionDetail) {
        if (!new Set<String>{'Repair', 'Replace', 'Deny'}.contains(decision)) {
            throw handled(System.Label.Warranty_Submission_Invalid_Decision);
        }
        Case claim = getCaseState(caseId);
        requireManufacturer(claim);
        Case updateClaim = new Case(
            Id = claim.Id,
            Warranty_Claim_Status__c = 'Decision Recorded',
            Manufacturer_Decision__c = decision,
            Manufacturer_Decision_Detail__c = decisionDetail
        );
        Database.update(new List<Case>{updateClaim}, AccessLevel.USER_MODE);
    }

    public static Id createCsvFile(Id caseId) {
        Case claim = getCaseState(caseId);
        requireManufacturer(claim);
        String mappingJson = csvMappingOverride;
        if (String.isBlank(mappingJson)) {
            List<Warranty_Manufacturer_Submission__mdt> configurations = [
                SELECT Csv_Column_Mapping__c
                FROM Warranty_Manufacturer_Submission__mdt
                WHERE Manufacturer__c = :claim.Warranty_Manufacturer__c
                  AND Submission_Method__c = 'CSV Email'
                LIMIT 1
            ];
            if (configurations.isEmpty()) {
                throw handled(System.Label.Warranty_Submission_Config_Missing);
            }
            mappingJson = configurations[0].Csv_Column_Mapping__c;
        }
        if (String.isBlank(mappingJson)) {
            throw handled(System.Label.Warranty_Submission_Config_Missing);
        }

        List<CsvColumn> columns;
        try {
            columns = (List<CsvColumn>) JSON.deserialize(mappingJson, List<CsvColumn>.class);
        } catch (Exception e) {
            throw handled(System.Label.Warranty_Submission_Config_Missing);
        }
        if (columns == null || columns.isEmpty()) {
            throw handled(System.Label.Warranty_Submission_Config_Missing);
        }

        Set<String> queryFields = new Set<String>{'Id', 'CaseNumber'};
        Map<String, Schema.SObjectField> caseFields = Schema.SObjectType.Case.fields.getMap();
        for (CsvColumn column : columns) {
            if (column == null || String.isBlank(column.header) || String.isBlank(column.fieldApiName)
                || !caseFields.containsKey(column.fieldApiName) || column.fieldApiName.contains('.')) {
                throw handled(System.Label.Warranty_Submission_Config_Missing);
            }
            queryFields.add(column.fieldApiName);
        }

        List<String> fieldNames = new List<String>(queryFields);
        String soql = 'SELECT ' + String.join(fieldNames, ',') + ' FROM Case WHERE Id = :caseId';
        List<SObject> exportRows = Database.queryWithBinds(
            soql,
            new Map<String, Object>{'caseId' => caseId},
            AccessLevel.USER_MODE
        );
        if (exportRows.isEmpty()) {
            throw handled(System.Label.Warranty_Submission_Invalid_Case);
        }

        Map<String, Object> values = exportRows[0].getPopulatedFieldsAsMap();
        String csv = buildCsv(columns, values);
        ContentVersion file = new ContentVersion(
            Title = System.Label.Warranty_Submission_CSV_Title + ' ' + claim.CaseNumber,
            PathOnClient = System.Label.Warranty_Submission_CSV_Title + '-' + claim.CaseNumber + '.csv',
            VersionData = Blob.valueOf(csv),
            FirstPublishLocationId = claim.Id,
            SharingPrivacy = 'P'
        );
        Database.insert(file, AccessLevel.USER_MODE);

        ContentVersion savedFile = [
            SELECT ContentDocumentId, SharingPrivacy
            FROM ContentVersion
            WHERE Id = :file.Id
            WITH USER_MODE
        ];

        Case updateClaim = new Case(
            Id = claim.Id,
            Warranty_Claim_Status__c = 'Submitted',
            Warranty_Submitted_Date__c = claim.Warranty_Submitted_Date__c == null ? Date.today() : claim.Warranty_Submitted_Date__c
        );
        Database.update(new List<Case>{updateClaim}, AccessLevel.USER_MODE);

        return savedFile.ContentDocumentId;
    }

    @TestVisible
    private static String buildCsv(List<CsvColumn> columns, Map<String, Object> values) {
        List<String> rows = new List<String>();
        List<String> headers = new List<String>();
        List<String> cells = new List<String>();
        for (CsvColumn column : columns) {
            headers.add(escapeCsv(column.header));
            Object value = values.get(column.fieldApiName);
            cells.add(escapeCsv(value == null ? '' : String.valueOf(value)));
        }
        rows.add(String.join(headers, ','));
        rows.add(String.join(cells, ','));
        return String.join(rows, '\r\n') + '\r\n';
    }

    private static String escapeCsv(String value) {
        String safeValue = value == null ? '' : value;
        if (safeValue.contains(',') || safeValue.contains('"') || safeValue.contains('\r') || safeValue.contains('\n')) {
            return '"' + safeValue.replace('"', '""') + '"';
        }
        return safeValue;
    }

    private static void requireManufacturer(Case claim) {
        if (String.isBlank(claim.Warranty_Manufacturer__c)) {
            throw handled(System.Label.Warranty_Submission_Manufacturer_Required);
        }
    }

    private static AuraHandledException handled(String message) {
        return new AuraHandledException(message);
    }
}
