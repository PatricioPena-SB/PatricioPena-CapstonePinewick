import { LightningElement, api } from 'lwc';
import getLines from '@salesforce/apex/PinewickBuyerReturns.getLines';
import previewFees from '@salesforce/apex/PinewickBuyerFeePreview.preview';
import previewReview from '@salesforce/label/c.PW20_Preview_Review';
import waiting from '@salesforce/label/c.PW14_Buyer_Waiting';
import loading from '@salesforce/label/c.PW14_Buyer_Loading';
import error from '@salesforce/label/c.PW14_Buyer_Load_Error';
import notice from '@salesforce/label/c.PW14_Buyer_Notice';

// Reads the selected order only. Submission remains disabled until trusted
// shipment facts, access, and atomic return accounting are integrated.
export default class PinewickBuyerReturn extends LightningElement {
    labels = { waiting, loading, error, notice, previewReview };
    _recordId;
    lines;
    failed = false;
    generation = 0;
    previewGeneration = 0;
    previewLines = [];
    previewFailed = false;

    @api get recordId() { return this._recordId; }
    set recordId(value) {
        if (value === this._recordId) return;
        this._recordId = value;
        if (this.isConnected) this.load();
    }
    connectedCallback() { this.load(); }
    disconnectedCallback() { this.generation++; this.previewGeneration++; }
    async load() {
        const generation = ++this.generation;
        this.previewGeneration++;
        this.previewLines = [];
        this.previewFailed = false;
        this.lines = undefined;
        this.failed = false;
        if (!this._recordId) return;
        try {
            const result = await getLines({ orderSummaryId: this._recordId });
            if (!this.isConnected || generation !== this.generation) return;
            if (!Array.isArray(result)) throw new Error();
            // Refuse client-side selection until the entire submission path exists.
            this.lines = result.map((row) => ({ ...row, reason: 'INCOMPLETE', availableQuantity: 0, requiresBranchDropOff: null }));
        } catch {
            if (this.isConnected && generation === this.generation) this.failed = true;
        }
    }
    async handleSelectionChange(event) {
        const generation = ++this.previewGeneration;
        this.previewLines = [];
        this.previewFailed = false;
        const selections = event.detail?.valid && Array.isArray(event.detail.selections) ? event.detail.selections : [];
        if (!this._recordId || !selections.length) return;
        try {
            const result = await previewFees({
                orderSummaryId: this._recordId,
                lineIds: selections.map((row) => row.lineKey),
                quantities: selections.map((row) => row.quantity),
                reasonCodes: selections.map((row) => row.returnReason || null)
            });
            if (!this.isConnected || generation !== this.previewGeneration) return;
            if (!Array.isArray(result)) throw new Error();
            this.previewLines = result;
        } catch {
            if (this.isConnected && generation === this.previewGeneration) this.previewFailed = true;
        }
    }
    get waiting() { return !this._recordId; }
    get loading() { return Boolean(this._recordId) && !this.lines && !this.failed; }
}