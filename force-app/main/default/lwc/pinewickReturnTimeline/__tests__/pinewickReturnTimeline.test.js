import { createElement } from 'lwc';
import PinewickReturnTimeline from 'c/pinewickReturnTimeline';

const completed = (status) => ({ key: status, status, complete: true, completedAt: '2026-12-20T12:00:00.000Z' });
const pending = (status) => ({ key: status, status, complete: false, completedAt: null });

function render(record) {
    const element = createElement('c-pinewick-return-timeline', {
        is: PinewickReturnTimeline
    });
    element.timeline = [record];
    document.body.appendChild(element);
    return element;
}

describe('c-pinewick-return-timeline', () => {
    afterEach(() => {
        while (document.body.firstChild) {
            document.body.removeChild(document.body.firstChild);
        }
    });

    it('does not treat a credit as complete before receipt is complete', () => {
        const element = render({
            returnKey: 'return-1',
            returnNumber: 'RO-1',
            currentStatus: 'Credited',
            creditPosted: true,
            creditMemoNumber: 'CM-1',
            creditAmount: 100,
            milestones: [
                completed('Requested'),
                completed('RMA Issued'),
                completed('Partially Received'),
                pending('Received'),
                completed('Credited')
            ]
        });

        expect(element.timeline[0].currentStatus).toBe('Partially Received');
        const creditedMilestone = element.timeline[0].milestones.find((item) => item.status === 'Credited');
        expect(creditedMilestone.complete).toBe(false);
        expect(creditedMilestone.className).toContain('pending');
        expect(creditedMilestone.completedAt).toBeNull();
        return Promise.resolve().then(() => {
            expect(element.shadowRoot.querySelector('.credit-details')).toBeNull();
        });
    });

    it('does not show credit details unless the memo is posted and has a number and amount', () => {
        const element = render({
            returnKey: 'return-2',
            returnNumber: 'RO-2',
            currentStatus: 'Credited',
            creditPosted: false,
            creditMemoNumber: '',
            creditAmount: null,
            milestones: [completed('Received'), completed('Credited')]
        });

        expect(element.timeline[0].currentStatus).toBe('Received');
        expect(element.timeline[0].showCreditDetails).toBe(false);
    });

    it('shows credit details after receipt and posted-credit data are both confirmed', () => {
        const element = render({
            returnKey: 'return-3',
            returnNumber: 'RO-3',
            currentStatus: 'Credited',
            creditPosted: true,
            creditMemoNumber: 'CM-3',
            creditAmount: 0,
            milestones: [completed('Received'), completed('Credited')]
        });

        expect(element.timeline[0].currentStatus).toBe('Credited');
        expect(element.timeline[0].showCreditDetails).toBe(true);
    });

    it('renders the synthetic progression dataset with guarded credit details', () => {
        const fixtures = require('./fixtures/returnTimelineFixtures.json');
        expect(fixtures.datasetType).toBe('Synthetic PP-18 return timeline test fixtures');
        expect(fixtures.contractStatus).toContain('does not define or verify the ERP API schema');
        expect(fixtures.records).toHaveLength(6);

        const element = createElement('c-pinewick-return-timeline', {
            is: PinewickReturnTimeline
        });
        element.timeline = fixtures.records;
        document.body.appendChild(element);

        expect(element.timeline.map((record) => record.currentStatus)).toEqual([
            'Requested',
            'RMA Issued',
            'In Transit',
            'Partially Received',
            'Received',
            'Credited'
        ]);
        expect(element.timeline.slice(0, 5).every((record) => record.showCreditDetails === false)).toBe(true);
        expect(element.timeline[5].showCreditDetails).toBe(true);
        expect(element.timeline[5].creditMemoNumber).toBe('SYN-CM-006');
        expect(element.timeline[5].creditAmount).toBe(125.5);
        expect(element.timeline[3].lineItems.map((line) => line.receivedQuantity)).toEqual([2, 0]);
        expect(element.timeline[4].isStale).toBe(true);
    });
});
