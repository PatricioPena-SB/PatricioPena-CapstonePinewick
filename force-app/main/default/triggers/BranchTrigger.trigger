trigger BranchTrigger on Branch__c (after insert, after undelete) {
    ReturnOrderBranchSharingService.afterBranchSave(Trigger.new);
}
