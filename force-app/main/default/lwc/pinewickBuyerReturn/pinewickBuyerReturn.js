import { LightningElement, api } from 'lwc';
import getLines from '@salesforce/apex/PinewickBuyerReturns.getLines';
import waiting from '@salesforce/label/c.PW14_Buyer_Waiting';
import loading from '@salesforce/label/c.PW14_Buyer_Loading';
import error from '@salesforce/label/c.PW14_Buyer_Load_Error';
import notice from '@salesforce/label/c.PW14_Buyer_Notice';

// Reads the selected order only. Submission remains disabled until trusted
// shipment facts, access, and atomic return accounting are integrated.
export default class PinewickBuyerReturn extends LightningElement {
    labels = { waiting, loading, error, notice };
    _recordId;
    lines;
    failed = false;
    generation = 0;

    @api get recordId() { return this._recordId; }
    set recordId(value) {
        if (value === this._recordId) return;
        this._recordId = value;
        if (this.isConnected) this.load();
    }
    connectedCallback() { this.load(); }
    disconnectedCallback() { this.generation++; }
    async load() {
        const generation = ++this.generation;
        this.lines = undefined;
        this.failed = false;
        if (!this._recordId) return;
        try {
            const result = await getLines({ orderSummaryId: this._recordId });
            if (!this.isConnected || generation !== this.generation) return;
            if (!Array.isArray(result)) throw new Error();
            // Refuse client-side selection until the entire submission path exists.
            this.lines = result.map((row) => ({ ...row, reason: 'INCOMPLETE', availableQuantity: 0, requiresBranchDropOff: null }));
        } catch (ignored) {
            if (this.isConnected && generation === this.generation) this.failed = true;
        }
    }
    get waiting() { return !this._recordId; }
    get loading() { return Boolean(this._recordId) && !this.lines && !this.failed; }
}
