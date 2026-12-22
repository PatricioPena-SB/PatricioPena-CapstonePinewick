/**
 * Read-only PP-20 bridge. Reuses PP-14's buyer-scoped reader for every preview.
 * No client-provided price or fee is accepted. PP-14 currently reports every
 * line as incomplete; this endpoint therefore remains fail-closed in Dev.
 * A null snapshot is intentional until the authoritative account feed exists.
 * This preview never reserves a line or authorizes a return submission.
 */
public with sharing class PinewickBuyerFeePreview {
    @TestVisible private virtual class LineReader {
        public virtual List<Map<String, Object>> load(Id orderSummaryId) {
            return PinewickBuyerReturns.getLines(orderSummaryId);
        }
    }
    @TestVisible private static LineReader reader = new LineReader();

    @AuraEnabled
    public static List<Map<String, Object>> preview(Id orderSummaryId, List<Id> lineIds,
            List<Decimal> quantities, List<String> reasonCodes) {
        try {
            if (orderSummaryId == null || orderSummaryId.getSObjectType() != OrderSummary.SObjectType ||
                lineIds == null || quantities == null || reasonCodes == null || lineIds.isEmpty() ||
                lineIds.size() > 200 || lineIds.size() != quantities.size() || lineIds.size() != reasonCodes.size()) {
                throw new SecurityException();
            }
            // The reader enforces authenticated, same-account access, record sharing
            // and field security. It is called again for each preview, not cached.
            List<Map<String, Object>> current = reader.load(orderSummaryId);
            if (current == null || current.size() > 500) throw new SecurityException();
            Map<Id, Map<String, Object>> byId = new Map<Id, Map<String, Object>>();
            for (Map<String, Object> line : current) {
                if (line == null || line.get('lineKey') == null) throw new SecurityException();
                Id key = Id.valueOf(String.valueOf(line.get('lineKey')));
                if (key.getSObjectType() != OrderItemSummary.SObjectType || byId.containsKey(key)) throw new SecurityException();
                byId.put(key, line);
            }
            Set<Id> seen = new Set<Id>();
            List<Map<String, Object>> result = new List<Map<String, Object>>();
            for (Integer i = 0; i < lineIds.size(); i++) {
                Id key = lineIds[i];
                Decimal quantity = quantities[i];
                if (key == null || key.getSObjectType() != OrderItemSummary.SObjectType || seen.contains(key) ||
                    !byId.containsKey(key) || quantity == null || quantity <= 0 ||
                    quantity != quantity.setScale(0, System.RoundingMode.DOWN)) throw new SecurityException();
                seen.add(key);
                Map<String, Object> line = byId.get(key);
                Object dropOff = line.get('requiresBranchDropOff');
                if (line.get('reason') != 'ELIGIBLE' || line.get('availableQuantity') == null ||
                    !(dropOff instanceof Boolean) || quantity > Decimal.valueOf(String.valueOf(line.get('availableQuantity')))) {
                    throw new SecurityException();
                }
                PinewickRestockingPolicy.Reason reason;
                try { reason = PinewickRestockingPolicy.Reason.valueOf(reasonCodes[i]); }
                catch (Exception ignored) { reason = null; }
                // Tool classification and account rate are deliberately unavailable.
                PinewickRestockingPolicy.Decision decision = PinewickRestockingPolicy.evaluate(reason, null, null);
                String status = String.valueOf(decision.outcome);
                String amount;
                if (decision.outcome == PinewickRestockingPolicy.Outcome.FEE_WAIVED) {
                    status = 'WAIVED';
                    amount = '0.00';
                }
                result.add(new Map<String, Object>{
                    'lineId' => String.valueOf(key), 'label' => line.get('productName'),
                    'status' => status, 'amount' => amount
                });
            }
            return result;
        } catch (Exception ex) {
            // Do not reveal whether an order or line exists outside the buyer's scope.
            throw new AuraHandledException(Label.PW14_Buyer_Load_Error);
        }
    }
}
