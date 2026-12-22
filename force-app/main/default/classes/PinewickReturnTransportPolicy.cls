/**
 * Internal, fail-closed transport decision policy for PP-19.
 * This class has no data access or carrier callout. Its caller must provide
 * server-verified facts; CARRIER_CANDIDATE is not a generated carrier label.
 */
public with sharing class PinewickReturnTransportPolicy {
    public enum Decision {
        NOT_APPROVED,
        INELIGIBLE,
        MANUAL_REVIEW,
        CARRIER_CANDIDATE,
        HOME_BRANCH_DROPOFF
    }

    public class LineFacts {
        public Boolean eligible { get; set; }
        public Decimal requestedQuantity { get; set; }
        public Decimal availableQuantity { get; set; }
        public Boolean hazmatConfirmed { get; set; }
        public Boolean hazmat { get; set; }
        public Boolean homeBranchKnown { get; set; }
        public Boolean branchAcceptsHazmat { get; set; }
    }

    public static Decision classify(LineFacts facts, Boolean approved) {
        if (facts == null) {
            return Decision.MANUAL_REVIEW;
        }
        if (approved != true) {
            return Decision.NOT_APPROVED;
        }
        if (facts.eligible == null) {
            return Decision.MANUAL_REVIEW;
        }
        if (facts.eligible == false) {
            return Decision.INELIGIBLE;
        }
        if (facts.requestedQuantity == null || facts.availableQuantity == null ||
            facts.requestedQuantity <= 0 || facts.availableQuantity < 0 ||
            facts.requestedQuantity > facts.availableQuantity) {
            return Decision.MANUAL_REVIEW;
        }
        if (facts.hazmatConfirmed != true || facts.hazmat == null) {
            return Decision.MANUAL_REVIEW;
        }
        if (facts.hazmat == true) {
            if (facts.homeBranchKnown == true && facts.branchAcceptsHazmat == true) {
                return Decision.HOME_BRANCH_DROPOFF;
            }
            return Decision.MANUAL_REVIEW;
        }
        return Decision.CARRIER_CANDIDATE;
    }
}
