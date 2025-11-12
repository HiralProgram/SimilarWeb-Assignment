public with sharing class OrderFulfillmentInvocable {
    
    @InvocableMethod(label='Create Orders for Closed Won Opportunities')
    public static void createOrders(List<Id> opportunityIds) {
        if (opportunityIds == null || opportunityIds.isEmpty()) {
            return;
        }
        
        List<Opportunity> opportunities = [
            SELECT Id, CloseDate
            FROM Opportunity
            WHERE Id IN :opportunityIds
            WITH SECURITY_ENFORCED
        ];
        
        OrderFulfillmentService.createOrdersForOpportunities(opportunities);
    }
}