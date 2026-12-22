import { LightningElement, api, track } from 'lwc';
import getLines from '@salesforce/apex/PinewickWarrantyClaims.getLines';
import submitClaim from '@salesforce/apex/PinewickWarrantyClaims.submitClaim';
import title from '@salesforce/label/c.PP22_Claim_Title';
import waiting from '@salesforce/label/c.PP22_Waiting';
import loading from '@salesforce/label/c.PP22_Loading';
import submitting from '@salesforce/label/c.PP22_Submitting';
import loadError from '@salesforce/label/c.PP22_Load_Error';
import notice from '@salesforce/label/c.PP22_Notice';
import noLines from '@salesforce/label/c.PP22_No_Lines';
import startClaim from '@salesforce/label/c.PP22_Start_Claim';
import purchaseDate from '@salesforce/label/c.PP22_Purchase_Date';
import serialNumber from '@salesforce/label/c.PP22_Serial_Number';
import inServiceDate from '@salesforce/label/c.PP22_In_Service_Date';
import problem from '@salesforce/label/c.PP22_Problem';
import submitLabel from '@salesforce/label/c.PP22_Submit';
import submitError from '@salesforce/label/c.PP22_Submit_Error';
import priorSubmitError from '@salesforce/label/c.PP22_Prior_Submit_Error';
import success from '@salesforce/label/c.PP22_Success';
import uploadEvidence from '@salesforce/label/c.PP22_Upload_Evidence';
import uploadSuccess from '@salesforce/label/c.PP22_Upload_Success';
import reviewRequired from '@salesforce/label/c.PP22_Review_Required';

const labels = {
    title, waiting, loading, submitting, loadError, notice, noLines, startClaim,
    purchaseDate, serialNumber, inServiceDate, problem, submitLabel,
    submitError, priorSubmitError, success, uploadEvidence, uploadSuccess, reviewRequired
};

export default class PinewickWarrantyClaim extends LightningElement {
    _recordId;
    _orderSummaryId;

    @api get recordId() { return this._recordId; }
    set recordId(value) {
        if (value === this._recordId) return;
        this._recordId = value;
        this.handleOrderContextChange();
    }

    @api get orderSummaryId() { return this._orderSummaryId; }
    set orderSummaryId(value) {
        if (value === this._orderSummaryId) return;
        this._orderSummaryId = value;
        this.handleOrderContextChange();
    }

    labels = labels;
    lines = [];
    @track selectedLine;
    serialNumber = '';
    inServiceDate = '';
    problemDescription = '';
    submittedClaims = [];
    submissionErrors = [];
    loadingLines = false;
    failed = false;
    submissionFailed = false;
    submitting = false;
    submitted = false;
    requestGeneration = 0;

    get effectiveOrderId() {
        return this.orderSummaryId || this.recordId;
    }

    get waitingForOrder() {
        return !this.effectiveOrderId;
    }

    get showLoading() {
        return this.loadingLines && !this.failed;
    }

    get showLineList() {
        return !this.loadingLines && !this.failed && this.lines.length > 0 && !this.submitted;
    }

    get showClaimForm() {
        return Boolean(this.selectedLine) && !this.submitted;
    }

    get showEmpty() {
        return !this.loadingLines && !this.failed && this.lines.length === 0 && Boolean(this.effectiveOrderId) && !this.submitted;
    }

    get hasSubmittedClaims() {
        return this.submittedClaims.length > 0;
    }

    get hasSubmissionErrors() {
        return this.submissionErrors.length > 0;
    }

    get acceptedFormats() {
        return ['.jpg', '.jpeg', '.png', '.pdf'];
    }

    connectedCallback() {
        this.loadLines();
    }

    handleOrderContextChange() {
        if (!this.isConnected) return;
        this.submitted = false;
        this.submissionFailed = false;
        this.selectedLine = undefined;
        this.serialNumber = '';
        this.inServiceDate = '';
        this.problemDescription = '';
        this.loadLines();
    }

    async loadLines() {
        const generation = ++this.requestGeneration;
        this.lines = [];
        this.failed = false;
        if (!this.effectiveOrderId) {
            this.loadingLines = false;
            return;
        }
        this.loadingLines = true;
        try {
            const result = await getLines({ orderSummaryId: this.effectiveOrderId });
            if (!this.isConnected || generation !== this.requestGeneration) return;
            if (!Array.isArray(result)) throw new Error();
            this.lines = result;
        } catch {
            if (this.isConnected && generation === this.requestGeneration) this.failed = true;
        } finally {
            if (this.isConnected && generation === this.requestGeneration) this.loadingLines = false;
        }
    }

    handleSelectLine(event) {
        const target = event.currentTarget;
        const lineId = target.value || target.dataset.lineId || event.target.value || event.target.dataset.lineId;
        this.selectedLine = this.lines.find((line) => line.lineKey === lineId);
        this.serialNumber = '';
        this.inServiceDate = '';
        this.problemDescription = '';
    }

    handleInputChange(event) {
        const { name, value } = event.target;
        if (name === 'serialNumber') this.serialNumber = value;
        if (name === 'inServiceDate') this.inServiceDate = value;
        if (name === 'problemDescription') this.problemDescription = value;
    }

    @api async submitSelectedClaim() {
        const inputs = [...this.template.querySelectorAll('lightning-input, lightning-textarea')];
        const valid = inputs.reduce((allValid, input) => input.reportValidity() && allValid, true);
        if (!valid || !this.selectedLine || this.submitting) return;

        const orderSummaryId = this.effectiveOrderId;
        const orderItemSummaryId = this.selectedLine.lineKey;
        const productName = this.selectedLine.productName;
        const enteredSerial = this.serialNumber;
        const enteredServiceDate = this.inServiceDate;
        const reportedProblem = this.problemDescription;
        this.submitting = true;
        this.submissionFailed = false;
        try {
            const createdCaseId = await submitClaim({
                orderSummaryId,
                orderItemSummaryId,
                serialNumber: enteredSerial,
                inServiceDate: enteredServiceDate,
                problemDescription: reportedProblem
            });
            if (!this.isConnected) return;
            if (!createdCaseId) {
                this.recordSubmissionFailure(orderSummaryId, productName);
                return;
            }
            this.submittedClaims = [...this.submittedClaims, {
                caseId: createdCaseId,
                orderSummaryId,
                productName,
                uploaded: false
            }];
            this.submitted = orderSummaryId === this.effectiveOrderId;
        } catch {
            if (this.isConnected) this.recordSubmissionFailure(orderSummaryId, productName);
        } finally {
            if (this.isConnected) this.submitting = false;
        }
    }

    recordSubmissionFailure(orderSummaryId, productName) {
        if (orderSummaryId === this.effectiveOrderId) {
            this.submissionFailed = true;
            return;
        }
        this.submissionErrors = [...this.submissionErrors, { orderSummaryId, productName }];
    }

    handleUploadFinished(event) {
        const caseId = event.currentTarget.name;
        if (!caseId || !event.detail.files.length) return;
        this.submittedClaims = this.submittedClaims.map((claim) => {
            if (claim.caseId === caseId) return { ...claim, uploaded: true };
            return claim;
        });
    }
}
