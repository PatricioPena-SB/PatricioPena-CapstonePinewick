public with sharing class PinewickMockRmaQueueable implements Queueable {
    private final Id requestId;
    private final String outcome;

    public PinewickMockRmaQueueable(Id requestId, String outcome) {
        this.requestId = requestId;
        this.outcome = outcome;
    }

    public void execute(QueueableContext context) {
        System.attachFinalizer(new PinewickMockRmaFinalizer(requestId));
        try {
            PinewickMockRmaProcessor.applyQueuedResponse(requestId, outcome);
        } catch (Exception workerFailure) {
            PinewickMockRmaProcessor.markQueueFailureForReconciliation(requestId);
        }
    }
}
