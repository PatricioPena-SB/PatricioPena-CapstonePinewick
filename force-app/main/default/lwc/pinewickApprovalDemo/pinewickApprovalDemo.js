import { LightningElement } from 'lwc';
import title from '@salesforce/label/c.PW15_Demo_Title';
import notice from '@salesforce/label/c.PW15_Demo_Notice';
import assumptions from '@salesforce/label/c.PW15_Demo_Assumptions';
import scenario from '@salesforce/label/c.PW15_Demo_Scenario';
import low from '@salesforce/label/c.PW15_Demo_Low';
import boundary from '@salesforce/label/c.PW15_Demo_Boundary';
import high from '@salesforce/label/c.PW15_Demo_High';
import exception from '@salesforce/label/c.PW15_Demo_Exception';
import baseFee from '@salesforce/label/c.PW15_Demo_BaseFee';
import proposedFee from '@salesforce/label/c.PW15_Demo_ProposedFee';
import effectiveFee from '@salesforce/label/c.PW15_Demo_EffectiveFee';
import submit from '@salesforce/label/c.PW15_Demo_Submit';
import buyerView from '@salesforce/label/c.PW15_Demo_BuyerView';
import status from '@salesforce/label/c.PW15_Demo_Status';
import pending from '@salesforce/label/c.PW15_Demo_Pending';
import approved from '@salesforce/label/c.PW15_Demo_Approved';
import rejected from '@salesforce/label/c.PW15_Demo_Rejected';
import noReview from '@salesforce/label/c.PW15_Demo_NoReview';
import reviewerView from '@salesforce/label/c.PW15_Demo_ReviewerView';
import reviewerNotice from '@salesforce/label/c.PW15_Demo_ReviewerNotice';
import reason from '@salesforce/label/c.PW15_Demo_Reason';
import reasonRequired from '@salesforce/label/c.PW15_Demo_ReasonRequired';
import approve from '@salesforce/label/c.PW15_Demo_Approve';
import reject from '@salesforce/label/c.PW15_Demo_Reject';
import decisionTime from '@salesforce/label/c.PW15_Demo_DecisionTime';
import reset from '@salesforce/label/c.PW15_Demo_Reset';

// Browser-only demo: no Apex, records, real authorization, submission or ERP call.
const VALUES = Object.freeze({ low: 1800, boundary: 2000, high: 2500 });
const DEMO_THRESHOLD = 2000;
const DEMO_FEE_PERCENT = 15;
export default class PinewickApprovalDemo extends LightningElement {
    labels = { title, notice, assumptions, scenario, low, boundary, high, exception, baseFee, proposedFee,
        effectiveFee, submit, buyerView, status, pending, approved, rejected, noReview, reviewerView,
        reviewerNotice, reason, reasonRequired, approve, reject, decisionTime, reset };
    scenario = 'high';
    exception = false;
    state = 'draft';
    reason = '';
    decidedAt;
    showReasonError = false;

    get options() {
        return [
            { label: this.labels.low, value: 'low' },
            { label: this.labels.boundary, value: 'boundary' },
            { label: this.labels.high, value: 'high' }
        ];
    }
    get isDraft() { return this.state === 'draft'; }
    get isSubmitted() { return !this.isDraft; }
    get isPending() { return this.state === 'pending'; }
    get isDecided() { return this.state === 'approved' || this.state === 'rejected'; }
    get statusLabel() {
        return { pending: this.labels.pending, approved: this.labels.approved,
            rejected: this.labels.rejected, noReview: this.labels.noReview }[this.state];
    }
    get baseFee() { return VALUES[this.scenario] * DEMO_FEE_PERCENT / 100; }
    get effectiveFee() { return this.exception && this.state === 'approved' ? 0 : this.baseFee; }
    get showProposedFee() { return this.exception && (this.isDraft || this.isPending); }
    handleScenario(event) {
        if (this.isDraft && Object.prototype.hasOwnProperty.call(VALUES, event.detail.value)) {
            this.scenario = event.detail.value;
        }
    }
    handleException(event) { if (this.isDraft) this.exception = event.target.checked; }
    handleReason(event) { if (this.isPending) { this.reason = event.target.value; this.showReasonError = false; } }
    handleSubmit() {
        if (!this.isDraft) return;
        // For demonstration only: the PIN-1 boundary option, not an agreed PP-15 policy.
        this.state = VALUES[this.scenario] > DEMO_THRESHOLD || this.exception ? 'pending' : 'noReview';
    }
    handleApprove() { this.decide('approved'); }
    handleReject() { this.decide('rejected'); }
    decide(nextState) {
        if (!this.isPending) return;
        const trimmed = this.reason.trim();
        if (!trimmed) { this.showReasonError = true; return; }
        this.reason = trimmed;
        this.decidedAt = new Date().toISOString();
        this.state = nextState;
    }
    handleReset() {
        this.scenario = 'high';
        this.exception = false;
        this.state = 'draft';
        this.reason = '';
        this.decidedAt = undefined;
        this.showReasonError = false;
    }
}
