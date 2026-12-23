trigger Branch_User_AssignmentTrigger on Branch_User_Assignment__c (after insert, after update, after delete, after undelete) {
    ReturnOrderBranchSharingService.afterAssignmentChange(Trigger.isDelete ? null : Trigger.new, Trigger.isUpdate || Trigger.isDelete ? Trigger.old : null);
}
