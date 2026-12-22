public with sharing class PinewickMockSubmission {
    private static final String TRAINING_PERMISSION = 'Pinewick_Mock_Training_Access';
    private static final Set<String> REASONS = new Set<String>{
        'over-ordered', 'wrong item ordered', 'wrong item shipped', 'damaged in transit',
        'defective', 'changed mind', 'duplicate order', 'quality issue', 'other'
    };
    @TestVisible private static Boolean failChildInsertForTest = false;
    @TestVisible private static Boolean failEnqueueForTest = false;
    private static Boolean serviceWriteContext = false;

    private static void requireTrainingAccess() {
        if (UserInfo.getUserType() != 'Standard' || !FeatureManagement.checkPermission(TRAINING_PERMISSION)) {
            throw new AuraHandledException(Label.PW16_AccessDenied);
        }
    }

    public static Boolean isServiceWriteContext() {
        return serviceWriteContext;
    }

    private static void beginServiceWrite() {
        requireTrainingAccess();
        serviceWriteContext = true;
    }

    private static void endServiceWrite() {
        serviceWriteContext = false;
    }

    private static final Set<String> ALLOWED_ACCOUNT_REFERENCES = new Set<String>{
        'SYNTHETIC-ACCOUNT-001', 'SYNTHETIC-ACCOUNT-002', 'SYNTHETIC-ACCOUNT-003',
        'SYNTHETIC-ACCOUNT-004', 'SYNTHETIC-ACCOUNT-005', 'SYNTHETIC-ACCOUNT-006',
        'SYNTHETIC-ACCOUNT-007', 'SYNTHETIC-ACCOUNT-008', 'SYNTHETIC-ACCOUNT-009',
        'SYNTHETIC-ACCOUNT-010', 'SYNTHETIC-ACCOUNT-011', 'SYNTHETIC-ACCOUNT-012',
        'SYNTHETIC-ACCOUNT-100'
    };
    private static final Set<String> ALLOWED_ORDER_REFERENCES = new Set<String>{
        'SYNTHETIC-ORDER-001', 'SYNTHETIC-ORDER-002', 'SYNTHETIC-ORDER-003',
        'SYNTHETIC-ORDER-004', 'SYNTHETIC-ORDER-005', 'SYNTHETIC-ORDER-006',
        'SYNTHETIC-ORDER-007', 'SYNTHETIC-ORDER-008', 'SYNTHETIC-ORDER-009',
        'SYNTHETIC-ORDER-010', 'SYNTHETIC-ORDER-011', 'SYNTHETIC-ORDER-012',
        'SYNTHETIC-ORDER-100'
    };
    private static final Set<String> ALLOWED_LINE_REFERENCES = new Set<String>{
        'SYNTHETIC-LINE-001', 'SYNTHETIC-LINE-002', 'SYNTHETIC-LINE-003',
        'SYNTHETIC-LINE-004', 'SYNTHETIC-LINE-005', 'SYNTHETIC-LINE-006',
        'SYNTHETIC-LINE-007', 'SYNTHETIC-LINE-008', 'SYNTHETIC-LINE-009',
        'SYNTHETIC-LINE-010', 'SYNTHETIC-LINE-011', 'SYNTHETIC-LINE-012',
        'SYNTHETIC-LINE-051', 'SYNTHETIC-LINE-052', 'SYNTHETIC-LINE-061',
        'SYNTHETIC-LINE-062', 'SYNTHETIC-LINE-071', 'SYNTHETIC-LINE-072',
        'SYNTHETIC-LINE-081', 'SYNTHETIC-LINE-082', 'SYNTHETIC-LINE-091',
        'SYNTHETIC-LINE-092', 'SYNTHETIC-LINE-100', 'SYNTHETIC-LINE-101',
        'SYNTHETIC-LINE-102', 'SYNTHETIC-LINE-111', 'SYNTHETIC-LINE-112',
        'SYNTHETIC-LINE-121', 'SYNTHETIC-LINE-122', 'SYNTHETIC-PRODUCT-A',
        'SYNTHETIC-PRODUCT-B', 'SYNTHETIC-LINE-C'
    };

    private static Boolean isAllowedReference(String value, Set<String> allowedValues) {
        return !String.isBlank(value) && allowedValues.contains(value.trim().toUpperCase());
    }

    private static Boolean validQuantity(Decimal quantity) {
        return quantity != null && quantity > 0 && quantity <= 999999999 && quantity.setScale(0) == quantity;
    }

    private static Boolean validCorrelationKey(String correlationKey) {
        if (String.isBlank(correlationKey)) {
            return false;
        }
        String normalizedKey = correlationKey.trim();
        if (normalizedKey.length() != 41 || !normalizedKey.startsWith('TRAINING-')) {
            return false;
        }
        String token = normalizedKey.substring(9).toUpperCase();
        String hexadecimalCharacters = '0123456789ABCDEF';
        for (Integer index = 0; index < token.length(); index++) {
            if (!hexadecimalCharacters.contains(token.substring(index, index + 1))) {
                return false;
            }
        }
        return true;
    }

    @AuraEnabled
    public static Pinewick_Mock_Request__c submitLines(String correlationKey, String accountRef, String orderRef, String linesJson) {
        requireTrainingAccess();
        if (!validCorrelationKey(correlationKey) || String.isBlank(accountRef) || accountRef.trim().length() > 80 || String.isBlank(orderRef) || orderRef.trim().length() > 80 || String.isBlank(linesJson)) {
            throw new AuraHandledException(Label.PW16_Invalid);
        }
        if (!isAllowedReference(accountRef, ALLOWED_ACCOUNT_REFERENCES) ||
            !isAllowedReference(orderRef, ALLOWED_ORDER_REFERENCES)) {
            throw new AuraHandledException(Label.PW16_TrainingOnly);
        }

        List<PinewickMockSubmissionLineInput> requestedLines;
        try {
            requestedLines = (List<PinewickMockSubmissionLineInput>) JSON.deserializeStrict(
                linesJson,
                List<PinewickMockSubmissionLineInput>.class
            );
        } catch (Exception e) {
            throw new AuraHandledException(Label.PW16_Invalid);
        }
        if (requestedLines == null || requestedLines.size() < 2) {
            throw new AuraHandledException(Label.PW16_Invalid);
        }

        Set<String> lineKeys = new Set<String>();
        List<Pinewick_Mock_Request_Line__c> lineRecords = new List<Pinewick_Mock_Request_Line__c>();
        for (PinewickMockSubmissionLineInput line : requestedLines) {
            if (line == null || String.isBlank(line.lineReference) || line.lineReference.trim().length() > 80 ||
                !validQuantity(line.quantity) || !REASONS.contains(line.reason)) {
                throw new AuraHandledException(Label.PW16_Invalid);
            }
            if (!isAllowedReference(line.lineReference, ALLOWED_LINE_REFERENCES)) {
                throw new AuraHandledException(Label.PW16_TrainingOnly);
            }
            String normalizedLine = line.lineReference.trim();
            String normalizedKey = normalizedLine.toLowerCase();
            if (lineKeys.contains(normalizedKey)) {
                throw new AuraHandledException(Label.PW16_Invalid);
            }
            lineKeys.add(normalizedKey);
            lineRecords.add(new Pinewick_Mock_Request_Line__c(
                Order_Line_Reference__c=normalizedLine,
                Requested_Quantity__c=line.quantity,
                Reason_Code__c=line.reason
            ));
        }

        PinewickMockSubmissionLineInput firstLine = requestedLines[0];
        PinewickMockSubmissionLineInput secondLine = requestedLines[1];
        Pinewick_Mock_Request__c request = new Pinewick_Mock_Request__c(
            OwnerId=UserInfo.getUserId(),
            Correlation_Key__c=correlationKey.trim(),
            Account_Reference__c=accountRef.trim(),
            Order_Reference__c=orderRef.trim(),
            Line_One__c=firstLine.lineReference.trim(),
            Quantity_One__c=firstLine.quantity,
            Line_Two__c=secondLine.lineReference.trim(),
            Quantity_Two__c=secondLine.quantity,
            Reason__c=firstLine.reason,
            Status__c='Processing'
        );

        Savepoint savepoint = Database.setSavepoint();
        try {
            beginServiceWrite();
            try {
                insert as system request;
                for (Pinewick_Mock_Request_Line__c lineRecord : lineRecords) {
                    lineRecord.Request__c = request.Id;
                }
                if (Test.isRunningTest() && failChildInsertForTest) {
                    lineRecords[0].Reason_Code__c = null;
                }
                insert as system lineRecords;
            } finally {
                endServiceWrite();
            }
        } catch (DmlException e) {
            Database.rollback(savepoint);
            for (Integer i = 0; i < e.getNumDml(); i++) {
                if (e.getDmlStatusCode(i) == 'DUPLICATE_VALUE') {
                    throw new AuraHandledException(Label.PW16_Duplicate);
                }
            }
            throw new AuraHandledException(Label.PW16_Error);
        }
        return findByKey(correlationKey.trim());
    }

    @AuraEnabled
    public static Pinewick_Mock_Request__c submit(String correlationKey, String accountRef, String orderRef, String lineOne, Decimal quantityOne, String lineTwo, Decimal quantityTwo, String reason) {
        PinewickMockSubmissionLineInput firstLine = new PinewickMockSubmissionLineInput();
        firstLine.lineReference = lineOne;
        firstLine.quantity = quantityOne;
        firstLine.reason = reason;
        PinewickMockSubmissionLineInput secondLine = new PinewickMockSubmissionLineInput();
        secondLine.lineReference = lineTwo;
        secondLine.quantity = quantityTwo;
        secondLine.reason = reason;
        return submitLines(
            correlationKey,
            accountRef,
            orderRef,
            JSON.serialize(new List<PinewickMockSubmissionLineInput>{firstLine, secondLine})
        );
    }

    @AuraEnabled
    public static Pinewick_Mock_Request__c findByKey(String correlationKey) {
        requireTrainingAccess();
        if (!validCorrelationKey(correlationKey)) {
            throw new AuraHandledException(Label.PW16_Invalid);
        }
        String normalizedKey = correlationKey.trim();
        Id currentUserId = UserInfo.getUserId();
        List<Pinewick_Mock_Request__c> matches = [
            SELECT Id, Name, Correlation_Key__c, Account_Reference__c, Order_Reference__c,
                Line_One__c, Quantity_One__c, Line_Two__c, Quantity_Two__c, Reason__c,
                Status__c, Mock_RMA__c, Failure_Summary__c, Next_Action__c, Response_Queued__c,
                (SELECT Id, Order_Line_Reference__c, Requested_Quantity__c, Reason_Code__c
                    FROM Request_Lines__r ORDER BY CreatedDate ASC)
            FROM Pinewick_Mock_Request__c
            WHERE Correlation_Key__c = :normalizedKey AND OwnerId = :currentUserId
            WITH USER_MODE
            LIMIT 1
        ];
        if (matches.isEmpty()) {
            throw new AuraHandledException(Label.PW16_NotFound);
        }
        return matches[0];
    }

    @AuraEnabled
    public static Pinewick_Mock_Request__c queueSimulatedResponse(Id requestId, String outcome) {
        requireTrainingAccess();
        Boolean testOnlyFailure = Test.isRunningTest() && outcome == 'test-failure';
        if (requestId == null || (!new Set<String>{'issued', 'rejected', 'timeout'}.contains(outcome) && !testOnlyFailure)) {
            throw new AuraHandledException(Label.PW16_Invalid);
        }
        Id currentUserId = UserInfo.getUserId();
        List<Pinewick_Mock_Request__c> matches = [
            SELECT Id, Correlation_Key__c, Status__c, Response_Queued__c
            FROM Pinewick_Mock_Request__c
            WHERE Id = :requestId AND OwnerId = :currentUserId
            WITH USER_MODE
            FOR UPDATE
        ];
        if (matches.isEmpty()) {
            throw new AuraHandledException(Label.PW16_NotFound);
        }
        Pinewick_Mock_Request__c request = matches[0];
        if (request.Status__c != 'Processing' || request.Response_Queued__c) {
            throw new AuraHandledException(Label.PW16_Transition);
        }
        request.Response_Queued__c = true;
        Savepoint enqueueSavepoint = Database.setSavepoint();
        try {
            beginServiceWrite();
            try {
                update as system request;
            } finally {
                endServiceWrite();
            }
            if (Test.isRunningTest() && failEnqueueForTest) {
                throw new IllegalArgumentException(Label.PW16_Error);
            }
            System.enqueueJob(new PinewickMockRmaQueueable(request.Id, outcome));
        } catch (Exception e) {
            Database.rollback(enqueueSavepoint);
            throw new AuraHandledException(Label.PW16_Error);
        }
        return findByKey(request.Correlation_Key__c);
    }

    @AuraEnabled
    public static List<Pinewick_Mock_Request__c> listForRecovery() {
        requireTrainingAccess();
        Id currentUserId = UserInfo.getUserId();
        List<Pinewick_Mock_Request__c> requests = [
            SELECT Id, Name, Correlation_Key__c, Account_Reference__c, Order_Reference__c,
                Status__c, Mock_RMA__c, Failure_Summary__c, Next_Action__c,
                Response_Queued__c, LastModifiedDate,
                (SELECT Id, Order_Line_Reference__c, Requested_Quantity__c, Reason_Code__c
                    FROM Request_Lines__r ORDER BY CreatedDate ASC)
            FROM Pinewick_Mock_Request__c
            WHERE OwnerId = :currentUserId
                AND (Status__c IN ('Rejected', 'Reconciliation')
                    OR (Status__c = 'Processing' AND Response_Queued__c = true))
            WITH USER_MODE
            ORDER BY LastModifiedDate DESC
            LIMIT 50
        ];
        for (Pinewick_Mock_Request__c request : requests) {
            if (request.Status__c == 'Processing' && request.Response_Queued__c) {
                request.Next_Action__c = Label.PW16_PendingRecovery;
            }
        }
        return requests;
    }
}