import { LightningElement, api } from 'lwc';
import title from '@salesforce/label/c.PW14_Selector_Title';
import notice from '@salesforce/label/c.PW14_Selector_Notice';
import empty from '@salesforce/label/c.PW14_Selector_Empty';
import available from '@salesforce/label/c.PW14_Available_Quantity';
import invalidQuantity from '@salesforce/label/c.PW14_Invalid_Quantity';
import invalidIdentity from '@salesforce/label/c.PW14_Invalid_Line_Identity';
import wholeQuantity from '@salesforce/label/c.PW14_Whole_Quantity_Required';
import unknownQuantityPolicy from '@salesforce/label/c.PW14_Quantity_Policy_Unknown';
import noQuantity from '@salesforce/label/c.PW14_No_Quantity';
import lineIdentifier from '@salesforce/label/c.PW_Line_Identifier';
import requested from '@salesforce/label/c.PW_Requested_Quantity';
import eligible from '@salesforce/label/c.PW_Eligible_Result';
import incomplete from '@salesforce/label/c.PW_Incomplete_Review';
import boundaryUnconfirmed from '@salesforce/label/c.PW14_Boundary_Unconfirmed';
import expired from '@salesforce/label/c.PW_Expired';
import cut from '@salesforce/label/c.PW_Excluded_Cut';
import special from '@salesforce/label/c.PW_Excluded_Special';
import safety from '@salesforce/label/c.PW_Excluded_Safety';
import tool from '@salesforce/label/c.PW_Used_Tool_Warranty';
import defectiveTool from '@salesforce/label/c.PW14_Defective_Tool_Warranty';
import hazmat from '@salesforce/label/c.PW_Hazmat_Result';
import returnReason from '@salesforce/label/c.PW20_Return_Reason';
import overOrdered from '@salesforce/label/c.PW16_OverOrdered';
import wrongOrdered from '@salesforce/label/c.PW16_WrongOrdered';
import wrongShipped from '@salesforce/label/c.PW16_WrongShipped';
import damaged from '@salesforce/label/c.PW16_Damaged';
import defective from '@salesforce/label/c.PW16_Defective';
import changedMind from '@salesforce/label/c.PW16_ChangedMind';
import duplicateOrder from '@salesforce/label/c.PW16_DuplicateOrder';
import quality from '@salesforce/label/c.PW16_Quality';
import other from '@salesforce/label/c.PW16_Other';

const returnReasons = Object.freeze([
    { label: overOrdered, value: 'OVER_ORDERED' },
    { label: wrongOrdered, value: 'WRONG_ITEM_ORDERED' },
    { label: wrongShipped, value: 'WRONG_ITEM_SHIPPED' },
    { label: damaged, value: 'DAMAGED_IN_TRANSIT' },
    { label: defective, value: 'DEFECTIVE' },
    { label: changedMind, value: 'CHANGED_MIND' },
    { label: duplicateOrder, value: 'DUPLICATE_ORDER' },
    { label: quality, value: 'QUALITY_ISSUE' },
    { label: other, value: 'OTHER' }
]);

const reasonText = Object.freeze({
    INCOMPLETE: incomplete,
    BOUNDARY_UNCONFIRMED: boundaryUnconfirmed,
    QUANTITY_UNCONFIRMED: unknownQuantityPolicy,
    EXPIRED: expired,
    CUT_TO_LENGTH: cut,
    SPECIAL_ORDER: special,
    OPENED_SAFETY_GEAR: safety,
    USED_POWER_TOOL: tool,
    DEFECTIVE_POWER_TOOL: defectiveTool,
    NO_QUANTITY: noQuantity
});

// Display-only child: a trusted parent must supply evaluated lines and must
// independently authorize, re-evaluate and reserve them before submission.
export default class PinewickReturnLineSelector extends LightningElement {
    labels = { title, empty, available, invalidQuantity, invalidIdentity, lineIdentifier, requested, returnReason };
    returnReasons = returnReasons;
    @api noticeText = notice;
    rows = [];
    hasInvalidIdentities = false;
    generation = 0;
    _quantityMode = null;
    _sourceLines = [];

    // Caller must select a confirmed policy; an omitted or unknown mode disables selection.
    @api
    get quantityMode() {
        return this._quantityMode;
    }

    set quantityMode(value) {
        const next = value === 'WHOLE' || value === 'FRACTIONAL' ? value : null;
        if (next === this._quantityMode) return;
        this._quantityMode = next;
        this.applyLines(this._sourceLines);
    }

    get quantityStep() {
        return this._quantityMode === 'WHOLE' ? '1' : 'any';
    }

    get invalidQuantityMessage() {
        return this._quantityMode === 'WHOLE' ? wholeQuantity : invalidQuantity;
    }

    @api
    get lines() {
        return this.rows.map(({ lineKey, productName, reason, availableQuantity, requiresBranchDropOff }) =>
            ({ lineKey, productName, reason, availableQuantity, requiresBranchDropOff }));
    }

    set lines(value) {
        this.applyLines(value);
    }

    applyLines(value) {
        const source = Array.isArray(value) ? value.map((item) =>
            (item && typeof item === 'object' ? { ...item } : item)) : [];
        this._sourceLines = source;
        const generation = ++this.generation;
        const counts = new Map();
        // Conservative until the authoritative line identifier contract is known.
        source.forEach((item) => {
            const key = typeof item?.lineKey === 'string' ? item.lineKey.trim().toLowerCase() : '';
            if (key) counts.set(key, (counts.get(key) || 0) + 1);
        });
        // The server rejects the whole supplied batch if any source identity is
        // missing, whitespace-altered or ambiguous. Do not offer a selection
        // that its revalidation would reject for that reason.
        const invalidIdentities = source.some((item) => {
            if (typeof item?.lineKey !== 'string') return true;
            const trimmed = item.lineKey.trim();
            return !trimmed || item.lineKey !== trimmed || counts.get(trimmed.toLowerCase()) !== 1;
        });
        this.hasInvalidIdentities = invalidIdentities;
        this.rows = source.map((item, index) => {
            const lineKey = typeof item?.lineKey === 'string' ? item.lineKey.trim() : '';
            const amount = item?.availableQuantity;
            const hasValidAmount = typeof amount === 'number' && Number.isFinite(amount) && amount > 0;
            const good = !invalidIdentities && Boolean(this._quantityMode) && Boolean(lineKey) &&
                item?.reason === 'ELIGIBLE' && hasValidAmount &&
                typeof item?.requiresBranchDropOff === 'boolean';
            const message = good ? (item.requiresBranchDropOff ? hazmat : eligible) :
                (reasonText[item?.reason] || (invalidIdentities && item?.reason === 'ELIGIBLE' ? invalidIdentity :
                    (!this._quantityMode && item?.reason === 'ELIGIBLE' ? unknownQuantityPolicy : incomplete)));
            return {
                rowKey: `${generation}:${index}`, lineKey, productName: item?.productName || '',
                reason: item?.reason, availableQuantity: good ? amount : null,
                requiresBranchDropOff: item?.requiresBranchDropOff,
                disabled: !good, canChooseReason: good, rowClass: good ? 'line' : 'line line-disabled',
                message, quantity: '', returnReason: null, invalid: false
            };
        });
        // Previously emitted choices are no longer safe when the input changes.
        if (this.isConnected) this.emitSelection(false);
    }

    get hasLines() {
        return this.rows.length > 0;
    }

    handleQuantityChange(event) {
        const rowKey = event.target.dataset.rowKey;
        // A delayed event from an earlier input generation must never target a new line.
        if (!this.rows.some((row) => row.rowKey === rowKey && !row.disabled)) return;
        const raw = event.target.value;
        this.rows = this.rows.map((row) => {
            if (row.rowKey !== rowKey || row.disabled) return row;
            const quantity = raw === '' || raw === null || raw === undefined ? null : Number(raw);
            const invalid = quantity !== null &&
                (!Number.isFinite(quantity) || quantity < 0 || quantity > row.availableQuantity ||
                 (this._quantityMode === 'WHOLE' && !Number.isInteger(quantity)));
            return { ...row, quantity: raw, invalid };
        });
        this.emitSelection(!this.rows.some((row) => row.invalid));
    }

    handleReasonChange(event) {
        const rowKey = event.target.dataset.rowKey;
        const reason = event.detail.value;
        if (!this.rows.some((row) => row.rowKey === rowKey && !row.disabled)) return;
        const validReason = this.returnReasons.some((option) => option.value === reason) ? reason : null;
        this.rows = this.rows.map((row) => (row.rowKey === rowKey ? { ...row, returnReason: validReason } : row));
        this.emitSelection(!this.rows.some((row) => row.invalid));
    }

    emitSelection(valid) {
        const selections = valid ? this.rows
            .filter((row) => !row.disabled && Number(row.quantity) > 0)
            .map((row) => ({ lineKey: row.lineKey, quantity: Number(row.quantity),
                requiresBranchDropOff: row.requiresBranchDropOff,
                ...(row.returnReason ? { returnReason: row.returnReason } : {}) })) : [];
        this.dispatchEvent(new CustomEvent('selectionchange', { detail: { valid, selections } }));
    }
}