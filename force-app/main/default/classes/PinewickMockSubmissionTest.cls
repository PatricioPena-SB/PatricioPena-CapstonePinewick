@IsTest
private class PinewickMockSubmissionTest {
    private static String username(String suffix) {
        return 'pw16-' + suffix + '-' + String.valueOf(Crypto.getRandomLong()) + '@example.invalid';
    }

    private static String trainingKey(String seed) {
        return 'TRAINING-' + EncodingUtil.convertToHex(
            Crypto.generateDigest('SHA-256', Blob.valueOf(seed))
        ).substring(0, 32).toUpperCase();
    }

    @TestSetup
    static void setup() {
        Profile leastPrivilegeProfile = [
            SELECT Id FROM Profile WHERE Name='Minimum Access - Salesforce' AND UserType='Standard' LIMIT 1
        ];
        User trainingUser = new User(
            Username=username('training'), Email='pw16-training@example.invalid', Alias='pw16tr',
            LastName='Mock Training User', ProfileId=leastPrivilegeProfile.Id,
            TimeZoneSidKey='America/Los_Angeles', LocaleSidKey='en_US',
            EmailEncodingKey='UTF-8', LanguageLocaleKey='en_US'
        );
        User peerTrainingUser = new User(
            Username=username('peer'), Email='pw16-peer@example.invalid', Alias='pw16peer',
            LastName='Mock Peer Training User', ProfileId=leastPrivilegeProfile.Id,
            TimeZoneSidKey='America/Los_Angeles', LocaleSidKey='en_US',
            EmailEncodingKey='UTF-8', LanguageLocaleKey='en_US'
        );
        User unassignedUser = new User(
            Username=username('unassigned'), Email='pw16-unassigned@example.invalid', Alias='pw16un',
            LastName='Mock Unassigned User', ProfileId=leastPrivilegeProfile.Id,
            TimeZoneSidKey='America/Los_Angeles', LocaleSidKey='en_US',
            EmailEncodingKey='UTF-8', LanguageLocaleKey='en_US'
        );
        insert as system new List<User>{trainingUser, peerTrainingUser, unassignedUser};
        PermissionSet access = [
            SELECT Id FROM PermissionSet WHERE Name = 'Pinewick_Mock_Prototype' WITH SYSTEM_MODE LIMIT 1
        ];
        insert as system new List<PermissionSetAssignment>{
            new PermissionSetAssignment(AssigneeId=trainingUser.Id, PermissionSetId=access.Id),
            new PermissionSetAssignment(AssigneeId=peerTrainingUser.Id, PermissionSetId=access.Id)
        };
        System.runAs(trainingUser) {
            PinewickMockSubmission.submit(
                trainingKey('lookup-key'), 'SYNTHETIC-ACCOUNT-001', 'SYNTHETIC-ORDER-001',
                'SYNTHETIC-LINE-001', 2, 'SYNTHETIC-LINE-002', 1, 'other'
            );
        }
    }

    private static User trainingUser() {
        return [SELECT Id FROM User WHERE Alias='pw16tr' AND Email='pw16-training@example.invalid' WITH SYSTEM_MODE LIMIT 1];
    }

    private static User peerTrainingUser() {
        return [SELECT Id FROM User WHERE Alias='pw16peer' AND Email='pw16-peer@example.invalid' WITH SYSTEM_MODE LIMIT 1];
    }

    private static User unassignedUser() {
        return [SELECT Id FROM User WHERE Alias='pw16un' AND Email='pw16-unassigned@example.invalid' WITH SYSTEM_MODE LIMIT 1];
    }

    @IsTest
    static void legacySubmitPersistsChildLinesAndReturnsProcessing() {
        System.runAs(trainingUser()) {
            Test.startTest();
            Pinewick_Mock_Request__c request = PinewickMockSubmission.submit(
                trainingKey('issue-key'), 'SYNTHETIC-ACCOUNT-002', 'SYNTHETIC-ORDER-002',
                'SYNTHETIC-LINE-011', 2, 'SYNTHETIC-LINE-012', 1, 'other'
            );
            Test.stopTest();

            System.assertEquals('Processing', request.Status__c);
            System.assertEquals(null, request.Mock_RMA__c);
            System.assertEquals(2, request.Request_Lines__r.size());
            System.assertEquals('SYNTHETIC-LINE-012', request.Line_Two__c);
            System.assertEquals(1, request.Quantity_Two__c);
        }
    }

    @IsTest
    static void duplicateIsBlocked() {
        System.runAs(trainingUser()) {
            Test.startTest();
            try {
                PinewickMockSubmission.submit(
                    trainingKey('lookup-key'), 'SYNTHETIC-ACCOUNT-001', 'SYNTHETIC-ORDER-001',
                    'SYNTHETIC-LINE-001', 2, 'SYNTHETIC-LINE-002', 1, 'other'
                );
                System.assert(false, 'A duplicate key must not be submitted');
            } catch (AuraHandledException expected) {
                System.assertNotEquals(null, expected);
            }
            Test.stopTest();
            System.assertEquals(1, [SELECT count() FROM Pinewick_Mock_Request__c WHERE Order_Reference__c='SYNTHETIC-ORDER-001' WITH USER_MODE]);
        }
    }

    @IsTest
    static void submitLinesPersistsDistinctLineReasons() {
        System.runAs(trainingUser()) {
            List<Object> requestedLines = new List<Object>{
                new Map<String, Object>{'lineReference' => 'SYNTHETIC-PRODUCT-A', 'quantity' => 2, 'reason' => 'damaged in transit'},
                new Map<String, Object>{'lineReference' => 'SYNTHETIC-PRODUCT-B', 'quantity' => 1, 'reason' => 'defective'},
                new Map<String, Object>{'lineReference' => 'SYNTHETIC-LINE-C', 'quantity' => 4, 'reason' => 'other'}
            };
            Test.startTest();
            Pinewick_Mock_Request__c request = PinewickMockSubmission.submitLines(
                trainingKey('line-set-key'), 'SYNTHETIC-ACCOUNT-003', 'SYNTHETIC-ORDER-003', JSON.serialize(requestedLines)
            );
            Test.stopTest();

            System.assertEquals('Processing', request.Status__c);
            System.assertEquals(null, request.Mock_RMA__c);
            List<Pinewick_Mock_Request_Line__c> persistedLines = [
                SELECT Order_Line_Reference__c, Requested_Quantity__c, Reason_Code__c
                FROM Pinewick_Mock_Request_Line__c
                WHERE Request__c = :request.Id WITH USER_MODE
            ];
            System.assertEquals(3, persistedLines.size());
            Map<String, Pinewick_Mock_Request_Line__c> byReference = new Map<String, Pinewick_Mock_Request_Line__c>();
            for (Pinewick_Mock_Request_Line__c line : persistedLines) {
                byReference.put(line.Order_Line_Reference__c, line);
            }
            System.assertEquals(2, byReference.get('SYNTHETIC-PRODUCT-A').Requested_Quantity__c);
            System.assertEquals('damaged in transit', byReference.get('SYNTHETIC-PRODUCT-A').Reason_Code__c);
            System.assertEquals(1, byReference.get('SYNTHETIC-PRODUCT-B').Requested_Quantity__c);
            System.assertEquals('defective', byReference.get('SYNTHETIC-PRODUCT-B').Reason_Code__c);
            System.assertEquals(4, byReference.get('SYNTHETIC-LINE-C').Requested_Quantity__c);
            System.assertEquals('other', byReference.get('SYNTHETIC-LINE-C').Reason_Code__c);
        }
    }

    @IsTest
    static void invalidPayloadsAndNonSyntheticReferencesAreRejected() {
        System.runAs(trainingUser()) {
            Test.startTest();
            for (String payload : new List<String>{'not-json', '[]', '[{"lineReference":"SYNTHETIC-LINE-1","quantity":1,"reason":"other"}]'}) {
                try {
                    PinewickMockSubmission.submitLines(trainingKey('invalid-' + String.valueOf(payload.length())), 'SYNTHETIC-ACCOUNT-004', 'SYNTHETIC-ORDER-004', payload);
                    System.assert(false, 'Invalid payload must be rejected');
                } catch (AuraHandledException expected) {
                    System.assertNotEquals(null, expected);
                }
            }
            try {
                PinewickMockSubmission.submit(
                    trainingKey('real-ref'), 'ACME-ACCOUNT', 'REAL-ORDER-009', 'SYNTHETIC-LINE-1', 1, 'SYNTHETIC-LINE-2', 1, 'other'
                );
                System.assert(false, 'Non-synthetic references must be rejected');
            } catch (AuraHandledException expected) {
                System.assertNotEquals(null, expected);
            }
            try {
                PinewickMockSubmission.submit(
                    trainingKey('unapproved-ref'), 'SYNTHETIC-ACCOUNT-999', 'SYNTHETIC-ORDER-999',
                    'SYNTHETIC-LINE-001', 1, 'SYNTHETIC-LINE-002', 1, 'other'
                );
                System.assert(false, 'A synthetic prefix alone must not authorize an unapproved fixture');
            } catch (AuraHandledException expected) {
                System.assertNotEquals(null, expected);
            }
            Test.stopTest();
            System.assertEquals(0, [SELECT count() FROM Pinewick_Mock_Request__c WHERE Order_Reference__c='REAL-ORDER-009' WITH USER_MODE]);
            System.assertEquals(0, [SELECT count() FROM Pinewick_Mock_Request__c WHERE Order_Reference__c='SYNTHETIC-ORDER-999' WITH USER_MODE]);
        }
    }

    @IsTest
    static void childInsertFailureRollsBackParent() {
        System.runAs(trainingUser()) {
            PinewickMockSubmission.failChildInsertForTest = true;
            Test.startTest();
            try {
                PinewickMockSubmission.submit(
                    trainingKey('rollback-key'), 'SYNTHETIC-ACCOUNT-005', 'SYNTHETIC-ORDER-005',
                    'SYNTHETIC-LINE-051', 1, 'SYNTHETIC-LINE-052', 1, 'other'
                );
                System.assert(false, 'A failed child insert must abort the request');
            } catch (AuraHandledException expected) {
                System.assertNotEquals(null, expected);
            } finally {
                PinewickMockSubmission.failChildInsertForTest = false;
            }
            Test.stopTest();
            System.assertEquals(0, [SELECT count() FROM Pinewick_Mock_Request__c WHERE Order_Reference__c='SYNTHETIC-ORDER-005' WITH USER_MODE]);
        }
    }

    @IsTest
    static void directDmlCannotCreateOrChangeMockRecords() {
        System.runAs(trainingUser()) {
            Pinewick_Mock_Request__c directCreate = PinewickMockTestFactory.build('direct-create');
            Test.startTest();
            try {
                insert as system directCreate;
                System.assert(false, 'Direct parent creation must be blocked by the trigger guard');
            } catch (DmlException expected) {
                System.assertNotEquals(null, expected);
            }

            Pinewick_Mock_Request__c existing = [
                SELECT Id, Status__c FROM Pinewick_Mock_Request__c
                WHERE Order_Reference__c='SYNTHETIC-ORDER-001' WITH USER_MODE LIMIT 1
            ];
            existing.Status__c = 'Issued';
            try {
                update as system existing;
                System.assert(false, 'Direct status changes must be blocked by the trigger guard');
            } catch (DmlException expected) {
                System.assertNotEquals(null, expected);
            }

            Pinewick_Mock_Request_Line__c directLine = new Pinewick_Mock_Request_Line__c(
                Request__c=existing.Id,
                Order_Line_Reference__c='SYNTHETIC-DIRECT-LINE',
                Requested_Quantity__c=1,
                Reason_Code__c='other'
            );
            try {
                insert as system directLine;
                System.assert(false, 'Direct child creation must be blocked by the trigger guard');
            } catch (DmlException expected) {
                System.assertNotEquals(null, expected);
            }
            Test.stopTest();

            System.assertEquals('Processing', PinewickMockSubmission.findByKey(trainingKey('lookup-key')).Status__c);
            System.assertEquals(0, [SELECT count() FROM Pinewick_Mock_Request_Line__c WHERE Order_Line_Reference__c='SYNTHETIC-DIRECT-LINE' WITH SYSTEM_MODE]);
        }
    }

    @IsTest
    static void trainingPermissionIsRequiredForApexEntryPoints() {
        System.runAs(unassignedUser()) {
            Test.startTest();
            try {
                PinewickMockSubmission.submit(
                    'unauthorized-key', 'SYNTHETIC-ACCOUNT-006', 'SYNTHETIC-ORDER-006',
                    'SYNTHETIC-LINE-061', 1, 'SYNTHETIC-LINE-062', 1, 'other'
                );
                System.assert(false, 'A user without the custom permission must be denied');
            } catch (AuraHandledException expected) {
                System.assertNotEquals(null, expected);
            }
            try {
                PinewickMockSubmission.listForRecovery();
                System.assert(false, 'A user without the custom permission must be denied');
            } catch (AuraHandledException expected) {
                System.assertNotEquals(null, expected);
            }
            Test.stopTest();
        }
    }

    @IsTest
    static void enqueueFailureRollsBackTheQueuedMarker() {
        System.runAs(trainingUser()) {
            Pinewick_Mock_Request__c request = PinewickMockSubmission.submit(
                trainingKey('enqueue-failure-key'), 'SYNTHETIC-ACCOUNT-001', 'SYNTHETIC-ORDER-001',
                'SYNTHETIC-LINE-001', 1, 'SYNTHETIC-LINE-002', 1, 'other'
            );
            PinewickMockSubmission.failEnqueueForTest = true;
            Test.startTest();
            try {
                PinewickMockSubmission.queueSimulatedResponse(request.Id, 'issued');
                System.assert(false, 'A failed enqueue must return an error');
            } catch (AuraHandledException expected) {
                System.assertNotEquals(null, expected);
            } finally {
                PinewickMockSubmission.failEnqueueForTest = false;
            }
            Test.stopTest();

            Pinewick_Mock_Request__c unchanged = PinewickMockSubmission.findByKey(trainingKey('enqueue-failure-key'));
            System.assertEquals('Processing', unchanged.Status__c);
            System.assertEquals(false, unchanged.Response_Queued__c);
            System.assertEquals(null, unchanged.Mock_RMA__c);
        }
    }

    @IsTest
    static void queuedResponseIsDeduplicatedAndCompletesAsynchronously() {
        System.runAs(trainingUser()) {
            Pinewick_Mock_Request__c request = PinewickMockSubmission.submit(
                trainingKey('queue-key'), 'SYNTHETIC-ACCOUNT-007', 'SYNTHETIC-ORDER-007',
                'SYNTHETIC-LINE-071', 2, 'SYNTHETIC-LINE-072', 1, 'other'
            );
            Test.startTest();
            Pinewick_Mock_Request__c acknowledgement = PinewickMockSubmission.queueSimulatedResponse(request.Id, 'issued');
            System.assertEquals('Processing', acknowledgement.Status__c);
            System.assertEquals(true, acknowledgement.Response_Queued__c);
            try {
                PinewickMockSubmission.queueSimulatedResponse(request.Id, 'rejected');
                System.assert(false, 'A second response must not be queued');
            } catch (AuraHandledException expected) {
                System.assertNotEquals(null, expected);
            }
            Test.stopTest();

            Pinewick_Mock_Request__c issued = PinewickMockSubmission.findByKey(trainingKey('queue-key'));
            System.assertEquals('Issued', issued.Status__c);
            System.assertEquals(false, issued.Response_Queued__c);
            System.assertEquals('SIMULATED-' + String.valueOf(request.Id).substring(0, 15), issued.Mock_RMA__c);
        }
    }

    @IsTest
    static void catchableWorkerFailureMovesToReconciliation() {
        System.runAs(trainingUser()) {
            Pinewick_Mock_Request__c request = PinewickMockSubmission.submit(
                trainingKey('failed-job-key'), 'SYNTHETIC-ACCOUNT-008', 'SYNTHETIC-ORDER-008',
                'SYNTHETIC-LINE-081', 1, 'SYNTHETIC-LINE-082', 1, 'other'
            );
            Test.startTest();
            PinewickMockSubmission.queueSimulatedResponse(request.Id, 'test-failure');
            Test.stopTest();

            Pinewick_Mock_Request__c recovered = PinewickMockSubmission.findByKey(trainingKey('failed-job-key'));
            System.assertEquals('Reconciliation', recovered.Status__c);
            System.assertEquals(false, recovered.Response_Queued__c);
            System.assertEquals(Label.PW16_QueueFailure, recovered.Failure_Summary__c);
            System.assertNotEquals(null, recovered.Next_Action__c);
            System.assertEquals(null, recovered.Mock_RMA__c);
        }
    }

    @IsTest
    static void finalizerFailureHandlerReconcilesPendingRequest() {
        Id requestId;
        Test.startTest();
        System.runAs(trainingUser()) {
            Pinewick_Mock_Request__c request = PinewickMockSubmission.submit(
                trainingKey('finalizer-key'), 'SYNTHETIC-ACCOUNT-012', 'SYNTHETIC-ORDER-012',
                'SYNTHETIC-LINE-121', 1, 'SYNTHETIC-LINE-122', 1, 'other'
            );
            requestId = request.Id;
            PinewickMockSubmission.queueSimulatedResponse(requestId, 'issued');
            List<Pinewick_Mock_Request__c> pending = PinewickMockSubmission.listForRecovery();
            System.assertEquals(1, pending.size());
            System.assertEquals('Processing', pending[0].Status__c);
            System.assertEquals(true, pending[0].Response_Queued__c);
            System.assertNotEquals(null, pending[0].LastModifiedDate);
        }
        System.runAs(unassignedUser()) {
            PinewickMockRmaFinalizer.handleResult(true, requestId);
        }
        Test.stopTest();

        System.runAs(trainingUser()) {
            Pinewick_Mock_Request__c recovered = PinewickMockSubmission.findByKey(trainingKey('finalizer-key'));
            System.assertEquals('Reconciliation', recovered.Status__c);
            System.assertEquals(false, recovered.Response_Queued__c);
            System.assertEquals(Label.PW16_QueueFailure, recovered.Failure_Summary__c);
            System.assertNotEquals(null, recovered.Next_Action__c);
            System.assertEquals(null, recovered.Mock_RMA__c);
        }
    }

    @IsTest
    static void timeoutNeverRetriesAndFailureShowsNextStep() {
        System.runAs(trainingUser()) {
            Pinewick_Mock_Request__c request = PinewickMockSubmission.submit(
                trainingKey('timeout-key'), 'SYNTHETIC-ACCOUNT-009', 'SYNTHETIC-ORDER-009',
                'SYNTHETIC-LINE-091', 1, 'SYNTHETIC-LINE-092', 1, 'other'
            );
            Test.startTest();
            PinewickMockSubmission.queueSimulatedResponse(request.Id, 'timeout');
            Test.stopTest();

            Pinewick_Mock_Request__c timedOut = PinewickMockSubmission.findByKey(trainingKey('timeout-key'));
            System.assertEquals('Reconciliation', timedOut.Status__c);
            System.assertEquals(null, timedOut.Mock_RMA__c);
            System.assertEquals(false, timedOut.Response_Queued__c);
            System.assertNotEquals(null, timedOut.Failure_Summary__c);
            System.assertNotEquals(null, timedOut.Next_Action__c);
        }
    }

    @IsTest
    static void recoveryQueueContainsOnlyRejectedOrUnresolvedRequests() {
        System.runAs(trainingUser()) {
            Pinewick_Mock_Request__c rejected = PinewickMockSubmission.submit(
                trainingKey('recovery-rejected'), 'SYNTHETIC-ACCOUNT-010', 'SYNTHETIC-ORDER-010',
                'SYNTHETIC-LINE-101', 1, 'SYNTHETIC-LINE-102', 1, 'other'
            );
            Pinewick_Mock_Request__c issued = PinewickMockSubmission.submit(
                trainingKey('recovery-issued'), 'SYNTHETIC-ACCOUNT-011', 'SYNTHETIC-ORDER-011',
                'SYNTHETIC-LINE-111', 1, 'SYNTHETIC-LINE-112', 1, 'other'
            );
            Test.startTest();
            PinewickMockSubmission.queueSimulatedResponse(rejected.Id, 'rejected');
            PinewickMockSubmission.queueSimulatedResponse(issued.Id, 'issued');
            Test.stopTest();

            List<Pinewick_Mock_Request__c> recovery = PinewickMockSubmission.listForRecovery();
            System.assertEquals(1, recovery.size());
            System.assertEquals(trainingKey('recovery-rejected'), recovery[0].Correlation_Key__c);
            System.assertEquals('Rejected', recovery[0].Status__c);
            System.assertNotEquals(null, recovery[0].Failure_Summary__c);
            System.assertNotEquals(null, recovery[0].Next_Action__c);
        }
    }

    @IsTest
    static void rejectsFreeTextCorrelationKeys() {
        System.runAs(trainingUser()) {
            Test.startTest();
            try {
                PinewickMockSubmission.submitLines(
                    'buyer@example.com', 'SYNTHETIC-ACCOUNT-100', 'SYNTHETIC-ORDER-100',
                    '[{"lineReference":"SYNTHETIC-LINE-100","quantity":1,"reason":"other"},{"lineReference":"SYNTHETIC-LINE-101","quantity":1,"reason":"other"}]'
                );
                System.assert(false, 'A free-text key must be rejected before persistence');
            } catch (AuraHandledException expected) {
                System.assertNotEquals(null, expected);
            }
            Test.stopTest();
            System.assertEquals(0, [SELECT count() FROM Pinewick_Mock_Request__c WHERE Order_Reference__c='SYNTHETIC-ORDER-100' WITH USER_MODE]);
        }
    }

    @IsTest
    static void recoveryQueueIsScopedToTheSubmittingTrainingOwner() {
        Id queuedRequestId;
        Id unqueuedRequestId;
        Test.startTest();
        System.runAs(trainingUser()) {
            Pinewick_Mock_Request__c queuedRequest = PinewickMockSubmission.submit(
                trainingKey('owner-scope'), 'SYNTHETIC-ACCOUNT-100', 'SYNTHETIC-ORDER-100',
                'SYNTHETIC-LINE-100', 1, 'SYNTHETIC-LINE-101', 1, 'other'
            );
            queuedRequestId = queuedRequest.Id;
            PinewickMockSubmission.queueSimulatedResponse(queuedRequestId, 'issued');

            Pinewick_Mock_Request__c unqueuedRequest = PinewickMockSubmission.submit(
                trainingKey('owner-unqueueable'), 'SYNTHETIC-ACCOUNT-010', 'SYNTHETIC-ORDER-010',
                'SYNTHETIC-LINE-101', 1, 'SYNTHETIC-LINE-102', 1, 'other'
            );
            unqueuedRequestId = unqueuedRequest.Id;
        }

        Id peerId = peerTrainingUser().Id;
        insert as system new List<Pinewick_Mock_Request__Share>{
            new Pinewick_Mock_Request__Share(ParentId=queuedRequestId, UserOrGroupId=peerId, AccessLevel='Edit', RowCause='Manual'),
            new Pinewick_Mock_Request__Share(ParentId=unqueuedRequestId, UserOrGroupId=peerId, AccessLevel='Edit', RowCause='Manual')
        };

        Set<Id> sharedRequestIds = new Set<Id>{queuedRequestId, unqueuedRequestId};
        System.runAs(peerTrainingUser()) {
            List<Pinewick_Mock_Request__c> otherwiseVisible = [
                SELECT Id FROM Pinewick_Mock_Request__c WHERE Id IN :sharedRequestIds WITH USER_MODE
            ];
            System.assertEquals(2, otherwiseVisible.size(), 'The peer can read both requests through explicit shares.');
            try {
                PinewickMockSubmission.submit(
                    trainingKey('owner-scope'), 'SYNTHETIC-ACCOUNT-002', 'SYNTHETIC-ORDER-002',
                    'SYNTHETIC-LINE-011', 1, 'SYNTHETIC-LINE-012', 1, 'other'
                );
                System.assert(false, 'A peer must not submit another owner’s correlation key.');
            } catch (AuraHandledException expected) {
                System.assertNotEquals(null, expected);
            }
            try {
                PinewickMockSubmission.findByKey(trainingKey('owner-unqueueable'));
                System.assert(false, 'A read-shared peer must not retrieve another owner’s unqueued request by its key.');
            } catch (AuraHandledException expected) {
                System.assertNotEquals(null, expected);
            }
            try {
                PinewickMockSubmission.queueSimulatedResponse(unqueuedRequestId, 'issued');
                System.assert(false, 'A read-shared peer must not queue another owner’s unqueued Processing request.');
            } catch (AuraHandledException expected) {
                System.assertNotEquals(null, expected);
            }
            Pinewick_Mock_Request__c unqueuedAfterAttempt = [
                SELECT Status__c, Response_Queued__c
                FROM Pinewick_Mock_Request__c
                WHERE Id = :unqueuedRequestId
                WITH USER_MODE
                LIMIT 1
            ];
            System.assertEquals('Processing', unqueuedAfterAttempt.Status__c);
            System.assertEquals(false, unqueuedAfterAttempt.Response_Queued__c);
            System.assertEquals(0, PinewickMockSubmission.listForRecovery().size(), 'The owner predicate must exclude the peer-readable queued request.');
        }
        System.runAs(trainingUser()) {
            Pinewick_Mock_Request__c ownedRequest = PinewickMockSubmission.findByKey(trainingKey('owner-scope'));
            System.assertEquals('Processing', ownedRequest.Status__c);
            System.assertEquals(true, ownedRequest.Response_Queued__c);
            List<Pinewick_Mock_Request__c> recovery = PinewickMockSubmission.listForRecovery();
            System.assertEquals(1, recovery.size(), 'The owner can see the queued request in recovery.');
            System.assertEquals(trainingKey('owner-scope'), recovery[0].Correlation_Key__c);
        }
        Test.stopTest();
    }
}