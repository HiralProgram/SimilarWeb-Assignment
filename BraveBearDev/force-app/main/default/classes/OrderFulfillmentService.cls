public with sharing class OrderFulfillmentService {
    
    private static final Map<String, FulfillmentSteps__mdt> STEP_DURATIONS = new Map<String, FulfillmentSteps__mdt>{};
        static {
            for (FulfillmentSteps__mdt fs : [SELECT DeveloperName, Label, Sequence__c, Days__c FROM FulfillmentSteps__mdt ORDER BY Sequence__c ASC]) {
                STEP_DURATIONS.put(fs.Label	, fs);
            }
        }    private static final List<String> DEFAULT_STEP_NAMES = new List<String>(STEP_DURATIONS.keySet());
    
    /*
Creates orders and fulfillment steps for closed-won opportunities
*/public static void createOrdersForOpportunities(List<Opportunity> opportunities) {
    if (opportunities == null || opportunities.isEmpty()) return;
    
    try {
        if (!Schema.sObjectType.Order__c.isCreateable() || 
            !Schema.sObjectType.FulfillmentStep__c.isCreateable()) {
                throw new AuraHandledException('Insufficient permissions to create Orders or Fulfillment Steps');
            }
        
        List<Order__c> ordersToInsert = new List<Order__c>();
        Map<Id, Date> oppIdToCloseDate = new Map<Id, Date>();
        
        for (Opportunity opp : opportunities) {
            Order__c order = new Order__c(
                Opportunity__c = opp.Id,
                Overall_Status__c = 'Not Started',
                Forecast_Eligible__c = false
            );
            ordersToInsert.add(order);
            oppIdToCloseDate.put(opp.Id, opp.CloseDate);
        }
        
        insert ordersToInsert;
        
        List<FulfillmentStep__c> stepsToInsert = new List<FulfillmentStep__c>();
        for (Order__c order : ordersToInsert) {
            Date closeDate = oppIdToCloseDate.get(order.Opportunity__c);
            stepsToInsert.addAll(generateDefaultSteps(order.Id, closeDate));
        }
        
        insert stepsToInsert;
        
        updateOrderProjections(new Set<Id>(new List<Id>(new Map<Id, Order__c>(ordersToInsert).keySet())));
        
    } catch (DmlException ex) {
        throw new AuraHandledException('Failed to create orders or steps: ' + ex.getMessage());
    }  catch (Exception ex) {
        throw new AuraHandledException('Unexpected Error Occured: ' + ex.getMessage());
    }
}
    
    //Generates default fulfillment steps with sequential, non-overlapping dates
    private static List<FulfillmentStep__c> generateDefaultSteps(Id orderId, Date startDate) {
        List<FulfillmentStep__c> steps = new List<FulfillmentStep__c>();
        Date currentStart = startDate;
        Integer sequence = 1;
        try{
            for (String stepName : DEFAULT_STEP_NAMES) {
                Integer duration = integer.valueof(STEP_DURATIONS.get(stepName).Days__c);
                Date targetEnd = currentStart.addDays(duration - 1);
                
                FulfillmentStep__c step = new FulfillmentStep__c(
                    Orders__c = orderId,
                    Name = stepName,
                    Sequence__c = STEP_DURATIONS.get(stepName).Sequence__c,
                    Status__c = 'Not Started',
                    Target_Start__c = currentStart,
                    Target_End__c = targetEnd
                );
                
                steps.add(step);
                currentStart = targetEnd.addDays(1);
                sequence++;
            }
            
            return steps;
        }
        catch (Exception ex) {
            throw new AuraHandledException('Unexpected Error Occured: ' + ex.getMessage());
        }       
    }
    
    // Updates order projections based on fulfillment steps
    public static void updateOrderProjections(Set<Id> orderIds) {
        if (orderIds == null || orderIds.isEmpty()) {
            return;
        }
        
        // Security check
        if (!Schema.sObjectType.Order__c.isUpdateable() ||
            !Schema.sObjectType.Order__c.fields.Overall_Status__c.isUpdateable() ||
            !Schema.sObjectType.Order__c.fields.Projected_Delivery_Date__c.isUpdateable() ||
            !Schema.sObjectType.Order__c.fields.Forecast_Eligible__c.isUpdateable()) {
                throw new SecurityException('Insufficient permissions to update Orders');
            }
        
        // Query orders with their steps
        Map<Id, Order__c> ordersToUpdate = new Map<Id, Order__c>([
            SELECT Id, Overall_Status__c, Projected_Delivery_Date__c, Forecast_Eligible__c,
            (SELECT Id, Status__c, Target_End__c, Sequence__c, Is_Blocked__c
             FROM FulfillmentSteps__r
             ORDER BY Sequence__c ASC)
            FROM Order__c
            WHERE Id IN :orderIds
            WITH SECURITY_ENFORCED
        ]);
        
        for (Order__c order : ordersToUpdate.values()) {
            calculateOrderProjections(order);
        }
        try{
            update ordersToUpdate.values();
        }
        catch (Exception ex) {
            System.debug('An exception occurred: ' + ex.getMessage());
        }
        
        
    }
    
    /**
* Calculates projections for a single order based on its steps
*/
    private static void calculateOrderProjections(Order__c order) {
        List<FulfillmentStep__c> steps = order.FulfillmentSteps__r;
        
        if (steps.isEmpty()) {
            return;
        }
        
        // Calculate worst status
        order.Overall_Status__c = calculateWorstStatus(steps);
        
        // Find projected delivery date (last incomplete step's target end)
        Date projectedDate = null;
        for (Integer i = steps.size() - 1; i >= 0; i--) {
            if (steps[i].Status__c != 'Done') {
                projectedDate = steps[i].Target_End__c;
                break;
            }
        }
        
        // If all done, use the last step's date
        if (projectedDate == null && !steps.isEmpty()) {
            projectedDate = steps[steps.size() - 1].Target_End__c;
        }
        
        order.Projected_Delivery_Date__c = projectedDate;
        
        // Calculate forecast eligibility
        Boolean hasBlockedSteps = false;
        for (FulfillmentStep__c step : steps) {
            if (step.Is_Blocked__c) {
                hasBlockedSteps = true;
                break;
            }
        }
        
        Boolean within30Days = false;
        if (projectedDate != null) {
            Integer daysDiff = Date.today().daysBetween(projectedDate);
            within30Days = daysDiff >= 0 && daysDiff <= 30;
        }
        
        order.Forecast_Eligible__c = within30Days && !hasBlockedSteps;
    }
    
    // Calculate worst status
    private static String calculateWorstStatus(List<FulfillmentStep__c> steps) {
        Boolean hasBlocked = false;
        Boolean hasInProgress = false;
        Boolean hasNotStarted = false;
        Boolean allDone = true;
        
        for (FulfillmentStep__c step : steps) {
            if (step.Status__c == 'Blocked') hasBlocked = true;
            if (step.Status__c == 'In Progress') hasInProgress = true;
            if (step.Status__c == 'Not Started') hasNotStarted = true;
            if (step.Status__c != 'Done') allDone = false;
        }
        
        if (hasBlocked) return 'Blocked';
        if (hasInProgress) return 'In Progress';
        if (hasNotStarted) return 'Not Started';
        if (allDone) return 'Done';
        
        return 'Not Started';
    }
    
    /**
* Re-cascades dates for steps after sequence changes
*/
    public static void recascadeStepDates(Id orderId, List<FulfillmentStep__c> reorderedSteps) {
        if (reorderedSteps == null || reorderedSteps.isEmpty()) {
            return;
        }
        
        // Security check
        if (!Schema.sObjectType.FulfillmentStep__c.isUpdateable()) {
            throw new SecurityException('Insufficient permissions to update Fulfillment Steps');
        }
        
        Order__c order = [
            SELECT Opportunity__r.CloseDate
            FROM Order__c
            WHERE Id = :orderId
            WITH SECURITY_ENFORCED
            LIMIT 1
        ];
        
        Date currentStart = order.Opportunity__r.CloseDate;
        
        for (FulfillmentStep__c step : reorderedSteps) {
            integer duration = STEP_DURATIONS.containsKey(step.Name) ? 
                integer.valueof (STEP_DURATIONS.get(step.Name).Days__c) : 1;
            
            step.Target_Start__c = currentStart;
            step.Target_End__c = currentStart.addDays(duration - 1);
            
            currentStart = step.Target_End__c.addDays(1);
        }
        try{
            update reorderedSteps;
        }
        catch (Exception ex) {
            System.debug('An exception occurred: ' + ex.getMessage());
        }
        
        updateOrderProjections(new Set<Id>{orderId});
    }
}