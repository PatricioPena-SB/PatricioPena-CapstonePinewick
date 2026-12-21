@IsTest
private class PinewickReturnApprovalPolicyTest {
    @IsTest
    static void valueAboveConfiguredThresholdRequiresApproval() {
        Test.startTest();
        PinewickReturnApprovalPolicy.Outcome result = PinewickReturnApprovalPolicy.evaluate(2000.01, 2000, true);
        Test.stopTest();
        System.assertEquals(PinewickReturnApprovalPolicy.Outcome.THRESHOLD_APPROVAL_REQUIRED, result);
    }

    @IsTest
    static void valueBelowConfiguredThresholdDoesNotRequireThresholdApproval() {
        Test.startTest();
        PinewickReturnApprovalPolicy.Outcome result = PinewickReturnApprovalPolicy.evaluate(1999.99, 2000, true);
        Test.stopTest();
        System.assertEquals(PinewickReturnApprovalPolicy.Outcome.NO_THRESHOLD_APPROVAL_REQUIRED, result);
    }

    @IsTest
    static void unconfiguredComparatorRequiresReviewAtExactThreshold() {
        Test.startTest();
        PinewickReturnApprovalPolicy.Outcome result = PinewickReturnApprovalPolicy.evaluate(2000, 2000, true);
        Test.stopTest();
        System.assertEquals(PinewickReturnApprovalPolicy.Outcome.POLICY_REVIEW_REQUIRED, result);
    }

    @IsTest
    static void thresholdIsAnInputNotAHardCodedAmount() {
        Test.startTest();
        PinewickReturnApprovalPolicy.Outcome above = PinewickReturnApprovalPolicy.evaluate(1500, 1000, true);
        PinewickReturnApprovalPolicy.Outcome below = PinewickReturnApprovalPolicy.evaluate(1500, 3000, true);
        Test.stopTest();
        System.assertEquals(PinewickReturnApprovalPolicy.Outcome.THRESHOLD_APPROVAL_REQUIRED, above);
        System.assertEquals(PinewickReturnApprovalPolicy.Outcome.NO_THRESHOLD_APPROVAL_REQUIRED, below);
    }

    @IsTest
    static void invalidOrMissingValuesReturnPolicyReviewRequired() {
        Test.startTest();
        PinewickReturnApprovalPolicy.Outcome missingValue = PinewickReturnApprovalPolicy.evaluate(null, 2000, true);
        PinewickReturnApprovalPolicy.Outcome missingThreshold = PinewickReturnApprovalPolicy.evaluate(100, null, true);
        PinewickReturnApprovalPolicy.Outcome negativeValue = PinewickReturnApprovalPolicy.evaluate(-1, 2000, true);
        PinewickReturnApprovalPolicy.Outcome negativeThreshold = PinewickReturnApprovalPolicy.evaluate(100, -1, true);
        Test.stopTest();
        System.assertEquals(PinewickReturnApprovalPolicy.Outcome.POLICY_REVIEW_REQUIRED, missingValue);
        System.assertEquals(PinewickReturnApprovalPolicy.Outcome.POLICY_REVIEW_REQUIRED, missingThreshold);
        System.assertEquals(PinewickReturnApprovalPolicy.Outcome.POLICY_REVIEW_REQUIRED, negativeValue);
        System.assertEquals(PinewickReturnApprovalPolicy.Outcome.POLICY_REVIEW_REQUIRED, negativeThreshold);
    }

    @IsTest
    static void configuredPolicyRequiresTrustedConfirmation() {
        Pinewick_Return_Approval_Settings__mdt unconfirmed = new Pinewick_Return_Approval_Settings__mdt(
            Approval_Threshold__c = 2000,
            Policy_Confirmed__c = false,
            Threshold_Currency__c = 'USD',
            Return_Value_Basis__c = 'PRORATED_NET_LINE_V1'
        );
        Pinewick_Return_Approval_Settings__mdt confirmed = new Pinewick_Return_Approval_Settings__mdt(
            Approval_Threshold__c = 2000,
            Policy_Confirmed__c = true,
            Threshold_Currency__c = 'USD',
            Return_Value_Basis__c = 'PRORATED_NET_LINE_V1',
            Boundary_Rule__c = 'NO_APPROVAL'
        );
        Pinewick_Return_Approval_Settings__mdt missingThreshold = new Pinewick_Return_Approval_Settings__mdt(
            Policy_Confirmed__c = true,
            Threshold_Currency__c = 'USD',
            Return_Value_Basis__c = 'PRORATED_NET_LINE_V1'
        );
        Test.startTest();
        PinewickReturnApprovalPolicy.Outcome missing = PinewickReturnApprovalPolicy.evaluateConfigured(100, null);
        PinewickReturnApprovalPolicy.Outcome disabled = PinewickReturnApprovalPolicy.evaluateConfigured(100, unconfirmed);
        PinewickReturnApprovalPolicy.Outcome invalid = PinewickReturnApprovalPolicy.evaluateConfigured(100, missingThreshold);
        PinewickReturnApprovalPolicy.Outcome high = PinewickReturnApprovalPolicy.evaluateConfigured(2000.01, confirmed);
        PinewickReturnApprovalPolicy.Outcome low = PinewickReturnApprovalPolicy.evaluateConfigured(1999.99, confirmed);
        PinewickReturnApprovalPolicy.Outcome equal = PinewickReturnApprovalPolicy.evaluateConfigured(2000, confirmed);
        Test.stopTest();
        System.assertEquals(PinewickReturnApprovalPolicy.Outcome.POLICY_REVIEW_REQUIRED, missing);
        System.assertEquals(PinewickReturnApprovalPolicy.Outcome.POLICY_REVIEW_REQUIRED, disabled);
        System.assertEquals(PinewickReturnApprovalPolicy.Outcome.POLICY_REVIEW_REQUIRED, invalid);
        System.assertEquals(PinewickReturnApprovalPolicy.Outcome.THRESHOLD_APPROVAL_REQUIRED, high);
        System.assertEquals(PinewickReturnApprovalPolicy.Outcome.NO_THRESHOLD_APPROVAL_REQUIRED, low);
        System.assertEquals(PinewickReturnApprovalPolicy.Outcome.NO_THRESHOLD_APPROVAL_REQUIRED, equal);
    }

    @IsTest
    static void exactBoundaryUsesExplicitBusinessRuleAndOtherwiseRequiresReview() {
        Pinewick_Return_Approval_Settings__mdt setting = confirmedSettings();
        setting.Boundary_Rule__c = null;
        Test.startTest();
        System.assertEquals(PinewickReturnApprovalPolicy.Outcome.POLICY_REVIEW_REQUIRED,
            PinewickReturnApprovalPolicy.evaluateConfigured(2000, setting));
        setting.Boundary_Rule__c = 'REVIEW';
        System.assertEquals(PinewickReturnApprovalPolicy.Outcome.POLICY_REVIEW_REQUIRED,
            PinewickReturnApprovalPolicy.evaluateConfigured(2000, setting));
        setting.Boundary_Rule__c = 'UNRECOGNIZED';
        System.assertEquals(PinewickReturnApprovalPolicy.Outcome.POLICY_REVIEW_REQUIRED,
            PinewickReturnApprovalPolicy.evaluateConfigured(2000, setting));
        setting.Boundary_Rule__c = 'REQUIRE_APPROVAL';
        System.assertEquals(PinewickReturnApprovalPolicy.Outcome.THRESHOLD_APPROVAL_REQUIRED,
            PinewickReturnApprovalPolicy.evaluateConfigured(2000, setting));
        setting.Boundary_Rule__c = 'NO_APPROVAL';
        System.assertEquals(PinewickReturnApprovalPolicy.Outcome.NO_THRESHOLD_APPROVAL_REQUIRED,
            PinewickReturnApprovalPolicy.evaluateConfigured(2000, setting));
        setting.Boundary_Rule__c = null;
        System.assertEquals(PinewickReturnApprovalPolicy.Outcome.NO_THRESHOLD_APPROVAL_REQUIRED,
            PinewickReturnApprovalPolicy.evaluateConfigured(1999.99, setting));
        System.assertEquals(PinewickReturnApprovalPolicy.Outcome.THRESHOLD_APPROVAL_REQUIRED,
            PinewickReturnApprovalPolicy.evaluateConfigured(2000.01, setting));
        Test.stopTest();
    }

    @IsTest
    static void boundaryDecisionCannotOverrideUnconfirmedOrInvalidPolicy() {
        Pinewick_Return_Approval_Settings__mdt unconfirmed = confirmedSettings();
        unconfirmed.Policy_Confirmed__c = false;
        Pinewick_Return_Approval_Settings__mdt negative = confirmedSettings();
        negative.Approval_Threshold__c = -1;
        Pinewick_Return_Approval_Settings__mdt unknown = confirmedSettings();
        unknown.Policy_Confirmed__c = null;
        Test.startTest();
        System.assertEquals(PinewickReturnApprovalPolicy.Outcome.POLICY_REVIEW_REQUIRED,
            PinewickReturnApprovalPolicy.evaluateConfigured(2000, unconfirmed));
        System.assertEquals(PinewickReturnApprovalPolicy.Outcome.POLICY_REVIEW_REQUIRED,
            PinewickReturnApprovalPolicy.evaluateConfigured(-1, negative));
        System.assertEquals(PinewickReturnApprovalPolicy.Outcome.POLICY_REVIEW_REQUIRED,
            PinewickReturnApprovalPolicy.evaluateConfigured(2000, unknown));
        Test.stopTest();
    }

    @IsTest
    static void configuredThresholdFailsClosedWhenBasisOrCurrencyIsUnknown() {
        Pinewick_Return_Approval_Settings__mdt missingCurrency = confirmedSettings();
        missingCurrency.Threshold_Currency__c = null;
        Pinewick_Return_Approval_Settings__mdt wrongCurrency = confirmedSettings();
        wrongCurrency.Threshold_Currency__c = 'EUR';
        Pinewick_Return_Approval_Settings__mdt missingBasis = confirmedSettings();
        missingBasis.Return_Value_Basis__c = null;
        Pinewick_Return_Approval_Settings__mdt wrongBasis = confirmedSettings();
        wrongBasis.Return_Value_Basis__c = 'GROSS';
        Test.startTest();
        for (Pinewick_Return_Approval_Settings__mdt setting : new List<Pinewick_Return_Approval_Settings__mdt>{
            missingCurrency, wrongCurrency, missingBasis, wrongBasis
        }) {
            System.assertEquals(PinewickReturnApprovalPolicy.Outcome.POLICY_REVIEW_REQUIRED,
                PinewickReturnApprovalPolicy.evaluateConfigured(100, setting));
        }
        Test.stopTest();
    }

    @IsTest
    static void publicEvaluationUsesCurrentConfiguration() {
        Pinewick_Return_Approval_Settings__mdt setting = Pinewick_Return_Approval_Settings__mdt.getInstance('Default');
        Boolean usable = setting != null && setting.Policy_Confirmed__c == true &&
            setting.Approval_Threshold__c != null && setting.Approval_Threshold__c >= 0 &&
            setting.Threshold_Currency__c == 'USD' && setting.Return_Value_Basis__c == 'PRORATED_NET_LINE_V1';
        Decimal valueAboveThreshold = usable ? setting.Approval_Threshold__c + 1 : 1;
        Decimal equalValue = usable ? setting.Approval_Threshold__c : 1;
        Decimal belowValue = usable && setting.Approval_Threshold__c > 0 ? 0 : equalValue;
        PinewickReturnApprovalPolicy.Outcome expectedHigh = usable
            ? PinewickReturnApprovalPolicy.Outcome.THRESHOLD_APPROVAL_REQUIRED
            : PinewickReturnApprovalPolicy.Outcome.POLICY_REVIEW_REQUIRED;
        PinewickReturnApprovalPolicy.Outcome expectedEqual = PinewickReturnApprovalPolicy.Outcome.POLICY_REVIEW_REQUIRED;
        if (usable && setting.Boundary_Rule__c == 'NO_APPROVAL') {
            expectedEqual = PinewickReturnApprovalPolicy.Outcome.NO_THRESHOLD_APPROVAL_REQUIRED;
        } else if (usable && setting.Boundary_Rule__c == 'REQUIRE_APPROVAL') {
            expectedEqual = PinewickReturnApprovalPolicy.Outcome.THRESHOLD_APPROVAL_REQUIRED;
        }
        PinewickReturnApprovalPolicy.Outcome expectedLow = usable && setting.Approval_Threshold__c > 0
            ? PinewickReturnApprovalPolicy.Outcome.NO_THRESHOLD_APPROVAL_REQUIRED : expectedEqual;
        Test.startTest();
        PinewickReturnApprovalPolicy.Outcome high = PinewickReturnApprovalPolicy.evaluate(valueAboveThreshold);
        PinewickReturnApprovalPolicy.Outcome low = PinewickReturnApprovalPolicy.evaluate(belowValue);
        PinewickReturnApprovalPolicy.Outcome equal = PinewickReturnApprovalPolicy.evaluate(equalValue);
        PinewickReturnApprovalPolicy.Outcome missing = PinewickReturnApprovalPolicy.evaluate(null);
        Test.stopTest();
        System.assertEquals(expectedHigh, high);
        System.assertEquals(expectedLow, low);
        System.assertEquals(expectedEqual, equal);
        System.assertEquals(PinewickReturnApprovalPolicy.Outcome.POLICY_REVIEW_REQUIRED, missing);
    }

    @IsTest
    static void feeExceptionsRequireApprovalRegardlessOfThreshold() {
        Test.startTest();
        PinewickReturnApprovalPolicy.ReviewOutcome below = PinewickReturnApprovalPolicy.classifyThresholdAndFeeReview(
            PinewickReturnApprovalPolicy.Outcome.NO_THRESHOLD_APPROVAL_REQUIRED, true);
        PinewickReturnApprovalPolicy.ReviewOutcome above = PinewickReturnApprovalPolicy.classifyThresholdAndFeeReview(
            PinewickReturnApprovalPolicy.Outcome.THRESHOLD_APPROVAL_REQUIRED, true);
        PinewickReturnApprovalPolicy.ReviewOutcome thresholdOnly = PinewickReturnApprovalPolicy.classifyThresholdAndFeeReview(
            PinewickReturnApprovalPolicy.Outcome.THRESHOLD_APPROVAL_REQUIRED, false);
        PinewickReturnApprovalPolicy.ReviewOutcome neither = PinewickReturnApprovalPolicy.classifyThresholdAndFeeReview(
            PinewickReturnApprovalPolicy.Outcome.NO_THRESHOLD_APPROVAL_REQUIRED, false);
        Test.stopTest();
        System.assertEquals(PinewickReturnApprovalPolicy.ReviewOutcome.THRESHOLD_OR_FEE_REVIEW_REQUIRED, below);
        System.assertEquals(PinewickReturnApprovalPolicy.ReviewOutcome.THRESHOLD_OR_FEE_REVIEW_REQUIRED, above);
        System.assertEquals(PinewickReturnApprovalPolicy.ReviewOutcome.THRESHOLD_OR_FEE_REVIEW_REQUIRED, thresholdOnly);
        System.assertEquals(PinewickReturnApprovalPolicy.ReviewOutcome.NO_THRESHOLD_OR_FEE_REVIEW_REQUIRED, neither);
    }

    @IsTest
    static void missingFeeOrThresholdOutcomeRequiresPolicyReview() {
        Test.startTest();
        PinewickReturnApprovalPolicy.ReviewOutcome unknownFee = PinewickReturnApprovalPolicy.classifyThresholdAndFeeReview(
            PinewickReturnApprovalPolicy.Outcome.NO_THRESHOLD_APPROVAL_REQUIRED, null);
        PinewickReturnApprovalPolicy.ReviewOutcome unknownThreshold = PinewickReturnApprovalPolicy.classifyThresholdAndFeeReview(null, false);
        PinewickReturnApprovalPolicy.ReviewOutcome reviewEvenWithFee = PinewickReturnApprovalPolicy.classifyThresholdAndFeeReview(
            PinewickReturnApprovalPolicy.Outcome.POLICY_REVIEW_REQUIRED, true);
        PinewickReturnApprovalPolicy.ReviewOutcome reviewWithoutFee = PinewickReturnApprovalPolicy.classifyThresholdAndFeeReview(
            PinewickReturnApprovalPolicy.Outcome.POLICY_REVIEW_REQUIRED, false);
        PinewickReturnApprovalPolicy.ReviewOutcome reviewUnknownFee = PinewickReturnApprovalPolicy.classifyThresholdAndFeeReview(
            PinewickReturnApprovalPolicy.Outcome.POLICY_REVIEW_REQUIRED, null);
        PinewickReturnApprovalPolicy.ReviewOutcome aboveUnknownFee = PinewickReturnApprovalPolicy.classifyThresholdAndFeeReview(
            PinewickReturnApprovalPolicy.Outcome.THRESHOLD_APPROVAL_REQUIRED, null);
        PinewickReturnApprovalPolicy.ReviewOutcome unknownThresholdWithFee = PinewickReturnApprovalPolicy.classifyThresholdAndFeeReview(null, true);
        PinewickReturnApprovalPolicy.ReviewOutcome bothUnknown = PinewickReturnApprovalPolicy.classifyThresholdAndFeeReview(null, null);
        Test.stopTest();
        System.assertEquals(PinewickReturnApprovalPolicy.ReviewOutcome.POLICY_REVIEW_REQUIRED, unknownFee);
        System.assertEquals(PinewickReturnApprovalPolicy.ReviewOutcome.POLICY_REVIEW_REQUIRED, unknownThreshold);
        System.assertEquals(PinewickReturnApprovalPolicy.ReviewOutcome.POLICY_REVIEW_REQUIRED, reviewEvenWithFee);
        System.assertEquals(PinewickReturnApprovalPolicy.ReviewOutcome.POLICY_REVIEW_REQUIRED, reviewWithoutFee);
        System.assertEquals(PinewickReturnApprovalPolicy.ReviewOutcome.POLICY_REVIEW_REQUIRED, reviewUnknownFee);
        System.assertEquals(PinewickReturnApprovalPolicy.ReviewOutcome.POLICY_REVIEW_REQUIRED, aboveUnknownFee);
        System.assertEquals(PinewickReturnApprovalPolicy.ReviewOutcome.POLICY_REVIEW_REQUIRED, unknownThresholdWithFee);
        System.assertEquals(PinewickReturnApprovalPolicy.ReviewOutcome.POLICY_REVIEW_REQUIRED, bothUnknown);
    }

    private static PinewickReturnApprovalPolicy.ProvisionalLineValue lineValue(
        String key, Decimal ordered, Decimal requested, Decimal net, String currencyCode
    ) {
        return new PinewickReturnApprovalPolicy.ProvisionalLineValue(key, ordered, requested, net, currencyCode);
    }

    private static Pinewick_Return_Approval_Settings__mdt confirmedSettings() {
        return new Pinewick_Return_Approval_Settings__mdt(Approval_Threshold__c = 2000, Policy_Confirmed__c = true,
            Threshold_Currency__c = 'USD', Return_Value_Basis__c = 'PRORATED_NET_LINE_V1',
            Boundary_Rule__c = 'NO_APPROVAL');
    }

    @IsTest
    static void provisionalValueProratesAndAggregatesSelectedLines() {
        List<PinewickReturnApprovalPolicy.ProvisionalLineValue> selected =
            new List<PinewickReturnApprovalPolicy.ProvisionalLineValue>{
                lineValue('line-a', 4, 2, 3200, 'USD'),
                lineValue('line-b', 2, 1, 802, 'USD')
            };
        Test.startTest();
        Decimal total = PinewickReturnApprovalPolicy.provisionalValue(selected);
        PinewickReturnApprovalPolicy.ReviewOutcome review =
            PinewickReturnApprovalPolicy.evaluateProvisionalLinesConfigured(selected, false, confirmedSettings());
        Test.stopTest();
        System.assertEquals(2001, total);
        System.assertEquals(PinewickReturnApprovalPolicy.ReviewOutcome.THRESHOLD_OR_FEE_REVIEW_REQUIRED, review);
    }

    @IsTest
    static void provisionalBoundaryAndFeeReviewAreSeparate() {
        List<PinewickReturnApprovalPolicy.ProvisionalLineValue> selected =
            new List<PinewickReturnApprovalPolicy.ProvisionalLineValue>{lineValue('line-a', 2, 1, 4000, 'USD')};
        Test.startTest();
        PinewickReturnApprovalPolicy.ReviewOutcome exact =
            PinewickReturnApprovalPolicy.evaluateProvisionalLinesConfigured(selected, false, confirmedSettings());
        PinewickReturnApprovalPolicy.ReviewOutcome feeReview =
            PinewickReturnApprovalPolicy.evaluateProvisionalLinesConfigured(selected, true, confirmedSettings());
        PinewickReturnApprovalPolicy.ReviewOutcome unknownFee =
            PinewickReturnApprovalPolicy.evaluateProvisionalLinesConfigured(selected, null, confirmedSettings());
        PinewickReturnApprovalPolicy.ReviewOutcome unknownPolicy =
            PinewickReturnApprovalPolicy.evaluateProvisionalLinesConfigured(selected, false, null);
        Test.stopTest();
        System.assertEquals(PinewickReturnApprovalPolicy.ReviewOutcome.NO_THRESHOLD_OR_FEE_REVIEW_REQUIRED, exact);
        System.assertEquals(PinewickReturnApprovalPolicy.ReviewOutcome.THRESHOLD_OR_FEE_REVIEW_REQUIRED, feeReview);
        System.assertEquals(PinewickReturnApprovalPolicy.ReviewOutcome.POLICY_REVIEW_REQUIRED, unknownFee);
        System.assertEquals(PinewickReturnApprovalPolicy.ReviewOutcome.POLICY_REVIEW_REQUIRED, unknownPolicy);
    }

    @IsTest
    static void provisionalValuesOnBothSidesOfThreshold() {
        Test.startTest();
        PinewickReturnApprovalPolicy.ReviewOutcome below = PinewickReturnApprovalPolicy.evaluateProvisionalLinesConfigured(
            new List<PinewickReturnApprovalPolicy.ProvisionalLineValue>{lineValue('a', 1, 1, 1999.99, 'USD')}, false, confirmedSettings());
        PinewickReturnApprovalPolicy.ReviewOutcome above = PinewickReturnApprovalPolicy.evaluateProvisionalLinesConfigured(
            new List<PinewickReturnApprovalPolicy.ProvisionalLineValue>{lineValue('a', 1, 1, 2000.01, 'USD')}, false, confirmedSettings());
        Test.stopTest();
        System.assertEquals(PinewickReturnApprovalPolicy.ReviewOutcome.NO_THRESHOLD_OR_FEE_REVIEW_REQUIRED, below);
        System.assertEquals(PinewickReturnApprovalPolicy.ReviewOutcome.THRESHOLD_OR_FEE_REVIEW_REQUIRED, above);
    }

    @IsTest
    static void publicProvisionalPathHonorsEnvironmentConfiguration() {
        Pinewick_Return_Approval_Settings__mdt settings = Pinewick_Return_Approval_Settings__mdt.getInstance('Default');
        PinewickReturnApprovalPolicy.ReviewOutcome expected = PinewickReturnApprovalPolicy.ReviewOutcome.POLICY_REVIEW_REQUIRED;
        if (settings != null && settings.Threshold_Currency__c == 'USD' &&
            settings.Return_Value_Basis__c == 'PRORATED_NET_LINE_V1') {
            expected = PinewickReturnApprovalPolicy.classifyThresholdAndFeeReview(
                PinewickReturnApprovalPolicy.evaluate(100), false);
        }
        Test.startTest();
        PinewickReturnApprovalPolicy.ReviewOutcome actual = PinewickReturnApprovalPolicy.evaluateProvisionalLines(
            new List<PinewickReturnApprovalPolicy.ProvisionalLineValue>{lineValue('a', 1, 1, 100, 'USD')}, false);
        Test.stopTest();
        System.assertEquals(expected, actual);
    }

    @IsTest
    static void provisionalBasisAndCurrencyMustMatchSettings() {
        List<PinewickReturnApprovalPolicy.ProvisionalLineValue> selected =
            new List<PinewickReturnApprovalPolicy.ProvisionalLineValue>{lineValue('a', 1, 1, 100, 'USD')};
        Pinewick_Return_Approval_Settings__mdt wrongCurrency = confirmedSettings();
        wrongCurrency.Threshold_Currency__c = 'EUR';
        Pinewick_Return_Approval_Settings__mdt wrongBasis = confirmedSettings();
        wrongBasis.Return_Value_Basis__c = 'GROSS';
        Pinewick_Return_Approval_Settings__mdt noCurrency = confirmedSettings();
        noCurrency.Threshold_Currency__c = null;
        Pinewick_Return_Approval_Settings__mdt noBasis = confirmedSettings();
        noBasis.Return_Value_Basis__c = null;
        Test.startTest();
        for (Pinewick_Return_Approval_Settings__mdt setting :
            new List<Pinewick_Return_Approval_Settings__mdt>{wrongCurrency, wrongBasis, noCurrency, noBasis}) {
            System.assertEquals(PinewickReturnApprovalPolicy.ReviewOutcome.POLICY_REVIEW_REQUIRED,
                PinewickReturnApprovalPolicy.evaluateProvisionalLinesConfigured(selected, false, setting));
        }
        Test.stopTest();
    }

    @IsTest
    static void provisionalArithmeticRejectsOutOfBoundsAndAccumulationIsExact() {
        List<PinewickReturnApprovalPolicy.ProvisionalLineValue> limitLines =
            new List<PinewickReturnApprovalPolicy.ProvisionalLineValue>();
        for (Integer i = 0; i < 1000; i++) limitLines.add(lineValue('line-' + i, 1000000, 500000, 1000000000, 'USD'));
        Test.startTest();
        System.assertEquals(500000000000.00, PinewickReturnApprovalPolicy.provisionalValue(limitLines));
        limitLines.add(lineValue('extra', 1, 1, 0, 'USD'));
        System.assertEquals(null, PinewickReturnApprovalPolicy.provisionalValue(limitLines));
        System.assertEquals(null, PinewickReturnApprovalPolicy.provisionalValue(
            new List<PinewickReturnApprovalPolicy.ProvisionalLineValue>{lineValue('a', 1000000.001, 1, 1, 'USD')}));
        System.assertEquals(null, PinewickReturnApprovalPolicy.provisionalValue(
            new List<PinewickReturnApprovalPolicy.ProvisionalLineValue>{lineValue('a', 2, 1.0001, 1, 'USD')}));
        System.assertEquals(null, PinewickReturnApprovalPolicy.provisionalValue(
            new List<PinewickReturnApprovalPolicy.ProvisionalLineValue>{lineValue('a', 1, 1, 1000000000.01, 'USD')}));
        System.assertEquals(null, PinewickReturnApprovalPolicy.provisionalValue(
            new List<PinewickReturnApprovalPolicy.ProvisionalLineValue>{lineValue('a', 1, 1, 100.001, 'USD')}));
        Test.stopTest();
    }

    @IsTest
    static void provisionalValueFailsClosedForInvalidLines() {
        List<List<PinewickReturnApprovalPolicy.ProvisionalLineValue>> invalidInputs =
            new List<List<PinewickReturnApprovalPolicy.ProvisionalLineValue>>{
                null,
                new List<PinewickReturnApprovalPolicy.ProvisionalLineValue>(),
                new List<PinewickReturnApprovalPolicy.ProvisionalLineValue>{null},
                new List<PinewickReturnApprovalPolicy.ProvisionalLineValue>{lineValue(null, 1, 1, 100, 'USD')},
                new List<PinewickReturnApprovalPolicy.ProvisionalLineValue>{lineValue('  ', 1, 1, 100, 'USD')},
                new List<PinewickReturnApprovalPolicy.ProvisionalLineValue>{lineValue('x', null, 1, 100, 'USD')},
                new List<PinewickReturnApprovalPolicy.ProvisionalLineValue>{lineValue('x', 0, 1, 100, 'USD')},
                new List<PinewickReturnApprovalPolicy.ProvisionalLineValue>{lineValue('x', 1, null, 100, 'USD')},
                new List<PinewickReturnApprovalPolicy.ProvisionalLineValue>{lineValue('x', 1, 0, 100, 'USD')},
                new List<PinewickReturnApprovalPolicy.ProvisionalLineValue>{lineValue('x', 1, 2, 100, 'USD')},
                new List<PinewickReturnApprovalPolicy.ProvisionalLineValue>{lineValue('x', 1, 1, null, 'USD')},
                new List<PinewickReturnApprovalPolicy.ProvisionalLineValue>{lineValue('x', 1, 1, -1, 'USD')},
                new List<PinewickReturnApprovalPolicy.ProvisionalLineValue>{lineValue('x', 1, 1, 100, null)},
                new List<PinewickReturnApprovalPolicy.ProvisionalLineValue>{lineValue('x', 1, 1, 100, 'EUR')},
                new List<PinewickReturnApprovalPolicy.ProvisionalLineValue>{lineValue('x', 1, 1, 100, 'USD'), lineValue('x', 1, 1, 100, 'USD')},
                new List<PinewickReturnApprovalPolicy.ProvisionalLineValue>{lineValue('x', 1, 1, 100, 'USD'), lineValue('y', 1, 1, 100, 'EUR')},
                new List<PinewickReturnApprovalPolicy.ProvisionalLineValue>{lineValue('x', 3, 1, 1, 'USD')},
                new List<PinewickReturnApprovalPolicy.ProvisionalLineValue>{lineValue('x', 2, 1, 0.01, 'USD')}
            };
        Test.startTest();
        for (List<PinewickReturnApprovalPolicy.ProvisionalLineValue> invalid : invalidInputs) {
            System.assertEquals(null, PinewickReturnApprovalPolicy.provisionalValue(invalid));
            System.assertEquals(PinewickReturnApprovalPolicy.ReviewOutcome.POLICY_REVIEW_REQUIRED,
                PinewickReturnApprovalPolicy.evaluateProvisionalLinesConfigured(invalid, false, confirmedSettings()));
        }
        Test.stopTest();
    }

    @IsTest
    static void provisionalValueAllowsZeroAndExactFractionalQuantities() {
        List<PinewickReturnApprovalPolicy.ProvisionalLineValue> selected =
            new List<PinewickReturnApprovalPolicy.ProvisionalLineValue>{
                lineValue('line-a', 2.5, 1.5, 50, 'USD'), lineValue('line-b', 1, 1, 0, 'USD')
            };
        Test.startTest();
        Decimal total = PinewickReturnApprovalPolicy.provisionalValue(selected);
        PinewickReturnApprovalPolicy.ReviewOutcome review =
            PinewickReturnApprovalPolicy.evaluateProvisionalLinesConfigured(selected, false, confirmedSettings());
        Test.stopTest();
        System.assertEquals(30, total);
        System.assertEquals(PinewickReturnApprovalPolicy.ReviewOutcome.NO_THRESHOLD_OR_FEE_REVIEW_REQUIRED, review);
    }

    @IsTest
    static void unconfirmedPolicyAlwaysRequiresReview() {
        Test.startTest();
        PinewickReturnApprovalPolicy.Outcome unconfirmed = PinewickReturnApprovalPolicy.evaluate(100, 2000, false);
        PinewickReturnApprovalPolicy.Outcome unknown = PinewickReturnApprovalPolicy.evaluate(3000, 2000, null);
        Test.stopTest();
        System.assertEquals(PinewickReturnApprovalPolicy.Outcome.POLICY_REVIEW_REQUIRED, unconfirmed);
        System.assertEquals(PinewickReturnApprovalPolicy.Outcome.POLICY_REVIEW_REQUIRED, unknown);
    }
}
