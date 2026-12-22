import { createElement } from 'lwc';
import PinewickWarrantyClaim from 'c/pinewickWarrantyClaim';
import getLines from '@salesforce/apex/PinewickWarrantyClaims.getLines';
import submitClaim from '@salesforce/apex/PinewickWarrantyClaims.submitClaim';

jest.mock('@salesforce/apex/PinewickWarrantyClaims.getLines', () => ({ default: jest.fn() }), { virtual: true });
jest.mock('@salesforce/apex/PinewickWarrantyClaims.submitClaim', () => ({ default: jest.fn() }), { virtual: true });
const flush = async () => { await Promise.resolve(); await Promise.resolve(); await Promise.resolve(); };
const pumpLine = { lineKey: 'line-1', productName: 'Pump Model', productCode: 'P-1', purchaseDate: '2026-02-03', reviewRequired: true, reviewMessage: 'PP22_Review_Required' };
const newValveLine = { lineKey: 'new-line', productName: 'New valve', productCode: 'V-2', purchaseDate: '2026-02-01', reviewRequired: true, reviewMessage: 'Review' };

afterEach(() => {
    while (document.body.firstChild) document.body.removeChild(document.body.firstChild);
    jest.resetAllMocks();
});

describe('pinewickWarrantyClaim', () => {
    it('waits for an order context and does not query without one', async () => {
        const element = createElement('c-pinewick-warranty-claim', { is: PinewickWarrantyClaim });
        document.body.appendChild(element);
        await flush();
        expect(getLines).not.toHaveBeenCalled();
        expect(element.shadowRoot.textContent).toContain('PP22_Waiting');
    });

    it('loads shipped order context and displays the manual-review notice and claim action', async () => {
        getLines.mockResolvedValue([pumpLine]);
        const element = createElement('c-pinewick-warranty-claim', { is: PinewickWarrantyClaim });
        element.orderSummaryId = 'order-1';
        document.body.appendChild(element);
        await flush();
        expect(getLines).toHaveBeenCalledWith({ orderSummaryId: 'order-1' });
        expect(element.shadowRoot.textContent).toContain('Pump Model');
        expect(element.shadowRoot.textContent).toContain('P-1');
        expect(element.shadowRoot.textContent).toContain('2026-02-03');
        expect(element.shadowRoot.textContent).toContain('PP22_Review_Required');
        expect(element.shadowRoot.querySelector('lightning-button[data-line-id]').value).toBe('line-1');
        expect(element.shadowRoot.querySelector('lightning-file-upload')).toBeNull();
        expect(submitClaim).not.toHaveBeenCalled();
    });

    it('shows the empty state when the order has no shipped product lines', async () => {
        getLines.mockResolvedValue([]);
        const element = createElement('c-pinewick-warranty-claim', { is: PinewickWarrantyClaim });
        element.orderSummaryId = 'order-empty';
        document.body.appendChild(element);
        await flush();
        expect(getLines).toHaveBeenCalledWith({ orderSummaryId: 'order-empty' });
        expect(element.shadowRoot.textContent).toContain('PP22_No_Lines');
        expect(element.shadowRoot.querySelector('lightning-button')).toBeNull();
    });

    it('shows only the generic load message when the server rejects the request', async () => {
        getLines.mockRejectedValue(new Error('sensitive diagnostic'));
        const element = createElement('c-pinewick-warranty-claim', { is: PinewickWarrantyClaim });
        element.orderSummaryId = 'order-error';
        document.body.appendChild(element);
        await flush();
        expect(element.shadowRoot.textContent).toContain('PP22_Load_Error');
        expect(element.shadowRoot.textContent).not.toContain('sensitive diagnostic');
        expect(submitClaim).not.toHaveBeenCalled();
    });

    it('reloads when the order context changes and ignores a stale line response', async () => {
        let resolveOld;
        getLines.mockImplementationOnce(() => new Promise((resolve) => { resolveOld = resolve; }))
            .mockResolvedValueOnce([newValveLine]);
        const element = createElement('c-pinewick-warranty-claim', { is: PinewickWarrantyClaim });
        element.orderSummaryId = 'order-old';
        document.body.appendChild(element);
        await flush();
        expect(getLines).toHaveBeenCalledWith({ orderSummaryId: 'order-old' });
        expect(element.shadowRoot.textContent).toContain('PP22_Loading');
        element.orderSummaryId = 'order-new';
        await flush();
        resolveOld([{ ...pumpLine, productName: 'Old pump' }]);
        await flush();
        expect(getLines).toHaveBeenNthCalledWith(2, { orderSummaryId: 'order-new' });
        expect(element.shadowRoot.textContent).toContain('New valve');
        expect(element.shadowRoot.textContent).not.toContain('Old pump');
    });

    it('returns to the waiting state if the order context clears while loading', async () => {
        getLines.mockImplementation(() => new Promise(() => {}));
        const element = createElement('c-pinewick-warranty-claim', { is: PinewickWarrantyClaim });
        element.orderSummaryId = 'order-pending';
        document.body.appendChild(element);
        await flush();
        expect(element.shadowRoot.textContent).toContain('PP22_Loading');
        element.orderSummaryId = null;
        await flush();
        expect(element.shadowRoot.textContent).toContain('PP22_Waiting');
        expect(element.shadowRoot.textContent).not.toContain('PP22_Loading');
    });
});
