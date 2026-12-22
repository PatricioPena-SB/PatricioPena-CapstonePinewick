import { LightningElement, api } from 'lwc';
import title from '@salesforce/label/c.PW20_Preview_Title';
import notice from '@salesforce/label/c.PW20_Preview_Notice';
import empty from '@salesforce/label/c.PW20_Preview_Empty';
import review from '@salesforce/label/c.PW20_Preview_Review';
import warranty from '@salesforce/label/c.PW20_Preview_Warranty';
import unknownLine from '@salesforce/label/c.PW20_Preview_Unknown_Line';
import total from '@salesforce/label/c.PW20_Preview_Total';

/**
 * Presentation only; not an authorization, policy or submission boundary.
 * The future trusted parent must supply distinct authorized lines and amounts
 * already calculated and rounded server-side. No fee is calculated here.
 * Contract: { lineId, label, status, amount }, with an exact two-decimal USD
 * amount string only when status is RESOLVED or WAIVED. Unknown inputs are
 * displayed as needing review. The parent must enforce every submission gate.
 */
export default class PinewickRestockingPreview extends LightningElement {
    labels = { title, notice, empty, review, warranty, unknownLine, total };
    _lines = [];

    // Sum only well-formed displayed line amounts in integer cents. This is a
    // presentation total, never a fee calculation or an authorization gate.
    get totalAmount() {
        const lines = this.displayLines;
        if (!lines.length || lines.some((line) => !line.showAmount)) return null;
        let cents = 0;
        for (const line of lines) {
            const [whole, fraction] = line.amount.split('.');
            cents += Number(whole) * 100 + Number(fraction);
            if (cents > 999999999999) return null;
        }
        return `${Math.floor(cents / 100)}.${String(cents % 100).padStart(2, '0')}`;
    }

    @api
    get lines() {
        return this._lines;
    }
    set lines(value) {
        this._lines = Array.isArray(value) ? value : [];
    }

    get hasLines() {
        return this._lines.length > 0;
    }

    get displayLines() {
        const counts = new Map();
        this._lines.forEach((line) => {
            const id = typeof line?.lineId === 'string' ? line.lineId.trim() : '';
            if (id) counts.set(id, (counts.get(id) || 0) + 1);
        });
        return this._lines.map((line, index) => {
            const id = typeof line?.lineId === 'string' ? line.lineId.trim() : '';
            const label = typeof line?.label === 'string' && line.label.trim() ? line.label : this.labels.unknownLine;
            const amount = line?.amount;
            // Conservative presentation limit, not a business policy. Larger
            // amounts need a verified exact-decimal rendering implementation.
            const validAmount = typeof amount === 'string' && /^(0|[1-9]\d{0,9})\.\d{2}$/.test(amount);
            const validId = Boolean(id) && counts.get(id) === 1;
            const showWarranty = validId && line?.status === 'WARRANTY_REQUIRED';
            const showAmount = validId && validAmount &&
                (line?.status === 'RESOLVED' || (line?.status === 'WAIVED' && amount === '0.00'));
            return {
                key: String(index), label, amount, showAmount, showWarranty,
                showReview: !showAmount && !showWarranty
            };
        });
    }
}
