import { api, LightningElement } from 'lwc';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';
import { NavigationMixin } from 'lightning/navigation';
import getCaseState from '@salesforce/apex/WarrantySubmissionController.getCaseState';
import generateCsv from '@salesforce/apex/WarrantySubmissionController.generateCsv';
import recordManualSubmission from '@salesforce/apex/WarrantySubmissionController.recordManualSubmission';
import markSent from '@salesforce/apex/WarrantySubmissionController.markSent';
import recordDecision from '@salesforce/apex/WarrantySubmissionController.recordDecision';
import TITLE from '@salesforce/label/c.Warranty_Submission_Title';
import MANUFACTURER from '@salesforce/label/c.Warranty_Manufacturer';
import STATUS from '@salesforce/label/c.Warranty_Claim_Status';
import SUBMITTED_DATE from '@salesforce/label/c.Warranty_Submitted_Date';
import SENT_DATE from '@salesforce/label/c.Manufacturer_Sent_Date';
import DECISION from '@salesforce/label/c.Manufacturer_Decision';
import DECISION_DETAIL from '@salesforce/label/c.Warranty_Submission_Decision_Detail_Input';
import SUBMISSION_REFERENCE from '@salesforce/label/c.Warranty_Submission_Reference_Input';
import GENERATE_CSV from '@salesforce/label/c.Warranty_Submission_Generate';
import MANUAL_SUBMISSION from '@salesforce/label/c.Warranty_Submission_Manual';
import RECORD_SENT from '@salesforce/label/c.Warranty_Submission_Mark_Sent';
import SAVE_DECISION from '@salesforce/label/c.Warranty_Submission_Decision_Save';
import REPAIR from '@salesforce/label/c.Warranty_Submission_Repair';
import REPLACE from '@salesforce/label/c.Warranty_Submission_Replace';
import DENY from '@salesforce/label/c.Warranty_Submission_Deny';
import CSV_SAVED from '@salesforce/label/c.Warranty_Submission_Csv_Saved';
import MANUAL_RECORDED from '@salesforce/label/c.Warranty_Submission_Manual_Recorded';
import SENT_RECORDED from '@salesforce/label/c.Warranty_Submission_Sent_Recorded';
import DECISION_RECORDED from '@salesforce/label/c.Warranty_Submission_Decision_Recorded';
import ERROR_MESSAGE from '@salesforce/label/c.Warranty_Submission_Error';

export default class WarrantySubmissionPanel extends NavigationMixin(LightningElement) {
    @api recordId;

    claim;
    decisionValue = '';
    decisionDetailValue = '';
    submissionReferenceValue = '';
    isLoading = true;
    isBusy = false;

    labels = {
        title: TITLE,
        manufacturer: MANUFACTURER,
        status: STATUS,
        submittedDate: SUBMITTED_DATE,
        sentDate: SENT_DATE,
        decision: DECISION,
        decisionDetail: DECISION_DETAIL,
        submissionReference: SUBMISSION_REFERENCE,
        generateCsv: GENERATE_CSV,
        manualSubmission: MANUAL_SUBMISSION,
        recordSent: RECORD_SENT,
        saveDecision: SAVE_DECISION
    };

    connectedCallback() {
        this.loadCase();
    }

    get manufacturer() {
        return this.claim?.Warranty_Manufacturer__c || '';
    }

    get status() {
        return this.claim?.Warranty_Claim_Status__c || '';
    }

    get submittedDate() {
        return this.claim?.Warranty_Submitted_Date__c || '';
    }

    get sentDate() {
        return this.claim?.Manufacturer_Sent_Date__c || '';
    }

    get decisionOptions() {
        return [
            { label: REPAIR, value: 'Repair' },
            { label: REPLACE, value: 'Replace' },
            { label: DENY, value: 'Deny' }
        ];
    }

    get actionsDisabled() {
        return this.isLoading || this.isBusy || !this.recordId;
    }

    async loadCase() {
        this.isLoading = true;
        try {
            this.claim = await getCaseState({ recordId: this.recordId });
            this.decisionValue = this.claim?.Manufacturer_Decision__c || '';
            this.decisionDetailValue = this.claim?.Manufacturer_Decision_Detail__c || '';
            this.submissionReferenceValue = this.claim?.Manufacturer_Submission_Reference__c || '';
        } catch (error) {
            this.showToast(TITLE, ERROR_MESSAGE, 'error');
        } finally {
            this.isLoading = false;
        }
    }

    handleDecisionChange(event) {
        this.decisionValue = event.detail.value;
    }

    handleDecisionDetailChange(event) {
        this.decisionDetailValue = event.detail.value;
    }

    handleReferenceChange(event) {
        this.submissionReferenceValue = event.detail.value;
    }

    async handleGenerateCsv() {
        await this.runAction(async () => {
            const contentDocumentId = await generateCsv({ recordId: this.recordId });
            this.showToast(TITLE, CSV_SAVED, 'success');
            await this.loadCase();
            if (contentDocumentId) {
                this[NavigationMixin.Navigate]({
                    type: 'standard__namedPage',
                    attributes: { pageName: 'filePreview' },
                    state: { selectedRecordId: contentDocumentId }
                });
            }
        });
    }

    async handleManualSubmission() {
        await this.runAction(async () => {
            await recordManualSubmission({
                recordId: this.recordId,
                submissionReference: this.submissionReferenceValue
            });
            this.showToast(TITLE, MANUAL_RECORDED, 'success');
            await this.loadCase();
        });
    }

    async handleMarkSent() {
        await this.runAction(async () => {
            await markSent({
                recordId: this.recordId,
                submissionReference: this.submissionReferenceValue
            });
            this.showToast(TITLE, SENT_RECORDED, 'success');
            await this.loadCase();
        });
    }

    async handleSaveDecision() {
        await this.runAction(async () => {
            await recordDecision({
                recordId: this.recordId,
                decision: this.decisionValue,
                decisionDetail: this.decisionDetailValue
            });
            this.showToast(TITLE, DECISION_RECORDED, 'success');
            await this.loadCase();
        });
    }

    async runAction(action) {
        this.isBusy = true;
        try {
            await action();
        } catch (error) {
            this.showToast(TITLE, ERROR_MESSAGE, 'error');
        } finally {
            this.isBusy = false;
        }
    }

    showToast(title, message, variant) {
        this.dispatchEvent(new ShowToastEvent({ title, message, variant }));
    }
}
