/**
 * Temporary guard for the new Pinewick fields while the ERP contract and the
 * approval/submission integration are unavailable. This is not an approval
 * gate and cannot stop independent ERP integrations or other return models.
 */
public with sharing class PinewickReturnOrderHandler {
    // S1-STANDARD-EXCEPTION apex.validation-rule-before-guard: validation-rule
    // errorMessage is a literal metadata string; this guard uses a Custom Label
    // so the required user-visible error can be rewritten and translated.
    public static void preventUnverifiedErpStates(List<ReturnOrder> requests, Map<Id, ReturnOrder> oldById) {
        for (ReturnOrder request : requests) {
            ReturnOrder previous = oldById == null ? null : oldById.get(request.Id);
            Boolean stateChanged = previous == null ||
                previous.Pinewick_Processing_State__c != request.Pinewick_Processing_State__c;
            Boolean rmaChanged = previous == null ||
                previous.Pinewick_ERP_RMA_Number__c != request.Pinewick_ERP_RMA_Number__c;
            Boolean blockedState = request.Pinewick_Processing_State__c == 'Processing' ||
                request.Pinewick_Processing_State__c == 'RMA Issued';
            if ((stateChanged && blockedState) ||
                (rmaChanged && String.isNotEmpty(request.Pinewick_ERP_RMA_Number__c))) {
                request.addError(System.Label.PW16_ERP_Not_Available);
            }
        }
    }
}
