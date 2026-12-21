@IsTest
private class PinewickReturnFeePolicyTest {
    private static PinewickReturnFeePolicy.Result fee(Decimal amount, Decimal ordered, Decimal requested,
        String reason, Boolean defectiveTool, PinewickReturnFeePolicy.RateSource source, Decimal rate) {
        return PinewickReturnFeePolicy.calculate(amount, ordered, requested, 'USD', reason, defectiveTool, source, rate);
    }

    @IsTest
    static void standardAndContractualRatesUseProratedLinePrice() {
        Test.startTest();
        PinewickReturnFeePolicy.Result standard = fee(200, 4, 2, 'Changed mind', false,
            PinewickReturnFeePolicy.RateSource.AUTHORITATIVE_BLANK, null);
        PinewickReturnFeePolicy.Result five = fee(200, 4, 2, 'Changed mind', false,
            PinewickReturnFeePolicy.RateSource.AUTHORITATIVE_RATE, 5);
        PinewickReturnFeePolicy.Result zero = fee(200, 4, 2, 'Changed mind', false,
            PinewickReturnFeePolicy.RateSource.AUTHORITATIVE_RATE, 0);
        Test.stopTest();
        System.assertEquals(PinewickReturnFeePolicy.Status.DETERMINED, standard.status);
        System.assertEquals(15, standard.feeAmount);
        System.assertEquals(15, standard.ratePercent);
        System.assertEquals(PinewickReturnFeePolicy.AppliedSource.STANDARD, standard.appliedSource);
        System.assertEquals(PinewickReturnFeePolicy.Status.DETERMINED, five.status);
        System.assertEquals(5, five.feeAmount);
        System.assertEquals(5, five.ratePercent);
        System.assertEquals(PinewickReturnFeePolicy.AppliedSource.CONTRACTUAL, five.appliedSource);
        System.assertEquals(PinewickReturnFeePolicy.Status.DETERMINED, zero.status);
        System.assertEquals(0, zero.feeAmount);
        System.assertEquals(0, zero.ratePercent);
        System.assertEquals(PinewickReturnFeePolicy.AppliedSource.CONTRACTUAL, zero.appliedSource);
    }

    @IsTest
    static void pinewickErrorWaiversAreSeparateFromContractualRates() {
        Test.startTest();
        PinewickReturnFeePolicy.Result wrong = fee(100, 1, 1, 'Wrong item shipped', false,
            PinewickReturnFeePolicy.RateSource.UNKNOWN, null);
        PinewickReturnFeePolicy.Result damaged = fee(100, 1, 1, 'Damaged in transit', false,
            PinewickReturnFeePolicy.RateSource.STALE, null);
        Test.stopTest();
        for (PinewickReturnFeePolicy.Result result : new List<PinewickReturnFeePolicy.Result>{wrong, damaged}) {
            System.assertEquals(PinewickReturnFeePolicy.Status.DETERMINED, result.status);
            System.assertEquals(0, result.ratePercent);
            System.assertEquals(0, result.feeAmount);
            System.assertEquals(PinewickReturnFeePolicy.AppliedSource.POLICY_WAIVER, result.appliedSource);
        }
    }

    @IsTest
    static void exactZeroFeeDoesNotRequireRoundingProratedValue() {
        Test.startTest();
        PinewickReturnFeePolicy.Result zero = fee(1, 3, 1, 'Over-ordered', false,
            PinewickReturnFeePolicy.RateSource.AUTHORITATIVE_RATE, 0);
        PinewickReturnFeePolicy.Result waiver = fee(1, 3, 1, 'Wrong item shipped', false,
            PinewickReturnFeePolicy.RateSource.UNKNOWN, null);
        PinewickReturnFeePolicy.Result invalidScale = fee(1.001, 3, 1, 'Wrong item shipped', false,
            PinewickReturnFeePolicy.RateSource.UNKNOWN, null);
        Test.stopTest();
        System.assertEquals(PinewickReturnFeePolicy.Status.DETERMINED, zero.status);
        System.assertEquals(0, zero.feeAmount);
        System.assertEquals(PinewickReturnFeePolicy.AppliedSource.CONTRACTUAL, zero.appliedSource);
        System.assertEquals(PinewickReturnFeePolicy.Status.DETERMINED, waiver.status);
        System.assertEquals(0, waiver.feeAmount);
        System.assertEquals(PinewickReturnFeePolicy.AppliedSource.POLICY_WAIVER, waiver.appliedSource);
        System.assertEquals(PinewickReturnFeePolicy.Status.REVIEW_REQUIRED, invalidScale.status);
    }

    @IsTest
    static void missingStaleOrInconsistentRateSourceIsNotAValidBlank() {
        Test.startTest();
        List<PinewickReturnFeePolicy.Result> results = new List<PinewickReturnFeePolicy.Result>{
            fee(100, 1, 1, 'Over-ordered', false, null, null),
            fee(100, 1, 1, 'Over-ordered', false, PinewickReturnFeePolicy.RateSource.UNKNOWN, null),
            fee(100, 1, 1, 'Over-ordered', false, PinewickReturnFeePolicy.RateSource.STALE, 5),
            fee(100, 1, 1, 'Over-ordered', false, PinewickReturnFeePolicy.RateSource.AUTHORITATIVE_RATE, null),
            fee(100, 1, 1, 'Over-ordered', false, PinewickReturnFeePolicy.RateSource.AUTHORITATIVE_RATE, -1),
            fee(100, 1, 1, 'Over-ordered', false, PinewickReturnFeePolicy.RateSource.AUTHORITATIVE_RATE, 101),
            fee(100, 1, 1, 'Over-ordered', false, PinewickReturnFeePolicy.RateSource.AUTHORITATIVE_BLANK, 0)
        };
        Test.stopTest();
        for (PinewickReturnFeePolicy.Result result : results) {
            System.assertEquals(PinewickReturnFeePolicy.Status.REVIEW_REQUIRED, result.status);
            System.assertEquals(null, result.feeAmount);
            System.assertEquals(null, result.ratePercent);
            System.assertEquals(null, result.appliedSource);
        }
    }

    @IsTest
    static void defectiveToolsAreDirectedToWarrantyAndUnknownToolStatusIsHeld() {
        Test.startTest();
        PinewickReturnFeePolicy.Result tool = fee(100, 1, 1, 'Defective', true,
            PinewickReturnFeePolicy.RateSource.AUTHORITATIVE_BLANK, null);
        PinewickReturnFeePolicy.Result unknown = fee(100, 1, 1, 'Defective', null,
            PinewickReturnFeePolicy.RateSource.AUTHORITATIVE_BLANK, null);
        PinewickReturnFeePolicy.Result nonTool = fee(100, 1, 1, 'Defective', false,
            PinewickReturnFeePolicy.RateSource.AUTHORITATIVE_BLANK, null);
        Test.stopTest();
        System.assertEquals(PinewickReturnFeePolicy.Status.WARRANTY_REQUIRED, tool.status);
        System.assertEquals(null, tool.feeAmount);
        System.assertEquals(PinewickReturnFeePolicy.Status.REVIEW_REQUIRED, unknown.status);
        System.assertEquals(PinewickReturnFeePolicy.Status.DETERMINED, nonTool.status);
        System.assertEquals(15, nonTool.feeAmount);
    }

    @IsTest
    static void invalidValuesAndUnresolvedRoundingRequireReview() {
        Test.startTest();
        List<PinewickReturnFeePolicy.Result> results = new List<PinewickReturnFeePolicy.Result>{
            fee(null, 1, 1, 'Over-ordered', false, PinewickReturnFeePolicy.RateSource.AUTHORITATIVE_BLANK, null),
            fee(-1, 1, 1, 'Over-ordered', false, PinewickReturnFeePolicy.RateSource.AUTHORITATIVE_BLANK, null),
            fee(100, 0, 1, 'Over-ordered', false, PinewickReturnFeePolicy.RateSource.AUTHORITATIVE_BLANK, null),
            fee(100, 1, 0, 'Over-ordered', false, PinewickReturnFeePolicy.RateSource.AUTHORITATIVE_BLANK, null),
            fee(100, 1, 2, 'Over-ordered', false, PinewickReturnFeePolicy.RateSource.AUTHORITATIVE_BLANK, null),
            fee(100, 1, 1, 'Unknown', false, PinewickReturnFeePolicy.RateSource.AUTHORITATIVE_BLANK, null),
            fee(100, 3, 1, 'Over-ordered', false, PinewickReturnFeePolicy.RateSource.AUTHORITATIVE_BLANK, null),
            fee(1, 1, 1, 'Over-ordered', false, PinewickReturnFeePolicy.RateSource.AUTHORITATIVE_RATE, 5.5),
            PinewickReturnFeePolicy.calculate(100, 1, 1, 'EUR', 'Over-ordered', false,
                PinewickReturnFeePolicy.RateSource.AUTHORITATIVE_BLANK, null)
        };
        Test.stopTest();
        for (PinewickReturnFeePolicy.Result result : results) {
            System.assertEquals(PinewickReturnFeePolicy.Status.REVIEW_REQUIRED, result.status);
            System.assertEquals(null, result.feeAmount);
        }
    }
}
