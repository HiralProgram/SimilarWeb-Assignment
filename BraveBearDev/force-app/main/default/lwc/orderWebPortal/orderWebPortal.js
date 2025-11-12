import { LightningElement, api, wire, track } from 'lwc';
import { updateRecord } from 'lightning/uiRecordApi';
import { refreshApex } from '@salesforce/apex';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';
import getOrderTimeline from '@salesforce/apex/OrderTimelineController.getOrderTimeline';
import resequenceSteps from '@salesforce/apex/OrderTimelineController.resequenceSteps';
import STATUS_FIELD from '@salesforce/schema/FulfillmentStep__c.Status__c';
import ID_FIELD from '@salesforce/schema/FulfillmentStep__c.Id';

export default class orderWebPortal extends LightningElement {
    @api recordId;
    @track steps = [];
    overallStatus;
    projectedDeliveryDate;
    forecastEligible;
    wiredOrderResult;

    statusOptions = [
        { label: 'Not Started', value: 'Not Started' },
        { label: 'In Progress', value: 'In Progress' },
        { label: 'Blocked', value: 'Blocked' },
        { label: 'Done', value: 'Done' }
    ];

    @wire(getOrderTimeline, { orderId: '$recordId' })
    wiredOrder(result) {
        this.wiredOrderResult = result;
        if (result.data) {
            this.overallStatus = result.data.overallStatus;
            this.projectedDeliveryDate = result.data.projectedDeliveryDate;
            this.forecastEligible = result.data.forecastEligible;
            this.steps = result.data.steps.map((step, index) => ({
                ...step,
                index: index,
                isFirst: index === 0,
                isLast: index === result.data.steps.length - 1,
                formattedStartDate: this.formatDate(step.Target_Start__c),
                formattedEndDate: this.formatDate(step.Target_End__c)
            }));
        } else if (result.error) {
            this.showError('Error loading order timeline', result.error);
        }
    }

    get formattedDeliveryDate() {
        return this.formatDate(this.projectedDeliveryDate);
    }

    get forecastBadgeClass() {
        return this.forecastEligible 
            ? 'slds-badge slds-theme_success' 
            : 'slds-badge';
    }

    get forecastLabel() {
        return this.forecastEligible ? 'Forecast Eligible' : 'Not Forecast Eligible';
    }

    formatDate(dateValue) {
        if (!dateValue) return '';
        const date = new Date(dateValue);
        return date.toLocaleDateString('en-US', { 
            month: 'short', 
            day: 'numeric', 
            year: 'numeric' 
        });
    }

    handleStatusChange(event) {
        const stepId = event.target.dataset.stepId;
        const newStatus = event.detail.value;

        const fields = {};
        fields[ID_FIELD.fieldApiName] = stepId;
        fields[STATUS_FIELD.fieldApiName] = newStatus;

        const recordInput = { fields };

        updateRecord(recordInput)
            .then(() => {
                this.showSuccess('Status updated successfully');
                return refreshApex(this.wiredOrderResult);
            })
            .catch(error => {
                this.showError('Error updating status', error);
            });
    }

    handleMoveUp(event) {
        const index = parseInt(event.target.dataset.index);
        if (index > 0) {
            this.swapSteps(index, index - 1);
        }
    }

    handleMoveDown(event) {
        const index = parseInt(event.target.dataset.index);
        if (index < this.steps.length - 1) {
            this.swapSteps(index, index + 1);
        }
    }

    swapSteps(index1, index2) {
        const newSteps = [...this.steps];
        [newSteps[index1], newSteps[index2]] = [newSteps[index2], newSteps[index1]];
        
        const stepIds = newSteps.map(step => step.Id);

        // Still need Apex for complex resequencing logic with date cascade
        resequenceSteps({ orderId: this.recordId, stepIdsInNewOrder: stepIds })
            .then(() => {
                this.showSuccess('Steps reordered successfully');
                return refreshApex(this.wiredOrderResult);
            })
            .catch(error => {
                this.showError('Error reordering steps', error);
            });
    }

    showSuccess(message) {
        this.dispatchEvent(new ShowToastEvent({
            title: 'Success',
            message: message,
            variant: 'success'
        }));
    }

    showError(title, error) {
        let message = 'Unknown error';
        if (error && error.body && error.body.message) {
            message = error.body.message;
        } else if (error && error.message) {
            message = error.message;
        }

        this.dispatchEvent(new ShowToastEvent({
            title: title,
            message: message,
            variant: 'error',
            mode: 'sticky'
        }));
    }
}