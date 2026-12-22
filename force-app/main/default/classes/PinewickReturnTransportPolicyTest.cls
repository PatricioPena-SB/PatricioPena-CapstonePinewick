@IsTest
private class PinewickReturnTransportPolicyTest {
    private static PinewickReturnTransportPolicy.LineFacts validFacts(Boolean isHazmat) {
        PinewickReturnTransportPolicy.LineFacts facts = new PinewickReturnTransportPolicy.LineFacts();
        facts.eligible = true;
        facts.requestedQuantity = 1;
        facts.availableQuantity = 2;
        facts.hazmatConfirmed = true;
        facts.hazmat = isHazmat;
        facts.homeBranchKnown = true;
        facts.branchAcceptsHazmat = true;
        return facts;
    }

    @IsTest
    static void approvedEligibleNonHazmatIsOnlyACarrierCandidate() {
        Test.startTest();
        PinewickReturnTransportPolicy.Decision decision =
            PinewickReturnTransportPolicy.classify(validFacts(false), true);
        Test.stopTest();

        System.assertEquals(PinewickReturnTransportPolicy.Decision.CARRIER_CANDIDATE, decision,
            'A policy decision must not claim a label was generated.');
    }

    @IsTest
    static void approvedHazmatUsesAcceptingHomeBranchOnly() {
        Test.startTest();
        PinewickReturnTransportPolicy.Decision decision =
            PinewickReturnTransportPolicy.classify(validFacts(true), true);
        Test.stopTest();

        System.assertEquals(PinewickReturnTransportPolicy.Decision.HOME_BRANCH_DROPOFF, decision);
    }

    @IsTest
    static void unknownOrNonAcceptingHazmatBranchFailsClosed() {
        PinewickReturnTransportPolicy.LineFacts unknownBranch = validFacts(true);
        unknownBranch.homeBranchKnown = false;
        PinewickReturnTransportPolicy.LineFacts nonAcceptingBranch = validFacts(true);
        nonAcceptingBranch.branchAcceptsHazmat = false;
        PinewickReturnTransportPolicy.LineFacts unknownAcceptance = validFacts(true);
        unknownAcceptance.branchAcceptsHazmat = null;
        PinewickReturnTransportPolicy.LineFacts unknownHomeBranchFlag = validFacts(true);
        unknownHomeBranchFlag.homeBranchKnown = null;

        Test.startTest();
        PinewickReturnTransportPolicy.Decision unknownDecision =
            PinewickReturnTransportPolicy.classify(unknownBranch, true);
        PinewickReturnTransportPolicy.Decision nonAcceptingDecision =
            PinewickReturnTransportPolicy.classify(nonAcceptingBranch, true);
        PinewickReturnTransportPolicy.Decision unknownAcceptanceDecision =
            PinewickReturnTransportPolicy.classify(unknownAcceptance, true);
        PinewickReturnTransportPolicy.Decision unknownHomeBranchDecision =
            PinewickReturnTransportPolicy.classify(unknownHomeBranchFlag, true);
        Test.stopTest();

        System.assertEquals(PinewickReturnTransportPolicy.Decision.MANUAL_REVIEW, unknownDecision);
        System.assertEquals(PinewickReturnTransportPolicy.Decision.MANUAL_REVIEW, nonAcceptingDecision);
        System.assertEquals(PinewickReturnTransportPolicy.Decision.MANUAL_REVIEW, unknownAcceptanceDecision);
        System.assertEquals(PinewickReturnTransportPolicy.Decision.MANUAL_REVIEW, unknownHomeBranchDecision);
    }

    @IsTest
    static void unknownFactsAndInvalidQuantitiesFailClosed() {
        PinewickReturnTransportPolicy.LineFacts unknownHazmatConfirmation = validFacts(false);
        unknownHazmatConfirmation.hazmatConfirmed = false;
        PinewickReturnTransportPolicy.LineFacts nullHazmatConfirmation = validFacts(false);
        nullHazmatConfirmation.hazmatConfirmed = null;
        PinewickReturnTransportPolicy.LineFacts unknownHazmatValue = validFacts(false);
        unknownHazmatValue.hazmat = null;
        PinewickReturnTransportPolicy.LineFacts unknownEligibility = validFacts(false);
        unknownEligibility.eligible = null;
        PinewickReturnTransportPolicy.LineFacts invalidQuantity = validFacts(false);
        invalidQuantity.requestedQuantity = 3;
        PinewickReturnTransportPolicy.LineFacts missingAvailableQuantity = validFacts(false);
        missingAvailableQuantity.availableQuantity = null;
        PinewickReturnTransportPolicy.LineFacts zeroAvailableQuantity = validFacts(false);
        zeroAvailableQuantity.availableQuantity = 0;
        PinewickReturnTransportPolicy.LineFacts negativeAvailableQuantity = validFacts(false);
        negativeAvailableQuantity.availableQuantity = -1;
        PinewickReturnTransportPolicy.LineFacts missingRequestedQuantity = validFacts(false);
        missingRequestedQuantity.requestedQuantity = null;
        PinewickReturnTransportPolicy.LineFacts zeroQuantity = validFacts(false);
        zeroQuantity.requestedQuantity = 0;
        PinewickReturnTransportPolicy.LineFacts negativeQuantity = validFacts(false);
        negativeQuantity.requestedQuantity = -1;

        Test.startTest();
        PinewickReturnTransportPolicy.Decision unknownHazmatConfirmationDecision =
            PinewickReturnTransportPolicy.classify(unknownHazmatConfirmation, true);
        PinewickReturnTransportPolicy.Decision nullHazmatConfirmationDecision =
            PinewickReturnTransportPolicy.classify(nullHazmatConfirmation, true);
        PinewickReturnTransportPolicy.Decision unknownHazmatValueDecision =
            PinewickReturnTransportPolicy.classify(unknownHazmatValue, true);
        PinewickReturnTransportPolicy.Decision unknownEligibilityDecision =
            PinewickReturnTransportPolicy.classify(unknownEligibility, true);
        PinewickReturnTransportPolicy.Decision invalidQuantityDecision =
            PinewickReturnTransportPolicy.classify(invalidQuantity, true);
        PinewickReturnTransportPolicy.Decision missingAvailableDecision =
            PinewickReturnTransportPolicy.classify(missingAvailableQuantity, true);
        PinewickReturnTransportPolicy.Decision zeroAvailableDecision =
            PinewickReturnTransportPolicy.classify(zeroAvailableQuantity, true);
        PinewickReturnTransportPolicy.Decision negativeAvailableDecision =
            PinewickReturnTransportPolicy.classify(negativeAvailableQuantity, true);
        PinewickReturnTransportPolicy.Decision missingRequestedDecision =
            PinewickReturnTransportPolicy.classify(missingRequestedQuantity, true);
        PinewickReturnTransportPolicy.Decision zeroQuantityDecision =
            PinewickReturnTransportPolicy.classify(zeroQuantity, true);
        PinewickReturnTransportPolicy.Decision negativeQuantityDecision =
            PinewickReturnTransportPolicy.classify(negativeQuantity, true);
        Test.stopTest();

        System.assertEquals(PinewickReturnTransportPolicy.Decision.MANUAL_REVIEW, unknownHazmatConfirmationDecision);
        System.assertEquals(PinewickReturnTransportPolicy.Decision.MANUAL_REVIEW, nullHazmatConfirmationDecision);
        System.assertEquals(PinewickReturnTransportPolicy.Decision.MANUAL_REVIEW, unknownHazmatValueDecision);
        System.assertEquals(PinewickReturnTransportPolicy.Decision.MANUAL_REVIEW, unknownEligibilityDecision);
        System.assertEquals(PinewickReturnTransportPolicy.Decision.MANUAL_REVIEW, invalidQuantityDecision);
        System.assertEquals(PinewickReturnTransportPolicy.Decision.MANUAL_REVIEW, missingAvailableDecision);
        System.assertEquals(PinewickReturnTransportPolicy.Decision.MANUAL_REVIEW, zeroAvailableDecision);
        System.assertEquals(PinewickReturnTransportPolicy.Decision.MANUAL_REVIEW, negativeAvailableDecision);
        System.assertEquals(PinewickReturnTransportPolicy.Decision.MANUAL_REVIEW, missingRequestedDecision);
        System.assertEquals(PinewickReturnTransportPolicy.Decision.MANUAL_REVIEW, zeroQuantityDecision);
        System.assertEquals(PinewickReturnTransportPolicy.Decision.MANUAL_REVIEW, negativeQuantityDecision);
    }

    @IsTest
    static void unapprovedIneligibleAndMissingFactsCannotRoute() {
        PinewickReturnTransportPolicy.LineFacts unapprovedFacts = validFacts(false);
        PinewickReturnTransportPolicy.LineFacts ineligibleFacts = validFacts(false);
        ineligibleFacts.eligible = false;

        Test.startTest();
        PinewickReturnTransportPolicy.Decision unapprovedDecision =
            PinewickReturnTransportPolicy.classify(unapprovedFacts, false);
        PinewickReturnTransportPolicy.Decision ineligibleDecision =
            PinewickReturnTransportPolicy.classify(ineligibleFacts, true);
        PinewickReturnTransportPolicy.Decision missingDecision =
            PinewickReturnTransportPolicy.classify(null, true);
        Test.stopTest();

        System.assertEquals(PinewickReturnTransportPolicy.Decision.NOT_APPROVED, unapprovedDecision);
        System.assertEquals(PinewickReturnTransportPolicy.Decision.INELIGIBLE, ineligibleDecision);
        System.assertEquals(PinewickReturnTransportPolicy.Decision.MANUAL_REVIEW, missingDecision);
    }

    @IsTest
    static void nullApprovalDoesNotRouteAndExactAvailableQuantityIsAccepted() {
        PinewickReturnTransportPolicy.LineFacts exactLimitFacts = validFacts(false);
        exactLimitFacts.requestedQuantity = exactLimitFacts.availableQuantity;

        Test.startTest();
        PinewickReturnTransportPolicy.Decision nullApprovalDecision =
            PinewickReturnTransportPolicy.classify(validFacts(false), null);
        PinewickReturnTransportPolicy.Decision exactLimitDecision =
            PinewickReturnTransportPolicy.classify(exactLimitFacts, true);
        Test.stopTest();

        System.assertEquals(PinewickReturnTransportPolicy.Decision.NOT_APPROVED, nullApprovalDecision);
        System.assertEquals(PinewickReturnTransportPolicy.Decision.CARRIER_CANDIDATE, exactLimitDecision);
    }

    @IsTest
    static void mixedLinesAreClassifiedIndependently() {
        Test.startTest();
        PinewickReturnTransportPolicy.Decision nonHazmatDecision =
            PinewickReturnTransportPolicy.classify(validFacts(false), true);
        PinewickReturnTransportPolicy.Decision hazmatDecision =
            PinewickReturnTransportPolicy.classify(validFacts(true), true);
        Test.stopTest();

        System.assertEquals(PinewickReturnTransportPolicy.Decision.CARRIER_CANDIDATE, nonHazmatDecision);
        System.assertEquals(PinewickReturnTransportPolicy.Decision.HOME_BRANCH_DROPOFF, hazmatDecision);
    }
}
