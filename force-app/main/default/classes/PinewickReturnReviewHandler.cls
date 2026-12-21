/**
 * Isolated decision audit. This is not a threshold classifier, fee exception
 * authorization, trusted snapshot, buyer-sharing mechanism, or ERP gate.
 * Its decisions must not be used for submission until those are implemented.
 */
public with sharing class PinewickReturnReviewHandler {
    // S1-STANDARD-EXCEPTION apex.validation-rule-before-guard: this lifecycle
    // stamps a trusted actor/time and uses translated custom-label errors.
    public static void beforeSave(List<Pinewick_Return_Review__c> rows, Map<Id, Pinewick_Return_Review__c> oldById) {
        Boolean canDecide = FeatureManagement.checkPermission('Pinewick_Decide_Return_Review');
        for (Pinewick_Return_Review__c row : rows) {
            Pinewick_Return_Review__c oldRow = oldById == null ? null : oldById.get(row.Id);
            if (oldRow == null) {
                if (row.Decision_Status__c != 'Pending' || !String.isBlank(row.Decision_Reason__c) ||
                    row.Decided_By__c != null || row.Decided_At__c != null) {
                    row.addError(System.Label.PW15_Review_Invalid);
                }
                continue;
            }
            if (row.Return_Order__c != oldRow.Return_Order__c || row.Decided_By__c != oldRow.Decided_By__c ||
                row.Decided_At__c != oldRow.Decided_At__c) {
                row.addError(System.Label.PW15_Review_Invalid);
                continue;
            }
            Boolean changed = row.Decision_Status__c != oldRow.Decision_Status__c;
            if (!changed) {
                if (row.Decision_Reason__c != oldRow.Decision_Reason__c) row.addError(System.Label.PW15_Review_Invalid);
                continue;
            }
            if (oldRow.Decision_Status__c != 'Pending' ||
                (row.Decision_Status__c != 'Approved' && row.Decision_Status__c != 'Rejected')) {
                row.addError(System.Label.PW15_Review_Invalid);
            } else if (!canDecide) {
                row.addError(System.Label.PW15_Review_Not_Authorized);
            } else if (String.isBlank(row.Decision_Reason__c)) {
                row.addError(System.Label.PW15_Review_Reason_Required);
            } else {
                row.Decision_Reason__c = row.Decision_Reason__c.trim();
                row.Decided_By__c = UserInfo.getUserId();
                row.Decided_At__c = System.now();
            }
        }
    }
    public static void preventDelete(List<Pinewick_Return_Review__c> rows) {
        for (Pinewick_Return_Review__c row : rows) row.addError(System.Label.PW15_Review_Invalid);
    }
}
