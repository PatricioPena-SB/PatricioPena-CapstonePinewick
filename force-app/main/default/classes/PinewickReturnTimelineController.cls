public with sharing class PinewickReturnTimelineController {
    @TestVisible
    private virtual class Reader {
        public virtual Id buyerAccount() {
            List<User> users = [
                SELECT AccountId
                FROM User
                WHERE Id = :UserInfo.getUserId()
                WITH USER_MODE
                LIMIT 1
            ];
            return users.isEmpty() ? null : users[0].AccountId;
        }

        public virtual List<ReturnOrder> returnOrders(Id orderSummaryId, Id buyerAccountId) {
            return [
                SELECT Id, ReturnOrderNumber, AccountId, OrderSummaryId, Buyer_Status__c,
                    Requested_At__c, RMA_Issued_At__c, In_Transit_At__c,
                    Partially_Received_At__c, Received_At__c, Credited_At__c,
                    ERP_Credit_Posted__c, ERP_Credit_Memo_Number__c,
                    ERP_Credit_Amount__c, Last_Status_Poll__c
                FROM ReturnOrder
                WHERE OrderSummaryId = :orderSummaryId AND AccountId = :buyerAccountId
                WITH USER_MODE
                ORDER BY ReturnOrderNumber
                LIMIT 500
            ];
        }

        public virtual List<ReturnOrderLineItem> lineItems(Set<Id> returnOrderIds) {
            if (returnOrderIds == null || returnOrderIds.isEmpty()) {
                return new List<ReturnOrderLineItem>();
            }
            return [
                SELECT Id, ReturnOrderId, QuantityExpected, ERP_Received_Quantity__c
                FROM ReturnOrderLineItem
                WHERE ReturnOrderId IN :returnOrderIds
                WITH USER_MODE
                ORDER BY ReturnOrderId, Id
                LIMIT 2000
            ];
        }

        public virtual Integer staleAfterMinutes() {
            Pinewick_Return_Sync_Config__mdt config = Pinewick_Return_Sync_Config__mdt.getInstance('Default');
            return config == null || config.Stale_After_Minutes__c == null
                ? 120
                : config.Stale_After_Minutes__c.intValue();
        }
    }

    @TestVisible private static Reader reader = new Reader();

    @AuraEnabled(cacheable=true)
    public static List<Map<String, Object>> getTimeline(Id orderSummaryId) {
        List<Map<String, Object>> result = new List<Map<String, Object>>();
        if (orderSummaryId == null || UserInfo.getUserType() == 'Guest') {
            return result;
        }

        try {
            Id buyerAccountId = reader.buyerAccount();
            if (buyerAccountId == null) {
                return result;
            }

            List<ReturnOrder> returns = reader.returnOrders(orderSummaryId, buyerAccountId);
            if (returns == null || returns.isEmpty()) {
                return result;
            }

            Set<Id> returnOrderIds = new Set<Id>();
            for (ReturnOrder returnOrder : returns) {
                if (returnOrder != null && returnOrder.Id != null
                    && returnOrder.AccountId == buyerAccountId
                    && returnOrder.OrderSummaryId == orderSummaryId) {
                    returnOrderIds.add(returnOrder.Id);
                }
            }

            Map<Id, List<Map<String, Object>>> lineItemsByReturn = new Map<Id, List<Map<String, Object>>>();
            for (ReturnOrderLineItem line : reader.lineItems(returnOrderIds)) {
                if (line == null || line.Id == null || !returnOrderIds.contains(line.ReturnOrderId)) {
                    continue;
                }
                if (!lineItemsByReturn.containsKey(line.ReturnOrderId)) {
                    lineItemsByReturn.put(line.ReturnOrderId, new List<Map<String, Object>>());
                }
                lineItemsByReturn.get(line.ReturnOrderId).add(new Map<String, Object>{
                    'key' => String.valueOf(line.Id),
                    'expectedQuantity' => line.QuantityExpected,
                    'receivedQuantity' => line.ERP_Received_Quantity__c == null ? 0 : line.ERP_Received_Quantity__c
                });
            }

            Integer staleMinutes = Math.max(1, reader.staleAfterMinutes());
            for (ReturnOrder returnOrder : returns) {
                if (returnOrder == null || returnOrder.Id == null
                    || returnOrder.AccountId != buyerAccountId
                    || returnOrder.OrderSummaryId != orderSummaryId) {
                    continue;
                }

                Boolean receiptConfirmed = returnOrder.Received_At__c != null;
                Boolean creditConfirmed = receiptConfirmed
                    && returnOrder.ERP_Credit_Posted__c == true
                    && !String.isBlank(returnOrder.ERP_Credit_Memo_Number__c)
                    && returnOrder.ERP_Credit_Amount__c != null;

                List<Map<String, Object>> milestones = new List<Map<String, Object>>();
                String currentStatus = addMilestone(milestones, 'requested', 'Requested', returnOrder.Requested_At__c, returnOrder.Requested_At__c != null);
                currentStatus = addMilestone(milestones, 'rmaIssued', 'RMA Issued', returnOrder.RMA_Issued_At__c, returnOrder.RMA_Issued_At__c != null, currentStatus);
                currentStatus = addMilestone(milestones, 'inTransit', 'In Transit', returnOrder.In_Transit_At__c, returnOrder.In_Transit_At__c != null, currentStatus);
                currentStatus = addMilestone(milestones, 'partiallyReceived', 'Partially Received', returnOrder.Partially_Received_At__c, returnOrder.Partially_Received_At__c != null, currentStatus);
                currentStatus = addMilestone(milestones, 'received', 'Received', returnOrder.Received_At__c, receiptConfirmed, currentStatus);
                currentStatus = addMilestone(milestones, 'credited', 'Credited', returnOrder.Credited_At__c, creditConfirmed, currentStatus);

                Datetime lastCheckedAt = returnOrder.Last_Status_Poll__c;
                Boolean isStale = lastCheckedAt != null && lastCheckedAt.addMinutes(staleMinutes) < Datetime.now();
                Map<String, Object> row = new Map<String, Object>{
                    'returnKey' => String.valueOf(returnOrder.Id),
                    'returnNumber' => returnOrder.ReturnOrderNumber,
                    'currentStatus' => currentStatus,
                    'creditPosted' => creditConfirmed,
                    'creditMemoNumber' => creditConfirmed ? returnOrder.ERP_Credit_Memo_Number__c : null,
                    'creditAmount' => creditConfirmed ? returnOrder.ERP_Credit_Amount__c : null,
                    'showCreditDetails' => creditConfirmed,
                    'lastCheckedAt' => lastCheckedAt,
                    'isStale' => isStale,
                    'milestones' => milestones,
                    'lineItems' => lineItemsByReturn.containsKey(returnOrder.Id)
                        ? lineItemsByReturn.get(returnOrder.Id)
                        : new List<Map<String, Object>>()
                };
                result.add(row);
            }
            return result;
        } catch (Exception ex) {
            // Fail closed: a buyer sees no return data when required user-mode access is missing.
            return new List<Map<String, Object>>();
        }
    }

    private static String addMilestone(List<Map<String, Object>> milestones, String key, String status, Datetime completedAt, Boolean complete) {
        milestones.add(new Map<String, Object>{
            'key' => key,
            'status' => status,
            'complete' => complete,
            'completedAt' => complete ? completedAt : null
        });
        return complete ? status : (milestones.size() == 1 ? status : (String) milestones[milestones.size() - 2].get('status'));
    }

    private static String addMilestone(List<Map<String, Object>> milestones, String key, String status, Datetime completedAt, Boolean complete, String previousStatus) {
        milestones.add(new Map<String, Object>{
            'key' => key,
            'status' => status,
            'complete' => complete,
            'completedAt' => complete ? completedAt : null
        });
        return complete ? status : previousStatus;
    }
}
