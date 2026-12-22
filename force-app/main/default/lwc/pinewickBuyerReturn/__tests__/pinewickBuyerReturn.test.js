import { createElement } from 'lwc';
import PinewickBuyerReturn from 'c/pinewickBuyerReturn';
import getLines from '@salesforce/apex/PinewickBuyerReturns.getLines';

jest.mock('@salesforce/apex/PinewickBuyerReturns.getLines', () => ({ default: jest.fn() }), { virtual: true });
const flush = async () => { await Promise.resolve(); await Promise.resolve(); await Promise.resolve(); };
afterEach(() => { while (document.body.firstChild) document.body.removeChild(document.body.firstChild); jest.clearAllMocks(); });

describe('pinewickBuyerReturn', () => {
    it('does not request or show an order until one is provided', async () => {
        const element = createElement('c-pinewick-buyer-return', { is: PinewickBuyerReturn });
        document.body.appendChild(element); await flush();
        expect(getLines).not.toHaveBeenCalled();
        expect(element.shadowRoot.textContent).toContain('PW14_Buyer_Waiting');
    });
    it('loads the chosen order but never enables selection before the integration exists', async () => {
        getLines.mockResolvedValue([{ lineKey:'line-1', productName:'Product', reason:'ELIGIBLE', availableQuantity:3, requiresBranchDropOff:false }]);
        const element = createElement('c-pinewick-buyer-return', { is: PinewickBuyerReturn });
        element.recordId = 'example-order'; document.body.appendChild(element); await flush();
        expect(getLines).toHaveBeenCalledWith({ orderSummaryId:'example-order' });
        const child = element.shadowRoot.querySelector('c-pinewick-return-line-selector');
        expect(child.lines[0].reason).toBe('INCOMPLETE');
        expect(child.shadowRoot.querySelector('lightning-input').disabled).toBe(true);
        expect(element.shadowRoot.querySelector('lightning-button')).toBeNull();
    });
    it('clears old data and ignores stale responses when the order changes', async () => {
        let resolveFirst;
        getLines.mockImplementationOnce(() => new Promise((resolve) => { resolveFirst = resolve; })).mockResolvedValueOnce([{ lineKey:'new-line', productName:'New' }]);
        const element = createElement('c-pinewick-buyer-return', { is: PinewickBuyerReturn });
        element.recordId = 'old'; document.body.appendChild(element);
        element.recordId = 'new'; await flush();
        resolveFirst([{ lineKey:'old-line', productName:'Old' }]); await flush();
        expect(element.shadowRoot.querySelector('c-pinewick-return-line-selector').lines[0].lineKey).toBe('new-line');
    });
    it('shows an error without exposing server details', async () => {
        getLines.mockRejectedValue(new Error('sensitive diagnostic'));
        const element = createElement('c-pinewick-buyer-return', { is: PinewickBuyerReturn });
        element.recordId = 'bad'; document.body.appendChild(element); await flush();
        expect(element.shadowRoot.querySelector('[role="alert"]').textContent).toContain('PW14_Buyer_Load_Error');
        expect(element.shadowRoot.textContent).not.toContain('sensitive diagnostic');
    });
});
