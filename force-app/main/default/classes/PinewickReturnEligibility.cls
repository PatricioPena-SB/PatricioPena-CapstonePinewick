/**
 * PP-14 policy calculation only. This class does not authorize a buyer, read an
 * order, persist a reservation, or provide a submission/transport endpoint.
 * A trusted caller must supply shipment-level facts and a deduplicated total of
 * already returned and reserved quantities. Whole-unit and allocation rules are
 * provisional and require stakeholder review before any buyer integration.
 */
public with sharing class PinewickReturnEligibility {
    public enum Reason {
        ELIGIBLE, INCOMPLETE, BOUNDARY_UNCONFIRMED, QUANTITY_UNCONFIRMED, EXPIRED, CUT_TO_LENGTH, SPECIAL_ORDER,
        OPENED_SAFETY_GEAR, USED_POWER_TOOL, DEFECTIVE_POWER_TOOL, NO_QUANTITY
    }

    public class Policy {
        public Integer standardDays;
        public Integer blanketDays;
        // Null means not yet agreed; do not silently choose business policy.
        public Boolean includeBoundaryDay;
        public Boolean allowFractionalQuantity;
    }

    /** Loads the draft/default policy; no fallback is used for missing or invalid configuration. */
    public static Policy readConfiguredPolicy() {
        return policyFromMetadata(Pinewick_Return_Policy__mdt.getInstance('Default'));
    }

    @TestVisible
    private static Policy policyFromMetadata(Pinewick_Return_Policy__mdt record) {
        if (record == null || !validWindow(record.Standard_Days__c) || !validWindow(record.Blanket_Days__c)) return null;
        String boundary = record.Boundary_Mode__c;
        String quantity = record.Quantity_Mode__c;
        if (boundary == null || quantity == null ||
            !(boundary.equals('UNCONFIRMED') || boundary.equals('INCLUSIVE') || boundary.equals('EXCLUSIVE')) ||
            !(quantity.equals('UNCONFIRMED') || quantity.equals('WHOLE') || quantity.equals('FRACTIONAL'))) return null;

        Policy policy = new Policy();
        policy.standardDays = record.Standard_Days__c.intValue();
        policy.blanketDays = record.Blanket_Days__c.intValue();
        if (boundary.equals('INCLUSIVE')) policy.includeBoundaryDay = true;
        else if (boundary.equals('EXCLUSIVE')) policy.includeBoundaryDay = false;
        if (quantity.equals('FRACTIONAL')) policy.allowFractionalQuantity = true;
        else if (quantity.equals('WHOLE')) policy.allowFractionalQuantity = false;
        return policy;
    }

    private static Boolean validWindow(Decimal days) {
        return days != null && days >= 0 && days <= 99999 && days == days.setScale(0, System.RoundingMode.DOWN);
    }

    public class LineFacts {
        public String lineKey;
        public Date shipDate;
        public Decimal shippedQuantity;
        // One deduplicated aggregate, including active reservations and returns.
        public Decimal reservedOrReturnedQuantity;
        public Boolean blanketRelease;
        public Boolean cutToLength;
        public Boolean specialOrder;
        public Boolean safetyGear;
        public Boolean opened;
        public Boolean powerTool;
        public Boolean used;
        public Boolean defective;
        public Boolean hazmat;
    }

    public class Evaluation {
        public String lineKey;
        public Reason reason;
        public Decimal availableQuantity;
        public Boolean requiresBranchDropOff;
        public Boolean warrantySuggested;
    }

    public static Evaluation evaluate(LineFacts facts, Policy policy, Date asOf) {
        Evaluation result = new Evaluation();
        result.lineKey = facts == null ? null : facts.lineKey;
        result.reason = Reason.INCOMPLETE;
        result.availableQuantity = 0;
        // Null means no transport decision; never treat missing hazmat facts as safe.
        result.requiresBranchDropOff = null;
        result.warrantySuggested = false;
        if (!complete(facts, policy, asOf)) return result;
        Integer age = facts.shipDate.daysBetween(asOf);
        Integer windowDays = facts.blanketRelease ? policy.blanketDays : policy.standardDays;

        if (facts.cutToLength) result.reason = Reason.CUT_TO_LENGTH;
        else if (facts.specialOrder) result.reason = Reason.SPECIAL_ORDER;
        else if (facts.safetyGear && facts.opened) result.reason = Reason.OPENED_SAFETY_GEAR;
        else if (facts.powerTool && facts.defective) {
            result.reason = Reason.DEFECTIVE_POWER_TOOL;
            result.warrantySuggested = true;
        } else if (facts.powerTool && facts.used) result.reason = Reason.USED_POWER_TOOL;
        else if (age > windowDays || (age == windowDays && policy.includeBoundaryDay == false)) {
            result.reason = Reason.EXPIRED;
        } else if (age == windowDays && policy.includeBoundaryDay == null) {
            // The boundary rule is unresolved; never assume the line is eligible.
            result.reason = Reason.BOUNDARY_UNCONFIRMED;
        } else if (facts.reservedOrReturnedQuantity == facts.shippedQuantity) {
            result.reason = Reason.NO_QUANTITY;
        } else if (policy.allowFractionalQuantity == null) {
            // A result is actionable only after the quantity policy is confirmed.
            result.reason = Reason.QUANTITY_UNCONFIRMED;
        } else {
            result.reason = Reason.ELIGIBLE;
            result.availableQuantity = facts.shippedQuantity - facts.reservedOrReturnedQuantity;
            result.requiresBranchDropOff = facts.hazmat;
        }
        return result;
    }

    // Internal states, not Salesforce or ERP status API values. A trusted caller
    // must map authoritative current state and provide one complete snapshot per
    // allocation, not a mixture of status history and received/returned records.
    public enum AllocationStatus { PENDING, ACCEPTED, RETURNED, RECONCILIATION, REJECTED, CANCELLED }
    public class ReturnAllocation {
        public String lineKey;
        public String allocationKey;
        public AllocationStatus status;
        public Decimal quantity;
    }

    /**
     * Provisional accounting for ONE line. Pending, accepted, returned and
     * reconciliation quantities remain committed. Only final rejected or
     * cancelled allocations are released. A null return means unusable input,
     * never zero. The trusted caller must prove snapshot completeness, map
     * external statuses, deduplicate underlying returns, and take the lock in
     * the submission transaction; this pure method cannot do any of those.
     */
    public static Decimal committedQuantity(String lineKey, List<ReturnAllocation> allocations, Policy policy) {
        if (String.isBlank(lineKey) || !lineKey.equals(lineKey.trim()) || allocations == null ||
            policy == null || policy.allowFractionalQuantity == null) return null;
        Set<String> keys = new Set<String>();
        Decimal total = 0;
        for (ReturnAllocation item : allocations) {
            if (item == null || item.lineKey == null || !item.lineKey.equals(lineKey) ||
                String.isBlank(item.allocationKey) || !item.allocationKey.equals(item.allocationKey.trim()) ||
                item.status == null || item.quantity == null || item.quantity <= 0 ||
                (!policy.allowFractionalQuantity && item.quantity != item.quantity.setScale(0, System.RoundingMode.DOWN))) return null;
            String normalizedKey = item.allocationKey.toLowerCase();
            if (keys.contains(normalizedKey)) return null;
            keys.add(normalizedKey);
            if (item.status == AllocationStatus.PENDING || item.status == AllocationStatus.ACCEPTED ||
                item.status == AllocationStatus.RETURNED || item.status == AllocationStatus.RECONCILIATION) {
                total += item.quantity;
            } else if (item.status != AllocationStatus.REJECTED && item.status != AllocationStatus.CANCELLED) {
                return null;
            }
        }
        return total;
    }

    public class Selection {
        public String lineKey;
        public Decimal quantity;
    }

    /**
     * Pure revalidation against facts supplied by a trusted caller. This method
     * does not fetch or authorize records, reserve quantities, or lock against
     * concurrent submissions. The submitter must do those in its transaction.
     * Ambiguous identifiers and duplicate selections fail closed.
     */
    public static Boolean validSelections(List<LineFacts> currentLines, List<Selection> selections, Policy policy, Date asOf) {
        if (currentLines == null || selections == null || selections.isEmpty()) return false;
        Map<String, LineFacts> linesByKey = new Map<String, LineFacts>();
        for (LineFacts facts : currentLines) {
            if (facts == null || String.isBlank(facts.lineKey) || !facts.lineKey.equals(facts.lineKey.trim())) return false;
            String normalized = facts.lineKey.toLowerCase();
            if (linesByKey.containsKey(normalized)) return false;
            linesByKey.put(normalized, facts);
        }
        Set<String> seen = new Set<String>();
        for (Selection selected : selections) {
            if (selected == null || String.isBlank(selected.lineKey) || !selected.lineKey.equals(selected.lineKey.trim())) return false;
            String normalized = selected.lineKey.toLowerCase();
            if (seen.contains(normalized) || !linesByKey.containsKey(normalized)) return false;
            LineFacts facts = linesByKey.get(normalized);
            if (!facts.lineKey.equals(selected.lineKey)) return false;
            seen.add(normalized);
            if (!validRequestedQuantity(evaluate(facts, policy, asOf), selected.quantity, policy)) return false;
        }
        return true;
    }

    // Only validSelections may use this helper: it re-evaluates the facts with
    // the same current policy immediately before this check.
    @TestVisible
    private static Boolean validRequestedQuantity(Evaluation result, Decimal requestedQuantity, Policy policy) {
        return result != null && result.reason == Reason.ELIGIBLE &&
            policy != null && policy.allowFractionalQuantity != null &&
            requestedQuantity != null && requestedQuantity > 0 &&
            result.availableQuantity != null && requestedQuantity <= result.availableQuantity &&
            (policy.allowFractionalQuantity || requestedQuantity == requestedQuantity.setScale(0, System.RoundingMode.DOWN));
    }

    private static Boolean complete(LineFacts f, Policy p, Date asOf) {
        if (f == null || p == null || asOf == null || String.isBlank(f.lineKey) ||
            f.shipDate == null || f.shipDate > asOf ||
            p.standardDays == null || p.blanketDays == null || p.standardDays < 0 || p.blanketDays < 0 ||
            f.shippedQuantity == null || f.shippedQuantity <= 0 ||
            f.reservedOrReturnedQuantity == null || f.reservedOrReturnedQuantity < 0 ||
            f.reservedOrReturnedQuantity > f.shippedQuantity ||
            f.blanketRelease == null || f.cutToLength == null || f.specialOrder == null ||
            f.safetyGear == null || f.powerTool == null || f.hazmat == null) return false;
        if (p.allowFractionalQuantity == false &&
            (f.shippedQuantity != f.shippedQuantity.setScale(0, System.RoundingMode.DOWN) ||
             f.reservedOrReturnedQuantity != f.reservedOrReturnedQuantity.setScale(0, System.RoundingMode.DOWN))) return false;
        if (f.safetyGear && f.opened == null) return false;
        if (f.powerTool && (f.used == null || f.defective == null)) return false;
        return true;
    }
}
