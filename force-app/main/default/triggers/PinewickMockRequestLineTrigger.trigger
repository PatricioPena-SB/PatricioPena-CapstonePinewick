trigger PinewickMockRequestLineTrigger on Pinewick_Mock_Request_Line__c (before insert, before update, before delete, after undelete) {
    PinewickMockRequestWriteGate.guardDirectLineWrites(Trigger.isDelete ? Trigger.old : Trigger.new);
}