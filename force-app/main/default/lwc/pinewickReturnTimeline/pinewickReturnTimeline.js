import { LightningElement, api, wire } from 'lwc';
import getTimeline from '@salesforce/apex/PinewickReturnTimelineController.getTimeline';
import Title from '@salesforce/label/c.PW18_Title';
import Empty from '@salesforce/label/c.PW18_Empty';
import ErrorMessage from '@salesforce/label/c.PW18_Error';
import Loading from '@salesforce/label/c.PW18_Loading';
import Requested from '@salesforce/label/c.PW18_Requested';
import RmaIssued from '@salesforce/label/c.PW18_Rma_Issued';
import InTransit from '@salesforce/label/c.PW18_In_Transit';
import PartiallyReceived from '@salesforce/label/c.PW18_Partially_Received';
import Received from '@salesforce/label/c.PW18_Received';
import Credited from '@salesforce/label/c.PW18_Credited';
import CreditMemo from '@salesforce/label/c.PW18_Credit_Memo';
import CreditAmount from '@salesforce/label/c.PW18_Credit_Amount';
import LastChecked from '@salesforce/label/c.PW18_Last_Checked';
import Stale from '@salesforce/label/c.PW18_Stale';
import LineReceived from '@salesforce/label/c.PW18_Line_Received';
import ProgressAria from '@salesforce/label/c.PW18_Progress_Aria';
import ReturnNumber from '@salesforce/label/c.PW18_Return_Number';

const labels = {
    title: Title,
    empty: Empty,
    error: ErrorMessage,
    loading: Loading,
    requested: Requested,
    rmaIssued: RmaIssued,
    inTransit: InTransit,
    partiallyReceived: PartiallyReceived,
    received: Received,
    credited: Credited,
    creditMemo: CreditMemo,
    creditAmount: CreditAmount,
    lastChecked: LastChecked,
    progressAria: ProgressAria,
    returnNumber: ReturnNumber
};

export default class PinewickReturnTimeline extends LightningElement {
    _timeline = [];
    @api orderSummaryId;
    errorMessage = '';
    isLoading = true;

    @wire(getTimeline, { orderSummaryId: '$orderSummaryId' })
    wiredTimeline({ data, error }) {
        if (data) {
            this._timeline = Array.isArray(data) ? data.map((record) => this.decorateRecord(record)) : [];
            this.errorMessage = '';
            this.isLoading = false;
        } else if (error) {
            this._timeline = [];
            this.errorMessage = ErrorMessage;
            this.isLoading = false;
        }
    }

    @api
    get timeline() {
        return this._timeline;
    }

    set timeline(value) {
        this._timeline = Array.isArray(value) ? value.map((record) => this.decorateRecord(record)) : [];
        this.errorMessage = '';
        this.isLoading = false;
    }

    get labels() {
        return labels;
    }

    get hasTimeline() {
        return Array.isArray(this.timeline) && this.timeline.length > 0;
    }

    decorateRecord(record) {
        const milestones = (record.milestones || []).map((milestone) => ({
            ...milestone,
            label: this.statusLabel(milestone.status),
            className: milestone.complete ? 'milestone complete' : 'milestone pending'
        }));
        const lines = (record.lineItems || []).map((line, index) => ({
            ...line,
            key: line.key || `${record.returnKey}-line-${index}`,
            receivedLabel: LineReceived
                .replace('{0}', String(line.receivedQuantity ?? 0))
                .replace('{1}', String(line.expectedQuantity ?? 0))
        }));
        const receiptConfirmed = milestones.some((item) => item.status === 'Received' && item.complete === true);
        const creditConfirmed = record.creditPosted === true
            && Boolean(record.creditMemoNumber)
            && record.creditAmount !== null
            && record.creditAmount !== undefined;
        const currentStatus = record.currentStatus === 'Credited' && (!receiptConfirmed || !creditConfirmed)
            ? [...milestones].reverse().find((item) => item.complete && item.status !== 'Credited')?.status || 'Requested'
            : record.currentStatus;
        const milestonesWithCreditGuard = milestones.map((item) => {
            const complete = item.status === 'Credited'
                ? receiptConfirmed && creditConfirmed
                : item.complete;
            return {
                ...item,
                complete,
                completedAt: complete ? item.completedAt : null,
                className: complete ? 'milestone complete' : 'milestone pending'
            };
        });
        const hasLastCheck = Boolean(record.lastCheckedAt);
        const lastCheckedForMessage = hasLastCheck
            ? new Intl.DateTimeFormat(undefined, {
                year: 'numeric',
                month: 'short',
                day: '2-digit',
                hour: '2-digit',
                minute: '2-digit'
            }).format(new Date(record.lastCheckedAt))
            : '';
        const staleMessage = record.isStale && hasLastCheck
            ? Stale.replace('{0}', lastCheckedForMessage)
            : '';
        return {
            ...record,
            currentStatus,
            milestones: milestonesWithCreditGuard.map((item) => ({
                ...item,
                className: item.status === currentStatus
                    ? `${item.className} current`
                    : item.className
            })),
            lineItems: lines,
            hasLineItems: lines.length > 0,
            showCreditDetails: receiptConfirmed && creditConfirmed && currentStatus === 'Credited',
            isStale: Boolean(record.isStale),
            staleMessage
        };
    }

    statusLabel(status) {
        return {
            Requested,
            'RMA Issued': RmaIssued,
            'In Transit': InTransit,
            'Partially Received': PartiallyReceived,
            Received,
            Credited
        }[status] || Requested;
    }
}
