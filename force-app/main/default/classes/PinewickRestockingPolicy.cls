/**
 * PP-20 calculation foundation. This class is not a storefront endpoint.
 * A future trusted server-side caller must establish buyer access, source
 * authenticity and freshness, pricing/tax basis, rounding and approval before
 * using its output. A fraction is not a displayable or chargeable fee.
 */
public with sharing class PinewickRestockingPolicy {
    public enum Reason {
        OVER_ORDERED, WRONG_ITEM_ORDERED, WRONG_ITEM_SHIPPED,
        DAMAGED_IN_TRANSIT, DEFECTIVE, CHANGED_MIND, DUPLICATE_ORDER,
        QUALITY_ISSUE, OTHER
    }
    public enum SourceState { VERIFIED_BLANK, VERIFIED_VALUE, MISSING, FAILED, STALE, UNKNOWN_FRESHNESS, INVALID }
    public enum PolicyBasis { VERIFIED_BLANK, VERIFIED_VALUE, COMPANY_ERROR }
    public enum Outcome {
        RATE_RESOLVED, FEE_WAIVED, WARRANTY_REQUIRED, PRODUCT_REVIEW,
        INPUT_REVIEW, SOURCE_MISSING, SOURCE_FAILED, SOURCE_STALE, SOURCE_UNKNOWN_FRESHNESS, SOURCE_INVALID
    }

    public class Snapshot {
        public SourceState state { get; private set; }
        public String source { get; private set; }
        public Decimal ratePercent { get; private set; }
        @TestVisible private Long expiresAtMillis;
        @TestVisible
        private Snapshot(SourceState state, String source, Decimal ratePercent) {
            this.state = state;
            this.source = source;
            this.ratePercent = ratePercent;
        }
    }

    /**
     * Deliberately private until an authoritative adapter can bind the latest
     * sync status, field presence, value and receipt time to one account and
     * source response. Caller-supplied evidence must not resolve a live rate.
     */
    @TestVisible
    private static Snapshot snapshotFromSync(String source, Boolean latestAttemptSucceeded,
            Boolean fieldPresent, Decimal ratePercent, Datetime receivedAt, Integer maxAgeSeconds) {
        return snapshotFromSyncAt(source, latestAttemptSucceeded, fieldPresent, ratePercent,
                                  receivedAt, maxAgeSeconds, System.now());
    }

    @TestVisible
    private static Snapshot snapshotFromSyncAt(String source, Boolean latestAttemptSucceeded,
            Boolean fieldPresent, Decimal ratePercent, Datetime receivedAt, Integer maxAgeSeconds,
            Datetime evaluatedAt) {
        if (latestAttemptSucceeded == null) return new Snapshot(SourceState.MISSING, source, null);
        if (!latestAttemptSucceeded) return new Snapshot(SourceState.FAILED, source, null);
        if (fieldPresent != true) return new Snapshot(SourceState.MISSING, source, null);
        if (String.isBlank(source)) return new Snapshot(SourceState.INVALID, null, null);
        if (receivedAt == null || evaluatedAt == null || maxAgeSeconds == null || maxAgeSeconds <= 0 ||
            receivedAt.getTime() > evaluatedAt.getTime()) {
            return new Snapshot(SourceState.UNKNOWN_FRESHNESS, source, null);
        }
        Long ageMilliseconds = evaluatedAt.getTime() - receivedAt.getTime();
        Long maxAgeMilliseconds = maxAgeSeconds;
        maxAgeMilliseconds *= 1000;
        if (ageMilliseconds > maxAgeMilliseconds) return new Snapshot(SourceState.STALE, source, null);
        Snapshot verified = new Snapshot(ratePercent == null ? SourceState.VERIFIED_BLANK : SourceState.VERIFIED_VALUE,
                                         source, ratePercent);
        verified.expiresAtMillis = receivedAt.getTime() + maxAgeMilliseconds;
        return verified;
    }

    public class Decision {
        public Outcome outcome { get; private set; }
        public Decimal ratePercent { get; private set; }
        public String policySource { get; private set; }
        private Decision(Outcome outcome, Decimal ratePercent, String policySource) {
            this.outcome = outcome;
            this.ratePercent = ratePercent;
            this.policySource = policySource;
        }
    }

    public class FeeFraction {
        public Decimal numerator { get; private set; }
        public Decimal denominator { get; private set; }
        private FeeFraction(Decimal numerator, Decimal denominator) {
            this.numerator = numerator;
            this.denominator = denominator;
        }
    }

    /** Line inputs must be established and authorized by a trusted server-side caller. */
    public class LineInput {
        public String lineId { get; private set; }
        public Reason returnReason { get; private set; }
        public Boolean isTool { get; private set; }
        public Decimal extendedPrice { get; private set; }
        public Decimal originalQuantity { get; private set; }
        public Decimal selectedQuantity { get; private set; }
        public LineInput(String lineId, Reason returnReason, Boolean isTool, Decimal extendedPrice,
                         Decimal originalQuantity, Decimal selectedQuantity) {
            this.lineId = lineId;
            this.returnReason = returnReason;
            this.isTool = isTool;
            this.extendedPrice = extendedPrice;
            this.originalQuantity = originalQuantity;
            this.selectedQuantity = selectedQuantity;
        }
    }

    public class LineDecision {
        public String lineId { get; private set; }
        public Reason returnReason { get; private set; }
        public Decision decision { get; private set; }
        public FeeFraction fraction { get; private set; }
        private LineDecision(String lineId, Reason returnReason, Decision decision, FeeFraction fraction) {
            this.lineId = lineId;
            this.returnReason = returnReason;
            this.decision = decision;
            this.fraction = fraction;
        }
    }

    /**
     * Internal-only batch calculation for one trusted account snapshot. Outputs
     * are provisional fractions, not authorization, rounded fees or an approval
     * to submit. A caller must revalidate eligibility, quantities and policy.
     */
    public static List<LineDecision> evaluateLines(List<LineInput> lines, Snapshot snapshot) {
        List<LineDecision> results = new List<LineDecision>();
        if (lines == null) return results;
        Map<String, Integer> idCounts = new Map<String, Integer>();
        for (LineInput line : lines) {
            if (line == null || String.isBlank(line.lineId)) continue;
            String key = line.lineId.trim();
            idCounts.put(key, (idCounts.containsKey(key) ? idCounts.get(key) : 0) + 1);
        }
        for (LineInput line : lines) {
            String key = line == null || String.isBlank(line.lineId) ? null : line.lineId.trim();
            Reason lineReason = line == null ? null : line.returnReason;
            if (key == null || idCounts.get(key) != 1 || line.originalQuantity == null ||
                line.originalQuantity <= 0 || line.selectedQuantity == null ||
                line.selectedQuantity <= 0 || line.selectedQuantity > line.originalQuantity) {
                results.add(new LineDecision(key, lineReason, new Decision(Outcome.INPUT_REVIEW, null, null), null));
                continue;
            }
            Decision policy = evaluate(lineReason, line.isTool, snapshot);
            FeeFraction fraction;
            if (policy.outcome == Outcome.RATE_RESOLVED || policy.outcome == Outcome.FEE_WAIVED) {
                fraction = feeFraction(policy, line.extendedPrice, line.originalQuantity, line.selectedQuantity);
                if (fraction == null) policy = new Decision(Outcome.INPUT_REVIEW, null, null);
            }
            results.add(new LineDecision(key, lineReason, policy, fraction));
        }
        return results;
    }

    /**
     * Internal provisional quote. A trusted caller supplies the display label
     * and must not persist or submit this result without revalidation.
     * Audit fields describe the calculated policy, not an authorized override.
     */
    public class PreviewLine {
        public String lineId { get; private set; }
        public Reason returnReason { get; private set; }
        public String status { get; private set; }
        public String amount { get; private set; }
        public Decimal ratePercent { get; private set; }
        public String policySource { get; private set; }
        public PolicyBasis policyBasis { get; private set; }
        private PreviewLine(String lineId, Reason returnReason, String status, String amount,
                            Decimal ratePercent, String policySource, PolicyBasis policyBasis) {
            this.lineId = lineId;
            this.returnReason = returnReason;
            this.status = status;
            this.amount = amount;
            this.ratePercent = ratePercent;
            this.policySource = policySource;
            this.policyBasis = policyBasis;
        }
    }

    /**
     * Provisional only: per-line USD cents, half-up, applied to the supplied
     * extended-price fraction. Price/tax basis and rounding remain to be
     * confirmed. Not an Aura endpoint and never authorization or submission
     * approval: a trusted caller must verify account, lines and source freshness.
     */
    public static List<PreviewLine> provisionalPreviewLines(List<LineInput> lines, Snapshot snapshot) {
        List<PreviewLine> preview = new List<PreviewLine>();
        for (LineDecision line : evaluateLines(lines, snapshot)) {
            String status = String.valueOf(line.decision.outcome);
            String amount;
            Decimal ratePercent;
            String policySource;
            PolicyBasis basis;
            if (line.decision.outcome == Outcome.RATE_RESOLVED || line.decision.outcome == Outcome.FEE_WAIVED) {
                Decimal rounded = line.fraction.numerator.divide(line.fraction.denominator, 2, RoundingMode.HALF_UP);
                // Match the LWC's conservative exact-currency presentation bound.
                if (rounded > Decimal.valueOf('9999999999.99')) {
                    status = String.valueOf(Outcome.INPUT_REVIEW);
                } else {
                    status = line.decision.outcome == Outcome.FEE_WAIVED ? 'WAIVED' : 'RESOLVED';
                    amount = rounded.toPlainString();
                    ratePercent = line.decision.ratePercent;
                    policySource = line.decision.policySource;
                    if (line.decision.outcome == Outcome.FEE_WAIVED) {
                        basis = PolicyBasis.COMPANY_ERROR;
                    } else if (snapshot.state == SourceState.VERIFIED_BLANK) {
                        basis = PolicyBasis.VERIFIED_BLANK;
                    } else {
                        basis = PolicyBasis.VERIFIED_VALUE;
                    }
                }
            }
            preview.add(new PreviewLine(line.lineId, line.returnReason, status, amount, ratePercent, policySource, basis));
        }
        return preview;
    }

    /** A trusted adapter establishes authenticity; this method rechecks expiry. */
    public static Decision evaluate(Reason returnReason, Boolean isTool, Snapshot snapshot) {
        if (returnReason == null) return new Decision(Outcome.INPUT_REVIEW, null, null);
        if (returnReason == Reason.WRONG_ITEM_SHIPPED || returnReason == Reason.DAMAGED_IN_TRANSIT) {
            return new Decision(Outcome.FEE_WAIVED, 0, 'COMPANY_ERROR:' + String.valueOf(returnReason));
        }
        if (returnReason == Reason.DEFECTIVE) {
            if (isTool == null) return new Decision(Outcome.PRODUCT_REVIEW, null, null);
            if (isTool) return new Decision(Outcome.WARRANTY_REQUIRED, null, null);
        }
        if (snapshot == null || snapshot.state == null || snapshot.state == SourceState.MISSING) {
            return new Decision(Outcome.SOURCE_MISSING, null, null);
        }
        if (snapshot.state == SourceState.FAILED) return new Decision(Outcome.SOURCE_FAILED, null, snapshot.source);
        if (snapshot.state == SourceState.STALE) return new Decision(Outcome.SOURCE_STALE, null, snapshot.source);
        if (snapshot.state == SourceState.UNKNOWN_FRESHNESS) return new Decision(Outcome.SOURCE_UNKNOWN_FRESHNESS, null, snapshot.source);
        if (snapshot.state == SourceState.INVALID || String.isBlank(snapshot.source)) return new Decision(Outcome.SOURCE_INVALID, null, null);
        if (snapshot.state == SourceState.VERIFIED_BLANK || snapshot.state == SourceState.VERIFIED_VALUE) {
            if (snapshot.expiresAtMillis == null) return new Decision(Outcome.SOURCE_UNKNOWN_FRESHNESS, null, snapshot.source);
            if (isExpired(snapshot.expiresAtMillis, System.now().getTime())) return new Decision(Outcome.SOURCE_STALE, null, snapshot.source);
        }
        if (snapshot.state == SourceState.VERIFIED_BLANK) {
            if (snapshot.ratePercent != null) return new Decision(Outcome.SOURCE_INVALID, null, snapshot.source);
            return new Decision(Outcome.RATE_RESOLVED, 15, snapshot.source);
        }
        if (snapshot.state == SourceState.VERIFIED_VALUE && snapshot.ratePercent != null &&
            snapshot.ratePercent >= 0 && snapshot.ratePercent <= 100) {
            return new Decision(Outcome.RATE_RESOLVED, snapshot.ratePercent, snapshot.source);
        }
        return new Decision(Outcome.SOURCE_INVALID, null, snapshot.source);
    }

    @TestVisible
    private static Boolean isExpired(Long expiresAtMillis, Long nowMillis) {
        return nowMillis > expiresAtMillis;
    }

    /**
     * Returns an unrounded fraction only; it is never a buyer-visible amount.
     * Conservative arithmetic bounds are technical safeguards, not business
     * limits. Values outside them require review, including zero-fee waivers.
     */
    public static FeeFraction feeFraction(Decision decision, Decimal extendedPrice, Decimal originalQuantity, Decimal selectedQuantity) {
        if (decision == null ||
            (decision.outcome != Outcome.RATE_RESOLVED && decision.outcome != Outcome.FEE_WAIVED) ||
            decision.ratePercent == null || extendedPrice == null || extendedPrice < 0 ||
            originalQuantity == null || originalQuantity <= 0 || selectedQuantity == null ||
            selectedQuantity <= 0 || selectedQuantity > originalQuantity) return null;
        if (!withinBounds(extendedPrice, 12, 6) || !withinBounds(originalQuantity, 8, 4) ||
            !withinBounds(selectedQuantity, 8, 4) || !withinBounds(decision.ratePercent, 6, 4)) return null;
        return new FeeFraction(extendedPrice * selectedQuantity * decision.ratePercent, originalQuantity * 100);
    }

    private static Boolean withinBounds(Decimal value, Integer maxPrecision, Integer maxScale) {
        // A negative scale can hide a large magnitude behind a short precision.
        return value.scale() >= 0 && value.precision() <= maxPrecision && value.scale() <= maxScale;
    }
}
