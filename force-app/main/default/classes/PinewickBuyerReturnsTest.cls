@IsTest
private class PinewickBuyerReturnsTest {
    // In-memory IDs only: never queried or written; real sharing is not tested by this seam.
    private static Id fixtureId(Schema.SObjectType objectType, Integer index) {
        String tail = String.valueOf(UserInfo.getUserId()).substring(3, 13) + String.valueOf(index).leftPad(2, '0');
        return Id.valueOf(objectType.getDescribe().getKeyPrefix() + tail);
    }
    private static OrderSummary order(Id orderId, Id accountId) {
        return (OrderSummary)JSON.deserialize(JSON.serialize(new Map<String, Object>{'Id'=>orderId, 'AccountId'=>accountId}), OrderSummary.class);
    }
    private static OrderItemSummary line(Id lineId, Id orderId, String name) {
        return (OrderItemSummary)JSON.deserialize(JSON.serialize(new Map<String, Object>{'Id'=>lineId, 'OrderSummaryId'=>orderId, 'Name'=>name}), OrderItemSummary.class);
    }
    private class StubReader extends PinewickBuyerReturns.Reader {
        Id accountId;
        List<OrderSummary> orderRows = new List<OrderSummary>();
        List<OrderItemSummary> lineRows = new List<OrderItemSummary>();
        public override Id buyerAccount() { return accountId; }
        public override List<OrderSummary> orders(Id orderId, Id buyerAccount) { return orderRows; }
        public override List<OrderItemSummary> lines(Id orderId) { return lineRows; }
    }
    private static void mustFail(Id orderId) {
        try { PinewickBuyerReturns.getLines(orderId); System.assert(false, 'Access must fail closed'); }
        catch (AuraHandledException expected) { System.assertNotEquals(null, expected); }
    }
    @IsTest static void separateLinesStayBlockedWithoutTrustedShipmentFacts() {
        Id accountId = fixtureId(Account.SObjectType, 1);
        Id orderId = fixtureId(OrderSummary.SObjectType, 2);
        Id firstId = fixtureId(OrderItemSummary.SObjectType, 3);
        Id secondId = fixtureId(OrderItemSummary.SObjectType, 4);
        StubReader stub = new StubReader(); stub.accountId = accountId;
        stub.orderRows.add(order(orderId, accountId));
        stub.lineRows.add(line(firstId, orderId, 'Same product'));
        stub.lineRows.add(line(secondId, orderId, 'Same product'));
        PinewickBuyerReturns.reader = stub;
        Test.startTest();
        List<Map<String, Object>> rows = PinewickBuyerReturns.getLines(orderId);
        Test.stopTest();
        System.assertEquals(2, rows.size());
        System.assertEquals(String.valueOf(firstId), rows[0].get('lineKey'));
        System.assertEquals(String.valueOf(secondId), rows[1].get('lineKey'));
        for (Map<String, Object> row : rows) {
            System.assertEquals('INCOMPLETE', row.get('reason'));
            System.assertEquals(0, row.get('availableQuantity'));
            System.assertEquals(null, row.get('requiresBranchDropOff'));
        }
    }
    @IsTest static void rejectsMissingAccountOtherOrdersAndOtherLines() {
        Id accountId = fixtureId(Account.SObjectType, 1);
        Id otherAccount = fixtureId(Account.SObjectType, 2);
        Id orderId = fixtureId(OrderSummary.SObjectType, 3);
        Id otherOrder = fixtureId(OrderSummary.SObjectType, 4);
        StubReader stub = new StubReader(); PinewickBuyerReturns.reader = stub;
        Test.startTest();
        mustFail(null); mustFail(orderId);
        stub.accountId = accountId; mustFail(orderId);
        stub.orderRows.add(order(orderId, otherAccount)); mustFail(orderId);
        stub.orderRows.clear(); stub.orderRows.add(order(otherOrder, accountId)); mustFail(orderId);
        stub.orderRows.clear(); stub.orderRows.add(order(orderId, accountId));
        stub.lineRows.add(line(fixtureId(OrderItemSummary.SObjectType, 5), otherOrder, 'Other'));
        mustFail(orderId);
        stub.lineRows.clear();
        System.assertEquals(0, PinewickBuyerReturns.getLines(orderId).size());
        Test.stopTest();
    }
    @IsTest static void realReaderQueriesRunInUserMode() {
        PinewickBuyerReturns.Reader realReader = new PinewickBuyerReturns.Reader();
        Test.startTest();
        realReader.buyerAccount();
        System.assertEquals(0, realReader.orders(null, null).size());
        System.assertEquals(0, realReader.lines(null).size());
        Test.stopTest();
    }
}
