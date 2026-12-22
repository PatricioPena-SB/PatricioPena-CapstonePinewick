/**
 * PP-14 buyer-scoped order read. Shipment, category, hazmat, blanket-order
 * and committed-return sources have not been verified or connected, so this reader
 * deliberately returns INCOMPLETE for every line. It does not submit returns.
 * Same-account filtering is deliberately restrictive; cross-account buying
 * and store-specific visibility require separate verification before release.
 */
public with sharing class PinewickBuyerReturns {
    @TestVisible private virtual class Reader {
        public virtual Id buyerAccount() {
            List<User> users = [SELECT AccountId FROM User WHERE Id = :UserInfo.getUserId() WITH USER_MODE LIMIT 1];
            return users.isEmpty() ? null : users[0].AccountId;
        }
        public virtual List<OrderSummary> orders(Id orderId, Id accountId) {
            return [SELECT Id, AccountId FROM OrderSummary WHERE Id = :orderId AND AccountId = :accountId WITH USER_MODE LIMIT 1];
        }
        public virtual List<OrderItemSummary> lines(Id orderId) {
            return [SELECT Id, OrderSummaryId, Name FROM OrderItemSummary WHERE OrderSummaryId = :orderId AND TypeCode = 'Product' WITH USER_MODE ORDER BY Id LIMIT 501];
        }
    }
    @TestVisible private static Reader reader = new Reader();

    @AuraEnabled
    public static List<Map<String, Object>> getLines(Id orderSummaryId) {
        try {
            if (orderSummaryId == null || UserInfo.getUserType() == 'Guest') throw new SecurityException();
            Id buyerAccount = reader.buyerAccount();
            if (buyerAccount == null) throw new SecurityException();
            List<OrderSummary> orders = reader.orders(orderSummaryId, buyerAccount);
            if (orders.size() != 1 || orders[0].Id != orderSummaryId || orders[0].AccountId != buyerAccount) throw new SecurityException();
            List<OrderItemSummary> source = reader.lines(orderSummaryId);
            if (source == null || source.size() > 500) throw new SecurityException();
            List<Map<String, Object>> result = new List<Map<String, Object>>();
            for (OrderItemSummary item : source) {
                if (item == null || item.Id == null || item.OrderSummaryId != orderSummaryId) throw new SecurityException();
                result.add(new Map<String, Object>{
                    'lineKey' => String.valueOf(item.Id),
                    'productName' => item.Name,
                    'reason' => 'INCOMPLETE',
                    'availableQuantity' => 0,
                    'requiresBranchDropOff' => null
                });
            }
            return result;
        } catch (Exception ex) {
            // One generic response avoids exposing whether another order exists.
            throw new AuraHandledException(Label.PW14_Buyer_Load_Error);
        }
    }
}
