@IsTest
private class PinewickReturnTimelineControllerTest {
    private static Id fixtureId(Schema.SObjectType objectType, Integer index) {
        String tail = String.valueOf(UserInfo.getUserId()).substring(3, 13) + String.valueOf(index).leftPad(2, '0');
        return Id.valueOf(objectType.getDescribe().getKeyPrefix() + tail);
    }

    private static ReturnOrder returnOrder(Id returnId, Id orderSummaryId, Id accountId, String status, Boolean posted, String memo, Decimal amount, Datetime receivedAt) {
        Map<String, Object> values = new Map<String, Object>{
            'Id' => returnId,
            'ReturnOrderNumber' => 'RO-TEST-' + String.valueOf(returnId).right(4),
            'AccountId' => accountId,
            'OrderSummaryId' => orderSummaryId,
            'Buyer_Status__c' => status,
            'Requested_At__c' => Datetime.now().addDays(-3),
            'RMA_Issued_At__c' => Datetime.now().addDays(-2),
            'Received_At__c' => receivedAt,
            'Credited_At__c' => receivedAt == null ? null : Datetime.now().addDays(-1),
            'ERP_Credit_Posted__c' => posted,
            'ERP_Credit_Memo_Number__c' => memo,
            'ERP_Credit_Amount__c' => amount,
            'Last_Status_Poll__c' => Datetime.now()
        };
        return (ReturnOrder) JSON.deserialize(JSON.serialize(values), ReturnOrder.class);
    }

    private static ReturnOrderLineItem line(Id lineId, Id returnId, Decimal expected, Decimal received) {
        return (ReturnOrderLineItem) JSON.deserialize(JSON.serialize(new Map<String, Object>{
            'Id' => lineId,
            'ReturnOrderId' => returnId,
            'QuantityExpected' => expected,
            'ERP_Received_Quantity__c' => received
        }), ReturnOrderLineItem.class);
    }

    private class StubReader extends PinewickReturnTimelineController.Reader {
        Id accountId;
        List<ReturnOrder> returnRows = new List<ReturnOrder>();
        List<ReturnOrderLineItem> lineRows = new List<ReturnOrderLineItem>();
        public override Id buyerAccount() { return accountId; }
        public override List<ReturnOrder> returnOrders(Id orderSummaryId, Id buyerAccountId) { return returnRows; }
        public override List<ReturnOrderLineItem> lineItems(Set<Id> returnOrderIds) { return lineRows; }
        public override Integer staleAfterMinutes() { return 120; }
    }

    @IsTest
    static void scopesTimelineAndOnlyShowsConfirmedCredit() {
        Id buyerAccount = fixtureId(Account.SObjectType, 1);
        Id otherAccount = fixtureId(Account.SObjectType, 2);
        Id orderSummaryId = fixtureId(OrderSummary.SObjectType, 3);
        Id confirmedId = fixtureId(ReturnOrder.SObjectType, 4);
        Id pendingCreditId = fixtureId(ReturnOrder.SObjectType, 5);
        Id pendingReceiptId = fixtureId(ReturnOrder.SObjectType, 6);
        Id otherId = fixtureId(ReturnOrder.SObjectType, 7);
        StubReader stub = new StubReader();
        stub.accountId = buyerAccount;
        stub.returnRows.add(returnOrder(confirmedId, orderSummaryId, buyerAccount, 'Credited', true, 'CM-SYNTH-1', 125.50, Datetime.now().addDays(-2)));
        stub.returnRows.add(returnOrder(pendingCreditId, orderSummaryId, buyerAccount, 'Credited', false, 'CM-SYNTH-2', 99.00, Datetime.now().addDays(-1)));
        stub.returnRows.add(returnOrder(pendingReceiptId, orderSummaryId, buyerAccount, 'Credited', true, 'CM-SYNTH-3', 50.00, null));
        stub.returnRows.add(returnOrder(otherId, orderSummaryId, otherAccount, 'Requested', false, null, null, null));
        stub.lineRows.add(line(fixtureId(ReturnOrderLineItem.SObjectType, 8), confirmedId, 4, 2));
        PinewickReturnTimelineController.reader = stub;

        Test.startTest();
        List<Map<String, Object>> rows = PinewickReturnTimelineController.getTimeline(orderSummaryId);
        Test.stopTest();

        System.assertEquals(3, rows.size(), 'Only the buyer account returns should be returned.');
        Map<String, Object> confirmed = rows[0];
        Map<String, Object> pendingCredit = rows[1];
        Map<String, Object> pendingReceipt = rows[2];
        System.assertEquals(String.valueOf(confirmedId), confirmed.get('returnKey'));
        System.assertEquals('Credited', confirmed.get('currentStatus'));
        System.assertEquals(true, confirmed.get('showCreditDetails'));
        System.assertEquals('CM-SYNTH-1', confirmed.get('creditMemoNumber'));
        System.assertEquals(Decimal.valueOf('125.50'), (Decimal) confirmed.get('creditAmount'));
        System.assertEquals(1, ((List<Object>) confirmed.get('lineItems')).size());
        System.assertEquals('Received', pendingCredit.get('currentStatus'), 'Credit must remain pending until the ERP confirms posting.');
        System.assertEquals(false, pendingCredit.get('showCreditDetails'));
        System.assertEquals(null, pendingCredit.get('creditMemoNumber'));
        System.assertEquals('RMA Issued', pendingReceipt.get('currentStatus'), 'Credit must remain pending until receipt is confirmed.');
        System.assertEquals(false, pendingReceipt.get('showCreditDetails'));
        System.assertEquals(null, pendingReceipt.get('creditMemoNumber'));
    }

    @IsTest
    static void invalidInputAndNoBuyerAccountFailClosed() {
        StubReader stub = new StubReader();
        PinewickReturnTimelineController.reader = stub;
        Test.startTest();
        System.assertEquals(0, PinewickReturnTimelineController.getTimeline(null).size());
        System.assertEquals(0, PinewickReturnTimelineController.getTimeline(fixtureId(OrderSummary.SObjectType, 8)).size());
        Test.stopTest();
    }
}
