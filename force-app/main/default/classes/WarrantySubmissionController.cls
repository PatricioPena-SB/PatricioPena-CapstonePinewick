public with sharing class WarrantySubmissionController {
    @AuraEnabled(cacheable=true)
    public static Case getCaseState(Id recordId) {
        return WarrantySubmissionService.getCaseState(recordId);
    }

    @AuraEnabled
    public static Id generateCsv(Id recordId) {
        return WarrantySubmissionService.createCsvFile(recordId);
    }

    @AuraEnabled
    public static void recordManualSubmission(Id recordId, String submissionReference) {
        WarrantySubmissionService.recordManualSubmission(recordId, submissionReference);
    }

    @AuraEnabled
    public static void markSent(Id recordId, String submissionReference) {
        WarrantySubmissionService.markSent(recordId, submissionReference);
    }

    @AuraEnabled
    public static void recordDecision(Id recordId, String decision, String decisionDetail) {
        WarrantySubmissionService.recordDecision(recordId, decision, decisionDetail);
    }
}
