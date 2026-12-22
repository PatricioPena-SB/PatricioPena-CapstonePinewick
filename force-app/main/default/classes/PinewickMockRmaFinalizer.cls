public with sharing class PinewickMockRmaFinalizer implements Finalizer {
    private final Id requestId;

    public PinewickMockRmaFinalizer(Id requestId) {
        this.requestId = requestId;
    }

    public void execute(FinalizerContext context) {
        handleResult(context.getResult() == ParentJobResult.UNHANDLED_EXCEPTION, requestId);
    }

    @TestVisible
    private static void handleResult(Boolean unhandledException, Id requestId) {
        if (unhandledException) {
            PinewickMockRmaProcessor.markQueueFailureForReconciliation(requestId);
        }
    }
}