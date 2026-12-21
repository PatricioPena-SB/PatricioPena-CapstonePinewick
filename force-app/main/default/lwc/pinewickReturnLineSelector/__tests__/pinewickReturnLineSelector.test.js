import { createElement } from 'lwc';
import PinewickReturnLineSelector from 'c/pinewickReturnLineSelector';

const flush = () => Promise.resolve();
const line = (lineKey, overrides = {}) => ({
    lineKey,
    productName: 'Sample product',
    reason: 'ELIGIBLE',
    availableQuantity: 5,
    requiresBranchDropOff: false,
    ...overrides
});

function make(lines, quantityMode = 'FRACTIONAL') {
    const element = createElement('c-pinewick-return-line-selector', { is: PinewickReturnLineSelector });
    element.quantityMode = quantityMode;
    element.lines = lines;
    document.body.appendChild(element);
    return element;
}

afterEach(() => {
    while (document.body.firstChild) document.body.removeChild(document.body.firstChild);
});

describe('pinewickReturnLineSelector', () => {
    it('disables excluded lines while rendering their reason and the distinct line keys', async () => {
        const element = make([line('line-A'), line('line-B', { reason: 'CUT_TO_LENGTH' }), line('line-C', { reason: 'SPECIAL_ORDER' })]);
        await flush();
        const rows = [...element.shadowRoot.querySelectorAll('[data-row]')];
        expect(rows).toHaveLength(3);
        expect(rows[0].textContent).toContain('line-A');
        expect(rows[1].textContent).toContain('line-B');
        expect(rows[2].textContent).toContain('line-C');
        expect(rows[0].querySelector('lightning-input').disabled).toBe(false);
        expect(rows[1].querySelector('lightning-input').disabled).toBe(true);
        expect(rows[2].querySelector('lightning-input').disabled).toBe(true);
        expect(rows[1].textContent).toContain('PW_Excluded_Cut');
        expect(rows[2].textContent).toContain('PW_Excluded_Special');
        expect(rows[1].textContent).not.toContain('PW14_Available_Quantity');
        expect(rows[2].textContent).not.toContain('PW14_Available_Quantity');
    });

    it('emits distinct partial selections and carries the hazmat branch flag', async () => {
        const element = make([line('line-A'), line('line-B', { availableQuantity: 3, requiresBranchDropOff: true })]);
        const handler = jest.fn();
        element.addEventListener('selectionchange', handler);
        await flush();
        let inputs = element.shadowRoot.querySelectorAll('lightning-input');
        inputs[0].value = '2';
        inputs[0].dispatchEvent(new CustomEvent('change'));
        await flush();
        inputs = element.shadowRoot.querySelectorAll('lightning-input');
        inputs[1].value = '1';
        inputs[1].dispatchEvent(new CustomEvent('change'));
        await flush();
        expect(handler.mock.calls.at(-1)[0].detail).toEqual({
            valid: true,
            selections: [
                { lineKey: 'line-A', quantity: 2, requiresBranchDropOff: false },
                { lineKey: 'line-B', quantity: 1, requiresBranchDropOff: true }
            ]
        });
    });

    it('fails closed for excessive and negative quantities, then clears a selection', async () => {
        const element = make([line('line-A')]);
        const handler = jest.fn();
        element.addEventListener('selectionchange', handler);
        await flush();
        const input = element.shadowRoot.querySelector('lightning-input');
        input.value = '6';
        input.dispatchEvent(new CustomEvent('change'));
        await flush();
        expect(handler.mock.calls.at(-1)[0].detail).toEqual({ valid: false, selections: [] });
        input.value = '-1';
        input.dispatchEvent(new CustomEvent('change'));
        await flush();
        expect(handler.mock.calls.at(-1)[0].detail).toEqual({ valid: false, selections: [] });
        input.value = '';
        input.dispatchEvent(new CustomEvent('change'));
        await flush();
        expect(handler.mock.calls.at(-1)[0].detail).toEqual({ valid: true, selections: [] });
    });

    it('disables unknown, duplicate or incomplete line data', async () => {
        const element = make([
            line('duplicate'), line('duplicate'),
            line('bad-reason', { reason: 'SOMETHING_ELSE' }),
            line('hazmat-unknown', { requiresBranchDropOff: null }),
            line('bad-quantity', { availableQuantity: null })
        ]);
        await flush();
        for (const input of element.shadowRoot.querySelectorAll('lightning-input')) expect(input.disabled).toBe(true);
    });

    it.each([
        ['untrimmed', [line(' line-A '), line('line-B')]],
        ['duplicate', [line('line-A'), line('line-A'), line('line-B')]],
        ['case-variant', [line('line-A'), line('LINE-A'), line('line-B')]],
        ['blank', [line(' '), line('line-B')]],
        ['missing', [null, line('line-B')]]
    ])('disables the entire batch for %s source identities', async (description, lines) => {
        const element = make(lines);
        const handler = jest.fn();
        element.addEventListener('selectionchange', handler);
        await flush();
        const inputs = [...element.shadowRoot.querySelectorAll('lightning-input')];
        expect(inputs).toHaveLength(lines.length);
        expect(inputs[0].disabled).toBe(true);
        expect(inputs[inputs.length - 1].disabled).toBe(true);
        expect(inputs.every((input) => input.disabled)).toBe(true);
        expect(element.shadowRoot.querySelector('[role="alert"]').textContent).toContain('PW14_Invalid_Line_Identity');
        inputs[inputs.length - 1].value = '1';
        inputs[inputs.length - 1].dispatchEvent(new CustomEvent('change'));
        await flush();
        expect(handler).not.toHaveBeenCalled();
    });

    it('explains an unconfirmed boundary-day policy', async () => {
        const element = make([line('line-A', { reason: 'BOUNDARY_UNCONFIRMED' })]);
        await flush();
        const row = element.shadowRoot.querySelector('[data-row]');
        expect(row.querySelector('lightning-input').disabled).toBe(true);
        expect(row.textContent).toContain('PW14_Boundary_Unconfirmed');
    });

    it('disables and explains an unconfirmed server quantity policy', async () => {
        const element = make([line('line-A', { reason: 'QUANTITY_UNCONFIRMED', availableQuantity: 0, requiresBranchDropOff: null })], 'WHOLE');
        await flush();
        const row = element.shadowRoot.querySelector('[data-row]');
        expect(row.querySelector('lightning-input').disabled).toBe(true);
        expect(row.textContent).toContain('PW14_Quantity_Policy_Unknown');
    });

    it('requires an explicit quantity mode and rejects unknown modes', async () => {
        const element = make([line('line-A')], null);
        await flush();
        expect(element.shadowRoot.querySelector('lightning-input').disabled).toBe(true);
        element.quantityMode = 'UNRECOGNIZED';
        await flush();
        expect(element.shadowRoot.querySelector('lightning-input').disabled).toBe(true);
    });

    it('allows only whole numbers in whole mode, and supports fractional mode explicitly', async () => {
        const element = make([line('line-A')], 'WHOLE');
        const handler = jest.fn();
        element.addEventListener('selectionchange', handler);
        await flush();
        let input = element.shadowRoot.querySelector('lightning-input');
        expect(input.step).toBe('1');
        input.value = '2.5';
        input.dispatchEvent(new CustomEvent('change'));
        await flush();
        expect(handler.mock.calls.at(-1)[0].detail).toEqual({ valid: false, selections: [] });
        expect(element.shadowRoot.textContent).toContain('PW14_Whole_Quantity_Required');
        input.value = '2';
        input.dispatchEvent(new CustomEvent('change'));
        await flush();
        expect(handler.mock.calls.at(-1)[0].detail.selections[0].quantity).toBe(2);
        element.quantityMode = 'FRACTIONAL';
        expect(handler.mock.calls.at(-1)[0].detail).toEqual({ valid: false, selections: [] });
        await flush();
        input = element.shadowRoot.querySelector('lightning-input');
        expect(input.step).toBe('any');
        input.value = '2.5';
        input.dispatchEvent(new CustomEvent('change'));
        await flush();
        expect(handler.mock.calls.at(-1)[0].detail.selections[0].quantity).toBe(2.5);
    });

    it('rejects stale events after the quantity policy changes', async () => {
        const element = make([line('line-A')], 'FRACTIONAL');
        const handler = jest.fn();
        element.addEventListener('selectionchange', handler);
        await flush();
        const oldInput = element.shadowRoot.querySelector('lightning-input');
        element.quantityMode = 'WHOLE';
        expect(handler.mock.calls.at(-1)[0].detail).toEqual({ valid: false, selections: [] });
        oldInput.value = '2.5';
        oldInput.dispatchEvent(new CustomEvent('change'));
        await flush();
        expect(handler.mock.calls.at(-1)[0].detail).toEqual({ valid: false, selections: [] });
    });

    it('disables keys that differ only by case until identity semantics are confirmed', async () => {
        const element = make([line('Line-A'), line('line-a')]);
        await flush();
        expect([...element.shadowRoot.querySelectorAll('lightning-input')].every((input) => input.disabled)).toBe(true);
    });

    it('ignores an old input event after the supplied order lines change', async () => {
        const element = make([line('line-A')]);
        const handler = jest.fn();
        element.addEventListener('selectionchange', handler);
        await flush();
        const oldInput = element.shadowRoot.querySelector('lightning-input');
        element.lines = [line('line-B')];
        expect(handler.mock.calls.at(-1)[0].detail).toEqual({ valid: false, selections: [] });
        oldInput.value = '2';
        oldInput.dispatchEvent(new CustomEvent('change'));
        await flush();
        expect(handler.mock.calls.at(-1)[0].detail).toEqual({ valid: false, selections: [] });
    });

    it('does not describe an unused defective tool as used', async () => {
        const element = make([line('tool', { reason: 'DEFECTIVE_POWER_TOOL' })]);
        await flush();
        const row = element.shadowRoot.querySelector('[data-row]');
        expect(row.querySelector('lightning-input').disabled).toBe(true);
        expect(row.textContent).toContain('PW14_Defective_Tool_Warranty');
        expect(row.textContent).not.toContain('PW_Used_Tool_Warranty');
    });

    it('clears stale selections when the parent replaces the supplied data', async () => {
        const element = make([line('line-A')]);
        const handler = jest.fn();
        element.addEventListener('selectionchange', handler);
        await flush();
        let input = element.shadowRoot.querySelector('lightning-input');
        input.value = '2';
        input.dispatchEvent(new CustomEvent('change'));
        await flush();
        element.lines = [line('line-B')];
        await flush();
        expect(handler.mock.calls.at(-1)[0].detail).toEqual({ valid: false, selections: [] });
        input = element.shadowRoot.querySelector('lightning-input');
        expect(input.value === '' || input.value === null || input.value === undefined).toBe(true);
        expect(element.shadowRoot.textContent).not.toContain('line-A');
        expect(element.shadowRoot.textContent).toContain('line-B');
    });
});
