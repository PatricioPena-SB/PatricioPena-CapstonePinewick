/**
 * Returns a threshold classification, not authorization to submit a return.
 * Eligibility, fee exceptions, approvals and ERP gating are separate.
 * The caller must derive the value on the confirmed server-side basis and in
 * the same currency as the configured threshold; never trust buyer input.
 * POLICY_REVIEW_REQUIRED must be held by the caller, not treated as approval.
 * The exact-threshold decision is configurable: the PIN-1 option is
 * NO_APPROVAL, but an unconfirmed or unknown rule requires policy review.
 * Other gates, including fee exceptions, still apply.
 */
public with sharing class PinewickReturnApprovalPolicy {
    public enum Outcome {
        THRESHOLD_APPROVAL_REQUIRED,
        NO_THRESHOLD_APPROVAL_REQUIRED,
        POLICY_REVIEW_REQUIRED
    }

    public enum ReviewOutcome {
        THRESHOLD_OR_FEE_REVIEW_REQUIRED,
        NO_THRESHOLD_OR_FEE_REVIEW_REQUIRED,
        POLICY_REVIEW_REQUIRED
    }

    /**
     * Provisional input only, never buyer-supplied or a source-of-truth record.
     * A future caller must derive and authorize these values from the actual
     * selected order lines, canonicalize line keys, and validate eligibility.
     * netLineValue is the full ordered line after discounts, before tax/fees.
     */
    public class ProvisionalLineValue {
        public String lineKey { get; private set; }
        public Decimal orderedQuantity { get; private set; }
        public Decimal requestedQuantity { get; private set; }
        public Decimal netLineValue { get; private set; }
        public String currencyCode { get; private set; }

        public ProvisionalLineValue(String lineKey, Decimal orderedQuantity, Decimal requestedQuantity,
            Decimal netLineValue, String currencyCode) {
            this.lineKey = lineKey;
            this.orderedQuantity = orderedQuantity;
            this.requestedQuantity = requestedQuantity;
            this.netLineValue = netLineValue;
            this.currencyCode = currencyCode;
        }
    }

    /**
     * Provisional USD calculation: discounted pre-tax/pre-fee line value,
     * prorated by requested quantity. The policy basis and currency are not yet
     * approved for production use. Any non-cent-exact result requires review;
     * this intentionally does not invent a rounding rule. No data is queried,
     * persisted, approved, authorized or submitted here.
     */
    public static ReviewOutcome evaluateProvisionalLines(List<ProvisionalLineValue> lines, Boolean hasFeeException) {
        return evaluateProvisionalLinesConfigured(lines, hasFeeException,
            Pinewick_Return_Approval_Settings__mdt.getInstance('Default'));
    }

    @TestVisible
    private static ReviewOutcome evaluateProvisionalLinesConfigured(List<ProvisionalLineValue> lines,
        Boolean hasFeeException, Pinewick_Return_Approval_Settings__mdt policy) {
        if (policy == null || policy.Threshold_Currency__c != 'USD' ||
            policy.Return_Value_Basis__c != 'PRORATED_NET_LINE_V1') {
            return ReviewOutcome.POLICY_REVIEW_REQUIRED;
        }
        return classifyThresholdAndFeeReview(evaluateConfigured(provisionalValue(lines), policy), hasFeeException);
    }

    @TestVisible
    private static Decimal provisionalValue(List<ProvisionalLineValue> lines) {
        // Defensive implementation bounds, not business or Salesforce limits.
        // At these bounds the integer numerator has at most 21 digits.
        if (lines == null || lines.isEmpty() || lines.size() > 1000) return null;
        Set<String> seen = new Set<String>();
        Decimal totalCents = 0;
        try {
            for (ProvisionalLineValue line : lines) {
                if (line == null || String.isBlank(line.lineKey) || line.lineKey != line.lineKey.trim() ||
                    seen.contains(line.lineKey) || line.orderedQuantity == null || line.orderedQuantity <= 0 ||
                    line.orderedQuantity > 1000000 || line.requestedQuantity == null || line.requestedQuantity <= 0 ||
                    line.requestedQuantity > line.orderedQuantity || line.netLineValue == null ||
                    line.netLineValue < 0 || line.netLineValue > 1000000000 || line.currencyCode != 'USD') {
                    return null;
                }
                seen.add(line.lineKey);
                Decimal fullLineCents = (line.netLineValue * 100).setScale(0, System.RoundingMode.UNNECESSARY);
                Decimal requestedMillis = (line.requestedQuantity * 1000).setScale(0, System.RoundingMode.UNNECESSARY);
                Decimal orderedMillis = (line.orderedQuantity * 1000).setScale(0, System.RoundingMode.UNNECESSARY);
                Decimal portionCents = (fullLineCents * requestedMillis).divide(
                    orderedMillis, 0, System.RoundingMode.UNNECESSARY);
                totalCents += portionCents;
            }
        } catch (MathException ex) {
            return null;
        }
        return totalCents / 100;
    }

    // Each environment owns its Default record. No record is shipped with this
    // code, so a later deploy cannot reset an administrator's policy settings.
    // Missing or unconfirmed settings return POLICY_REVIEW_REQUIRED.
    public static Outcome evaluate(Decimal returnValue) {
        return evaluateConfigured(returnValue, Pinewick_Return_Approval_Settings__mdt.getInstance('Default'));
    }

    /**
     * Classifies the additional fee-exception review requirement. This is not
     * authorization, an approval decision, or permission to send to the ERP.
     * Callers must establish the fee policy and exception from trusted data.
     * A mandatory policy waiver is not a discretionary fee exception.
     */
    public static ReviewOutcome classifyThresholdAndFeeReview(Outcome thresholdOutcome, Boolean hasFeeException) {
        if (thresholdOutcome == null || thresholdOutcome == Outcome.POLICY_REVIEW_REQUIRED || hasFeeException == null) {
            return ReviewOutcome.POLICY_REVIEW_REQUIRED;
        }
        if (thresholdOutcome == Outcome.THRESHOLD_APPROVAL_REQUIRED || hasFeeException) {
            return ReviewOutcome.THRESHOLD_OR_FEE_REVIEW_REQUIRED;
        }
        return ReviewOutcome.NO_THRESHOLD_OR_FEE_REVIEW_REQUIRED;
    }

    @TestVisible
    private static Outcome evaluateConfigured(Decimal returnValue, Pinewick_Return_Approval_Settings__mdt policy) {
        if (policy == null || policy.Threshold_Currency__c != 'USD' ||
            policy.Return_Value_Basis__c != 'PRORATED_NET_LINE_V1') {
            return Outcome.POLICY_REVIEW_REQUIRED;
        }
        Outcome result = evaluate(returnValue, policy.Approval_Threshold__c, policy.Policy_Confirmed__c);
        if (policy.Policy_Confirmed__c != true || returnValue == null ||
            policy.Approval_Threshold__c == null || returnValue < 0 || policy.Approval_Threshold__c < 0 ||
            returnValue != policy.Approval_Threshold__c) {
            return result;
        }
        if (policy.Boundary_Rule__c == 'NO_APPROVAL') {
            return Outcome.NO_THRESHOLD_APPROVAL_REQUIRED;
        }
        if (policy.Boundary_Rule__c == 'REQUIRE_APPROVAL') {
            return Outcome.THRESHOLD_APPROVAL_REQUIRED;
        }
        return Outcome.POLICY_REVIEW_REQUIRED;
    }

    @TestVisible
    private static Outcome evaluate(Decimal returnValue, Decimal threshold, Boolean policyConfirmed) {
        if (policyConfirmed != true || returnValue == null || threshold == null || returnValue < 0 || threshold < 0) {
            return Outcome.POLICY_REVIEW_REQUIRED;
        }
        if (returnValue > threshold) {
            return Outcome.THRESHOLD_APPROVAL_REQUIRED;
        }
        if (returnValue == threshold) {
            return Outcome.POLICY_REVIEW_REQUIRED;
        }
        return Outcome.NO_THRESHOLD_APPROVAL_REQUIRED;
    }
}
