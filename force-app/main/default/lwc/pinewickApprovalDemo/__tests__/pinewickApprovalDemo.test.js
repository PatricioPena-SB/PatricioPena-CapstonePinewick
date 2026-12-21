import { createElement } from 'lwc';
import PinewickApprovalDemo from 'c/pinewickApprovalDemo';

const flush = () => Promise.resolve();
const findButton = (element, name) => element.shadowRoot.querySelector(`lightning-button[data-action="${name}"]`);

function mount() {
    const element = createElement('c-pinewick-approval-demo', { is: PinewickApprovalDemo });
    document.body.appendChild(element);
    return element;
}

function selectScenario(element, value) {
    element.shadowRoot.querySelector('lightning-combobox').dispatchEvent(new CustomEvent('change', { detail: { value } }));
}

function selectException(element, checked) {
    const checkbox = element.shadowRoot.querySelector('lightning-input[data-field="exception"]');
    checkbox.checked = checked;
    checkbox.dispatchEvent(new CustomEvent('change'));
}

function decisionReason(element, value) {
    const input = element.shadowRoot.querySelector('lightning-textarea');
    input.value = value;
    input.dispatchEvent(new CustomEvent('change'));
}

afterEach(() => {
    while (document.body.firstChild) document.body.removeChild(document.body.firstChild);
});

describe('simulated approval flow', () => {
    it('routes a high value to simulated review and requires a decision reason', async () => {
        const el = mount();
        selectScenario(el, 'high');
        findButton(el, 'submit').click();
        await flush();
        expect(el.shadowRoot.textContent).toContain('c.PW15_Demo_Pending');
        expect(findButton(el, 'approve')).not.toBeNull();
        findButton(el, 'approve').click();
        await flush();
        expect(el.shadowRoot.textContent).toContain('c.PW15_Demo_ReasonRequired');
        expect(el.shadowRoot.textContent).toContain('c.PW15_Demo_Pending');
        decisionReason(el, 'Reviewed');
        findButton(el, 'approve').click();
        await flush();
        expect(el.shadowRoot.textContent).toContain('c.PW15_Demo_Approved');
        expect(el.shadowRoot.textContent).toContain('Reviewed');
        expect(findButton(el, 'approve')).toBeNull();
    });
    it('bypasses threshold review below and at the provisional boundary', async () => {
        const el = mount();
        selectScenario(el, 'low');
        findButton(el, 'submit').click();
        await flush();
        expect(el.shadowRoot.textContent).toContain('c.PW15_Demo_NoReview');
        expect(findButton(el, 'approve')).toBeNull();
        findButton(el, 'reset').click();
        await flush();
        selectScenario(el, 'boundary');
        findButton(el, 'submit').click();
        await flush();
        expect(el.shadowRoot.textContent).toContain('c.PW15_Demo_NoReview');
    });
    it('routes a low-value fee waiver to review and shows rejection', async () => {
        const el = mount();
        selectScenario(el, 'low');
        selectException(el, true);
        findButton(el, 'submit').click();
        await flush();
        expect(el.shadowRoot.textContent).toContain('c.PW15_Demo_Pending');
        decisionReason(el, 'Not justified');
        findButton(el, 'reject').click();
        await flush();
        expect(el.shadowRoot.textContent).toContain('c.PW15_Demo_Rejected');
        expect(el.shadowRoot.textContent).toContain('Not justified');
        expect(el.shadowRoot.textContent).not.toContain('c.PW15_Demo_ProposedFee');
        expect(el.shadowRoot.querySelector('lightning-formatted-number').value).toBe(270);
        expect(findButton(el, 'reject')).toBeNull();
    });
    it('applies the example waiver only after an approval with a non-blank reason', async () => {
        const el = mount();
        selectScenario(el, 'low');
        selectException(el, true);
        findButton(el, 'submit').click();
        await flush();
        expect(el.shadowRoot.querySelector('lightning-formatted-number').value).toBe(270);
        decisionReason(el, '   ');
        findButton(el, 'approve').click();
        await flush();
        expect(el.shadowRoot.textContent).toContain('c.PW15_Demo_ReasonRequired');
        expect(el.shadowRoot.querySelector('lightning-formatted-number').value).toBe(270);
        decisionReason(el, '  Approved for demo  ');
        findButton(el, 'approve').click();
        await flush();
        expect(el.shadowRoot.textContent).toContain('c.PW15_Demo_Approved');
        expect(el.shadowRoot.querySelector('lightning-formatted-number').value).toBe(0);
        expect(el.shadowRoot.textContent).toContain('Approved for demo');
        expect(el.shadowRoot.querySelector('lightning-formatted-date-time').value).toBeTruthy();
        expect(el.shadowRoot.textContent).not.toContain('c.PW15_Demo_ProposedFee');
    });
    it('clears the whole simulation when reset', async () => {
        const el = mount();
        selectScenario(el, 'high');
        findButton(el, 'submit').click();
        await flush();
        decisionReason(el, '  Decision  ');
        findButton(el, 'approve').click();
        await flush();
        findButton(el, 'reset').click();
        await flush();
        expect(findButton(el, 'submit')).not.toBeNull();
        expect(el.shadowRoot.textContent).not.toContain('Decision');
        expect(findButton(el, 'approve')).toBeNull();
    });
});
