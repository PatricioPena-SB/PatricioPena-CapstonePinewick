import { LightningElement } from 'lwc';
import submit from '@salesforce/apex/PinewickMockSubmission.submit';
import findByKey from '@salesforce/apex/PinewickMockSubmission.findByKey';
import simulateResponse from '@salesforce/apex/PinewickMockSubmission.simulateResponse';
import Title from '@salesforce/label/c.PW16_Title';
import Notice from '@salesforce/label/c.PW16_Notice';
import Key from '@salesforce/label/c.PW16_Key';
import Account from '@salesforce/label/c.PW16_Account';
import Order from '@salesforce/label/c.PW16_Order';
import Line1 from '@salesforce/label/c.PW16_Line1';
import Line2 from '@salesforce/label/c.PW16_Line2';
import Qty1 from '@salesforce/label/c.PW16_Qty1';
import Qty2 from '@salesforce/label/c.PW16_Qty2';
import Reason from '@salesforce/label/c.PW16_Reason';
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
import OverOrdered from '@salesforce/label/c.PW16_OverOrdered';
import WrongOrdered from '@salesforce/label/c.PW16_WrongOrdered';
import WrongShipped from '@salesforce/label/c.PW16_WrongShipped';
import Damaged from '@salesforce/label/c.PW16_Damaged';
import Defective from '@salesforce/label/c.PW16_Defective';
import ChangedMind from '@salesforce/label/c.PW16_ChangedMind';
import DuplicateOrder from '@salesforce/label/c.PW16_DuplicateOrder';
import Quality from '@salesforce/label/c.PW16_Quality';
import Other from '@salesforce/label/c.PW16_Other';
export default class PinewickMockSubmission extends LightningElement {
 labels = { Title, Notice, Key, Account, Order, Line1, Line2, Qty1, Qty2, Reason, Confirm, Submit, Lookup, Outcome, Apply, Status, Processing, Issued, Rejected, Reconcile, RMA, ChooseIssued, ChooseRejected, ChooseTimeout, Invalid, Duplicate, Error, Transition, NotFound, OverOrdered, WrongOrdered, WrongShipped, Damaged, Defective, ChangedMind, DuplicateOrder, Quality, Other };
 key = ''; account = ''; order = ''; line1 = ''; line2 = ''; qty1; qty2; reason = ''; outcome = ''; confirmed = false; busy = false; record; error = '';
 get reasonOptions() { return [
  {label:this.labels.OverOrdered,value:'over-ordered'}, {label:this.labels.WrongOrdered,value:'wrong item ordered'}, {label:this.labels.WrongShipped,value:'wrong item shipped'}, {label:this.labels.Damaged,value:'damaged in transit'}, {label:this.labels.Defective,value:'defective'}, {label:this.labels.ChangedMind,value:'changed mind'}, {label:this.labels.DuplicateOrder,value:'duplicate order'}, {label:this.labels.Quality,value:'quality issue'}, {label:this.labels.Other,value:'other'} ]; }
 get outcomeOptions() { return [{label:this.labels.ChooseIssued,value:'issued'},{label:this.labels.ChooseRejected,value:'rejected'},{label:this.labels.ChooseTimeout,value:'timeout'}]; }
 get statusMessage() { if (!this.record) return ''; return {Processing:this.labels.Processing, Issued:this.labels.Issued, Rejected:this.labels.Rejected, Reconciliation:this.labels.Reconcile}[this.record.Status__c] || this.labels.Error; }
 get canApply() { return this.busy || !this.record || this.record.Status__c !== 'Processing' || !this.outcome; }
 get cannotSubmit() { return this.busy || !this.confirmed; }
 handleInput(event) {
  const name=event.target.name;
  if (name === 'key') { this.record=undefined; this.outcome=''; this.error=''; }
  this[name] = event.target.type === 'checkbox' ? event.target.checked : event.detail.value;
 }
 async handleSubmit() {
  const inputs = [...this.template.querySelectorAll('[data-submit]')];
  if (!inputs.reduce((ok,input) => { input.reportValidity(); return input.checkValidity() && ok; }, true)) return;
  this.busy=true; this.error=''; this.record=undefined;
  try { this.record=await submit({correlationKey:this.key.trim(),accountRef:this.account.trim(),orderRef:this.order.trim(),lineOne:this.line1.trim(),quantityOne:this.qty1,lineTwo:this.line2.trim(),quantityTwo:this.qty2,reason:this.reason}); this.confirmed=false; }
  catch(e) { this.error=e?.body?.message || this.labels.Error; }
  finally { this.busy=false; }
 }
 async handleLookup() { this.busy=true; this.error=''; this.record=undefined; try { this.record=await findByKey({correlationKey:this.key.trim()}); } catch(e) { this.error=e?.body?.message || this.labels.Error; } finally {this.busy=false;} }
 async handleOutcome() { this.busy=true; this.error=''; try {this.record=await simulateResponse({requestId:this.record.Id,outcome:this.outcome}); this.outcome='';} catch(e) {this.error=e?.body?.message || this.labels.Error;} finally {this.busy=false;} }
}