@IsTest
private class PinewickBuyerFeePreviewTest {
    private static Id fixtureId(Schema.SObjectType t, Integer index) {
        String tail = String.valueOf(UserInfo.getUserId()).substring(3, 13) + String.valueOf(index).leftPad(2, '0');
        return Id.valueOf(t.getDescribe().getKeyPrefix() + tail);
    }
    private class StubReader extends PinewickBuyerFeePreview.LineReader {
        List<Map<String, Object>> rows = new List<Map<String, Object>>();
        public override List<Map<String, Object>> load(Id orderSummaryId) { return rows; }
    }
    private static Map<String, Object> row(Id key, String eligibility, Decimal available) {
        return new Map<String, Object>{ 'lineKey' => String.valueOf(key), 'productName' => 'Synthetic item',
            'reason' => eligibility, 'availableQuantity' => available, 'requiresBranchDropOff' => false };
    }
    private static void expectDenied(Id orderId, List<Id> lines, List<Decimal> quantities, List<String> reasons) {
        Boolean denied = false;
        try { PinewickBuyerFeePreview.preview(orderId, lines, quantities, reasons); }
        catch (AuraHandledException expected) { denied = true; }
        System.assertEquals(true, denied, 'Invalid or unauthorized selections must fail closed');
    }
    @IsTest static void connectsEligibleLinesToPolicyWithoutTrustingAClientFee() {
        Id orderId = fixtureId(OrderSummary.SObjectType, 1);
        Id a = fixtureId(OrderItemSummary.SObjectType, 2);
        Id b = fixtureId(OrderItemSummary.SObjectType, 3);
        Id c = fixtureId(OrderItemSummary.SObjectType, 4);
        Id d = fixtureId(OrderItemSummary.SObjectType, 5);
        StubReader stub = new StubReader();
        stub.rows.add(row(a, 'ELIGIBLE', 4)); stub.rows.add(row(b, 'ELIGIBLE', 1));
        stub.rows.add(row(c, 'ELIGIBLE', 2)); stub.rows.add(row(d, 'ELIGIBLE', 1));
        PinewickBuyerFeePreview.reader = stub;
        Test.startTest();
        List<Map<String, Object>> result = PinewickBuyerFeePreview.preview(orderId,
            new List<Id>{a,b,c,d}, new List<Decimal>{2,1,1,1},
            new List<String>{'OTHER','WRONG_ITEM_SHIPPED','DAMAGED_IN_TRANSIT','DEFECTIVE'});
        Test.stopTest();
        System.assertEquals(4, result.size());
        System.assertEquals(String.valueOf(a), result[0].get('lineId'));
        System.assertEquals('SOURCE_MISSING', result[0].get('status'));
        System.assertEquals(null, result[0].get('amount'));
        System.assertEquals('WAIVED', result[1].get('status'));
        System.assertEquals('0.00', result[1].get('amount'));
        System.assertEquals('WAIVED', result[2].get('status'));
        System.assertEquals('0.00', result[2].get('amount'));
        System.assertEquals('PRODUCT_REVIEW', result[3].get('status'));
        System.assertEquals(null, result[3].get('amount'));
        System.assertEquals('Synthetic item', result[0].get('label'));
    }
    @IsTest static void missingOrUnknownReasonRequiresReview() {
        Id orderId = fixtureId(OrderSummary.SObjectType, 1);
        Id a = fixtureId(OrderItemSummary.SObjectType, 2);
        Id b = fixtureId(OrderItemSummary.SObjectType, 3);
        StubReader stub = new StubReader(); stub.rows.add(row(a, 'ELIGIBLE', 2)); stub.rows.add(row(b, 'ELIGIBLE', 1));
        PinewickBuyerFeePreview.reader = stub;
        Test.startTest();
        List<Map<String, Object>> result = PinewickBuyerFeePreview.preview(orderId,
            new List<Id>{a,b}, new List<Decimal>{1,1}, new List<String>{null,'INVALID'});
        Test.stopTest();
        for (Map<String, Object> item : result) {
            System.assertEquals('INPUT_REVIEW', item.get('status'));
            System.assertEquals(null, item.get('amount'));
        }
    }
    @IsTest static void rejectsMissingDuplicateIneligibleAndExcessSelections() {
        Id orderId = fixtureId(OrderSummary.SObjectType, 1);
        Id a = fixtureId(OrderItemSummary.SObjectType, 2);
        Id b = fixtureId(OrderItemSummary.SObjectType, 3);
        StubReader stub = new StubReader(); stub.rows.add(row(a, 'ELIGIBLE', 2)); stub.rows.add(row(b, 'INCOMPLETE', 0));
        PinewickBuyerFeePreview.reader = stub;
        Test.startTest();
        expectDenied(null, new List<Id>{a}, new List<Decimal>{1}, new List<String>{'OTHER'});
        expectDenied(orderId, null, null, null);
        expectDenied(orderId, new List<Id>{a,a}, new List<Decimal>{1,1}, new List<String>{'OTHER','OTHER'});
        expectDenied(orderId, new List<Id>{a}, new List<Decimal>{3}, new List<String>{'OTHER'});
        expectDenied(orderId, new List<Id>{a}, new List<Decimal>{0.5}, new List<String>{'OTHER'});
        expectDenied(orderId, new List<Id>{b}, new List<Decimal>{1}, new List<String>{'OTHER'});
        expectDenied(orderId, new List<Id>{fixtureId(OrderItemSummary.SObjectType, 4)}, new List<Decimal>{1}, new List<String>{'OTHER'});
        expectDenied(orderId, new List<Id>{a}, new List<Decimal>{1}, new List<String>());
        stub.rows.add(row(a, 'ELIGIBLE', 2));
        expectDenied(orderId, new List<Id>{a}, new List<Decimal>{1}, new List<String>{'OTHER'});
        Test.stopTest();
    }
    @IsTest static void realReaderRejectsSyntheticNonexistentOrder() {
        PinewickBuyerFeePreview.reader = new PinewickBuyerFeePreview.LineReader();
        Test.startTest();
        expectDenied(fixtureId(OrderSummary.SObjectType, 1),
            new List<Id>{fixtureId(OrderItemSummary.SObjectType, 2)}, new List<Decimal>{1}, new List<String>{'OTHER'});
        Test.stopTest();
    }
}
