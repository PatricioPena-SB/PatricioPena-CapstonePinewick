@IsTest
private class PinewickRestockingPolicyTest {
    // Synthetic snapshots exercise the calculator separately from sync evidence.
    private static PinewickRestockingPolicy.Snapshot testSnapshot(
            PinewickRestockingPolicy.SourceState state, String source, Decimal rate) {
        PinewickRestockingPolicy.Snapshot snapshot = new PinewickRestockingPolicy.Snapshot(state, source, rate);
        snapshot.expiresAtMillis = System.now().getTime() + 600000;
        return snapshot;
    }
    @IsTest
    static void provisionalPreviewCarriesAuditFieldsOnlyForCalculatedFees() {
        PinewickRestockingPolicy.Snapshot zeroSource = testSnapshot(
            PinewickRestockingPolicy.SourceState.VERIFIED_VALUE, 'contract-source', 0);
        PinewickRestockingPolicy.Snapshot standardSource = testSnapshot(
            PinewickRestockingPolicy.SourceState.VERIFIED_BLANK, 'contract-source', null);
        PinewickRestockingPolicy.Snapshot explicitStandardSource = testSnapshot(
            PinewickRestockingPolicy.SourceState.VERIFIED_VALUE, 'contract-source', 15);
        PinewickRestockingPolicy.Snapshot staleSource = testSnapshot(
            PinewickRestockingPolicy.SourceState.STALE, 'old-source', 5);
        List<PinewickRestockingPolicy.LineInput> lines = new List<PinewickRestockingPolicy.LineInput>{
            new PinewickRestockingPolicy.LineInput('regular', PinewickRestockingPolicy.Reason.OTHER, false, 100, 1, 1),
            new PinewickRestockingPolicy.LineInput('waived', PinewickRestockingPolicy.Reason.DAMAGED_IN_TRANSIT, false, 100, 1, 1),
            new PinewickRestockingPolicy.LineInput('warranty', PinewickRestockingPolicy.Reason.DEFECTIVE, true, 100, 1, 1),
            new PinewickRestockingPolicy.LineInput('too-large', PinewickRestockingPolicy.Reason.OTHER, false,
                Decimal.valueOf('100000000000'), 1, 1)
        };
        Test.startTest();
        List<PinewickRestockingPolicy.PreviewLine> zero = PinewickRestockingPolicy.provisionalPreviewLines(lines, zeroSource);
        List<PinewickRestockingPolicy.PreviewLine> standard = PinewickRestockingPolicy.provisionalPreviewLines(lines, standardSource);
        List<PinewickRestockingPolicy.PreviewLine> explicitStandard = PinewickRestockingPolicy.provisionalPreviewLines(lines, explicitStandardSource);
        List<PinewickRestockingPolicy.PreviewLine> stale = PinewickRestockingPolicy.provisionalPreviewLines(lines, staleSource);
        Test.stopTest();

        System.assertEquals(PinewickRestockingPolicy.Reason.OTHER, zero[0].returnReason);
        System.assertEquals('RESOLVED', zero[0].status);
        System.assertEquals('0.00', zero[0].amount);
        System.assertEquals(0, zero[0].ratePercent);
        System.assertEquals('contract-source', zero[0].policySource);
        System.assertEquals(PinewickRestockingPolicy.PolicyBasis.VERIFIED_VALUE, zero[0].policyBasis);
        System.assertEquals('15.00', standard[0].amount);
        System.assertEquals(15, standard[0].ratePercent);
        System.assertEquals('contract-source', standard[0].policySource);
        System.assertEquals(PinewickRestockingPolicy.PolicyBasis.VERIFIED_BLANK, standard[0].policyBasis);
        System.assertEquals(standard[0].amount, explicitStandard[0].amount);
        System.assertEquals(standard[0].ratePercent, explicitStandard[0].ratePercent);
        System.assertEquals(standard[0].policySource, explicitStandard[0].policySource);
        System.assertEquals(PinewickRestockingPolicy.PolicyBasis.VERIFIED_VALUE, explicitStandard[0].policyBasis);
        System.assertEquals('WAIVED', stale[1].status);
        System.assertEquals(PinewickRestockingPolicy.Reason.DAMAGED_IN_TRANSIT, stale[1].returnReason);
        System.assertEquals('0.00', stale[1].amount);
        System.assertEquals(0, stale[1].ratePercent);
        System.assertEquals('COMPANY_ERROR:DAMAGED_IN_TRANSIT', stale[1].policySource);
        System.assertEquals(PinewickRestockingPolicy.PolicyBasis.COMPANY_ERROR, stale[1].policyBasis);
        System.assertEquals('SOURCE_STALE', stale[0].status);
        System.assertEquals(PinewickRestockingPolicy.Reason.OTHER, stale[0].returnReason);
        System.assertEquals(null, stale[0].amount);
        System.assertEquals(null, stale[0].ratePercent);
        System.assertEquals(null, stale[0].policySource);
        System.assertEquals(null, stale[0].policyBasis);
        System.assertEquals('WARRANTY_REQUIRED', zero[2].status);
        System.assertEquals(PinewickRestockingPolicy.Reason.DEFECTIVE, zero[2].returnReason);
        System.assertEquals(null, zero[2].ratePercent);
        System.assertEquals(null, zero[2].policySource);
        System.assertEquals('INPUT_REVIEW', standard[3].status);
        System.assertEquals(null, standard[3].amount);
        System.assertEquals(null, standard[3].ratePercent);
        System.assertEquals(null, standard[3].policySource);
        System.assertEquals(null, standard[3].policyBasis);
    }

    @IsTest
    static void syncSnapshotPreservesBlankZeroAndFreshnessBoundary() {
        Datetime nowAt = System.now();
        Test.startTest();
        PinewickRestockingPolicy.Snapshot blank = PinewickRestockingPolicy.snapshotFromSyncAt(
            'erp', true, true, null, nowAt, 60, nowAt);
        PinewickRestockingPolicy.Snapshot zero = PinewickRestockingPolicy.snapshotFromSyncAt(
            'erp', true, true, 0, nowAt, 60, nowAt);
        PinewickRestockingPolicy.Snapshot five = PinewickRestockingPolicy.snapshotFromSyncAt(
            'erp', true, true, 5, nowAt.addSeconds(-59), 60, nowAt);
        PinewickRestockingPolicy.Snapshot boundary = PinewickRestockingPolicy.snapshotFromSyncAt(
            'erp', true, true, 5, nowAt.addSeconds(-60), 60, nowAt);
        PinewickRestockingPolicy.Snapshot stale = PinewickRestockingPolicy.snapshotFromSyncAt(
            'erp', true, true, 5, nowAt.addSeconds(-61), 60, nowAt);
        PinewickRestockingPolicy.Snapshot live = PinewickRestockingPolicy.snapshotFromSync(
            'erp', true, true, 5, System.now(), 60);
        Test.stopTest();
        System.assertEquals(PinewickRestockingPolicy.SourceState.VERIFIED_BLANK, blank.state);
        System.assertEquals(15, PinewickRestockingPolicy.evaluate(PinewickRestockingPolicy.Reason.OTHER, false, blank).ratePercent);
        System.assertEquals(PinewickRestockingPolicy.SourceState.VERIFIED_VALUE, zero.state);
        System.assertEquals(0, PinewickRestockingPolicy.evaluate(PinewickRestockingPolicy.Reason.OTHER, false, zero).ratePercent);
        System.assertEquals(5, PinewickRestockingPolicy.evaluate(PinewickRestockingPolicy.Reason.OTHER, false, five).ratePercent);
        System.assertEquals(PinewickRestockingPolicy.SourceState.VERIFIED_VALUE, boundary.state);
        System.assertEquals(PinewickRestockingPolicy.SourceState.STALE, stale.state);
        System.assertEquals(PinewickRestockingPolicy.SourceState.VERIFIED_VALUE, live.state);
    }

    @IsTest
    static void syncSnapshotNeverTrustsMissingFailedOrUnknownEvidence() {
        Datetime nowAt = System.now();
        Test.startTest();
        List<PinewickRestockingPolicy.Snapshot> snapshots = new List<PinewickRestockingPolicy.Snapshot>{
            PinewickRestockingPolicy.snapshotFromSyncAt('erp', null, true, 5, nowAt, 60, nowAt),
            PinewickRestockingPolicy.snapshotFromSyncAt('erp', false, true, 5, nowAt, 60, nowAt),
            PinewickRestockingPolicy.snapshotFromSyncAt('erp', true, false, null, nowAt, 60, nowAt),
            PinewickRestockingPolicy.snapshotFromSyncAt('erp', true, null, null, nowAt, 60, nowAt),
            PinewickRestockingPolicy.snapshotFromSyncAt('erp', true, true, 5, null, 60, nowAt),
            PinewickRestockingPolicy.snapshotFromSyncAt('erp', true, true, 5, nowAt.addSeconds(1), 60, nowAt),
            PinewickRestockingPolicy.snapshotFromSyncAt('erp', true, true, 5, nowAt, null, nowAt),
            PinewickRestockingPolicy.snapshotFromSyncAt('erp', true, true, 5, nowAt, 0, nowAt),
            PinewickRestockingPolicy.snapshotFromSyncAt('erp', true, true, 5, nowAt, 60, null),
            PinewickRestockingPolicy.snapshotFromSyncAt(' ', true, true, 5, nowAt, 60, nowAt)
        };
        List<PinewickRestockingPolicy.SourceState> expected = new List<PinewickRestockingPolicy.SourceState>{
            PinewickRestockingPolicy.SourceState.MISSING, PinewickRestockingPolicy.SourceState.FAILED,
            PinewickRestockingPolicy.SourceState.MISSING, PinewickRestockingPolicy.SourceState.MISSING,
            PinewickRestockingPolicy.SourceState.UNKNOWN_FRESHNESS, PinewickRestockingPolicy.SourceState.UNKNOWN_FRESHNESS,
            PinewickRestockingPolicy.SourceState.UNKNOWN_FRESHNESS, PinewickRestockingPolicy.SourceState.UNKNOWN_FRESHNESS,
            PinewickRestockingPolicy.SourceState.UNKNOWN_FRESHNESS, PinewickRestockingPolicy.SourceState.INVALID
        };
        List<String> expectedStatus = new List<String>{
            'SOURCE_MISSING', 'SOURCE_FAILED', 'SOURCE_MISSING', 'SOURCE_MISSING',
            'SOURCE_UNKNOWN_FRESHNESS', 'SOURCE_UNKNOWN_FRESHNESS', 'SOURCE_UNKNOWN_FRESHNESS',
            'SOURCE_UNKNOWN_FRESHNESS', 'SOURCE_UNKNOWN_FRESHNESS', 'SOURCE_INVALID'
        };
        List<PinewickRestockingPolicy.LineInput> line = new List<PinewickRestockingPolicy.LineInput>{
            new PinewickRestockingPolicy.LineInput('line', PinewickRestockingPolicy.Reason.OTHER, false, 100, 1, 1)
        };
        for (Integer i = 0; i < snapshots.size(); i++) {
            System.assertEquals(expected[i], snapshots[i].state, 'state at ' + i);
            PinewickRestockingPolicy.PreviewLine result = PinewickRestockingPolicy.provisionalPreviewLines(line, snapshots[i])[0];
            System.assertEquals(expectedStatus[i], result.status, 'status at ' + i);
            System.assertEquals(null, result.amount, 'no definitive fee at ' + i);
            System.assertEquals(null, result.ratePercent, 'no definitive rate at ' + i);
            System.assertEquals(null, result.policySource, 'no audit source at ' + i);
            System.assertEquals(null, result.policyBasis, 'no audit basis at ' + i);
        }
        Test.stopTest();
    }

    @IsTest
    static void freshnessIsRecheckedAtUseAndForExtremeInputs() {
        Datetime nowAt = System.now();
        PinewickRestockingPolicy.Snapshot expired = PinewickRestockingPolicy.snapshotFromSyncAt(
            'erp', true, true, 5, nowAt, 60, nowAt);
        expired.expiresAtMillis = nowAt.getTime() - 1;
        PinewickRestockingPolicy.Snapshot noExpiry = testSnapshot(
            PinewickRestockingPolicy.SourceState.VERIFIED_VALUE, 'erp', 5);
        noExpiry.expiresAtMillis = null;
        Test.startTest();
        PinewickRestockingPolicy.Snapshot negative = PinewickRestockingPolicy.snapshotFromSyncAt(
            'erp', true, true, 5, nowAt, -1, nowAt);
        PinewickRestockingPolicy.Snapshot largeWindow = PinewickRestockingPolicy.snapshotFromSyncAt(
            'erp', true, true, 5, nowAt, 2147483647, nowAt);
        PinewickRestockingPolicy.Snapshot farPast = PinewickRestockingPolicy.snapshotFromSyncAt(
            'erp', true, true, 5, Datetime.newInstanceGMT(1900, 1, 1, 0, 0, 0), 60, nowAt);
        PinewickRestockingPolicy.Decision expiredDecision = PinewickRestockingPolicy.evaluate(
            PinewickRestockingPolicy.Reason.OTHER, false, expired);
        PinewickRestockingPolicy.Decision noExpiryDecision = PinewickRestockingPolicy.evaluate(
            PinewickRestockingPolicy.Reason.OTHER, false, noExpiry);
        Test.stopTest();
        System.assertEquals(PinewickRestockingPolicy.SourceState.UNKNOWN_FRESHNESS, negative.state);
        System.assertEquals(PinewickRestockingPolicy.SourceState.VERIFIED_VALUE, largeWindow.state);
        Long maxMillis = 2147483647;
        maxMillis *= 1000;
        System.assertEquals(nowAt.getTime() + maxMillis, largeWindow.expiresAtMillis);
        System.assertEquals(false, PinewickRestockingPolicy.isExpired(largeWindow.expiresAtMillis, largeWindow.expiresAtMillis));
        System.assertEquals(true, PinewickRestockingPolicy.isExpired(largeWindow.expiresAtMillis, largeWindow.expiresAtMillis + 1));
        System.assertEquals(PinewickRestockingPolicy.SourceState.STALE, farPast.state);
        System.assertEquals(PinewickRestockingPolicy.Outcome.SOURCE_STALE, expiredDecision.outcome);
        System.assertEquals(null, expiredDecision.ratePercent);
        System.assertEquals(PinewickRestockingPolicy.Outcome.SOURCE_UNKNOWN_FRESHNESS, noExpiryDecision.outcome);
        System.assertEquals(null, noExpiryDecision.ratePercent);
    }

    @IsTest
    static void trustedBlankAndExplicitRatesRemainDistinct() {
        Test.startTest();
        PinewickRestockingPolicy.Decision blank = PinewickRestockingPolicy.evaluate(
            PinewickRestockingPolicy.Reason.OTHER, false,
            testSnapshot(PinewickRestockingPolicy.SourceState.VERIFIED_BLANK, 'source', null));
        PinewickRestockingPolicy.Decision zero = PinewickRestockingPolicy.evaluate(
            PinewickRestockingPolicy.Reason.OTHER, false,
            testSnapshot(PinewickRestockingPolicy.SourceState.VERIFIED_VALUE, 'source', 0));
        PinewickRestockingPolicy.Decision five = PinewickRestockingPolicy.evaluate(
            PinewickRestockingPolicy.Reason.OTHER, false,
            testSnapshot(PinewickRestockingPolicy.SourceState.VERIFIED_VALUE, 'source', 5));
        Test.stopTest();
        System.assertEquals(PinewickRestockingPolicy.Outcome.RATE_RESOLVED, blank.outcome);
        System.assertEquals(15, blank.ratePercent);
        System.assertEquals('source', blank.policySource);
        System.assertEquals(PinewickRestockingPolicy.Outcome.RATE_RESOLVED, zero.outcome);
        System.assertEquals(0, zero.ratePercent);
        System.assertEquals(PinewickRestockingPolicy.Outcome.RATE_RESOLVED, five.outcome);
        System.assertEquals(5, five.ratePercent);
    }

    @IsTest
    static void uncertainSourceStatesNeverResolveARate() {
        Test.startTest();
        PinewickRestockingPolicy.Decision missing = PinewickRestockingPolicy.evaluate(PinewickRestockingPolicy.Reason.OTHER, false, null);
        PinewickRestockingPolicy.Decision failed = PinewickRestockingPolicy.evaluate(PinewickRestockingPolicy.Reason.OTHER, false,
            testSnapshot(PinewickRestockingPolicy.SourceState.FAILED, 'source', 5));
        PinewickRestockingPolicy.Decision stale = PinewickRestockingPolicy.evaluate(PinewickRestockingPolicy.Reason.OTHER, false,
            testSnapshot(PinewickRestockingPolicy.SourceState.STALE, 'source', 5));
        PinewickRestockingPolicy.Decision noState = PinewickRestockingPolicy.evaluate(PinewickRestockingPolicy.Reason.OTHER, false,
            testSnapshot(null, 'source', null));
        Test.stopTest();
        System.assertEquals(PinewickRestockingPolicy.Outcome.SOURCE_MISSING, missing.outcome);
        System.assertEquals(PinewickRestockingPolicy.Outcome.SOURCE_FAILED, failed.outcome);
        System.assertEquals(PinewickRestockingPolicy.Outcome.SOURCE_STALE, stale.outcome);
        System.assertEquals(PinewickRestockingPolicy.Outcome.SOURCE_MISSING, noState.outcome);
        System.assertEquals(null, missing.ratePercent);
        System.assertEquals(null, failed.ratePercent);
        System.assertEquals(null, stale.ratePercent);
    }

    @IsTest
    static void invalidTrustedSourceNeverDefaultsToFifteenPercent() {
        Test.startTest();
        List<PinewickRestockingPolicy.Snapshot> invalid = new List<PinewickRestockingPolicy.Snapshot>{
            testSnapshot(PinewickRestockingPolicy.SourceState.VERIFIED_VALUE, 'source', null),
            testSnapshot(PinewickRestockingPolicy.SourceState.VERIFIED_VALUE, 'source', -1),
            testSnapshot(PinewickRestockingPolicy.SourceState.VERIFIED_VALUE, 'source', 101),
            testSnapshot(PinewickRestockingPolicy.SourceState.VERIFIED_BLANK, 'source', 0),
            testSnapshot(PinewickRestockingPolicy.SourceState.VERIFIED_BLANK, ' ', null)
        };
        for (PinewickRestockingPolicy.Snapshot source : invalid) {
            PinewickRestockingPolicy.Decision result = PinewickRestockingPolicy.evaluate(PinewickRestockingPolicy.Reason.OTHER, false, source);
            System.assertEquals(PinewickRestockingPolicy.Outcome.SOURCE_INVALID, result.outcome);
            System.assertEquals(null, result.ratePercent);
        }
        Test.stopTest();
    }

    @IsTest
    static void companyErrorsAreWaivedEvenWithoutRateData() {
        Test.startTest();
        PinewickRestockingPolicy.Decision wrong = PinewickRestockingPolicy.evaluate(PinewickRestockingPolicy.Reason.WRONG_ITEM_SHIPPED, false, null);
        PinewickRestockingPolicy.Decision damaged = PinewickRestockingPolicy.evaluate(PinewickRestockingPolicy.Reason.DAMAGED_IN_TRANSIT, false, null);
        Test.stopTest();
        System.assertEquals(PinewickRestockingPolicy.Outcome.FEE_WAIVED, wrong.outcome);
        System.assertEquals(0, wrong.ratePercent);
        System.assertEquals(PinewickRestockingPolicy.Outcome.FEE_WAIVED, damaged.outcome);
        System.assertEquals(0, damaged.ratePercent);
    }

    @IsTest
    static void proratedFeeIsRepresentedAsAnUnroundedFraction() {
        PinewickRestockingPolicy.Decision policy = PinewickRestockingPolicy.evaluate(PinewickRestockingPolicy.Reason.OTHER, false,
            testSnapshot(PinewickRestockingPolicy.SourceState.VERIFIED_BLANK, 'source', null));
        PinewickRestockingPolicy.Decision uncertain = PinewickRestockingPolicy.evaluate(PinewickRestockingPolicy.Reason.OTHER, false, null);
        Test.startTest();
        PinewickRestockingPolicy.FeeFraction fraction = PinewickRestockingPolicy.feeFraction(policy, 200, 4, 2);
        PinewickRestockingPolicy.FeeFraction noPolicy = PinewickRestockingPolicy.feeFraction(uncertain, 200, 4, 2);
        PinewickRestockingPolicy.FeeFraction tooMany = PinewickRestockingPolicy.feeFraction(policy, 200, 4, 5);
        PinewickRestockingPolicy.FeeFraction noQuantity = PinewickRestockingPolicy.feeFraction(policy, 200, 0, 2);
        PinewickRestockingPolicy.FeeFraction negative = PinewickRestockingPolicy.feeFraction(policy, -1, 4, 2);
        Test.stopTest();
        System.assertEquals(6000, fraction.numerator);
        System.assertEquals(400, fraction.denominator);
        System.assertEquals(null, noPolicy);
        System.assertEquals(null, tooMany);
        System.assertEquals(null, noQuantity);
        System.assertEquals(null, negative);
    }

    @IsTest
    static void feeFractionRetainsZeroAndFractionalValues() {
        PinewickRestockingPolicy.Decision zero = PinewickRestockingPolicy.evaluate(PinewickRestockingPolicy.Reason.OTHER, false,
            testSnapshot(PinewickRestockingPolicy.SourceState.VERIFIED_VALUE, 'source', 0));
        PinewickRestockingPolicy.Decision five = PinewickRestockingPolicy.evaluate(PinewickRestockingPolicy.Reason.OTHER, false,
            testSnapshot(PinewickRestockingPolicy.SourceState.VERIFIED_VALUE, 'source', 5));
        PinewickRestockingPolicy.Decision waiver = PinewickRestockingPolicy.evaluate(PinewickRestockingPolicy.Reason.WRONG_ITEM_SHIPPED, false, null);
        Test.startTest();
        PinewickRestockingPolicy.FeeFraction zeroFee = PinewickRestockingPolicy.feeFraction(zero, 100, 3, 1);
        PinewickRestockingPolicy.FeeFraction fractionalFee = PinewickRestockingPolicy.feeFraction(five, 100, 3, 1);
        PinewickRestockingPolicy.FeeFraction waivedFee = PinewickRestockingPolicy.feeFraction(waiver, 100, 3, 1);
        Test.stopTest();
        System.assertEquals(0, zeroFee.numerator);
        System.assertEquals(300, zeroFee.denominator);
        System.assertEquals(500, fractionalFee.numerator);
        System.assertEquals(300, fractionalFee.denominator);
        System.assertEquals(0, waivedFee.numerator);
        System.assertEquals(300, waivedFee.denominator);
    }

    @IsTest
    static void maximumRateAndDecimalInputsPreserveUnroundedPrecision() {
        Test.startTest();
        PinewickRestockingPolicy.Decision full = PinewickRestockingPolicy.evaluate(PinewickRestockingPolicy.Reason.OTHER, false,
            testSnapshot(PinewickRestockingPolicy.SourceState.VERIFIED_VALUE, 'source', 100));
        PinewickRestockingPolicy.FeeFraction fraction = PinewickRestockingPolicy.feeFraction(full, 25.50, 1.5, 0.5);
        Test.stopTest();
        System.assertEquals(PinewickRestockingPolicy.Outcome.RATE_RESOLVED, full.outcome);
        System.assertEquals(100, full.ratePercent);
        System.assertEquals(1275, fraction.numerator);
        System.assertEquals(150, fraction.denominator);
    }

    @IsTest
    static void evaluatesDistinctSelectedLinesWithoutRounding() {
        PinewickRestockingPolicy.Snapshot source = testSnapshot(
            PinewickRestockingPolicy.SourceState.VERIFIED_BLANK, 'trusted-source', null);
        List<PinewickRestockingPolicy.LineInput> lines = new List<PinewickRestockingPolicy.LineInput>{
            new PinewickRestockingPolicy.LineInput('line-1', PinewickRestockingPolicy.Reason.OTHER, false, 200, 4, 2),
            new PinewickRestockingPolicy.LineInput('line-2', PinewickRestockingPolicy.Reason.WRONG_ITEM_SHIPPED, false, 200, 4, 1),
            new PinewickRestockingPolicy.LineInput('line-3', PinewickRestockingPolicy.Reason.DEFECTIVE, true, null, 1, 1)
        };
        Test.startTest();
        List<PinewickRestockingPolicy.LineDecision> result = PinewickRestockingPolicy.evaluateLines(lines, source);
        Test.stopTest();
        System.assertEquals(3, result.size());
        System.assertEquals('line-1', result[0].lineId);
        System.assertEquals(PinewickRestockingPolicy.Reason.OTHER, result[0].returnReason);
        System.assertEquals(PinewickRestockingPolicy.Outcome.RATE_RESOLVED, result[0].decision.outcome);
        System.assertEquals('trusted-source', result[0].decision.policySource);
        System.assertEquals(6000, result[0].fraction.numerator);
        System.assertEquals(400, result[0].fraction.denominator);
        System.assertEquals('line-2', result[1].lineId);
        System.assertEquals(PinewickRestockingPolicy.Outcome.FEE_WAIVED, result[1].decision.outcome);
        System.assertEquals(0, result[1].fraction.numerator);
        System.assertEquals('line-3', result[2].lineId);
        System.assertEquals(PinewickRestockingPolicy.Outcome.WARRANTY_REQUIRED, result[2].decision.outcome);
        System.assertEquals(null, result[2].fraction);
    }

    @IsTest
    static void batchFailsClosedOnDuplicateMissingAndInvalidLines() {
        PinewickRestockingPolicy.Snapshot source = testSnapshot(
            PinewickRestockingPolicy.SourceState.VERIFIED_VALUE, 'trusted-source', 5);
        List<PinewickRestockingPolicy.LineInput> lines = new List<PinewickRestockingPolicy.LineInput>{
            new PinewickRestockingPolicy.LineInput('dup', PinewickRestockingPolicy.Reason.OTHER, false, 100, 4, 1),
            new PinewickRestockingPolicy.LineInput(' dup ', PinewickRestockingPolicy.Reason.OTHER, false, 100, 4, 1),
            new PinewickRestockingPolicy.LineInput(' ', PinewickRestockingPolicy.Reason.OTHER, false, 100, 4, 1),
            null,
            new PinewickRestockingPolicy.LineInput('invalid-qty', PinewickRestockingPolicy.Reason.OTHER, false, 100, 4, 5),
            new PinewickRestockingPolicy.LineInput('invalid-price', PinewickRestockingPolicy.Reason.OTHER, false, null, 4, 1),
            new PinewickRestockingPolicy.LineInput('valid', PinewickRestockingPolicy.Reason.OTHER, false, 100, 4, 1)
        };
        Test.startTest();
        List<PinewickRestockingPolicy.LineDecision> result = PinewickRestockingPolicy.evaluateLines(lines, source);
        List<PinewickRestockingPolicy.LineDecision> empty = PinewickRestockingPolicy.evaluateLines(null, source);
        Test.stopTest();
        System.assertEquals(7, result.size());
        for (Integer i = 0; i < 6; i++) {
            System.assertEquals(PinewickRestockingPolicy.Outcome.INPUT_REVIEW, result[i].decision.outcome);
            System.assertEquals(null, result[i].fraction);
        }
        System.assertEquals('valid', result[6].lineId);
        System.assertEquals(PinewickRestockingPolicy.Outcome.RATE_RESOLVED, result[6].decision.outcome);
        System.assertEquals(500, result[6].fraction.numerator);
        System.assertEquals(400, result[6].fraction.denominator);
        System.assertEquals(0, empty.size());
    }

    @IsTest
    static void batchDoesNotResolveUncertainRateButRetainsPolicyWaivers() {
        PinewickRestockingPolicy.Snapshot stale = testSnapshot(
            PinewickRestockingPolicy.SourceState.STALE, 'sync', 5);
        List<PinewickRestockingPolicy.LineInput> lines = new List<PinewickRestockingPolicy.LineInput>{
            new PinewickRestockingPolicy.LineInput('standard', PinewickRestockingPolicy.Reason.OTHER, false, 100, 2, 1),
            new PinewickRestockingPolicy.LineInput('waived', PinewickRestockingPolicy.Reason.DAMAGED_IN_TRANSIT, false, 100, 2, 1),
            new PinewickRestockingPolicy.LineInput('unknown', null, false, 100, 2, 1)
        };
        Test.startTest();
        List<PinewickRestockingPolicy.LineDecision> result = PinewickRestockingPolicy.evaluateLines(lines, stale);
        Test.stopTest();
        System.assertEquals(PinewickRestockingPolicy.Outcome.SOURCE_STALE, result[0].decision.outcome);
        System.assertEquals(null, result[0].fraction);
        System.assertEquals(PinewickRestockingPolicy.Outcome.FEE_WAIVED, result[1].decision.outcome);
        System.assertEquals(0, result[1].fraction.numerator);
        System.assertEquals(PinewickRestockingPolicy.Outcome.INPUT_REVIEW, result[2].decision.outcome);
        System.assertEquals(null, result[2].fraction);
    }

    @IsTest
    static void numericBoundsRouteUnsupportedValuesToReview() {
        PinewickRestockingPolicy.Snapshot preciseRate = testSnapshot(
            PinewickRestockingPolicy.SourceState.VERIFIED_VALUE, 'source', Decimal.valueOf('99.9999'));
        List<PinewickRestockingPolicy.LineInput> lines = new List<PinewickRestockingPolicy.LineInput>{
            new PinewickRestockingPolicy.LineInput('boundary', PinewickRestockingPolicy.Reason.OTHER, false,
                Decimal.valueOf('999999.999999'), Decimal.valueOf('9999.9999'), Decimal.valueOf('9999.9999')),
            new PinewickRestockingPolicy.LineInput('large-price', PinewickRestockingPolicy.Reason.OTHER, false,
                Decimal.valueOf('1000000000000'), 1, 1),
            new PinewickRestockingPolicy.LineInput('large-qty', PinewickRestockingPolicy.Reason.OTHER, false,
                100, Decimal.valueOf('100000000'), 1),
            new PinewickRestockingPolicy.LineInput('tiny-price', PinewickRestockingPolicy.Reason.OTHER, false,
                Decimal.valueOf('0.0000001'), 1, 1),
            new PinewickRestockingPolicy.LineInput('waiver-large', PinewickRestockingPolicy.Reason.WRONG_ITEM_SHIPPED, false,
                Decimal.valueOf('1000000000000'), 1, 1),
            new PinewickRestockingPolicy.LineInput('negative-scale', PinewickRestockingPolicy.Reason.OTHER, false,
                Decimal.valueOf('1000000000000').stripTrailingZeros(), 1, 1),
            new PinewickRestockingPolicy.LineInput('valid-after', PinewickRestockingPolicy.Reason.OTHER, false, 100, 2, 1)
        };
        Test.startTest();
        List<PinewickRestockingPolicy.LineDecision> result = PinewickRestockingPolicy.evaluateLines(lines, preciseRate);
        PinewickRestockingPolicy.Decision tinyRate = PinewickRestockingPolicy.evaluate(
            PinewickRestockingPolicy.Reason.OTHER, false,
            testSnapshot(PinewickRestockingPolicy.SourceState.VERIFIED_VALUE, 'source', Decimal.valueOf('0.00001')));
        PinewickRestockingPolicy.FeeFraction unsupportedRate = PinewickRestockingPolicy.feeFraction(tinyRate, 100, 1, 1);
        Test.stopTest();
        System.assertEquals(PinewickRestockingPolicy.Outcome.RATE_RESOLVED, result[0].decision.outcome);
        System.assertEquals(Decimal.valueOf('999998989999.01000100999999'), result[0].fraction.numerator);
        System.assertEquals(Decimal.valueOf('999999.9900'), result[0].fraction.denominator);
        for (Integer i = 1; i <= 5; i++) {
            System.assertEquals(PinewickRestockingPolicy.Outcome.INPUT_REVIEW, result[i].decision.outcome);
            System.assertEquals(null, result[i].fraction);
        }
        System.assertEquals(PinewickRestockingPolicy.Outcome.RATE_RESOLVED, result[6].decision.outcome);
        System.assertEquals(null, unsupportedRate);
    }

    @IsTest
    static void batchProcessesManyLinesWithoutMixingThem() {
        List<PinewickRestockingPolicy.LineInput> lines = new List<PinewickRestockingPolicy.LineInput>();
        for (Integer i = 0; i < 200; i++) {
            lines.add(new PinewickRestockingPolicy.LineInput('line-' + i,
                PinewickRestockingPolicy.Reason.OTHER, false, 100, 4, 1));
        }
        PinewickRestockingPolicy.Snapshot source = testSnapshot(
            PinewickRestockingPolicy.SourceState.VERIFIED_VALUE, 'source', 0);
        Test.startTest();
        List<PinewickRestockingPolicy.LineDecision> result = PinewickRestockingPolicy.evaluateLines(lines, source);
        Test.stopTest();
        System.assertEquals(200, result.size());
        for (Integer i = 0; i < result.size(); i++) {
            System.assertEquals('line-' + i, result[i].lineId);
            System.assertEquals(PinewickRestockingPolicy.Outcome.RATE_RESOLVED, result[i].decision.outcome);
            System.assertEquals(0, result[i].decision.ratePercent);
            System.assertEquals(0, result[i].fraction.numerator);
        }
    }

    @IsTest
    static void provisionalPreviewUsesLineRoundingAndUiStatuses() {
        PinewickRestockingPolicy.Snapshot source = testSnapshot(
            PinewickRestockingPolicy.SourceState.VERIFIED_VALUE, 'trusted-source', 5);
        List<PinewickRestockingPolicy.LineInput> lines = new List<PinewickRestockingPolicy.LineInput>{
            new PinewickRestockingPolicy.LineInput('half-cent', PinewickRestockingPolicy.Reason.OTHER, false, 0.10, 1, 1),
            new PinewickRestockingPolicy.LineInput('below-half', PinewickRestockingPolicy.Reason.OTHER, false, 0.09, 1, 1),
            new PinewickRestockingPolicy.LineInput('partial', PinewickRestockingPolicy.Reason.OTHER, false, 100, 3, 1),
            new PinewickRestockingPolicy.LineInput('waiver', PinewickRestockingPolicy.Reason.DAMAGED_IN_TRANSIT, false, 100, 2, 1),
            new PinewickRestockingPolicy.LineInput('warranty', PinewickRestockingPolicy.Reason.DEFECTIVE, true, null, 1, 1),
            new PinewickRestockingPolicy.LineInput('too-large', PinewickRestockingPolicy.Reason.OTHER, false, Decimal.valueOf('999999999999'), 1, 1)
        };
        Test.startTest();
        List<PinewickRestockingPolicy.PreviewLine> result = PinewickRestockingPolicy.provisionalPreviewLines(lines, source);
        Test.stopTest();
        System.assertEquals(6, result.size());
        System.assertEquals('half-cent', result[0].lineId);
        System.assertEquals('RESOLVED', result[0].status);
        System.assertEquals('0.01', result[0].amount);
        System.assertEquals('0.00', result[1].amount);
        System.assertEquals('1.67', result[2].amount);
        System.assertEquals('WAIVED', result[3].status);
        System.assertEquals('0.00', result[3].amount);
        System.assertEquals('WARRANTY_REQUIRED', result[4].status);
        System.assertEquals(null, result[4].amount);
        System.assertEquals('INPUT_REVIEW', result[5].status);
        System.assertEquals(null, result[5].amount);
    }

    @IsTest
    static void provisionalPreviewPreservesUnknownsAndDistinctLineIds() {
        List<PinewickRestockingPolicy.LineInput> lines = new List<PinewickRestockingPolicy.LineInput>{
            new PinewickRestockingPolicy.LineInput('dup', PinewickRestockingPolicy.Reason.OTHER, false, 100, 1, 1),
            new PinewickRestockingPolicy.LineInput('dup', PinewickRestockingPolicy.Reason.OTHER, false, 100, 1, 1),
            new PinewickRestockingPolicy.LineInput('stale', PinewickRestockingPolicy.Reason.OTHER, false, 100, 1, 1),
            new PinewickRestockingPolicy.LineInput('waiver', PinewickRestockingPolicy.Reason.WRONG_ITEM_SHIPPED, false, 100, 1, 1)
        };
        PinewickRestockingPolicy.Snapshot stale = testSnapshot(
            PinewickRestockingPolicy.SourceState.STALE, 'source', 5);
        PinewickRestockingPolicy.Snapshot zero = testSnapshot(
            PinewickRestockingPolicy.SourceState.VERIFIED_VALUE, 'source', 0);
        Test.startTest();
        List<PinewickRestockingPolicy.PreviewLine> results = PinewickRestockingPolicy.provisionalPreviewLines(lines, stale);
        List<PinewickRestockingPolicy.PreviewLine> zeroResults = PinewickRestockingPolicy.provisionalPreviewLines(
            new List<PinewickRestockingPolicy.LineInput>{ lines[2] }, zero);
        List<PinewickRestockingPolicy.PreviewLine> empty = PinewickRestockingPolicy.provisionalPreviewLines(null, null);
        Test.stopTest();
        System.assertEquals('INPUT_REVIEW', results[0].status);
        System.assertEquals('INPUT_REVIEW', results[1].status);
        System.assertEquals(null, results[0].amount);
        System.assertEquals('stale', results[2].lineId);
        System.assertEquals('SOURCE_STALE', results[2].status);
        System.assertEquals(null, results[2].amount);
        System.assertEquals('WAIVED', results[3].status);
        System.assertEquals('0.00', results[3].amount);
        System.assertEquals('RESOLVED', zeroResults[0].status);
        System.assertEquals('0.00', zeroResults[0].amount);
        System.assertEquals(0, empty.size());
    }

    @IsTest
    static void provisionalPreviewEnforcesDisplayBoundaryAfterRounding() {
        PinewickRestockingPolicy.Snapshot full = testSnapshot(
            PinewickRestockingPolicy.SourceState.VERIFIED_VALUE, 'source', 100);
        PinewickRestockingPolicy.Snapshot precise = testSnapshot(
            PinewickRestockingPolicy.SourceState.VERIFIED_VALUE, 'source', Decimal.valueOf('99.9999'));
        List<PinewickRestockingPolicy.LineInput> boundaries = new List<PinewickRestockingPolicy.LineInput>{
            new PinewickRestockingPolicy.LineInput('maximum', PinewickRestockingPolicy.Reason.OTHER, false,
                Decimal.valueOf('9999999999.99'), 1, 1),
            new PinewickRestockingPolicy.LineInput('rounds-over', PinewickRestockingPolicy.Reason.OTHER, false,
                Decimal.valueOf('10000000100'), Decimal.valueOf('99999999'), Decimal.valueOf('99999998'))
        };
        List<PinewickRestockingPolicy.LineInput> preciseLines = new List<PinewickRestockingPolicy.LineInput>{
            new PinewickRestockingPolicy.LineInput('precise', PinewickRestockingPolicy.Reason.OTHER, false,
                Decimal.valueOf('999999.999999'), Decimal.valueOf('9999.9999'), Decimal.valueOf('9999.9999'))
        };
        Test.startTest();
        List<PinewickRestockingPolicy.PreviewLine> result = PinewickRestockingPolicy.provisionalPreviewLines(boundaries, full);
        List<PinewickRestockingPolicy.PreviewLine> preciseResult = PinewickRestockingPolicy.provisionalPreviewLines(preciseLines, precise);
        Test.stopTest();
        System.assertEquals('RESOLVED', result[0].status);
        System.assertEquals('9999999999.99', result[0].amount);
        System.assertEquals('INPUT_REVIEW', result[1].status);
        System.assertEquals(null, result[1].amount);
        System.assertEquals('RESOLVED', preciseResult[0].status);
        System.assertEquals('999999.00', preciseResult[0].amount);
    }

    @IsTest
    static void provisionalPreviewNeverAssignsAnAmountToUncertainOutcomes() {
        PinewickRestockingPolicy.LineInput regular = new PinewickRestockingPolicy.LineInput(
            'regular', PinewickRestockingPolicy.Reason.OTHER, false, 100, 1, 1);
        List<PinewickRestockingPolicy.Snapshot> states = new List<PinewickRestockingPolicy.Snapshot>{
            null,
            testSnapshot(PinewickRestockingPolicy.SourceState.FAILED, 'source', null),
            testSnapshot(PinewickRestockingPolicy.SourceState.STALE, 'source', 5),
            testSnapshot(PinewickRestockingPolicy.SourceState.VERIFIED_VALUE, 'source', null)
        };
        List<String> expected = new List<String>{ 'SOURCE_MISSING', 'SOURCE_FAILED', 'SOURCE_STALE', 'SOURCE_INVALID' };
        Test.startTest();
        for (Integer i = 0; i < states.size(); i++) {
            PinewickRestockingPolicy.PreviewLine result = PinewickRestockingPolicy.provisionalPreviewLines(
                new List<PinewickRestockingPolicy.LineInput>{ regular }, states[i])[0];
            System.assertEquals(expected[i], result.status);
            System.assertEquals(null, result.amount);
        }
        List<PinewickRestockingPolicy.PreviewLine> productReview = PinewickRestockingPolicy.provisionalPreviewLines(
            new List<PinewickRestockingPolicy.LineInput>{
                new PinewickRestockingPolicy.LineInput('unknown-product', PinewickRestockingPolicy.Reason.DEFECTIVE, null, 100, 1, 1)
            }, null);
        Test.stopTest();
        System.assertEquals('PRODUCT_REVIEW', productReview[0].status);
        System.assertEquals(null, productReview[0].amount);
    }

    @IsTest
    static void defectiveToolRequiresWarrantyAndUnknownTypeRequiresReview() {
        PinewickRestockingPolicy.Snapshot source = testSnapshot(PinewickRestockingPolicy.SourceState.VERIFIED_VALUE, 'source', 5);
        Test.startTest();
        PinewickRestockingPolicy.Decision tool = PinewickRestockingPolicy.evaluate(PinewickRestockingPolicy.Reason.DEFECTIVE, true, source);
        PinewickRestockingPolicy.Decision unknown = PinewickRestockingPolicy.evaluate(PinewickRestockingPolicy.Reason.DEFECTIVE, null, source);
        PinewickRestockingPolicy.Decision nonTool = PinewickRestockingPolicy.evaluate(PinewickRestockingPolicy.Reason.DEFECTIVE, false, source);
        PinewickRestockingPolicy.Decision noReason = PinewickRestockingPolicy.evaluate(null, false, source);
        Test.stopTest();
        System.assertEquals(PinewickRestockingPolicy.Outcome.WARRANTY_REQUIRED, tool.outcome);
        System.assertEquals(null, tool.ratePercent);
        System.assertEquals(PinewickRestockingPolicy.Outcome.PRODUCT_REVIEW, unknown.outcome);
        System.assertEquals(null, unknown.ratePercent);
        System.assertEquals(PinewickRestockingPolicy.Outcome.RATE_RESOLVED, nonTool.outcome);
        System.assertEquals(5, nonTool.ratePercent);
        System.assertEquals(PinewickRestockingPolicy.Outcome.INPUT_REVIEW, noReason.outcome);
    }
}
