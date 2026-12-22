/**
 * Buyer-scoped warranty claim intake. Warranty eligibility and shipment serial
 * mappings are not present in the current org data, so every shipped order line
 * is flagged for staff review and serial entry remains buyer supplied.
 */
public with sharing class PinewickWarrantyClaims {
    @TestVisible private class BuyerContext {
        @TestVisible private Id accountId;
        @TestVisible private Id contactId;
    }

    @TestVisible private virtual class Reader {
        public virtual BuyerContext buyerContext() {
            List<User> users = [
                SELECT AccountId, ContactId
                FROM User
                WHERE Id = :UserInfo.getUserId()
                WITH USER_MODE
                LIMIT 1
            ];
            if (users.isEmpty()) return null;
            BuyerContext context = new BuyerContext();
            context.accountId = users[0].AccountId;
            context.contactId = users[0].ContactId;
            return context;
        }

        public virtual List<OrderSummary> order(Id orderId, Id accountId) {
            return [
                SELECT Id, AccountId, OrderNumber, OrderedDate
                FROM OrderSummary
                WHERE Id = :orderId AND AccountId = :accountId
                WITH USER_MODE
                LIMIT 1
            ];
        }

        public virtual List<OrderItemSummary> lines(Id orderId, Id lineId) {
            if (lineId != null) {
                return [
                    SELECT Id, OrderSummaryId, QuantityShipped, Product2.Name, Product2.ProductCode
                    FROM OrderItemSummary
                    WHERE Id = :lineId AND OrderSummaryId = :orderId
                        AND TypeCode = 'Product' AND QuantityShipped > 0
                    WITH USER_MODE
                    LIMIT 1
                ];
            }
            return [
                SELECT Id, OrderSummaryId, QuantityShipped, Product2.Name, Product2.ProductCode
                FROM OrderItemSummary
                WHERE OrderSummaryId = :orderId
                    AND TypeCode = 'Product' AND QuantityShipped > 0
                WITH USER_MODE
                ORDER BY Id
                LIMIT 501
            ];
        }

        public virtual Id createCase(Case claim) {
            insert as user claim;
            return claim.Id;
        }
    }

    @TestVisible private static Reader reader = new Reader();

    @AuraEnabled
    public static List<Map<String, Object>> getLines(Id orderSummaryId) {
        try {
            BuyerContext buyer = requireBuyer(orderSummaryId);
            List<OrderSummary> orders = reader.order(orderSummaryId, buyer.accountId);
            if (orders.size() != 1 || orders[0].Id != orderSummaryId ||
                orders[0].AccountId != buyer.accountId || orders[0].OrderedDate == null) {
                throw new SecurityException();
            }
            List<OrderItemSummary> source = reader.lines(orderSummaryId, null);
            if (source == null || source.size() > 500) throw new SecurityException();

            List<Map<String, Object>> result = new List<Map<String, Object>>();
            for (OrderItemSummary item : source) {
                if (item == null || item.Id == null || item.OrderSummaryId != orderSummaryId ||
                    item.QuantityShipped == null || item.QuantityShipped <= 0 ||
                    item.Product2 == null || String.isBlank(item.Product2.Name)) {
                    throw new SecurityException();
                }
                result.add(new Map<String, Object>{
                    'lineKey' => String.valueOf(item.Id),
                    'productName' => item.Product2.Name,
                    'productCode' => item.Product2.ProductCode,
                    'purchaseDate' => String.valueOf(orders[0].OrderedDate.date()),
                    'reviewRequired' => true,
                    'reviewMessage' => Label.PP22_Review_Required
                });
            }
            return result;
        } catch (Exception ex) {
            throw new AuraHandledException(Label.PP22_Load_Error);
        }
    }

    @AuraEnabled
    public static Id submitClaim(
        Id orderSummaryId,
        Id orderItemSummaryId,
        String serialNumber,
        Date inServiceDate,
        String problemDescription
    ) {
        try {
            if (String.isBlank(serialNumber) || inServiceDate == null ||
                String.isBlank(problemDescription) || serialNumber.length() > 255 ||
                problemDescription.length() > 30000) {
                throw new SecurityException();
            }

            BuyerContext buyer = requireBuyer(orderSummaryId);
            List<OrderSummary> orders = reader.order(orderSummaryId, buyer.accountId);
            if (orders.size() != 1 || orders[0].Id != orderSummaryId ||
                orders[0].AccountId != buyer.accountId || orders[0].OrderedDate == null) {
                throw new SecurityException();
            }
            List<OrderItemSummary> lines = reader.lines(orderSummaryId, orderItemSummaryId);
            if (lines == null || lines.size() != 1) throw new SecurityException();
            OrderItemSummary item = lines[0];
            if (item == null || item.Id != orderItemSummaryId || item.OrderSummaryId != orderSummaryId ||
                item.QuantityShipped == null || item.QuantityShipped <= 0 ||
                item.Product2 == null || String.isBlank(item.Product2.Name)) {
                throw new SecurityException();
            }

            Date purchaseDate = orders[0].OrderedDate.date();
            String details = String.format(Label.PP22_Case_Details, new List<String>{
                orders[0].OrderNumber,
                String.valueOf(item.Id),
                item.Product2.Name,
                String.valueOf(item.Product2.ProductCode),
                String.valueOf(purchaseDate),
                serialNumber.trim(),
                String.valueOf(inServiceDate),
                problemDescription.trim(),
                Label.PP22_Review_Required
            });
            if (details.length() > 32000) throw new SecurityException();

            Case claim = new Case(
                AccountId = buyer.accountId,
                ContactId = buyer.contactId,
                Type = 'Other',
                Status = 'New',
                Origin = 'Web',
                Subject = String.format(Label.PP22_Case_Subject, new List<String>{item.Product2.Name}),
                Description = details
            );
            return reader.createCase(claim);
        } catch (Exception ex) {
            throw new AuraHandledException(Label.PP22_Submit_Error);
        }
    }

    private static BuyerContext requireBuyer(Id orderSummaryId) {
        if (orderSummaryId == null || UserInfo.getUserType() == 'Guest') throw new SecurityException();
        BuyerContext buyer = reader.buyerContext();
        if (buyer == null || buyer.accountId == null) throw new SecurityException();
        return buyer;
    }
}
