import { createElement } from 'lwc';
import PinewickBuyerReturn from 'c/pinewickBuyerReturn';
import getLines from '@salesforce/apex/PinewickBuyerReturns.getLines';
import previewFees from '@salesforce/apex/PinewickBuyerFeePreview.preview';

jest.mock('@salesforce/apex/PinewickBuyerReturns.getLines', () => ({ default: jest.fn() }), { virtual: true });
jest.mock('@salesforce/apex/PinewickBuyerFeePreview.preview', () => ({ default: jest.fn() }), { virtual: true });
const flush = () => Promise.resolve().then(() => Promise.resolve()).then(() => Promise.resolve());
function mount() {
    const element = createElement('c-pinewick-buyer-return', { is: PinewickBuyerReturn });
    element.recordId = 'order-one';
    document.body.appendChild(element);
    return element;
}
afterEach(() => {
    while (document.body.firstChild) document.body.removeChild(document.body.firstChild);
    jest.clearAllMocks();
});
describe('buyer return fee handoff', () => {
    it('keeps Dev lines blocked and passes only selections to the server', async () => {
        getLines.mockResolvedValue([{ lineKey: 'line-one', productName: 'Fixture', reason: 'ELIGIBLE', availableQuantity: 4, requiresBranchDropOff: false }]);
        previewFees.mockResolvedValue([{ lineId: 'line-one', label: 'Fixture', status: 'SOURCE_MISSING', amount: null }]);
        const element = mount(); await flush();
        const selector = element.shadowRoot.querySelector('c-pinewick-return-line-selector');
        expect(selector.lines[0].reason).toBe('INCOMPLETE');
        // The selector exposes unavailable quantities as null and disables input.
        expect(selector.lines[0].availableQuantity).toBeNull();
        expect(selector.shadowRoot.querySelector('lightning-input').disabled).toBe(true);
        // Synthetic event verifies the handoff; PP-14 cannot emit it in Dev yet.
        selector.dispatchEvent(new CustomEvent('selectionchange', { detail: { valid: true, selections: [
            { lineKey: 'line-one', quantity: 2, returnReason: 'OTHER', amount: '0.00', rate: 0 }
        ] } }));
        await flush();
        expect(previewFees).toHaveBeenCalledWith({ orderSummaryId: 'order-one', lineIds: ['line-one'], quantities: [2], reasonCodes: ['OTHER'] });
        expect(element.shadowRoot.querySelector('c-pinewick-restocking-preview').lines[0].status).toBe('SOURCE_MISSING');
    });
    it('clears a pending preview on invalid selection and ignores its late response', async () => {
        let resolvePreview;
        getLines.mockResolvedValue([{ lineKey: 'line-one', productName: 'Fixture' }]);
        previewFees.mockImplementation(() => new Promise((resolve) => { resolvePreview = resolve; }));
        const element = mount(); await flush();
        const selector = element.shadowRoot.querySelector('c-pinewick-return-line-selector');
        selector.dispatchEvent(new CustomEvent('selectionchange', { detail: { valid: true, selections: [{ lineKey: 'line-one', quantity: 1 }] } }));
        selector.dispatchEvent(new CustomEvent('selectionchange', { detail: { valid: false, selections: [] } }));
        resolvePreview([{ lineId: 'line-one', status: 'WAIVED', amount: '0.00' }]);
        await flush();
        expect(element.shadowRoot.querySelector('c-pinewick-restocking-preview').lines).toEqual([]);
    });
    it('shows review rather than an old amount when preview fails', async () => {
        getLines.mockResolvedValue([{ lineKey: 'line-one', productName: 'Fixture' }]);
        previewFees.mockRejectedValue(new Error('fixture failure'));
        const element = mount(); await flush();
        element.shadowRoot.querySelector('c-pinewick-return-line-selector').dispatchEvent(
            new CustomEvent('selectionchange', { detail: { valid: true, selections: [{ lineKey: 'line-one', quantity: 1 }] } }));
        await flush();
        expect(element.shadowRoot.querySelector('[role="alert"]')).not.toBeNull();
        expect(element.shadowRoot.querySelector('c-pinewick-restocking-preview').lines).toEqual([]);
    });
});
