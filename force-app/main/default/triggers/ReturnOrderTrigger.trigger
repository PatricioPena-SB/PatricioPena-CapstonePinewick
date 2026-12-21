trigger ReturnOrderTrigger on ReturnOrder (before insert, before update) {
    PinewickReturnOrderHandler.preventUnverifiedErpStates(Trigger.new, Trigger.oldMap);
}
