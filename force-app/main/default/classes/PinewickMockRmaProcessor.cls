// S1-STANDARD-EXCEPTION apex.sharing-declared: This non-Aura worker uses SYSTEM_MODE only for mock request IDs queued by the guarded internal training service, so recovery still works if the enqueuing user loses record access.
public without sharing class PinewickMockRmaProcessor {
    private static Boolean serviceWriteContext = false;

    public static Boolean isServiceWriteContext() {
        return serviceWriteContext;
    }

    private static void beginServiceWrite() {
        serviceWriteContext = true;
    }

    private static void endServiceWrite() {
        serviceWriteContext = false;
    }

    public static void applyQueuedResponse(Id requestId, String outcome) {
        List<Pinewick_Mock_Request__c> matches = [
            SELECT Id, Status__c, Response_Queued__c, Mock_RMA__c,
                Failure_Summary__c, Next_Action__c
            FROM Pinewick_Mock_Request__c
            WHERE Id = :requestId
            WITH SYSTEM_MODE
            FOR UPDATE
        ];
        if (matches.isEmpty()) {
            return;
        }
        Pinewick_Mock_Request__c request = matches[0];
        if (request.Status__c != 'Processing' || !request.Response_Queued__c) {
            return;
        }
        if (!new Set<String>{'issued', 'rejected', 'timeout'}.contains(outcome)) {
            throw new IllegalArgumentException(Label.PW16_Invalid);
        }

        request.Response_Queued__c = false;
        if (outcome == 'issued') {
            request.Status__c = 'Issued';
            request.Mock_RMA__c = 'SIMULATED-' + String.valueOf(request.Id).substring(0, 15);
            request.Failure_Summary__c = null;
            request.Next_Action__c = null;
        } else if (outcome == 'rejected') {
            request.Status__c = 'Rejected';
            request.Failure_Summary__c = Label.PW16_Rejected;
            request.Next_Action__c = Label.PW16_RecoveryFollowUp;
        } else {
            request.Status__c = 'Reconciliation';
            request.Failure_Summary__c = Label.PW16_Reconcile;
            request.Next_Action__c = Label.PW16_RecoveryFollowUp;
        }
        beginServiceWrite();
        try {
            update as system request;
        } finally {
            endServiceWrite();
        }
    }

    public static void markQueueFailureForReconciliation(Id requestId) {
        List<Pinewick_Mock_Request__c> matches = [
            SELECT Id, Status__c, Response_Queued__c
            FROM Pinewick_Mock_Request__c
            WHERE Id = :requestId
            WITH SYSTEM_MODE
            FOR UPDATE
        ];
        if (matches.isEmpty()) {
            return;
        }
        Pinewick_Mock_Request__c request = matches[0];
        if (request.Status__c != 'Processing' || !request.Response_Queued__c) {
            return;
        }
        request.Status__c = 'Reconciliation';
        request.Response_Queued__c = false;
        request.Failure_Summary__c = Label.PW16_QueueFailure;
        request.Next_Action__c = Label.PW16_RecoveryFollowUp;
        beginServiceWrite();
        try {
            update as system request;
        } finally {
            endServiceWrite();
        }
    }


}