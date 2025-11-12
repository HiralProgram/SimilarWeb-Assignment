# 🧾 Salesforce Order Fulfillment Solution — Online Merch Store

## 📘 Overview

This project implements a **lightweight Order Fulfillment system** for *Northwind Merch*, built entirely on Salesforce.  
When an **Opportunity** is marked **Closed Won**, the system automatically:

1. Creates an **Order__c** record linked to the Opportunity.  
2. Generates a default sequence of **FulfillmentStep__c** records (Pack → Ship → Deliver).  
3. Keeps Order projections — **Overall Status**, **Projected Delivery Date**, and **Forecast Eligibility** — up to date as fulfillment progresses.  
4. Provides a simple internal UI (LWC) for operations to manage step status, resequence steps, and visualize timelines.

---

## 🧩 Data Model

### **Custom Object: `Order__c`**
| Field | Type | Description |
|-------|------|-------------|
| Opportunity__c | Lookup(Opportunity) | Source opportunity |
| Overall_Status__c | Picklist | `Not Started`, `In Progress`, `Blocked`, `Done` |
| Projected_Delivery_Date__c | Date | Derived from last incomplete step |
| Forecast_Eligible__c | Checkbox | TRUE if delivery is within 30 days and not blocked |

---

### **Custom Object: `FulfillmentStep__c`**
| Field | Type | Description |
|-------|------|-------------|
| Order__c | Master-Detail (Order) | Parent Order |
| Name | Text | Step label (Pack, Ship, Deliver) |
| Sequence__c | Number | Step order |
| Status__c | Picklist | `Not Started`, `In Progress`, `Blocked`, `Done` |
| Target_Start__c | Date | Planned start date |
| Target_End__c | Date | Planned end date |
| Is_Blocked__c | Formula | `Status__c = 'Blocked'` |

---

### **Custom Metadata: `FulfillmentSteps__mdt`**
Stores default step names, durations, and sequence order for easy maintenance.

| Label | Sequence__c | Days__c |
|--------|-------------|---------|
| Pack | 1 | 1 |
| Ship | 2 | 2 |
| Deliver | 3 | 3 |

---

## ⚙️ Automation Design

### Entry Point
- ### Implementation Choice: Apex Trigger + Service Class (Domain/Service Pattern)

I implemented the solution using an **Apex trigger on Opportunity (after insert/update)** that invokes a dedicated 
**service class (`OrderFulfillmentService`)**. This aligns with the **Domain/Service Pattern**, which cleanly separates 
trigger logic from business logic.

#### Justification:
- **Bulk-Safe:** The trigger collects all eligible opportunities in a list and calls a single service method, ensuring it 
  handles bulk updates efficiently and respects governor limits.
- **Reusable & Testable:** The service class encapsulates all business logic (order creation, step generation, and 
  projections). It can be reused from other contexts like Flows or future automation without rewriting logic.
- **Maintainable:** The trigger remains lightweight (delegation-only), reducing complexity and following Apex best practices.
- **Extensible:** If new order creation rules or step types are introduced, only the service class needs updating, not the trigger.


### 📦 OrderFulfillmentService (Service Layer)

Handles all data generation and logic:
| Method | Purpose |
|---------|----------|
| `createOrdersForOpportunities(List<Opportunity>)` | Creates `Order__c` and default `FulfillmentStep__c` records. |
| `generateDefaultSteps(Id orderId, Date startDate)` | Builds sequential steps based on metadata. |
| `updateOrderProjections(Set<Id> orderIds)` | Updates `Overall_Status__c`, `Projected_Delivery_Date__c`, and `Forecast_Eligible__c`. |
| `recascadeStepDates(Id orderId, List<FulfillmentStep__c> reorderedSteps)` | Adjusts step dates when resequenced. |

**Error Handling:**
-  DML operations are enclosed in `try-catch` blocks.  


### 🧠 OrderTimelineController (Presentation Layer)

Exposes read/write Apex methods for UI and Flow access.

| Method | Description |
|---------|-------------|
| `getOrderTimeline(Id orderId)` | Returns overall order details and all steps (ordered). |
| `updateStepStatus(Id stepId, String newStatus)` | Updates a step’s status. |
| `resequenceSteps(Id orderId, List<Id> stepIdsInNewOrder)` | Updates sequence and re-cascades step dates. |

**Return Object:**
```apex
public class OrderTimelineData {
    @AuraEnabled public String overallStatus;
    @AuraEnabled public Date projectedDeliveryDate;
    @AuraEnabled public Boolean forecastEligible;
    @AuraEnabled public List<FulfillmentStep__c> steps;
}
