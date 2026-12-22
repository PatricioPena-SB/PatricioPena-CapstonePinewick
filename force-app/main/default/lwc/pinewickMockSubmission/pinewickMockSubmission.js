import { LightningElement } from 'lwc';
import hasTrainingPermission from '@salesforce/customPermission/Pinewick_Mock_Training_Access';
import submitLines from '@salesforce/apex/PinewickMockSubmission.submitLines';
import findByKey from '@salesforce/apex/PinewickMockSubmission.findByKey';
import queueSimulatedResponse from '@salesforce/apex/PinewickMockSubmission.queueSimulatedResponse';
import listForRecovery from '@salesforce/apex/PinewickMockSubmission.listForRecovery';
import Title from '@salesforce/label/c.PW16_Title';
import Notice from '@salesforce/label/c.PW16_Notice';
import Key from '@salesforce/label/c.PW16_Key';
import Account from '@salesforce/label/c.PW16_Account';
import Order from '@salesforce/label/c.PW16_Order';
import OrderLine from '@salesforce/label/c.PW16_OrderLine';
import LineQuantity from '@salesforce/label/c.PW16_LineQuantity';
import LineReason from '@salesforce/label/c.PW16_LineReason';
import AddLine from '@salesforce/label/c.PW16_AddLine';
import RemoveLine from '@salesforce/label/c.PW16_RemoveLine';
import Confirm from '@salesforce/label/c.PW16_Confirm';
import Submit from '@salesforce/label/c.PW16_Submit';
import Lookup from '@salesforce/label/c.PW16_Lookup';
import Outcome from '@salesforce/label/c.PW16_Outcome';
import Apply from '@salesforce/label/c.PW16_Apply';
import Status from '@salesforce/label/c.PW16_Status';
import Processing from '@salesforce/label/c.PW16_Processing';
import Issued from '@salesforce/label/c.PW16_Issued';
import Rejected from '@salesforce/label/c.PW16_Rejected';
import Reconcile from '@salesforce/label/c.PW16_Reconcile';
import RMA from '@salesforce/label/c.PW16_RMA';
import ChooseIssued from '@salesforce/label/c.PW16_ChooseIssued';
import ChooseRejected from '@salesforce/label/c.PW16_ChooseRejected';
import ChooseTimeout from '@salesforce/label/c.PW16_ChooseTimeout';
import Invalid from '@salesforce/label/c.PW16_Invalid';
import Duplicate from '@salesforce/label/c.PW16_Duplicate';
import Error from '@salesforce/label/c.PW16_Error';
import Transition from '@salesforce/label/c.PW16_Transition';
import NotFound from '@salesforce/label/c.PW16_NotFound';
import Failure from '@salesforce/label/c.PW16_Failure';
import NextAction from '@salesforce/label/c.PW16_NextAction';
import RecoveryTitle from '@salesforce/label/c.PW16_RecoveryTitle';
import RecoveryRefresh from '@salesforce/label/c.PW16_RecoveryRefresh';
import RecoveryEmpty from '@salesforce/label/c.PW16_RecoveryEmpty';
import OverOrdered from '@salesforce/label/c.PW16_OverOrdered';
import WrongOrdered from '@salesforce/label/c.PW16_WrongOrdered';
import WrongShipped from '@salesforce/label/c.PW16_WrongShipped';
import Damaged from '@salesforce/label/c.PW16_Damaged';
import Defective from '@salesforce/label/c.PW16_Defective';
import ChangedMind from '@salesforce/label/c.PW16_ChangedMind';
import DuplicateOrder from '@salesforce/label/c.PW16_DuplicateOrder';
import Quality from '@salesforce/label/c.PW16_Quality';
import Other from '@salesforce/label/c.PW16_Other';
import AccessDenied from '@salesforce/label/c.PW16_AccessDenied';
import RefreshStatus from '@salesforce/label/c.PW16_RefreshStatus';
import StillProcessing from '@salesforce/label/c.PW16_StillProcessing';
import TrainingOnly from '@salesforce/label/c.PW16_TrainingOnly';
import PendingRecovery from '@salesforce/label/c.PW16_PendingRecovery';
import LastUpdated from '@salesforce/label/c.PW16_LastUpdated';
import RecoveryCapWarning from '@salesforce/label/c.PW16_RecoveryCapWarning';

const CORRELATION_KEY_PATTERN = /^TRAINING-[A-F0-9]{32}$/;

function generateTrainingCorrelationKey() {
    const randomBytes = new Uint8Array(16);
    window.crypto.getRandomValues(randomBytes);
    const token = Array.from(randomBytes, (value) => value.toString(16).padStart(2, '0')).join('').toUpperCase();
    return `TRAINING-${token}`;
}

export default class PinewickMockSubmission extends LightningElement {
    labels = {
        Title,
        Notice,
        Key,
        Account,
        Order,
        OrderLine,
        LineQuantity,
        LineReason,
        AddLine,
        RemoveLine,
        Confirm,
        Submit,
        Lookup,
        Outcome,
        Apply,
        Status,
        Processing,
        Issued,
        Rejected,
        Reconcile,
        RMA,
        ChooseIssued,
        ChooseRejected,
        ChooseTimeout,
        Invalid,
        Duplicate,
        Error,
        Transition,
        NotFound,
        Failure,
        NextAction,
        RecoveryTitle,
        RecoveryRefresh,
        RecoveryEmpty,
        OverOrdered,
        WrongOrdered,
        WrongShipped,
        Damaged,
        Defective,
        ChangedMind,
        DuplicateOrder,
        Quality,
        Other,
        AccessDenied,
        RefreshStatus,
        StillProcessing,
        TrainingOnly,
        PendingRecovery,
        LastUpdated,
        RecoveryCapWarning
    };

    key = '';
    account = '';
    order = '';
    lines = [
        { key: '1', lineReference: '', quantity: null, reason: '' },
        { key: '2', lineReference: '', quantity: null, reason: '' }
    ];
    nextLineKey = 3;
    outcome = '';
    confirmed = false;
    busy = false;
    record;
    error = '';
    recoveryQueue = [];
    recoveryLoaded = false;
    recoveryError = '';
    hasTrainingAccess = hasTrainingPermission;
    pollTimer;
    pollAttempts = 0;
    pollVersion = 0;
    operationVersion = 0;

    disconnectedCallback() {
        this.operationVersion += 1;
        this.clearStatusPoll();
    }

    get responsePending() {
        return this.record?.Status__c === 'Processing' && this.record?.Response_Queued__c === true;
    }

    get reasonOptions() {
        return [
            { label: this.labels.OverOrdered, value: 'over-ordered' },
            { label: this.labels.WrongOrdered, value: 'wrong item ordered' },
            { label: this.labels.WrongShipped, value: 'wrong item shipped' },
            { label: this.labels.Damaged, value: 'damaged in transit' },
            { label: this.labels.Defective, value: 'defective' },
            { label: this.labels.ChangedMind, value: 'changed mind' },
            { label: this.labels.DuplicateOrder, value: 'duplicate order' },
            { label: this.labels.Quality, value: 'quality issue' },
            { label: this.labels.Other, value: 'other' }
        ];
    }

    get outcomeOptions() {
        return [
            { label: this.labels.ChooseIssued, value: 'issued' },
            { label: this.labels.ChooseRejected, value: 'rejected' },
            { label: this.labels.ChooseTimeout, value: 'timeout' }
        ];
    }

    get statusMessage() {
        if (!this.record) {
            return '';
        }
        return {
            Processing: this.labels.Processing,
            Issued: this.labels.Issued,
            Rejected: this.labels.Rejected,
            Reconciliation: this.labels.Reconcile
        }[this.record.Status__c] || this.labels.Error;
    }

    get canApply() {
        return this.busy || !this.record || this.record.Status__c !== 'Processing' || this.record.Response_Queued__c || !this.outcome;
    }

    get cannotSubmit() {
        return this.busy || !this.confirmed;
    }

    get cannotRemoveLine() {
        return this.busy || this.lines.length <= 2;
    }

    get recoveryQueueEmpty() {
        return this.recoveryLoaded && this.recoveryQueue.length === 0;
    }

    get recoveryMayBeTruncated() {
        return this.recoveryLoaded && this.recoveryQueue.length === 50;
    }

    handleInput(event) {
        const name = event.currentTarget.dataset.name || event.currentTarget.name;
        if (name === 'key') {
            this.operationVersion += 1;
            this.clearStatusPoll();
            this.record = undefined;
            this.outcome = '';
            this.error = '';
        }
        this[name] = event.detail.checked ?? event.detail.value;
    }

    handleLineInput(event) {
        const lineKey = event.currentTarget.dataset.lineKey;
        const field = event.currentTarget.dataset.field;
        const rawValue = event.detail.value;
        const value = field === 'quantity' ? (rawValue === '' ? null : Number(rawValue)) : rawValue;
        this.lines = this.lines.map((line) => {
            if (String(line.key) === lineKey) {
                return { ...line, [field]: value };
            }
            return line;
        });
    }

    handleAddLine() {
        this.lines = [
            ...this.lines,
            { key: String(this.nextLineKey), lineReference: '', quantity: null, reason: '' }
        ];
        this.nextLineKey += 1;
    }

    handleRemoveLine(event) {
        if (this.lines.length <= 2) {
            return;
        }
        const lineKey = event.currentTarget.dataset.lineKey;
        this.lines = this.lines.filter((line) => String(line.key) !== lineKey);
    }

    async handleSubmit() {
        const inputs = [...this.template.querySelectorAll('[data-submit]')];
        const valid = inputs.reduce((isValid, input) => {
            input.reportValidity();
            return input.checkValidity() && isValid;
        }, true);
        if (!valid) {
            return;
        }

        const operationVersion = this.operationVersion;
        const correlationKey = (this.key.trim() || generateTrainingCorrelationKey()).toUpperCase();
        if (!CORRELATION_KEY_PATTERN.test(correlationKey)) {
            this.error = this.labels.TrainingOnly;
            return;
        }
        this.key = correlationKey;
        const accountRef = this.account.trim();
        const orderRef = this.order.trim();
        this.busy = true;
        this.error = '';
        this.clearStatusPoll();
        this.record = undefined;
        const linesJson = JSON.stringify(
            this.lines.map((line) => ({
                lineReference: line.lineReference.trim(),
                quantity: line.quantity,
                reason: line.reason
            }))
        );
        try {
            const submittedRecord = await submitLines({
                correlationKey,
                accountRef,
                orderRef,
                linesJson
            });
            if (operationVersion !== this.operationVersion || correlationKey !== this.key.trim()) {
                return;
            }
            this.record = submittedRecord;
            this.key = submittedRecord.Correlation_Key__c;
            this.confirmed = false;
        } catch (error) {
            if (operationVersion === this.operationVersion && correlationKey === this.key.trim()) {
                this.error = error?.body?.message || this.labels.Error;
            }
        } finally {
            this.busy = false;
        }
    }

    async handleLookup() {
        const operationVersion = this.operationVersion;
        const correlationKey = this.key.trim();
        this.busy = true;
        this.error = '';
        this.record = undefined;
        try {
            const foundRecord = await findByKey({ correlationKey });
            if (operationVersion !== this.operationVersion || correlationKey !== this.key.trim()) {
                return;
            }
            this.record = foundRecord;
            this.startStatusPolling();
            const storedLines = this.record.Request_Lines__r || [];
            if (storedLines.length > 0) {
                this.lines = storedLines.map((line, index) => ({
                    key: String(index + 1),
                    lineReference: line.Order_Line_Reference__c,
                    quantity: line.Requested_Quantity__c,
                    reason: line.Reason_Code__c
                }));
                this.nextLineKey = this.lines.length + 1;
            }
        } catch (error) {
            if (operationVersion === this.operationVersion && correlationKey === this.key.trim()) {
                this.error = error?.body?.message || this.labels.Error;
            }
        } finally {
            this.busy = false;
        }
    }

    async handleOutcome() {
        const operationVersion = this.operationVersion;
        const correlationKey = this.key.trim();
        const requestId = this.record?.Id;
        this.busy = true;
        this.error = '';
        try {
            const queuedRecord = await queueSimulatedResponse({
                requestId,
                outcome: this.outcome
            });
            if (
                operationVersion !== this.operationVersion ||
                correlationKey !== this.key.trim() ||
                requestId !== this.record?.Id
            ) {
                return;
            }
            this.record = queuedRecord;
            this.outcome = '';
            this.startStatusPolling();
        } catch (error) {
            if (operationVersion === this.operationVersion && requestId === this.record?.Id) {
                this.error = error?.body?.message || this.labels.Error;
            }
        } finally {
            this.busy = false;
        }
    }

    clearStatusPoll() {
        this.pollVersion += 1;
        if (this.pollTimer) {
            clearTimeout(this.pollTimer);
            this.pollTimer = undefined;
        }
    }

    startStatusPolling() {
        this.clearStatusPoll();
        this.pollAttempts = 0;
        this.scheduleStatusPoll();
    }

    scheduleStatusPoll() {
        if (!this.responsePending || this.pollAttempts >= 15) {
            return;
        }
        // eslint-disable-next-line @lwc/lwc/no-async-operation -- bounded polling, cancelled on completion or component removal.
        this.pollTimer = setTimeout(() => this.refreshPendingStatus(), 1000);
    }

    async handleRefreshStatus() {
        this.clearStatusPoll();
        this.pollAttempts = 0;
        await this.refreshPendingStatus();
    }

    async refreshPendingStatus() {
        this.pollTimer = undefined;
        const expectedVersion = this.pollVersion;
        const expectedRecord = this.record;
        const correlationKey = expectedRecord?.Correlation_Key__c;
        if (!this.responsePending || !expectedRecord?.Id || !correlationKey) {
            return;
        }
        if (this.busy) {
            this.scheduleStatusPoll();
            return;
        }
        this.busy = true;
        this.pollAttempts += 1;
        try {
            const updatedRecord = await findByKey({ correlationKey });
            if (
                expectedVersion !== this.pollVersion ||
                this.record?.Id !== expectedRecord.Id ||
                this.record?.Correlation_Key__c !== correlationKey
            ) {
                return;
            }
            this.record = updatedRecord;
            this.error = '';
        } catch (error) {
            if (expectedVersion === this.pollVersion && this.record?.Id === expectedRecord.Id) {
                this.error = error?.body?.message || this.labels.Error;
            }
        } finally {
            this.busy = false;
        }
        if (expectedVersion === this.pollVersion && this.responsePending && this.pollAttempts < 15) {
            this.scheduleStatusPoll();
        }
    }

    async handleRecoveryRefresh() {
        this.busy = true;
        this.recoveryError = '';
        try {
            this.recoveryQueue = await listForRecovery();
            this.recoveryLoaded = true;
        } catch (error) {
            this.recoveryError = error?.body?.message || this.labels.Error;
        } finally {
            this.busy = false;
        }
    }
}