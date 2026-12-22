import { LightningElement, wire } from 'lwc';
import getMyClaims from '@salesforce/apex/WarrantyClaimStatusController.getMyClaims';
import TITLE from '@salesforce/label/c.Warranty_Claim_Status_Title';
import STATUS from '@salesforce/label/c.Warranty_Submission_Status';
import CASE_REFERENCE from '@salesforce/label/c.Warranty_Submission_Case_Reference';
import SUBMITTED_DATE from '@salesforce/label/c.Warranty_Submitted_Date';
import SENT_DATE from '@salesforce/label/c.Manufacturer_Sent_Date';
import DECISION from '@salesforce/label/c.Manufacturer_Decision';
import DECISION_DETAIL from '@salesforce/label/c.Warranty_Claim_Status_Decision_Detail';
import NO_CLAIMS from '@salesforce/label/c.Warranty_Claim_Status_No_Claims';
import LOAD_ERROR from '@salesforce/label/c.Warranty_Claim_Status_Load_Error';

export default class WarrantyClaimStatus extends LightningElement {
    claims = [];
    isLoading = true;
    hasError = false;

    labels = {
        title: TITLE,
        status: STATUS,
        caseReference: CASE_REFERENCE,
        submittedDate: SUBMITTED_DATE,
        sentDate: SENT_DATE,
        decision: DECISION,
        decisionDetail: DECISION_DETAIL,
        noClaims: NO_CLAIMS,
        loadError: LOAD_ERROR
    };

    @wire(getMyClaims)
    wiredClaims({ data, error }) {
        if (data) {
            this.claims = data.map((claim) => ({
                id: claim.Id,
                caseNumber: claim.CaseNumber,
                status: claim.Warranty_Claim_Status__c,
                submittedDate: claim.Warranty_Submitted_Date__c,
                sentDate: claim.Manufacturer_Sent_Date__c,
                decision: claim.Manufacturer_Decision__c,
                decisionDetail: claim.Manufacturer_Decision_Detail__c,
                hasDecision: Boolean(claim.Manufacturer_Decision__c)
            }));
            this.hasError = false;
            this.isLoading = false;
        } else if (error) {
            this.claims = [];
            this.hasError = true;
            this.isLoading = false;
        }
    }

    get hasClaims() {
        return this.claims.length > 0;
    }
}
