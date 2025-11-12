public with sharing class OrderTimelineController {
    
    @AuraEnabled(cacheable=true)
    public static OrderTimelineData getOrderTimeline(Id orderId) {
        // Security check
        if (!Schema.sObjectType.Order__c.isAccessible() ||
            !Schema.sObjectType.FulfillmentStep__c.isAccessible()) {
            throw new AuraHandledException('Insufficient permissions to view order data');
        }
        
        Order__c order = [
            SELECT Id, Overall_Status__c, Projected_Delivery_Date__c, Forecast_Eligible__c,
                   (SELECT Id, Name, Status__c, Sequence__c, Target_Start__c, Target_End__c
                    FROM FulfillmentSteps__r
                    ORDER BY Sequence__c ASC)
            FROM Order__c
            WHERE Id = :orderId
            WITH SECURITY_ENFORCED
            LIMIT 1
        ];
        
        OrderTimelineData data = new OrderTimelineData();
        data.overallStatus = order.Overall_Status__c;
        data.projectedDeliveryDate = order.Projected_Delivery_Date__c;
        data.forecastEligible = order.Forecast_Eligible__c;
        data.steps = order.FulfillmentSteps__r;
        
        return data;
    }
    
    @AuraEnabled
    public static void updateStepStatus(Id stepId, String newStatus) {
        // Security check
        if (!Schema.sObjectType.FulfillmentStep__c.isUpdateable() ||
            !Schema.sObjectType.FulfillmentStep__c.fields.Status__c.isUpdateable()) {
            throw new AuraHandledException('Insufficient permissions to update step status');
        }
        
        FulfillmentStep__c step = new FulfillmentStep__c(
            Id = stepId,
            Status__c = newStatus
        );
        
        update step;
    }
    
    @AuraEnabled
    public static void resequenceSteps(Id orderId, List<Id> stepIdsInNewOrder) {
        // Security check
        if (!Schema.sObjectType.FulfillmentStep__c.isUpdateable()) {
            throw new AuraHandledException('Insufficient permissions to update steps');
        }
        
        List<FulfillmentStep__c> steps = [
            SELECT Id, Name, Sequence__c, Target_Start__c, Target_End__c
            FROM FulfillmentStep__c
            WHERE Id IN :stepIdsInNewOrder
            WITH SECURITY_ENFORCED
        ];
        
        Map<Id, FulfillmentStep__c> stepMap = new Map<Id, FulfillmentStep__c>(steps);
        List<FulfillmentStep__c> reorderedSteps = new List<FulfillmentStep__c>();
        
        Integer newSequence = 1;
        for (Id stepId : stepIdsInNewOrder) {
            FulfillmentStep__c step = stepMap.get(stepId);
            step.Sequence__c = newSequence;
            reorderedSteps.add(step);
            newSequence++;
        }
        
        OrderFulfillmentService.recascadeStepDates(orderId, reorderedSteps);
    }
    
    public class OrderTimelineData {
        @AuraEnabled public String overallStatus;
        @AuraEnabled public Date projectedDeliveryDate;
        @AuraEnabled public Boolean forecastEligible;
        @AuraEnabled public List<FulfillmentStep__c> steps;
    }
}