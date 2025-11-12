trigger FulfillmentStepTrigger on FulfillmentStep__c (after insert, after update, after delete) {
    Set<Id> orderIds = new Set<Id>();
    
    if (Trigger.isInsert || Trigger.isUpdate) {
        for (FulfillmentStep__c step : Trigger.new) {
            orderIds.add(step.Orders__c);
        }
    }
    
    if (Trigger.isDelete) {
        for (FulfillmentStep__c step : Trigger.old) {
            orderIds.add(step.Orders__c);
        }
    }
    
    if (!orderIds.isEmpty()) {
        OrderFulfillmentService.updateOrderProjections(orderIds);
    }
}