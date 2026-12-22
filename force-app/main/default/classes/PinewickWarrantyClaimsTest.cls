@IsTest
private class PinewickWarrantyClaimsTest {
    private static Id fakeId(Schema.SObjectType objectType, Integer suffix) {
        String tail = String.valueOf(UserInfo.getUserId()).substring(3, 13) + String.valueOf(suffix).leftPad(2, '0');
        return Id.valueOf(objectType.getDescribe().getKeyPrefix() + tail);
    }

    private static PinewickWarrantyClaims.BuyerContext buyer(Id accountId, Id contactId) {
        PinewickWarrantyClaims.BuyerContext value = new PinewickWarrantyClaims.BuyerContext();
        value.accountId = accountId;
        value.contactId = contactId;
        return value;
    }

    private static OrderSummary order(Id orderId, Id accountId, String orderNumber, Datetime orderedDate) {
        return (OrderSummary) JSON.deserialize(JSON.serialize(new Map<String, Object>{
            'Id' => orderId, 'AccountId' => accountId, 'OrderNumber' => orderNumber, 'OrderedDate' => orderedDate
        }), OrderSummary.class);
    }

    private static OrderItemSummary line(Id lineId, Id orderId, String productName, String productCode) {
        return (OrderItemSummary) JSON.deserialize(JSON.serialize(new Map<String, Object>{
            'Id' => lineId, 'OrderSummaryId' => orderId, 'QuantityShipped' => 1,
            'Product2' => new Map<String, Object>{'Name' => productName, 'ProductCode' => productCode}
        }), OrderItemSummary.class);
    }

    private class StubReader extends PinewickWarrantyClaims.Reader {
        PinewickWarrantyClaims.BuyerContext context;
        List<OrderSummary> orders = new List<OrderSummary>();
        List<OrderItemSummary> lineRows = new List<OrderItemSummary>();
        Case capturedCase;
        Id resultId;

        public override PinewickWarrantyClaims.BuyerContext buyerContext() { return context; }
        public override List<OrderSummary> order(Id orderId, Id accountId) { return orders; }
        public override List<OrderItemSummary> lines(Id orderId, Id lineId) {
            if (lineId == null) return lineRows;
            List<OrderItemSummary> matched = new List<OrderItemSummary>();
            for (OrderItemSummary item : lineRows) if (item.Id == lineId) matched.add(item);
            return matched;
        }
        public override Id createCase(Case value) { capturedCase = value; return resultId; }
    }

    private static void expectFailure(Id orderId, Id lineId, String serialNumber, Date serviceDate, String problem) {
        try {
            PinewickWarrantyClaims.submitClaim(orderId, lineId, serialNumber, serviceDate, problem);
            System.assert(false, 'Invalid claim submissions must fail closed.');
        } catch (AuraHandledException expected) {
            System.assertNotEquals(null, expected);
        }
    }

    @IsTest static void listsOnlyShippedProductLinesForTheBuyerOrder() {
        Id accountId = fakeId(Account.SObjectType, 1);
        Id orderId = fakeId(OrderSummary.SObjectType, 2);
        Id lineId = fakeId(OrderItemSummary.SObjectType, 3);
        StubReader stub = new StubReader();
        stub.context = buyer(accountId, fakeId(Contact.SObjectType, 4));
        stub.orders.add(order(orderId, accountId, 'ORDER-1', Datetime.newInstance(2026, 1, 1, 0, 0, 0)));
        stub.lineRows.add(line(lineId, orderId, 'Pump Model', 'PUMP-1'));
        PinewickWarrantyClaims.reader = stub;

        Test.startTest();
        List<Map<String, Object>> rows = PinewickWarrantyClaims.getLines(orderId);
        Test.stopTest();

        System.assertEquals(1, rows.size());
        System.assertEquals(String.valueOf(lineId), rows[0].get('lineKey'));
        System.assertEquals('Pump Model', rows[0].get('productName'));
        System.assertEquals('PUMP-1', rows[0].get('productCode'));
        System.assertEquals('2026-01-01', rows[0].get('purchaseDate'));
        System.assertEquals(true, rows[0].get('reviewRequired'));
    }

    @IsTest static void createsAUserModeWarrantyCaseWithCapturedDetails() {
        Id accountId = fakeId(Account.SObjectType, 11);
        Id contactId = fakeId(Contact.SObjectType, 12);
        Id orderId = fakeId(OrderSummary.SObjectType, 13);
        Id lineId = fakeId(OrderItemSummary.SObjectType, 14);
        Id caseId = fakeId(Case.SObjectType, 15);
        StubReader stub = new StubReader();
        stub.context = buyer(accountId, contactId);
        stub.orders.add(order(orderId, accountId, 'ORDER-2', Datetime.newInstance(2026, 2, 3, 0, 0, 0)));
        stub.lineRows.add(line(lineId, orderId, 'Pump Model', 'PUMP-2'));
        stub.resultId = caseId;
        PinewickWarrantyClaims.reader = stub;

        Test.startTest();
        Id createdId = PinewickWarrantyClaims.submitClaim(orderId, lineId, 'SERIAL-42', Date.newInstance(2026, 2, 5), 'The pump leaks during use.');
        Test.stopTest();

        System.assertEquals(caseId, createdId);
        System.assertEquals(accountId, stub.capturedCase.AccountId);
        System.assertEquals(contactId, stub.capturedCase.ContactId);
        System.assertEquals('Other', stub.capturedCase.Type);
        System.assertEquals('New', stub.capturedCase.Status);
        System.assertEquals('Web', stub.capturedCase.Origin);
        System.assert(stub.capturedCase.Subject.startsWith('Warranty claim'));
        System.assert(stub.capturedCase.Description.contains('SERIAL-42'));
        System.assert(stub.capturedCase.Description.contains('2026-02-05'));
        System.assert(stub.capturedCase.Description.contains('The pump leaks during use.'));
        System.assert(stub.capturedCase.Description.contains(String.valueOf(lineId)));
    }

    @IsTest static void rejectsMissingRequiredFieldsAndUnauthorizedLines() {
        Id accountId = fakeId(Account.SObjectType, 21);
        Id orderId = fakeId(OrderSummary.SObjectType, 22);
        Id lineId = fakeId(OrderItemSummary.SObjectType, 23);
        StubReader stub = new StubReader();
        stub.context = buyer(accountId, fakeId(Contact.SObjectType, 24));
        stub.orders.add(order(orderId, accountId, 'ORDER-3', Datetime.newInstance(2026, 3, 1, 0, 0, 0)));
        stub.lineRows.add(line(lineId, orderId, 'Pump Model', 'PUMP-3'));
        PinewickWarrantyClaims.reader = stub;

        Test.startTest();
        expectFailure(orderId, lineId, '', Date.today(), 'Issue');
        expectFailure(orderId, lineId, 'SERIAL-1', null, 'Issue');
        expectFailure(orderId, lineId, 'SERIAL-1', Date.today(), '  ');
        expectFailure(orderId, fakeId(OrderItemSummary.SObjectType, 25), 'SERIAL-1', Date.today(), 'Issue');
        stub.orders[0].AccountId = fakeId(Account.SObjectType, 26);
        expectFailure(orderId, lineId, 'SERIAL-1', Date.today(), 'Issue');
        Test.stopTest();
    }

    private static void expectLoadFailure(Id orderId) {
        try {
            PinewickWarrantyClaims.getLines(orderId);
            System.assert(false, 'Order details must fail closed when not authorized or incomplete.');
        } catch (AuraHandledException expected) {
            System.assertNotEquals(null, expected);
        }
    }

    @IsTest static void rejectsMissingBuyerAndIncompleteOrderData() {
        Id accountId = fakeId(Account.SObjectType, 31);
        Id otherAccountId = fakeId(Account.SObjectType, 32);
        Id orderId = fakeId(OrderSummary.SObjectType, 33);
        Id lineId = fakeId(OrderItemSummary.SObjectType, 34);
        StubReader stub = new StubReader();
        PinewickWarrantyClaims.reader = stub;

        Test.startTest();
        expectLoadFailure(null);
        expectLoadFailure(orderId);
        stub.context = buyer(accountId, fakeId(Contact.SObjectType, 35));
        expectLoadFailure(orderId);
        stub.orders.add(order(orderId, otherAccountId, 'ORDER-4', Datetime.newInstance(2026, 4, 1, 0, 0, 0)));
        expectLoadFailure(orderId);
        stub.orders.clear();
        stub.orders.add(order(orderId, accountId, 'ORDER-4', null));
        expectLoadFailure(orderId);
        stub.orders.clear();
        stub.orders.add(order(orderId, accountId, 'ORDER-4', Datetime.newInstance(2026, 4, 1, 0, 0, 0)));
        stub.lineRows.add(line(lineId, orderId, null, null));
        expectLoadFailure(orderId);
        Test.stopTest();
    }

    @IsTest static void readerCreatesCaseWithUserModeDml() {
        Case claim = new Case(
            Type = 'Other',
            Status = 'New',
            Origin = 'Web',
            Subject = 'Warranty claim test'
        );

        Test.startTest();
        Id claimId = new PinewickWarrantyClaims.Reader().createCase(claim);
        Test.stopTest();

        Case saved = [
            SELECT Id, Type, Status, Origin, Subject
            FROM Case
            WHERE Id = :claimId
            WITH USER_MODE
        ];
        System.assertEquals(claimId, saved.Id);
        System.assertEquals('Other', saved.Type);
        System.assertEquals('New', saved.Status);
        System.assertEquals('Web', saved.Origin);
        System.assertEquals('Warranty claim test', saved.Subject);
    }
}
