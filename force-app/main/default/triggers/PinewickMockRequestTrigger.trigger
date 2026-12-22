trigger PinewickMockRequestTrigger on Pinewick_Mock_Request__c (before insert, before update, before delete, after undelete) {
    PinewickMockRequestWriteGate.guardDirectWrites(Trigger.isDelete ? Trigger.old : Trigger.new);
}