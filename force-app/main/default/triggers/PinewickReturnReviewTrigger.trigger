trigger PinewickReturnReviewTrigger on Pinewick_Return_Review__c (before insert, before update, before delete) {
    if (Trigger.isDelete) PinewickReturnReviewHandler.preventDelete(Trigger.old);
    else PinewickReturnReviewHandler.beforeSave(Trigger.new, Trigger.oldMap);
}
