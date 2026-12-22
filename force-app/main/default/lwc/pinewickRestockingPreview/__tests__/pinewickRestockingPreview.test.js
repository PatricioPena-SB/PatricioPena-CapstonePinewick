import { createElement } from 'lwc';
import PinewickRestockingPreview from 'c/pinewickRestockingPreview';

const flush = () => Promise.resolve();

function mount(lines) {
    const element = createElement('c-pinewick-restocking-preview', { is: PinewickRestockingPreview });
    element.lines = lines;
    document.body.appendChild(element);
    return element;
}

afterEach(() => {
    while (document.body.firstChild) document.body.removeChild(document.body.firstChild);
});

describe('c-pinewick-restocking-preview', () => {
    it('renders separate ready and zero-fee lines without controls', async () => {
        const element = mount([
            { lineId: 'A', label: 'Fitting — line A', status: 'RESOLVED', amount: '15.00' },
            { lineId: 'B', label: 'Fitting — line B', status: 'WAIVED', amount: '0.00' }
        ]);
        await flush();
        const rows = element.shadowRoot.querySelectorAll('[data-id="line"]');
        expect(rows).toHaveLength(2);
        expect(rows[0].textContent).toContain('Fitting — line A');
        expect(rows[1].textContent).toContain('Fitting — line B');
        expect(rows[0].querySelector('lightning-formatted-number').value).toBe('15.00');
        expect(rows[1].querySelector('lightning-formatted-number').value).toBe('0.00');
        expect(element.shadowRoot.querySelector('button, input, lightning-button, lightning-input')).toBeNull();
    });

    it('never presents an uncertain, malformed, nonzero waiver or duplicate-ID amount', async () => {
        const element = mount([
            { lineId: 'A', label: 'Stale', status: 'SOURCE_STALE', amount: '15.00' },
            { lineId: 'B', label: 'Unrounded', status: 'RESOLVED', amount: '1.234' },
            { lineId: 'C', label: 'Bad waiver', status: 'WAIVED', amount: '1.00' },
            { lineId: 'D', label: 'Duplicate one', status: 'RESOLVED', amount: '3.00' },
            { lineId: 'D', label: 'Duplicate two', status: 'RESOLVED', amount: '4.00' },
            { lineId: '', label: 'Missing ID', status: 'RESOLVED', amount: '5.00' },
            { lineId: 'E', label: 'Unsafe integer', status: 'RESOLVED', amount: '90071992547409.92' }
        ]);
        await flush();
        expect(element.shadowRoot.querySelectorAll('[data-id="line"]')).toHaveLength(7);
        expect(element.shadowRoot.querySelectorAll('lightning-formatted-number')).toHaveLength(0);
        expect(element.shadowRoot.querySelectorAll('[data-id="review"]')).toHaveLength(7);
    });

    it('requires review outside the conservative currency-formatting range', async () => {
        const element = mount([
            { lineId: 'A', label: 'Maximum', status: 'RESOLVED', amount: '9999999999.99' },
            { lineId: 'B', label: 'Over maximum', status: 'RESOLVED', amount: '10000000000.00' },
            { lineId: 'C', label: 'Precision boundary', status: 'RESOLVED', amount: '70368744177664.01' }
        ]);
        await flush();
        const rows = element.shadowRoot.querySelectorAll('[data-id="line"]');
        expect(rows[0].querySelector('lightning-formatted-number').value).toBe('9999999999.99');
        expect(rows[1].querySelector('[data-id="review"]')).not.toBeNull();
        expect(rows[2].querySelector('[data-id="review"]')).not.toBeNull();
    });

    it('routes every unresolved policy status and malformed amount to review', async () => {
        const statuses = ['SOURCE_MISSING', 'SOURCE_FAILED', 'SOURCE_STALE', 'SOURCE_UNKNOWN_FRESHNESS', 'SOURCE_INVALID', 'PRODUCT_REVIEW', 'INPUT_REVIEW'];
        const lines = statuses.map((status, index) => ({ lineId: `status-${index}`, status, amount: '9.00' }));
        lines.push(
            { lineId: 'negative', status: 'RESOLVED', amount: '-1.00' },
            { lineId: 'leading-zero', status: 'RESOLVED', amount: '01.00' },
            { lineId: 'number', status: 'RESOLVED', amount: 15 },
            { lineId: 'missing-amount', status: 'RESOLVED', amount: null },
            { lineId: 'unknown-status', status: 'UNKNOWN', amount: '1.00' }
        );
        const element = mount(lines);
        await flush();
        expect(element.shadowRoot.querySelectorAll('[data-id="line"]')).toHaveLength(lines.length);
        expect(element.shadowRoot.querySelectorAll('[data-id="review"]')).toHaveLength(lines.length);
        expect(element.shadowRoot.querySelectorAll('lightning-formatted-number')).toHaveLength(0);
        expect(element.shadowRoot.querySelectorAll('[data-id="warranty"]')).toHaveLength(0);
    });

    it('rechecks trimmed duplicate warranty IDs and status when lines are replaced', async () => {
        const element = mount([
            { lineId: 'A', label: 'Tool A', status: 'WARRANTY_REQUIRED' },
            { lineId: ' A ', label: 'Tool B', status: 'WARRANTY_REQUIRED' }
        ]);
        await flush();
        expect(element.shadowRoot.querySelectorAll('[data-id="review"]')).toHaveLength(2);
        expect(element.shadowRoot.querySelectorAll('[data-id="warranty"]')).toHaveLength(0);

        element.lines = [{ lineId: 'A', label: 'Tool A', status: 'RESOLVED', amount: '2.50' }];
        await flush();
        expect(element.shadowRoot.querySelectorAll('[data-id="review"]')).toHaveLength(0);
        expect(element.shadowRoot.querySelector('lightning-formatted-number').value).toBe('2.50');

        element.lines = [{ lineId: 'A', label: 'Tool A', status: 'SOURCE_STALE', amount: '2.50' }];
        await flush();
        expect(element.shadowRoot.querySelector('lightning-formatted-number')).toBeNull();
        expect(element.shadowRoot.querySelector('[data-id="review"]')).not.toBeNull();
    });

    it('totals supplied line amounts exactly in cents, including a zero waiver', async () => {
        const element = mount([
            { lineId: 'A', status: 'RESOLVED', amount: '0.10' },
            { lineId: 'B', status: 'RESOLVED', amount: '0.20' },
            { lineId: 'C', status: 'WAIVED', amount: '0.00' }
        ]);
        await flush();
        expect(element.shadowRoot.querySelector('[data-id="total-amount"]').value).toBe('0.30');
    });

    it('withholds the total for unresolved, duplicate and warranty lines', async () => {
        const element = mount([
            { lineId: 'A', status: 'RESOLVED', amount: '1.00' },
            { lineId: 'B', status: 'SOURCE_STALE', amount: '9.00' }
        ]);
        await flush();
        expect(element.shadowRoot.querySelector('[data-id="total-amount"]')).toBeNull();
        expect(element.shadowRoot.querySelector('[data-id="total-review"]')).not.toBeNull();
        element.lines = [
            { lineId: 'A', status: 'RESOLVED', amount: '1.00' },
            { lineId: 'A', status: 'RESOLVED', amount: '2.00' }
        ];
        await flush();
        expect(element.shadowRoot.querySelector('[data-id="total-amount"]')).toBeNull();
        element.lines = [
            { lineId: 'A', status: 'RESOLVED', amount: '1.00' },
            { lineId: 'B', status: 'WARRANTY_REQUIRED' }
        ];
        await flush();
        expect(element.shadowRoot.querySelector('[data-id="total-amount"]')).toBeNull();
        expect(element.shadowRoot.querySelector('[data-id="total-review"]')).not.toBeNull();
    });

    it('withholds totals above the supported display bound and clears the total for no lines', async () => {
        const element = mount([
            { lineId: 'A', status: 'RESOLVED', amount: '9999999999.99' },
            { lineId: 'B', status: 'RESOLVED', amount: '0.01' }
        ]);
        await flush();
        expect(element.shadowRoot.querySelector('[data-id="total-amount"]')).toBeNull();
        expect(element.shadowRoot.querySelector('[data-id="total-review"]')).not.toBeNull();
        element.lines = [];
        await flush();
        expect(element.shadowRoot.querySelector('[data-id="total-amount"]')).toBeNull();
        expect(element.shadowRoot.querySelector('[data-id="total-review"]')).toBeNull();
    });

    it('shows warranty rather than an amount, and clears old lines on replacement', async () => {
        const element = mount([{ lineId: 'A', label: 'Drill', status: 'WARRANTY_REQUIRED', amount: '0.00' }]);
        await flush();
        expect(element.shadowRoot.querySelector('[data-id="warranty"]')).not.toBeNull();
        expect(element.shadowRoot.querySelector('lightning-formatted-number')).toBeNull();
        element.lines = null;
        await flush();
        expect(element.shadowRoot.querySelectorAll('[data-id="line"]')).toHaveLength(0);
        expect(element.shadowRoot.querySelector('[data-id="empty"]')).not.toBeNull();
    });
});
