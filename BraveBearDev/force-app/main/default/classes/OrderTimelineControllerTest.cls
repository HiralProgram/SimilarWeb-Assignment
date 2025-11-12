@isTest
private class OrderTimelineControllerTest {
    @TestSetup
    static void setupMetadata() {
        FulfillmentSteps__mdt packStep = (FulfillmentSteps__mdt) JSON.deserialize(
            '{"Label":"Pack","Sequence__c":1,"Days__c":1}', FulfillmentSteps__mdt.class);
        FulfillmentSteps__mdt shipStep = (FulfillmentSteps__mdt) JSON.deserialize(
            '{"Label":"Ship","Sequence__c":2,"Days__c":2}', FulfillmentSteps__mdt.class);
        FulfillmentSteps__mdt deliverStep = (FulfillmentSteps__mdt) JSON.deserialize(
            '{"Label":"Deliver","Sequence__c":3,"Days__c":2}', FulfillmentSteps__mdt.class);
         Opportunity opp = new Opportunity(
            Name = 'Test Opp',
            StageName = 'In Progress',
            CloseDate = Date.today(),
            Amount = 1000
        );
        insert opp;
           opportunity o=[select id, StageName,CloseDate from opportunity where id=:opp.id];
            o.StageName = 'Closed Won';
		update o; 

        Test.startTest();
        List<FulfillmentSteps__mdt> meta = new List<FulfillmentSteps__mdt>{ packStep, shipStep, deliverStep };
        System.debug('Mock metadata created: ' + meta);
        Test.stopTest();
    }    
    @isTest
    static void testGetOrderTimeline() {
      
        opportunity opp=[select id, StageName,CloseDate from opportunity limit 1];        
        Order__c order = [SELECT Id FROM Order__c WHERE Opportunity__c = :opp.Id];
        
        Test.startTest();
        OrderTimelineController.OrderTimelineData data = OrderTimelineController.getOrderTimeline(order.Id);
        Test.stopTest();
        
        System.assertNotEquals(null, data);
        System.assertEquals(3, data.steps.size());
        System.assertNotEquals(null, data.overallStatus);
    }
    
    @isTest
    static void testUpdateStepStatus() {
        
        opportunity opp=[select id,closeDate from opportunity limit 1];
        FulfillmentStep__c step = [
            SELECT Id, Status__c 
            FROM FulfillmentStep__c 
            WHERE Orders__c IN (SELECT Id FROM Order__c WHERE Opportunity__c = :opp.Id)
            LIMIT 1
        ];
        
        Test.startTest();
        OrderTimelineController.updateStepStatus(step.Id, 'In Progress');
        Test.stopTest();
        
        step = [SELECT Status__c FROM FulfillmentStep__c WHERE Id = :step.Id];
        System.assertEquals('In Progress', step.Status__c);
    }
    
    @isTest
    static void testResequenceSteps() {
        // Fetch order and steps
        Order__c order = [SELECT Id FROM Order__c LIMIT 1];
        List<FulfillmentStep__c> steps = [
            SELECT Id, Sequence__c 
            FROM FulfillmentStep__c 
            WHERE Orders__c = :order.Id 
            ORDER BY Sequence__c
        ];

        // New order: reverse current sequence
        List<Id> newOrder = new List<Id>{ steps[2].Id, steps[0].Id, steps[1].Id };

        Test.startTest();
        OrderTimelineController.resequenceSteps(order.Id, newOrder);
        Test.stopTest();

        // Verify new sequences
        List<FulfillmentStep__c> updatedSteps = [
            SELECT Id, Sequence__c 
            FROM FulfillmentStep__c 
            WHERE Orders__c = :order.Id
            ORDER BY Sequence__c
        ];

        System.assertEquals(newOrder[0], updatedSteps[0].Id, 'Step 1 should match new order');
        System.assertEquals(newOrder[1], updatedSteps[1].Id, 'Step 2 should match new order');
        System.assertEquals(newOrder[2], updatedSteps[2].Id, 'Step 3 should match new order');
    }
}