public inherited sharing class PinewickMockRequestWriteGate {
    public static Boolean isServiceWriteContext() {
        return PinewickMockSubmission.isServiceWriteContext() || PinewickMockRmaProcessor.isServiceWriteContext();
    }

    public static void guardDirectWrites(List<Pinewick_Mock_Request__c> requests) {
        if (isServiceWriteContext()) {
            return;
        }
        for (Pinewick_Mock_Request__c request : requests) {
            request.addError(Label.PW16_DirectWriteDenied);
        }
    }

    public static void guardDirectLineWrites(List<Pinewick_Mock_Request_Line__c> requestLines) {
        if (isServiceWriteContext()) {
            return;
        }
        for (Pinewick_Mock_Request_Line__c requestLine : requestLines) {
            requestLine.addError(Label.PW16_DirectWriteDenied);
        }
    }
}