@IsTest
public with sharing class OrderFulfillmentService_Test {

    /**
     * Utility: Inject mock metadata using TestVisible setter
     */
    @TestSetup
    static void setupMetadata() {
          // Create a Closed Won Opportunity
        Opportunity opp = new Opportunity(
            Name = 'Test Opp',
            StageName = 'Prospecting',
            CloseDate = Date.today()
        );
        insert opp;
         Opportunity closeOpp = new Opportunity(
            Name = 'Test Opp',
            StageName = 'Closed Won',
            CloseDate = Date.today()
        );
        insert closeOpp;
        
        // Create mock metadata entries in memory (not in DB)
        // These are automatically available because static initializer runs first
        FulfillmentSteps__mdt packStep = (FulfillmentSteps__mdt) JSON.deserialize(
            '{"Label":"Pack","Sequence__c":1,"Days__c":1}', FulfillmentSteps__mdt.class);
        FulfillmentSteps__mdt shipStep = (FulfillmentSteps__mdt) JSON.deserialize(
            '{"Label":"Ship","Sequence__c":2,"Days__c":2}', FulfillmentSteps__mdt.class);
        FulfillmentSteps__mdt deliverStep = (FulfillmentSteps__mdt) JSON.deserialize(
            '{"Label":"Deliver","Sequence__c":3,"Days__c":2}', FulfillmentSteps__mdt.class);

        Test.startTest();
        List<FulfillmentSteps__mdt> meta = new List<FulfillmentSteps__mdt>{ packStep, shipStep, deliverStep };
        Test.stopTest();
    }

    @IsTest
    static void testCreateOrdersForOpportunities() {
      
		 opportunity opp=[select id, StageName,CloseDate from opportunity where stageName!='Closed Won'];
            opp.StageName = 'Closed Won';
	
        Test.startTest();
        update opp; // Fires trigger        
        Test.stopTest();

        // Verify Order creation
        List<Order__c> orders = [SELECT Id, Opportunity__c, Overall_Status__c FROM Order__c WHERE Opportunity__c = :opp.Id];
        System.assertEquals(1, orders.size(), 'Order should be created for Closed Won opportunity');
        System.assertEquals('Not Started', orders[0].Overall_Status__c, 'Initial status should be Not Started');

        // Verify Fulfillment steps
        List<FulfillmentStep__c> steps = [SELECT Name, Sequence__c, Target_Start__c, Target_End__c FROM FulfillmentStep__c WHERE Orders__c = :orders[0].Id ORDER BY Sequence__c];
        System.assert(steps.size() > 0, 'Fulfillment Steps should be generated');
        System.assertEquals('Pack', steps[0].Name);
    }

    @IsTest
    static void testUpdateOrderProjections() {
       
		 opportunity opp=[select id, StageName,CloseDate from opportunity where stageName='Closed Won'];
        Order__c order = new Order__c(Opportunity__c = opp.Id, Overall_Status__c = 'Not Started');
        insert order;

        FulfillmentStep__c step1 = new FulfillmentStep__c(
            Orders__c = order.Id,
            Name = 'Pack',
            Sequence__c = 1,
            Status__c = 'Not Started',
            Target_Start__c = Date.today(),
            Target_End__c = Date.today().addDays(1)
        );
        insert step1;

        Test.startTest();
        OrderFulfillmentService.updateOrderProjections(new Set<Id>{ order.Id });
        Test.stopTest();

        Order__c updatedOrder = [SELECT Projected_Delivery_Date__c FROM Order__c WHERE Id = :order.Id];
        System.assertNotEquals(null, updatedOrder.Projected_Delivery_Date__c, 'Projected date should be set');
    }

    @IsTest
    static void testRecascadeStepDates() {
        Opportunity opp = new Opportunity(Name='Opp Recascade', StageName='Closed Won', CloseDate=Date.today());
        insert opp;

        Order__c order = new Order__c(Opportunity__c = opp.Id, Overall_Status__c = 'Not Started');
        insert order;

        FulfillmentStep__c step1 = new FulfillmentStep__c(Orders__c = order.Id, Name = 'Pack', Sequence__c = 1, Status__c='Not Started', Target_Start__c = Date.today(), Target_End__c = Date.today());
        FulfillmentStep__c step2 = new FulfillmentStep__c(Orders__c = order.Id, Name = 'Ship', Sequence__c = 2, Status__c='Not Started', Target_Start__c = Date.today(), Target_End__c = Date.today());
        insert new List<FulfillmentStep__c>{ step1, step2 };

        List<FulfillmentStep__c> steps = [SELECT Id, Name, Target_Start__c, Target_End__c, Sequence__c FROM FulfillmentStep__c WHERE Orders__c = :order.Id ORDER BY Sequence__c];

        Test.startTest();
        OrderFulfillmentService.recascadeStepDates(order.Id, steps);
        Test.stopTest();

        steps = [SELECT Target_Start__c, Target_End__c FROM FulfillmentStep__c WHERE Orders__c = :order.Id ORDER BY Sequence__c];
        System.assert(steps[0].Target_End__c < steps[1].Target_Start__c, 'Steps should be recascaded sequentially');
    }
}