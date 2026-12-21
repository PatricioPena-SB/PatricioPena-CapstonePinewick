import { LightningElement } from 'lwc';
import sampleLines from '@salesforce/apex/PinewickReturnDemo.sampleLines';
import title from '@salesforce/label/c.PW14_Demo_Title';
import notice from '@salesforce/label/c.PW14_Demo_Notice';
import error from '@salesforce/label/c.PW14_Demo_Error';
import loading from '@salesforce/label/c.PW14_Demo_Loading';
import selected from '@salesforce/label/c.PW14_Demo_Selected';
import noneSelected from '@salesforce/label/c.PW14_Demo_None_Selected';
import conditions from '@salesforce/label/c.PW14_Demo_Conditions';
import safetyOpened from '@salesforce/label/c.PW14_Demo_Safety_Opened';
import toolUsed from '@salesforce/label/c.PW14_Demo_Tool_Used';
import toolDefective from '@salesforce/label/c.PW14_Demo_Tool_Defective';
import unknown from '@salesforce/label/c.PW14_Demo_Unknown';
import yes from '@salesforce/label/c.PW14_Demo_Yes';
import no from '@salesforce/label/c.PW14_Demo_No';

// No recordId, buyer data, submission or outgoing events: this is a training-only parent.
export default class PinewickReturnDemo extends LightningElement {
    labels = { title, notice, error, loading, selected, noneSelected, conditions, safetyOpened, toolUsed, toolDefective };
    conditionOptions = [{ label: unknown, value: 'unknown' }, { label: yes, value: 'yes' }, { label: no, value: 'no' }];
    safetyOpened = 'unknown';
    toolUsed = 'unknown';
    toolDefective = 'unknown';
    lines;
    selections = [];
    hasError = false;
    loadGeneration = 0;

    connectedCallback() {
        this.loadSamples();
    }

    handleCondition(event) {
        const name = event.target.dataset.condition;
        if (!['safetyOpened', 'toolUsed', 'toolDefective'].includes(name)) return;
        const value = event.detail.value;
        this[name] = value === 'yes' || value === 'no' ? value : 'unknown';
        this.loadSamples();
    }

    async loadSamples() {
        const generation = ++this.loadGeneration;
        this.lines = undefined;
        this.selections = [];
        this.hasError = false;
        const asBoolean = (value) => value === 'yes' ? true : value === 'no' ? false : null;
        try {
            const result = await sampleLines({ safetyOpened: asBoolean(this.safetyOpened),
                toolUsed: asBoolean(this.toolUsed), toolDefective: asBoolean(this.toolDefective) });
            if (!this.isConnected || generation !== this.loadGeneration) return;
            if (!Array.isArray(result)) throw new Error('Invalid sample response');
            this.lines = result;
        } catch (ignored) {
            if (!this.isConnected || generation !== this.loadGeneration) return;
            this.hasError = true;
        }
    }

    disconnectedCallback() {
        this.loadGeneration++;
    }

    get isLoading() { return !this.hasError && !this.lines; }
    get hasSelections() { return this.selections.length > 0; }

    handleSelection(event) {
        // The old selector can still emit before the loading render removes it.
        // Never restore its choices while new conditions are being evaluated.
        if (!this.lines || this.hasError || event.currentTarget !== this.template.querySelector('c-pinewick-return-line-selector')) return;
        const detail = event.detail;
        this.selections = detail?.valid && Array.isArray(detail.selections)
            ? detail.selections.map(({ lineKey, quantity }) => ({ lineKey, quantity })) : [];
    }
}
