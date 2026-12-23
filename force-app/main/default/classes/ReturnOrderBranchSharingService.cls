/**
 * Reconciles only this feature's managed shares. System-mode access is required to
 * inspect and remove this service's shares across branches; callers are internal
 * triggers only, and the service grants read access only.
 */
public inherited sharing class ReturnOrderBranchSharingService {
    private static final String RETURN_REASON = 'Branch_Staff__c';
    private static final String BRANCH_REASON = 'Branch_Staff__c';

    public static void afterReturnOrderSave(List<ReturnOrder> currentRows, Map<Id, ReturnOrder> priorById) {
        Set<Id> changedIds = new Set<Id>();
        for (ReturnOrder currentRow : currentRows) {
            ReturnOrder priorRow = priorById == null ? null : priorById.get(currentRow.Id);
            if (priorRow == null || currentRow.Return_Branch__c != priorRow.Return_Branch__c) changedIds.add(currentRow.Id);
        }
        syncReturns(changedIds);
    }

    public static void afterAssignmentChange(List<Branch_User_Assignment__c> currentRows, List<Branch_User_Assignment__c> priorRows) {
        Set<Id> affectedUserIds = new Set<Id>();
        if (currentRows != null) for (Branch_User_Assignment__c row : currentRows) if (row.User__c != null) affectedUserIds.add(row.User__c);
        if (priorRows != null) for (Branch_User_Assignment__c row : priorRows) if (row.User__c != null) affectedUserIds.add(row.User__c);
        syncForUsers(affectedUserIds);
    }

    public static void afterBranchSave(List<Branch__c> currentRows) {
        Set<Id> branchIds = new Set<Id>();
        for (Branch__c branchRecord : currentRows) branchIds.add(branchRecord.Id);
        syncBranches(branchIds);
    }

    private static void syncBranches(Set<Id> branchIds) {
        if (branchIds == null || branchIds.isEmpty()) return;
        List<Branch__c> branches = [SELECT Id FROM Branch__c WHERE Id IN :branchIds WITH SYSTEM_MODE];
        List<Branch_User_Assignment__c> assignments = [SELECT User__c, Branch__c, All_Branches__c FROM Branch_User_Assignment__c WHERE Is_Active__c = true AND (All_Branches__c = true OR Branch__c IN :branchIds) WITH SYSTEM_MODE];
        Map<Id, Set<Id>> byBranch = new Map<Id, Set<Id>>();
        Set<Id> allBranchUsers = new Set<Id>();
        for (Branch_User_Assignment__c assignment : assignments) {
            if (assignment.User__c == null) continue;
            if (assignment.All_Branches__c) allBranchUsers.add(assignment.User__c);
            else if (assignment.Branch__c != null) {
                if (!byBranch.containsKey(assignment.Branch__c)) byBranch.put(assignment.Branch__c, new Set<Id>());
                byBranch.get(assignment.Branch__c).add(assignment.User__c);
            }
        }
        Map<Id, Set<Id>> desired = new Map<Id, Set<Id>>();
        for (Branch__c branchRecord : branches) {
            Set<Id> users = new Set<Id>();
            users.addAll(allBranchUsers);
            if (byBranch.containsKey(branchRecord.Id)) users.addAll(byBranch.get(branchRecord.Id));
            if (!users.isEmpty()) desired.put(branchRecord.Id, users);
        }
        List<Branch__Share> existing = [SELECT Id, ParentId, UserOrGroupId, AccessLevel FROM Branch__Share WHERE ParentId IN :branchIds AND RowCause = :BRANCH_REASON WITH SYSTEM_MODE];
        applyBranchShares(desired, existing);
    }

    public static void syncReturns(Set<Id> returnOrderIds) {
        if (returnOrderIds == null || returnOrderIds.isEmpty()) return;
        List<ReturnOrder> orders = [SELECT Id, Return_Branch__c FROM ReturnOrder WHERE Id IN :returnOrderIds WITH SYSTEM_MODE];
        Set<Id> branchIds = new Set<Id>();
        for (ReturnOrder orderRecord : orders) if (orderRecord.Return_Branch__c != null) branchIds.add(orderRecord.Return_Branch__c);
        List<Branch_User_Assignment__c> assignments = new List<Branch_User_Assignment__c>();
        if (!branchIds.isEmpty()) {
            assignments = [SELECT User__c, Branch__c, All_Branches__c FROM Branch_User_Assignment__c WHERE Is_Active__c = true AND (All_Branches__c = true OR Branch__c IN :branchIds) WITH SYSTEM_MODE];
        }
        Map<Id, Set<Id>> desired = desiredReturnShares(orders, assignments);
        List<ReturnOrderShare> existing = [SELECT Id, ParentId, UserOrGroupId, AccessLevel FROM ReturnOrderShare WHERE ParentId IN :returnOrderIds AND RowCause = :RETURN_REASON WITH SYSTEM_MODE];
        applyReturnShares(desired, existing);
    }

    public static void syncForUsers(Set<Id> userIds) {
        if (userIds == null || userIds.isEmpty()) return;
        List<Branch_User_Assignment__c> assignments = [SELECT User__c, Branch__c, All_Branches__c FROM Branch_User_Assignment__c WHERE Is_Active__c = true AND User__c IN :userIds WITH SYSTEM_MODE];
        Set<Id> branchIds = new Set<Id>();
        Boolean allBranches = false;
        for (Branch_User_Assignment__c assignment : assignments) {
            if (assignment.All_Branches__c) allBranches = true;
            else if (assignment.Branch__c != null) branchIds.add(assignment.Branch__c);
        }
        List<ReturnOrder> orders = new List<ReturnOrder>();
        if (allBranches) orders = [SELECT Id, Return_Branch__c FROM ReturnOrder WHERE Return_Branch__c != null WITH SYSTEM_MODE];
        else if (!branchIds.isEmpty()) orders = [SELECT Id, Return_Branch__c FROM ReturnOrder WHERE Return_Branch__c IN :branchIds WITH SYSTEM_MODE];
        Map<Id, Set<Id>> desired = desiredReturnShares(orders, assignments);
        List<ReturnOrderShare> existing = [SELECT Id, ParentId, UserOrGroupId, AccessLevel FROM ReturnOrderShare WHERE UserOrGroupId IN :userIds AND RowCause = :RETURN_REASON WITH SYSTEM_MODE];
        applyReturnShares(desired, existing);
        syncBranchSharesForUsers(userIds, assignments, branchIds, allBranches);
    }

    private static Map<Id, Set<Id>> desiredReturnShares(List<ReturnOrder> orders, List<Branch_User_Assignment__c> assignments) {
        Map<Id, Set<Id>> byBranch = new Map<Id, Set<Id>>();
        Set<Id> allBranchUsers = new Set<Id>();
        for (Branch_User_Assignment__c assignment : assignments) {
            if (assignment.User__c == null) continue;
            if (assignment.All_Branches__c) allBranchUsers.add(assignment.User__c);
            else if (assignment.Branch__c != null) {
                if (!byBranch.containsKey(assignment.Branch__c)) byBranch.put(assignment.Branch__c, new Set<Id>());
                byBranch.get(assignment.Branch__c).add(assignment.User__c);
            }
        }
        Map<Id, Set<Id>> desired = new Map<Id, Set<Id>>();
        for (ReturnOrder orderRecord : orders) {
            if (orderRecord.Return_Branch__c == null) continue;
            Set<Id> users = new Set<Id>();
            users.addAll(allBranchUsers);
            if (byBranch.containsKey(orderRecord.Return_Branch__c)) users.addAll(byBranch.get(orderRecord.Return_Branch__c));
            if (!users.isEmpty()) desired.put(orderRecord.Id, users);
        }
        return desired;
    }

    private static void applyReturnShares(Map<Id, Set<Id>> desired, List<ReturnOrderShare> existing) {
        List<ReturnOrderShare> toInsert = new List<ReturnOrderShare>();
        List<ReturnOrderShare> toUpdate = new List<ReturnOrderShare>();
        List<ReturnOrderShare> toDelete = new List<ReturnOrderShare>();
        Set<String> persisted = new Set<String>();
        for (ReturnOrderShare shareRecord : existing) {
            Set<Id> users = desired.get(shareRecord.ParentId);
            if (users != null && users.remove(shareRecord.UserOrGroupId)) {
                persisted.add(shareRecord.ParentId + ':' + shareRecord.UserOrGroupId);
                if (shareRecord.AccessLevel != 'Read') {
                    shareRecord.AccessLevel = 'Read';
                    toUpdate.add(shareRecord);
                }
            } else toDelete.add(shareRecord);
        }
        for (Id parentId : desired.keySet()) for (Id userId : desired.get(parentId)) {
            if (!persisted.contains(parentId + ':' + userId)) {
                toInsert.add(new ReturnOrderShare(ParentId = parentId, UserOrGroupId = userId, AccessLevel = 'Read', RowCause = Schema.ReturnOrderShare.RowCause.Branch_Staff__c));
            }
        }
        if (!toDelete.isEmpty()) Database.delete(toDelete, true, AccessLevel.SYSTEM_MODE);
        if (!toUpdate.isEmpty()) Database.update(toUpdate, true, AccessLevel.SYSTEM_MODE);
        if (!toInsert.isEmpty()) Database.insert(toInsert, true, AccessLevel.SYSTEM_MODE);
    }

    private static void syncBranchSharesForUsers(Set<Id> userIds, List<Branch_User_Assignment__c> assignments, Set<Id> branchIds, Boolean allBranches) {
        List<Branch__c> branches = new List<Branch__c>();
        if (allBranches) branches = [SELECT Id FROM Branch__c WITH SYSTEM_MODE];
        else if (!branchIds.isEmpty()) branches = [SELECT Id FROM Branch__c WHERE Id IN :branchIds WITH SYSTEM_MODE];
        Map<Id, Set<Id>> byBranch = new Map<Id, Set<Id>>();
        Set<Id> allBranchUsers = new Set<Id>();
        for (Branch_User_Assignment__c assignment : assignments) {
            if (assignment.User__c == null) continue;
            if (assignment.All_Branches__c) allBranchUsers.add(assignment.User__c);
            else if (assignment.Branch__c != null) {
                if (!byBranch.containsKey(assignment.Branch__c)) byBranch.put(assignment.Branch__c, new Set<Id>());
                byBranch.get(assignment.Branch__c).add(assignment.User__c);
            }
        }
        Map<Id, Set<Id>> desired = new Map<Id, Set<Id>>();
        for (Branch__c branchRecord : branches) {
            Set<Id> users = new Set<Id>();
            users.addAll(allBranchUsers);
            if (byBranch.containsKey(branchRecord.Id)) users.addAll(byBranch.get(branchRecord.Id));
            if (!users.isEmpty()) desired.put(branchRecord.Id, users);
        }
        List<Branch__Share> existing = [SELECT Id, ParentId, UserOrGroupId, AccessLevel FROM Branch__Share WHERE UserOrGroupId IN :userIds AND RowCause = :BRANCH_REASON WITH SYSTEM_MODE];
        applyBranchShares(desired, existing);
    }

    private static void applyBranchShares(Map<Id, Set<Id>> desired, List<Branch__Share> existing) {
        List<Branch__Share> toInsert = new List<Branch__Share>();
        List<Branch__Share> toUpdate = new List<Branch__Share>();
        List<Branch__Share> toDelete = new List<Branch__Share>();
        Set<String> persisted = new Set<String>();
        for (Branch__Share shareRecord : existing) {
            Set<Id> users = desired.get(shareRecord.ParentId);
            if (users != null && users.remove(shareRecord.UserOrGroupId)) {
                persisted.add(shareRecord.ParentId + ':' + shareRecord.UserOrGroupId);
                if (shareRecord.AccessLevel != 'Read') {
                    shareRecord.AccessLevel = 'Read';
                    toUpdate.add(shareRecord);
                }
            } else toDelete.add(shareRecord);
        }
        for (Id parentId : desired.keySet()) for (Id userId : desired.get(parentId)) {
            if (!persisted.contains(parentId + ':' + userId)) {
                toInsert.add(new Branch__Share(ParentId = parentId, UserOrGroupId = userId, AccessLevel = 'Read', RowCause = Schema.Branch__Share.RowCause.Branch_Staff__c));
            }
        }
        if (!toDelete.isEmpty()) Database.delete(toDelete, true, AccessLevel.SYSTEM_MODE);
        if (!toUpdate.isEmpty()) Database.update(toUpdate, true, AccessLevel.SYSTEM_MODE);
        if (!toInsert.isEmpty()) Database.insert(toInsert, true, AccessLevel.SYSTEM_MODE);
    }
}
