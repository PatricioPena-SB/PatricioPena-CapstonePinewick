import { createElement } from 'lwc';
import PinewickMockSubmission from 'c/pinewickMockSubmission';
import submitLines from '@salesforce/apex/PinewickMockSubmission.submitLines';
import findByKey from '@salesforce/apex/PinewickMockSubmission.findByKey';
import queueSimulatedResponse from '@salesforce/apex/PinewickMockSubmission.queueSimulatedResponse';
import listForRecovery from '@salesforce/apex/PinewickMockSubmission.listForRecovery';

jest.mock(
    '@salesforce/customPermission/Pinewick_Mock_Training_Access',
    () => ({ default: true }),
    { virtual: true }
);
jest.mock('@salesforce/apex/PinewickMockSubmission.submitLines', () => ({ default: jest.fn() }), { virtual: true });
jest.mock('@salesforce/apex/PinewickMockSubmission.findByKey', () => ({ default: jest.fn() }), { virtual: true });
jest.mock('@salesforce/apex/PinewickMockSubmission.queueSimulatedResponse', () => ({ default: jest.fn() }), { virtual: true });
jest.mock('@salesforce/apex/PinewickMockSubmission.listForRecovery', () => ({ default: jest.fn() }), { virtual: true });

const flushPromises = () => Promise.resolve().then(() => Promise.resolve());

const processingRequest = {
    Id: 'a01000000000001AAA',
    Correlation_Key__c: 'TRAINING-00000000000000000000000000000000',
    Status__c: 'Processing',
    Response_Queued__c: false,
    Request_Lines__r: []
};

function createComponent() {
    const element = createElement('c-pinewick-mock-submission', {
        is: PinewickMockSubmission
    });
    document.body.appendChild(element);
    return element;
}

function changeValue(element, selector, value, detail = { value }) {
    const input = element.shadowRoot.querySelector(selector);
    input.value = value;
    input.dispatchEvent(new CustomEvent('change', { detail }));
}

function prepareValidSubmission(element) {
    changeValue(element, '[data-name="account"]', 'SYNTHETIC-ACCOUNT-100');
    changeValue(element, '[data-name="order"]', 'SYNTHETIC-ORDER-100');
    const lineReferences = element.shadowRoot.querySelectorAll('[data-line-reference]');
    const quantities = element.shadowRoot.querySelectorAll('[data-field="quantity"]');
    const reasons = element.shadowRoot.querySelectorAll('[data-field="reason"]');
    lineReferences[0].value = 'SYNTHETIC-LINE-100';
    lineReferences[0].dispatchEvent(new CustomEvent('change', { detail: { value: 'SYNTHETIC-LINE-100' } }));
    lineReferences[1].value = 'SYNTHETIC-LINE-101';
    lineReferences[1].dispatchEvent(new CustomEvent('change', { detail: { value: 'SYNTHETIC-LINE-101' } }));
    quantities[0].value = 2;
    quantities[0].dispatchEvent(new CustomEvent('change', { detail: { value: '2' } }));
    quantities[1].value = 1;
    quantities[1].dispatchEvent(new CustomEvent('change', { detail: { value: '1' } }));
    reasons[0].dispatchEvent(new CustomEvent('change', { detail: { value: 'damaged in transit' } }));
    reasons[1].dispatchEvent(new CustomEvent('change', { detail: { value: 'defective' } }));
    const confirmation = element.shadowRoot.querySelector('[data-name="confirmed"]');
    confirmation.checked = true;
    confirmation.dispatchEvent(new CustomEvent('change', { detail: { checked: true, value: true } }));
}

describe('c-pinewick-mock-submission', () => {
    afterEach(() => {
        while (document.body.firstChild) {
            document.body.removeChild(document.body.firstChild);
        }
        jest.clearAllMocks();
        jest.useRealTimers();
    });

    it('starts with two lines and lets a user add a third distinct line', async () => {
        const element = createComponent();
        await flushPromises();

        expect(element.shadowRoot.querySelectorAll('[data-line-reference]')).toHaveLength(2);
        element.shadowRoot.querySelector('[data-add-line]').dispatchEvent(new CustomEvent('click'));
        await flushPromises();

        expect(element.shadowRoot.querySelectorAll('[data-line-reference]')).toHaveLength(3);
    });

    it('submits synthetic lines and shows the processing acknowledgement', async () => {
        submitLines.mockResolvedValue(processingRequest);
        const element = createComponent();
        await flushPromises();
        changeValue(element, '[data-name="account"]', 'SYNTHETIC-ACCOUNT-100');
        changeValue(element, '[data-name="order"]', 'SYNTHETIC-ORDER-100');
        const lineReferences = element.shadowRoot.querySelectorAll('[data-line-reference]');
        const quantities = element.shadowRoot.querySelectorAll('[data-field="quantity"]');
        const reasons = element.shadowRoot.querySelectorAll('[data-field="reason"]');
        lineReferences[0].value = 'SYNTHETIC-LINE-100';
        lineReferences[0].dispatchEvent(new CustomEvent('change', { detail: { value: 'SYNTHETIC-LINE-100' } }));
        lineReferences[1].value = 'SYNTHETIC-LINE-101';
        lineReferences[1].dispatchEvent(new CustomEvent('change', { detail: { value: 'SYNTHETIC-LINE-101' } }));
        quantities[0].value = 2;
        quantities[0].dispatchEvent(new CustomEvent('change', { detail: { value: '2' } }));
        quantities[1].value = 1;
        quantities[1].dispatchEvent(new CustomEvent('change', { detail: { value: '1' } }));
        reasons[0].dispatchEvent(new CustomEvent('change', { detail: { value: 'damaged in transit' } }));
        reasons[1].dispatchEvent(new CustomEvent('change', { detail: { value: 'defective' } }));
        const confirmation = element.shadowRoot.querySelector('[data-name="confirmed"]');
        confirmation.checked = true;
        confirmation.dispatchEvent(new CustomEvent('change', { detail: { checked: true, value: true } }));
        await flushPromises();
        for (const input of element.shadowRoot.querySelectorAll('[data-submit]')) {
            input.reportValidity = jest.fn();
            input.checkValidity = jest.fn(() => true);
        }

        element.shadowRoot.querySelector('[data-submit-request]').dispatchEvent(new CustomEvent('click'));
        await flushPromises();

        expect(submitLines).toHaveBeenCalledTimes(1);
        const submitted = submitLines.mock.calls[0][0];
        expect(submitted.correlationKey).toMatch(/^TRAINING-[A-F0-9]{32}$/);
        expect(submitted.accountRef).toBe('SYNTHETIC-ACCOUNT-100');
        expect(JSON.parse(submitted.linesJson)).toEqual([
            { lineReference: 'SYNTHETIC-LINE-100', quantity: 2, reason: 'damaged in transit' },
            { lineReference: 'SYNTHETIC-LINE-101', quantity: 1, reason: 'defective' }
        ]);
        expect(element.shadowRoot.textContent).toContain('Processing');
    });

    it('reuses the generated training key when retrying after a submit error', async () => {
        submitLines.mockRejectedValueOnce(new Error('temporary failure'));
        submitLines.mockResolvedValueOnce(processingRequest);
        const element = createComponent();
        await flushPromises();
        prepareValidSubmission(element);
        await flushPromises();
        for (const input of element.shadowRoot.querySelectorAll('[data-submit]')) {
            input.reportValidity = jest.fn();
            input.checkValidity = jest.fn(() => true);
        }
        const submitButton = element.shadowRoot.querySelector('[data-submit-request]');

        submitButton.dispatchEvent(new CustomEvent('click'));
        await flushPromises();
        const firstKey = submitLines.mock.calls[0][0].correlationKey;
        expect(element.shadowRoot.querySelector('[data-name="key"]').value).toBe(firstKey);
        expect(element.shadowRoot.textContent).toContain('c.PW16_Error');

        submitButton.dispatchEvent(new CustomEvent('click'));
        await flushPromises();
        expect(submitLines).toHaveBeenCalledTimes(2);
        expect(submitLines.mock.calls[1][0].correlationKey).toBe(firstKey);
    });

    it('polls queued mock responses and replaces Processing when the worker finishes', async () => {
        jest.useFakeTimers();
        const queuedRequest = { ...processingRequest, Response_Queued__c: true };
        const issuedRequest = { ...queuedRequest, Status__c: 'Issued', Response_Queued__c: false, Mock_RMA__c: 'SIMULATED-000000000000001' };
        findByKey.mockResolvedValue(processingRequest);
        queueSimulatedResponse.mockResolvedValue(queuedRequest);
        const element = createComponent();
        await flushPromises();

        changeValue(element, '[data-name="key"]', 'TRAINING-00000000000000000000000000000000');
        element.shadowRoot.querySelector('lightning-button').dispatchEvent(new CustomEvent('click'));
        await flushPromises();
        element.shadowRoot.querySelector('[data-outcome]').dispatchEvent(new CustomEvent('change', { detail: { value: 'issued' } }));
        await flushPromises();
        findByKey.mockResolvedValueOnce(issuedRequest);
        element.shadowRoot.querySelector('[data-apply-outcome]').dispatchEvent(new CustomEvent('click'));
        await flushPromises();

        expect(queueSimulatedResponse).toHaveBeenCalledWith({ requestId: processingRequest.Id, outcome: 'issued' });
        expect(element.shadowRoot.querySelector('[data-refresh-status]')).not.toBeNull();
        await jest.advanceTimersByTimeAsync(1000);
        await flushPromises();

        expect(element.shadowRoot.textContent).toContain('Issued');
        expect(element.shadowRoot.textContent).toContain('SIMULATED-000000000000001');
        expect(element.shadowRoot.querySelector('[data-refresh-status]')).toBeNull();
    });

    it('ignores a queued-status response after the lookup key changes', async () => {
        jest.useFakeTimers();
        const pendingRequest = { ...processingRequest, Response_Queued__c: true };
        let resolvePendingPoll;
        const pendingPoll = new Promise(resolve => {
            resolvePendingPoll = resolve;
        });
        findByKey.mockResolvedValueOnce(pendingRequest);
        const element = createComponent();
        await flushPromises();

        changeValue(element, '[data-name="key"]', 'TRAINING-00000000000000000000000000000000');
        element.shadowRoot.querySelector('lightning-button').dispatchEvent(new CustomEvent('click'));
        await flushPromises();
        findByKey.mockReturnValueOnce(pendingPoll);
        jest.advanceTimersByTime(1000);
        await flushPromises();

        expect(
            [...element.shadowRoot.querySelectorAll('lightning-input, lightning-combobox')].every((input) => input.disabled)
        ).toBe(true);
        changeValue(element, '[data-name="key"]', 'different-request');
        resolvePendingPoll({
            ...pendingRequest,
            Status__c: 'Issued',
            Response_Queued__c: false,
            Mock_RMA__c: 'STALE-REQUEST-RMA'
        });
        await flushPromises();

        expect(element.shadowRoot.textContent).not.toContain('STALE-REQUEST-RMA');
        expect(element.shadowRoot.textContent).not.toContain('Issued');
        expect(element.shadowRoot.querySelector('[data-refresh-status]')).toBeNull();
    });

    it('ignores a lookup response when the key changes before the lookup completes', async () => {
        let resolveLookup;
        const pendingLookup = new Promise(resolve => {
            resolveLookup = resolve;
        });
        findByKey.mockReturnValueOnce(pendingLookup);
        const element = createComponent();
        await flushPromises();

        changeValue(element, '[data-name="key"]', 'TRAINING-00000000000000000000000000000000');
        element.shadowRoot.querySelector('lightning-button').dispatchEvent(new CustomEvent('click'));
        await flushPromises();
        changeValue(element, '[data-name="key"]', 'new-key');
        resolveLookup({ ...processingRequest, Correlation_Key__c: 'old-key', Status__c: 'Issued', Mock_RMA__c: 'STALE-LOOKUP-RMA' });
        await flushPromises();

        expect(element.shadowRoot.textContent).not.toContain('STALE-LOOKUP-RMA');
        expect(element.shadowRoot.querySelector('[aria-live="polite"]')).toBeNull();
    });

    it('ignores a submission response when the key changes before it completes', async () => {
        let resolveSubmission;
        const pendingSubmission = new Promise(resolve => {
            resolveSubmission = resolve;
        });
        submitLines.mockReturnValueOnce(pendingSubmission);
        const element = createComponent();
        await flushPromises();

        prepareValidSubmission(element);
        await flushPromises();
        for (const input of element.shadowRoot.querySelectorAll('[data-submit]')) {
            input.reportValidity = jest.fn();
            input.checkValidity = jest.fn(() => true);
        }
        element.shadowRoot.querySelector('[data-submit-request]').dispatchEvent(new CustomEvent('click'));
        await flushPromises();

        expect(submitLines).toHaveBeenCalledTimes(1);
        expect(element.shadowRoot.querySelector('[data-name="key"]').disabled).toBe(true);
        expect(element.shadowRoot.querySelector('[data-name="account"]').disabled).toBe(true);
        expect(element.shadowRoot.querySelector('[data-name="order"]').disabled).toBe(true);
        expect(element.shadowRoot.querySelector('[data-line-reference]').disabled).toBe(true);
        expect(element.shadowRoot.querySelector('[data-name="confirmed"]').disabled).toBe(true);
        changeValue(element, '[data-name="key"]', 'new-submit-key');
        resolveSubmission({ ...processingRequest, Correlation_Key__c: 'old-submit-key' });
        await flushPromises();

        expect(element.shadowRoot.querySelector('[aria-live="polite"]')).toBeNull();
    });

    it('ignores a queued-response result when the key changes before it completes', async () => {
        let resolveQueuedResponse;
        const pendingQueuedResponse = new Promise(resolve => {
            resolveQueuedResponse = resolve;
        });
        findByKey.mockResolvedValueOnce(processingRequest);
        queueSimulatedResponse.mockReturnValueOnce(pendingQueuedResponse);
        const element = createComponent();
        await flushPromises();

        changeValue(element, '[data-name="key"]', 'TRAINING-00000000000000000000000000000000');
        element.shadowRoot.querySelector('lightning-button').dispatchEvent(new CustomEvent('click'));
        await flushPromises();
        changeValue(element, '[data-name="outcome"]', 'issued');
        element.shadowRoot.querySelector('[data-apply-outcome]').dispatchEvent(new CustomEvent('click'));
        await flushPromises();

        changeValue(element, '[data-name="key"]', 'new-outcome-key');
        resolveQueuedResponse({ ...processingRequest, Response_Queued__c: true });
        await flushPromises();

        expect(element.shadowRoot.querySelector('[aria-live="polite"]')).toBeNull();
    });

    it('ignores an in-flight lookup after the component disconnects', async () => {
        jest.useFakeTimers();
        let resolveLookup;
        const pendingLookup = new Promise(resolve => {
            resolveLookup = resolve;
        });
        findByKey.mockReturnValueOnce(pendingLookup);
        const element = createComponent();
        await flushPromises();

        changeValue(element, '[data-name="key"]', 'TRAINING-00000000000000000000000000000000');
        element.shadowRoot.querySelector('lightning-button').dispatchEvent(new CustomEvent('click'));
        await flushPromises();
        document.body.removeChild(element);
        resolveLookup({ ...processingRequest, Response_Queued__c: true });
        await flushPromises();
        jest.advanceTimersByTime(1000);
        await flushPromises();

        expect(findByKey).toHaveBeenCalledTimes(1);
        expect(element.shadowRoot.querySelector('[aria-live="polite"]')).toBeNull();
    });

    it('ignores an in-flight submission after the component disconnects', async () => {
        let resolveSubmission;
        const pendingSubmission = new Promise(resolve => {
            resolveSubmission = resolve;
        });
        submitLines.mockReturnValueOnce(pendingSubmission);
        const element = createComponent();
        await flushPromises();

        changeValue(element, '[data-name="key"]', 'TRAINING-00000000000000000000000000000000');
        changeValue(element, '[data-name="account"]', 'SYNTHETIC-ACCOUNT-100');
        changeValue(element, '[data-name="order"]', 'SYNTHETIC-ORDER-100');
        const confirmation = element.shadowRoot.querySelector('[data-name="confirmed"]');
        confirmation.checked = true;
        confirmation.dispatchEvent(new CustomEvent('change', { detail: { checked: true } }));
        for (const input of element.shadowRoot.querySelectorAll('[data-submit]')) {
            input.reportValidity = jest.fn();
            input.checkValidity = jest.fn(() => true);
        }
        element.shadowRoot.querySelector('[data-submit-request]').dispatchEvent(new CustomEvent('click'));
        await flushPromises();
        document.body.removeChild(element);
        resolveSubmission({ ...processingRequest, Correlation_Key__c: 'disconnect-submit-key' });
        await flushPromises();

        expect(element.shadowRoot.querySelector('[aria-live="polite"]')).toBeNull();
    });

    it('ignores an in-flight simulated outcome after the component disconnects', async () => {
        jest.useFakeTimers();
        let resolveQueuedResponse;
        const pendingQueuedResponse = new Promise(resolve => {
            resolveQueuedResponse = resolve;
        });
        findByKey.mockResolvedValueOnce(processingRequest);
        queueSimulatedResponse.mockReturnValueOnce(pendingQueuedResponse);
        const element = createComponent();
        await flushPromises();

        changeValue(element, '[data-name="key"]', 'TRAINING-00000000000000000000000000000000');
        element.shadowRoot.querySelector('lightning-button').dispatchEvent(new CustomEvent('click'));
        await flushPromises();
        changeValue(element, '[data-name="outcome"]', 'issued');
        element.shadowRoot.querySelector('[data-apply-outcome]').dispatchEvent(new CustomEvent('click'));
        await flushPromises();
        document.body.removeChild(element);
        resolveQueuedResponse({ ...processingRequest, Response_Queued__c: true });
        await flushPromises();
        jest.advanceTimersByTime(1000);
        await flushPromises();

        expect(findByKey).toHaveBeenCalledTimes(1);
        expect(element.shadowRoot.querySelector('[data-refresh-status]')).toBeNull();
        expect(element.shadowRoot.textContent).not.toContain('c.PW16_StillProcessing');
    });

    it('shows recovery failure and queued requests that need stale-job review', async () => {
        listForRecovery.mockResolvedValue([
            {
                Id: 'a01000000000002AAA',
                Correlation_Key__c: 'recovery-key',
                Status__c: 'Rejected',
                Failure_Summary__c: 'Simulated rejection',
                Next_Action__c: 'Review this training request',
                LastModifiedDate: '2026-12-21T19:00:00.000Z'
            },
            {
                Id: 'a01000000000003AAA',
                Correlation_Key__c: 'queued-key',
                Status__c: 'Processing',
                Response_Queued__c: true,
                Failure_Summary__c: null,
                Next_Action__c: 'Check the async job before deciding whether to reconcile.',
                LastModifiedDate: '2026-12-21T18:55:00.000Z'
            }
        ]);
        const element = createComponent();
        await flushPromises();

        element.shadowRoot.querySelector('[data-recovery-refresh]').dispatchEvent(new CustomEvent('click'));
        await flushPromises();

        expect(listForRecovery).toHaveBeenCalledTimes(1);
        expect(element.shadowRoot.textContent).toContain('recovery-key');
        expect(element.shadowRoot.textContent).toContain('Simulated rejection');
        expect(element.shadowRoot.textContent).toContain('Review this training request');
        expect(element.shadowRoot.textContent).toContain('queued-key');
        expect(element.shadowRoot.textContent).toContain('Check the async job before deciding whether to reconcile.');
        expect(element.shadowRoot.textContent).toContain('c.PW16_LastUpdated');
    });

    it('warns when the recovery list reaches its 50-row cap', async () => {
        listForRecovery.mockResolvedValue(
            Array.from({ length: 50 }, (_, index) => ({
                Id: `recovery-${index}`,
                Correlation_Key__c: `recovery-key-${index}`,
                Status__c: 'Reconciliation',
                Failure_Summary__c: 'Simulated timeout',
                Next_Action__c: 'Review this training request',
                LastModifiedDate: '2026-12-21T19:00:00.000Z'
            }))
        );
        const element = createComponent();
        await flushPromises();
        element.shadowRoot.querySelector('[data-recovery-refresh]').dispatchEvent(new CustomEvent('click'));
        await flushPromises();

        expect(element.shadowRoot.querySelectorAll('article')).toHaveLength(50);
        expect(element.shadowRoot.textContent).toContain('c.PW16_RecoveryCapWarning');
    });
});