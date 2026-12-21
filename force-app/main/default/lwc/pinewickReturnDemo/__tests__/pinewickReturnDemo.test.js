import { createElement } from 'lwc';
import PinewickReturnDemo from 'c/pinewickReturnDemo';
import sampleLines from '@salesforce/apex/PinewickReturnDemo.sampleLines';

jest.mock('@salesforce/apex/PinewickReturnDemo.sampleLines', () => ({ default: jest.fn() }), { virtual: true });
const flush = async () => { await Promise.resolve(); await Promise.resolve(); await Promise.resolve(); };
const rows = [{ lineKey: 'DEMO-1', productName: 'Sample', reason: 'ELIGIBLE', availableQuantity: 4, requiresBranchDropOff: false }];

afterEach(() => {
    while (document.body.firstChild) document.body.removeChild(document.body.firstChild);
    jest.clearAllMocks();
});

describe('pinewickReturnDemo', () => {
    it('loads synthetic lines into the existing selector and displays an explicit training notice', async () => {
        sampleLines.mockResolvedValue(rows);
        const element = createElement('c-pinewick-return-demo', { is: PinewickReturnDemo });
        document.body.appendChild(element);
        await flush();
        expect(sampleLines).toHaveBeenCalledTimes(1);
        const child = element.shadowRoot.querySelector('c-pinewick-return-line-selector');
        expect(child.lines).toEqual(rows);
        expect(child.quantityMode).toBe('WHOLE');
        expect(element.shadowRoot.textContent).toContain('PW14_Demo_Notice');
        expect(element.shadowRoot.querySelector('lightning-button')).toBeNull();
    });

    it('shows selections locally and removes them on an invalid event', async () => {
        sampleLines.mockResolvedValue(rows);
        const element = createElement('c-pinewick-return-demo', { is: PinewickReturnDemo });
        document.body.appendChild(element);
        await flush();
        const child = element.shadowRoot.querySelector('c-pinewick-return-line-selector');
        child.dispatchEvent(new CustomEvent('selectionchange', { detail: { valid: true, selections: [{ lineKey: 'DEMO-1', quantity: 2, requiresBranchDropOff: false }] } }));
        await flush();
        expect(element.shadowRoot.textContent).toContain('DEMO-1');
        expect(element.shadowRoot.textContent).toContain('2');
        child.dispatchEvent(new CustomEvent('selectionchange', { detail: { valid: false, selections: [] } }));
        await flush();
        expect(element.shadowRoot.querySelector('[data-selection]')).toBeNull();
    });

    it('propagates actual selector changes and clears invalid selections', async () => {
        sampleLines.mockResolvedValue([
            ...rows,
            { lineKey: 'DEMO-2', productName: 'Sample', reason: 'ELIGIBLE', availableQuantity: 3, requiresBranchDropOff: false },
            { lineKey: 'DEMO-3', productName: 'Sample cut', reason: 'CUT_TO_LENGTH', availableQuantity: 0, requiresBranchDropOff: null }
        ]);
        const element = createElement('c-pinewick-return-demo', { is: PinewickReturnDemo });
        document.body.appendChild(element);
        await flush();
        const child = element.shadowRoot.querySelector('c-pinewick-return-line-selector');
        const inputs = child.shadowRoot.querySelectorAll('lightning-input');
        expect(inputs).toHaveLength(3);
        expect(inputs[2].disabled).toBe(true);
        inputs[0].value = '2';
        inputs[0].dispatchEvent(new CustomEvent('change'));
        await flush();
        expect(element.shadowRoot.querySelector('[data-selection]').textContent).toContain('DEMO-1: 2');
        inputs[1].value = '4';
        inputs[1].dispatchEvent(new CustomEvent('change'));
        await flush();
        expect(element.shadowRoot.querySelector('[data-selection]')).toBeNull();
        expect(child.shadowRoot.querySelector('[role="alert"]')).not.toBeNull();
    });

    it('ignores a stale response from a previous connection', async () => {
        let resolveFirst;
        const first = new Promise((resolve) => { resolveFirst = resolve; });
        const newer = [{ lineKey: 'DEMO-NEW', productName: 'Newer', reason: 'ELIGIBLE', availableQuantity: 1, requiresBranchDropOff: false }];
        sampleLines.mockImplementationOnce(() => first).mockResolvedValueOnce(newer);
        const element = createElement('c-pinewick-return-demo', { is: PinewickReturnDemo });
        document.body.appendChild(element);
        document.body.removeChild(element);
        document.body.appendChild(element);
        await flush();
        expect(element.shadowRoot.querySelector('c-pinewick-return-line-selector').lines).toEqual(newer);
        resolveFirst(rows);
        await flush();
        expect(element.shadowRoot.querySelector('c-pinewick-return-line-selector').lines).toEqual(newer);
    });

    it('keeps loading when an earlier response arrives before the current request', async () => {
        let resolveFirst;
        let resolveSecond;
        const first = new Promise((resolve) => { resolveFirst = resolve; });
        const second = new Promise((resolve) => { resolveSecond = resolve; });
        const newer = [{ lineKey: 'DEMO-NEW', productName: 'Newer', reason: 'ELIGIBLE', availableQuantity: 1, requiresBranchDropOff: false }];
        sampleLines.mockImplementationOnce(() => first).mockImplementationOnce(() => second);
        const element = createElement('c-pinewick-return-demo', { is: PinewickReturnDemo });
        document.body.appendChild(element);
        document.body.removeChild(element);
        document.body.appendChild(element);
        resolveFirst(rows);
        await flush();
        expect(element.shadowRoot.querySelector('c-pinewick-return-line-selector')).toBeNull();
        expect(element.shadowRoot.querySelector('[role="status"]')).not.toBeNull();
        resolveSecond(newer);
        await flush();
        expect(element.shadowRoot.querySelector('c-pinewick-return-line-selector').lines).toEqual(newer);
    });

    it('ignores a stale failure after a later connection succeeds', async () => {
        let rejectFirst;
        const first = new Promise((resolve, reject) => { rejectFirst = reject; });
        sampleLines.mockImplementationOnce(() => first).mockResolvedValueOnce(rows);
        const element = createElement('c-pinewick-return-demo', { is: PinewickReturnDemo });
        document.body.appendChild(element);
        document.body.removeChild(element);
        document.body.appendChild(element);
        await flush();
        rejectFirst(new Error('obsolete failure'));
        await flush();
        expect(element.shadowRoot.querySelector('c-pinewick-return-line-selector').lines).toEqual(rows);
        expect(element.shadowRoot.querySelector('[role="alert"]')).toBeNull();
    });

    it('clears an old error when reconnecting and shows newly loaded lines', async () => {
        sampleLines.mockRejectedValueOnce(new Error('first failure')).mockResolvedValueOnce(rows);
        const element = createElement('c-pinewick-return-demo', { is: PinewickReturnDemo });
        document.body.appendChild(element);
        await flush();
        expect(element.shadowRoot.querySelector('[role="alert"]')).not.toBeNull();
        document.body.removeChild(element);
        document.body.appendChild(element);
        await flush();
        expect(element.shadowRoot.querySelector('[role="alert"]')).toBeNull();
        expect(element.shadowRoot.querySelector('c-pinewick-return-line-selector').lines).toEqual(rows);
    });

    it('captures synthetic conditions and clears selections while recalculating', async () => {
        let resolveRecalculation;
        sampleLines.mockResolvedValueOnce(rows).mockImplementationOnce(() => new Promise((resolve) => { resolveRecalculation = resolve; }));
        const element = createElement('c-pinewick-return-demo', { is: PinewickReturnDemo });
        document.body.appendChild(element);
        await flush();
        expect(sampleLines).toHaveBeenCalledWith({ safetyOpened: null, toolUsed: null, toolDefective: null });
        const child = element.shadowRoot.querySelector('c-pinewick-return-line-selector');
        child.dispatchEvent(new CustomEvent('selectionchange', { detail: { valid: true, selections: [{ lineKey: 'DEMO-1', quantity: 2 }] } }));
        await flush();
        const input = element.shadowRoot.querySelector('[data-condition="safetyOpened"]');
        input.dispatchEvent(new CustomEvent('change', { detail: { value: 'yes' } }));
        await flush();
        expect(sampleLines).toHaveBeenLastCalledWith({ safetyOpened: true, toolUsed: null, toolDefective: null });
        expect(element.shadowRoot.querySelector('[data-selection]')).toBeNull();
        expect(element.shadowRoot.querySelector('c-pinewick-return-line-selector')).toBeNull();
        resolveRecalculation(rows);
        await flush();
        expect(element.shadowRoot.querySelector('c-pinewick-return-line-selector').lines).toEqual(rows);
    });

    it('ignores a selection from the previous selector during condition recalculation', async () => {
        let resolveRecalculation;
        sampleLines.mockResolvedValueOnce(rows).mockImplementationOnce(() => new Promise((resolve) => { resolveRecalculation = resolve; }));
        const element = createElement('c-pinewick-return-demo', { is: PinewickReturnDemo });
        document.body.appendChild(element);
        await flush();
        const oldChild = element.shadowRoot.querySelector('c-pinewick-return-line-selector');
        const oldInput = oldChild.shadowRoot.querySelector('lightning-input');
        const condition = element.shadowRoot.querySelector('[data-condition="safetyOpened"]');
        condition.dispatchEvent(new CustomEvent('change', { detail: { value: 'yes' } }));
        // The old child is still mounted until LWC rerenders. A delayed input
        // event must not restore a selection cleared by loadSamples().
        oldInput.value = '2';
        oldInput.dispatchEvent(new CustomEvent('change'));
        await flush();
        expect(element.shadowRoot.querySelector('c-pinewick-return-line-selector')).toBeNull();
        resolveRecalculation([{ ...rows[0], reason: 'OPENED_SAFETY_GEAR', availableQuantity: 0, requiresBranchDropOff: null }]);
        await flush();
        expect(element.shadowRoot.querySelector('c-pinewick-return-line-selector')).not.toBeNull();
        expect(element.shadowRoot.querySelector('[data-selection]')).toBeNull();
    });

    it('ignores an out-of-order response after conditions change twice', async () => {
        let resolveOld;
        sampleLines.mockResolvedValueOnce(rows).mockImplementationOnce(() => new Promise((resolve) => { resolveOld = resolve; })).mockResolvedValueOnce([{ ...rows[0], lineKey: 'LATEST' }]);
        const element = createElement('c-pinewick-return-demo', { is: PinewickReturnDemo });
        document.body.appendChild(element);
        await flush();
        const input = element.shadowRoot.querySelector('[data-condition="toolUsed"]');
        input.dispatchEvent(new CustomEvent('change', { detail: { value: 'yes' } }));
        input.dispatchEvent(new CustomEvent('change', { detail: { value: 'no' } }));
        await flush();
        expect(sampleLines).toHaveBeenLastCalledWith({ safetyOpened: null, toolUsed: false, toolDefective: null });
        resolveOld(rows);
        await flush();
        expect(element.shadowRoot.querySelector('c-pinewick-return-line-selector').lines[0].lineKey).toBe('LATEST');
    });

    it('shows a safe error and no selector when sample loading fails', async () => {
        sampleLines.mockRejectedValue(new Error('private diagnostic'));
        const element = createElement('c-pinewick-return-demo', { is: PinewickReturnDemo });
        document.body.appendChild(element);
        await flush();
        expect(element.shadowRoot.textContent).toContain('PW14_Demo_Error');
        expect(element.shadowRoot.textContent).not.toContain('private diagnostic');
        expect(element.shadowRoot.querySelector('c-pinewick-return-line-selector')).toBeNull();
    });
});
