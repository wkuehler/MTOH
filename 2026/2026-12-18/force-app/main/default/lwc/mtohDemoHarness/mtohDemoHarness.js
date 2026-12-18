import { LightningElement } from 'lwc';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';
import LightningConfirm from 'lightning/confirm';
import createOpportunity from '@salesforce/apex/MtohDemoHarnessController.createOpportunity';
import addProducts from '@salesforce/apex/MtohDemoHarnessController.addProducts';
import getRecentRuns from '@salesforce/apex/MtohDemoHarnessController.getRecentRuns';
import deleteOpportunities from '@salesforce/apex/MtohDemoHarnessController.deleteOpportunities';
import deleteAllOpportunities from '@salesforce/apex/MtohDemoHarnessController.deleteAllOpportunities';

const COLUMNS = [
    {
        label: 'Opportunity',
        fieldName: 'url',
        type: 'url',
        typeAttributes: { label: { fieldName: 'name' }, target: '_self' },
        initialWidth: 290
    },
    { label: 'Account', fieldName: 'accountName' },
    {
        label: 'Created',
        fieldName: 'createdDate',
        type: 'date',
        typeAttributes: { hour: 'numeric', minute: '2-digit', second: '2-digit' }
    },
    { label: 'Products', fieldName: 'products', type: 'number', initialWidth: 100 },
    { label: 'Products added', fieldName: 'productsAfter', initialWidth: 160 },
    { label: 'Sales Items', fieldName: 'salesItems', type: 'number', initialWidth: 110 },
    { label: 'Copied', fieldName: 'copiedAfter', initialWidth: 110 },
    { label: 'Scheduled flow', fieldName: 'scheduledStatus', initialWidth: 230 },
    { type: 'action', typeAttributes: { rowActions: [{ label: 'Delete', name: 'delete', iconName: 'utility:delete' }] } }
];

// Scheduled paths run in batches, so a run can land a minute or more after it is due. Past this, a run
// with products but no Sales Items is treated as having run before its products arrived.
const BATCH_GRACE_SECONDS = 180;

function scheduledStatus(run, now) {
    if (!run.scheduledFor) return '';
    if (run.salesItems > 0) return 'Ran';
    const secondsToDue = Math.round((Date.parse(run.scheduledFor) - now) / 1000);
    if (secondsToDue > 0) return `Due in ${secondsToDue}s`;
    const overdue = -secondsToDue;
    if (overdue < BATCH_GRACE_SECONDS) return `Due, waiting on batch (${overdue}s)`;
    return run.products > 0 ? 'Ran before products arrived' : 'Ran, no products';
}

export default class MtohDemoHarness extends LightningElement {
    columns = COLUMNS;
    delay = '10';
    delayOptions = [
        { label: 'Right away (separate call)', value: '0' },
        { label: '10 seconds later (normal)', value: '10' },
        { label: '30 seconds later', value: '30' },
        { label: '2.5 minutes later (late)', value: '150' }
    ];
    runs = [];
    rawRuns = [];
    clockOffset = 0;
    pending = [];
    selectedIds = [];
    ticker;
    poller;

    connectedCallback() {
        this.refresh();
        // eslint-disable-next-line @lwc/lwc/no-async-operation
        this.poller = setInterval(() => this.refresh(), 5000);
        // eslint-disable-next-line @lwc/lwc/no-async-operation
        this.ticker = setInterval(() => this.tick(), 1000);
    }

    disconnectedCallback() {
        clearInterval(this.poller);
        clearInterval(this.ticker);
    }

    handleRefresh() {
        this.refresh();
    }

    handleDelayChange(event) {
        this.delay = event.detail.value;
    }

    async handleCreate() {
        try {
            const opp = await createOpportunity();
            const wait = parseInt(this.delay, 10);
            if (wait === 0) {
                await this.sendProducts(opp);
            } else {
                this.pending = [...this.pending, { id: opp.Id, name: opp.Name, remaining: wait }];
            }
            this.refresh();
        } catch (error) {
            this.toast('Could not create the opportunity', error);
        }
    }

    tick() {
        this.decorate();
        if (!this.pending.length) return;
        const due = [];
        this.pending = this.pending
            .map((run) => ({ ...run, remaining: run.remaining - 1 }))
            .filter((run) => {
                if (run.remaining > 0) return true;
                due.push(run);
                return false;
            });
        due.forEach((run) => this.sendProducts({ Id: run.id, Name: run.name }));
    }

    async sendProducts(opp) {
        try {
            await addProducts({ opportunityId: opp.Id });
            this.refresh();
        } catch (error) {
            this.toast(`Could not add products to ${opp.Name}`, error);
        }
    }

    async refresh() {
        try {
            const snap = await getRecentRuns();
            this.clockOffset = Date.parse(snap.serverNow) - Date.now();
            this.rawRuns = snap.runs;
            this.decorate();
        } catch (error) {
            // Keep the last table; the next poll will try again.
        }
    }

    // Adds the live "Scheduled flow" status to each row; runs every second.
    decorate() {
        const now = Date.now() + this.clockOffset;
        const waiting = new Map(this.pending.map((run) => [run.id, run.remaining]));
        this.runs = this.rawRuns.map((run) => ({
            ...run,
            productsAfter: waiting.has(run.id) ? `Arriving in ${waiting.get(run.id)}s` : run.productsAfter,
            scheduledStatus: scheduledStatus(run, now)
        }));
    }

    get nothingSelected() {
        return this.selectedIds.length === 0;
    }

    get deleteSelectedLabel() {
        return this.selectedIds.length ? `Delete selected (${this.selectedIds.length})` : 'Delete selected';
    }

    handleRowSelection(event) {
        this.selectedIds = event.detail.selectedRows.map((row) => row.id);
    }

    handleRowAction(event) {
        if (event.detail.action.name === 'delete') {
            this.remove([event.detail.row.id]);
        }
    }

    handleDeleteSelected() {
        this.remove([...this.selectedIds]);
    }

    async handleDeleteAll() {
        const ok = await LightningConfirm.open({
            label: 'Delete all opportunities?',
            message: 'Deletes every Opportunity in this org, the seeded ones included, and every Sales Item.',
            theme: 'error'
        });
        if (!ok) return;
        try {
            const count = await deleteAllOpportunities();
            this.afterDelete(null, count);
        } catch (error) {
            this.toast('Could not delete the opportunities', error);
        }
    }

    async remove(ids) {
        try {
            const count = await deleteOpportunities({ opportunityIds: ids });
            this.afterDelete(ids, count);
        } catch (error) {
            this.toast('Could not delete', error);
        }
    }

    afterDelete(ids, count) {
        // Drop any countdown for a deleted Opportunity; null means everything went.
        this.pending = ids ? this.pending.filter((run) => !ids.includes(run.id)) : [];
        this.selectedIds = ids ? this.selectedIds.filter((id) => !ids.includes(id)) : [];
        this.dispatchEvent(
            new ShowToastEvent({ title: `Deleted ${count} ${count === 1 ? 'opportunity' : 'opportunities'}`, variant: 'success' })
        );
        this.refresh();
    }

    toast(title, error) {
        const message = error?.body?.message || error?.message || String(error);
        this.dispatchEvent(new ShowToastEvent({ title, message, variant: 'error', mode: 'sticky' }));
    }
}
