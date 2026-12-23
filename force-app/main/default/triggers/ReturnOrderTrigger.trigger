trigger ReturnOrderTrigger on ReturnOrder (after insert, after update, after undelete) {
    ReturnOrderBranchSharingService.afterReturnOrderSave(Trigger.new, Trigger.isUpdate ? Trigger.oldMap : null);
}
