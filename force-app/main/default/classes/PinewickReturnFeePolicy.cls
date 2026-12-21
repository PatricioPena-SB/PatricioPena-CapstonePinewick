/**
 * Provisional PP-20 calculation only; callers must obtain and validate every
 * input from authorized server-side records and a trusted policy source. This
 * class does not save fees, authorize exceptions, or allow ERP submission.
 */
public with sharing class PinewickReturnFeePolicy {
    public enum RateSource { AUTHORITATIVE_RATE, AUTHORITATIVE_BLANK, STALE, UNKNOWN }
    public enum Status { DETERMINED, REVIEW_REQUIRED, WARRANTY_REQUIRED }
    public enum AppliedSource { STANDARD, CONTRACTUAL, POLICY_WAIVER }

    public class Result {
        public Status status { get; private set; }
        public Decimal feeAmount { get; private set; }
        public Decimal ratePercent { get; private set; }
        public AppliedSource appliedSource { get; private set; }
    }
    public static Result calculate(Decimal fullExtendedPrice, Decimal orderedQuantity, Decimal requestedQuantity,
        String currencyCode, String reason, Boolean defectiveTool, RateSource source, Decimal contractualRate) {
        Result result = new Result();
        result.status = Status.REVIEW_REQUIRED;
        Set<String> allowedReasons = new Set<String>{'Over-ordered', 'Wrong item ordered', 'Wrong item shipped',
            'Damaged in transit', 'Defective', 'Changed mind', 'Duplicate order', 'Quality issue', 'Other'};
        // Bounds protect arithmetic; they are not representations of business limits.
        if (currencyCode != 'USD' || !allowedReasons.contains(reason) || fullExtendedPrice == null ||
            fullExtendedPrice < 0 || fullExtendedPrice > 1000000000 || orderedQuantity == null ||
            orderedQuantity <= 0 || orderedQuantity > 1000000 || requestedQuantity == null ||
            requestedQuantity <= 0 || requestedQuantity > orderedQuantity) {
            return result;
        }
        if (reason == 'Defective') {
            if (defectiveTool == null) return result;
            if (defectiveTool) {
                result.status = Status.WARRANTY_REQUIRED;
                return result;
            }
        }
        Decimal rate;
        AppliedSource applied;
        if (reason == 'Wrong item shipped' || reason == 'Damaged in transit') {
            rate = 0;
            applied = AppliedSource.POLICY_WAIVER;
        } else if (source == RateSource.AUTHORITATIVE_BLANK && contractualRate == null) {
            rate = 15;
            applied = AppliedSource.STANDARD;
        } else if (source == RateSource.AUTHORITATIVE_RATE && contractualRate != null &&
                   contractualRate >= 0 && contractualRate <= 100) {
            rate = contractualRate;
            applied = AppliedSource.CONTRACTUAL;
        } else {
            return result;
        }
        // No rounding convention has been agreed. Hold fractional-cent results.
        try {
            Decimal fullCents = (fullExtendedPrice * 100).setScale(0, System.RoundingMode.UNNECESSARY);
            Decimal requestedMillis = (requestedQuantity * 1000).setScale(0, System.RoundingMode.UNNECESSARY);
            Decimal orderedMillis = (orderedQuantity * 1000).setScale(0, System.RoundingMode.UNNECESSARY);
            // Zero fees are exact even when the prorated line value has fractions of a cent.
            Decimal feeCents = 0;
            if (rate != 0) {
                Decimal returnedCents = (fullCents * requestedMillis).divide(orderedMillis, 0, System.RoundingMode.UNNECESSARY);
                feeCents = (returnedCents * rate).divide(100, 0, System.RoundingMode.UNNECESSARY);
            }
            result.status = Status.DETERMINED;
            result.feeAmount = feeCents / 100;
            result.ratePercent = rate;
            result.appliedSource = applied;
        } catch (MathException ex) {
            // An invalid scale or non-exact result cannot be presented as a fee.
            return result;
        }
        return result;
    }
}
