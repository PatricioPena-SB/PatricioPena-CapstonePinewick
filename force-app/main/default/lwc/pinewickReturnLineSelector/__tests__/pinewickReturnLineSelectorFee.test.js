import { createElement } from 'lwc';
import Selector from 'c/pinewickReturnLineSelector';
const flush = () => Promise.resolve();
afterEach(() => { while (document.body.firstChild) document.body.removeChild(document.body.firstChild); });
it('emits the reason for each distinct selected line without a fee or price', async () => {
    const element = createElement('c-pinewick-return-line-selector', { is: Selector });
    element.quantityMode = 'WHOLE';
    element.lines = [
        { lineKey: 'line-A', productName: 'Fixture', reason: 'ELIGIBLE', availableQuantity: 3, requiresBranchDropOff: false },
        { lineKey: 'line-B', productName: 'Fixture', reason: 'ELIGIBLE', availableQuantity: 2, requiresBranchDropOff: true }
    ];
    const handler = jest.fn(); element.addEventListener('selectionchange', handler);
    document.body.appendChild(element); await flush();
    const quantities = element.shadowRoot.querySelectorAll('lightning-input');
    quantities[0].value = '2'; quantities[0].dispatchEvent(new CustomEvent('change'));
    quantities[1].value = '1'; quantities[1].dispatchEvent(new CustomEvent('change'));
    await flush();
    const reasons = element.shadowRoot.querySelectorAll('lightning-combobox');
    reasons[0].dispatchEvent(new CustomEvent('change', { detail: { value: 'OTHER' } }));
    reasons[1].dispatchEvent(new CustomEvent('change', { detail: { value: 'DAMAGED_IN_TRANSIT' } }));
    await flush();
    expect(handler.mock.calls.at(-1)[0].detail).toEqual({ valid: true, selections: [
        { lineKey: 'line-A', quantity: 2, requiresBranchDropOff: false, returnReason: 'OTHER' },
        { lineKey: 'line-B', quantity: 1, requiresBranchDropOff: true, returnReason: 'DAMAGED_IN_TRANSIT' }
    ] });
});
