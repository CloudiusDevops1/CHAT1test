/**
 * @description Screen quick action that replaces the standard "Add Products" button on
 *              Order. Page 1 searches the Standard Price Book and multi-selects products;
 *              page 2 lets the user set Quantity and Shipment Date (which together drive
 *              Unit Price via the Account Framework logic, falling back to List Price) and
 *              edit each line before saving them as OrderItems.
 * @author iCloudius
 * @date 2026
 */
import { LightningElement, api, track, wire } from 'lwc';
import { CurrentPageReference } from 'lightning/navigation';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';
import { CloseActionScreenEvent } from 'lightning/actions';
import { loadStyle } from 'lightning/platformResourceLoader';
import MODAL_STYLE from '@salesforce/resourceUrl/addProductsToOrderModal';
import getStandardPricebookEntries from '@salesforce/apex/OrderProductsController.GetStandardPricebookEntries';
import computeSalesPrice from '@salesforce/apex/OrderProductsController.ComputeSalesPrice';
import saveLines from '@salesforce/apex/OrderProductsController.SaveLines';

const SEARCH_DELAY = 300;

const COLUMNS = [
    { label: 'Product Name', fieldName: 'Name', type: 'text', wrapText: true },
    { label: 'Product Code', fieldName: 'ProductCode', type: 'text', initialWidth: 120 },
    { label: 'Product Description', fieldName: 'Description', type: 'text', wrapText: true },
    { label: 'Product Family', fieldName: 'Family', type: 'text', initialWidth: 150 }
];

export default class AddProductsToOrder extends LightningElement {
    columns = COLUMNS;

    /** @type {string} */
    _recordId;

    /** Current wizard step: 1 = search, 2 = edit selected. */
    @track step = 1;

    /** Rows returned by the current search. */
    @track allRows = [];

    /** Lines being edited on page 2. */
    @track lines = [];

    searchTerm = '';
    isLoading = false;
    isSaving = false;
    showSelectedOnly = false;

    /** Master selection keyed by PricebookEntryId, persisted across searches. */
    selectedMap = new Map();

    _searchTimeout;

    /** Widen the quick action modal once, so the page-2 grid fits without scrolling. */
    connectedCallback() {
        loadStyle(this, MODAL_STYLE).catch(() => {
            // Non-fatal: the grid still works with the default width + inner scroll.
        });
    }

    /**
     * LWC quick actions set recordId through a property setter rather than at
     * connectedCallback time, so load products once the id arrives.
     */
    @api
    set recordId(value) {
        this._recordId = value;
        if (value) {
            this.loadProducts();
        }
    }
    get recordId() {
        return this._recordId;
    }

    /** Fallback: capture the record id from the host page reference if the quick action
     *  did not inject recordId. */
    @wire(CurrentPageReference)
    capturePageRef(ref) {
        const refId = ref && ref.attributes && ref.attributes.recordId;
        if (!this._recordId && refId) {
            this._recordId = refId;
            this.loadProducts();
        }
    }

    // ---------------------------------------------------------------- data load

    /**
     * @description Loads Standard Price Book products for the current search term.
     */
    async loadProducts() {
        this.isLoading = true;
        try {
            const data = await getStandardPricebookEntries({ SearchTerm: this.searchTerm });
            this.allRows = data;
        } catch (error) {
            this.showToast('Error loading products', this.reduceError(error), 'error');
        } finally {
            this.isLoading = false;
        }
    }

    // ---------------------------------------------------------------- page 1 UI

    get isStepOne() {
        return this.step === 1;
    }

    get isStepTwo() {
        return this.step === 2;
    }

    /** Rows shown in the datatable (all results, or just the selected ones). */
    get displayedRows() {
        if (this.showSelectedOnly) {
            return Array.from(this.selectedMap.values());
        }
        return this.allRows;
    }

    /** Key list bound to the datatable so checkboxes reflect the master selection. */
    get selectedRowIds() {
        return Array.from(this.selectedMap.keys());
    }

    get selectedCount() {
        return this.selectedMap.size;
    }

    get showSelectedLabel() {
        return `Show Selected (${this.selectedCount})`;
    }

    get isNextDisabled() {
        return this.selectedCount === 0;
    }

    get hasNoResults() {
        return !this.isLoading && this.displayedRows.length === 0;
    }

    handleSearch(event) {
        const value = event.target.value;
        window.clearTimeout(this._searchTimeout);
        this._searchTimeout = setTimeout(() => {
            this.searchTerm = value;
            this.showSelectedOnly = false;
            this.loadProducts();
        }, SEARCH_DELAY);
    }

    handleToggleShowSelected() {
        this.showSelectedOnly = !this.showSelectedOnly;
    }

    /**
     * @description Syncs the master selection with the rows currently visible.
     */
    handleRowSelection(event) {
        const selectedIds = new Set(event.detail.selectedRows.map((r) => r.PricebookEntryId));
        this.displayedRows.forEach((row) => {
            if (selectedIds.has(row.PricebookEntryId)) {
                this.selectedMap.set(row.PricebookEntryId, row);
            } else {
                this.selectedMap.delete(row.PricebookEntryId);
            }
        });
        // Reassign to trigger reactivity on the derived getters.
        this.selectedMap = new Map(this.selectedMap);
    }

    // ---------------------------------------------------------------- navigation

    handleNext() {
        if (this.isNextDisabled) {
            return;
        }
        this.lines = Array.from(this.selectedMap.values()).map((row, index) => ({
            key: row.PricebookEntryId,
            rowNumber: index + 1,
            pricebookEntryId: row.PricebookEntryId,
            productId: row.ProductId,
            productName: row.Name,
            productCode: row.ProductCode,
            listPrice: row.ListPrice,
            quantity: null,
            lineDescription: '',
            requestedDate: null,
            serviceDate: null,
            ignoreShipDateValidation: false,
            salesPrice: null
        }));
        this.step = 2;
    }

    handleBack() {
        this.step = 1;
    }

    // ---------------------------------------------------------------- page 2 UI

    findLine(key) {
        return this.lines.find((l) => l.key === key);
    }

    /**
     * @description Recomputes Unit Price whenever Quantity or Shipment Date changes. Unit
     *              Price is derived from the Account Framework logic keyed on the year of the
     *              Shipment Date (Service_Date__c); it clears until both values are present.
     */
    async recomputePrice(line) {
        if (line.quantity === null || line.quantity === undefined || !line.serviceDate) {
            line.salesPrice = null;
            this.lines = [...this.lines];
            return;
        }
        try {
            const price = await computeSalesPrice({
                OrderId: this._recordId,
                ProductId: line.productId,
                Quantity: line.quantity,
                ServiceDate: line.serviceDate
            });
            line.salesPrice = price === null || price === undefined ? line.listPrice : price;
        } catch (error) {
            this.showToast('Error calculating price', this.reduceError(error), 'error');
        }
        this.lines = [...this.lines];
    }

    handleQuantityChange(event) {
        const line = this.findLine(event.target.dataset.key);
        if (!line) {
            return;
        }
        const raw = event.target.value;
        line.quantity = raw === '' || raw === null ? null : Number(raw);
        this.recomputePrice(line);
    }

    handleShipmentDateChange(event) {
        const line = this.findLine(event.target.dataset.key);
        if (!line) {
            return;
        }
        line.serviceDate = event.target.value || null;
        this.recomputePrice(line);
    }

    handleRequestedDateChange(event) {
        const line = this.findLine(event.target.dataset.key);
        if (line) {
            line.requestedDate = event.target.value || null;
        }
    }

    handleSalesPriceChange(event) {
        const line = this.findLine(event.target.dataset.key);
        if (line) {
            const raw = event.target.value;
            line.salesPrice = raw === '' || raw === null ? null : Number(raw);
        }
    }

    handleDescriptionChange(event) {
        const line = this.findLine(event.target.dataset.key);
        if (line) {
            line.lineDescription = event.target.value;
        }
    }

    handleIgnoreShipDateChange(event) {
        const line = this.findLine(event.target.dataset.key);
        if (line) {
            line.ignoreShipDateValidation = event.target.checked;
        }
    }

    handleDeleteRow(event) {
        const key = event.target.dataset.key;
        this.selectedMap.delete(key);
        this.selectedMap = new Map(this.selectedMap);
        this.lines = this.lines
            .filter((l) => l.key !== key)
            .map((l, index) => ({ ...l, rowNumber: index + 1 }));
        if (this.lines.length === 0) {
            this.step = 1;
        }
    }

    get isSaveDisabled() {
        return this.isSaving || this.lines.length === 0;
    }

    // ---------------------------------------------------------------- save

    async handleSave() {
        const missingQty = this.lines.some((l) => l.quantity === null || l.quantity === undefined);
        if (missingQty) {
            this.showToast('Quantity required', 'Enter a quantity for every product before saving.', 'warning');
            return;
        }
        const missingDates = this.lines.some((l) => !l.requestedDate || !l.serviceDate);
        if (missingDates) {
            this.showToast('Dates required', 'Enter a Requested Date and Shipment Date for every product before saving.', 'warning');
            return;
        }

        this.isSaving = true;
        try {
            await saveLines({
                OrderId: this._recordId,
                LinesJson: JSON.stringify(
                    this.lines.map((l) => ({
                        PricebookEntryId: l.pricebookEntryId,
                        Quantity: l.quantity,
                        SalesPrice: l.salesPrice,
                        LineDescription: l.lineDescription,
                        RequestedDate: l.requestedDate,
                        ServiceDate: l.serviceDate,
                        IgnoreShipDateValidation: l.ignoreShipDateValidation
                    }))
                )
            });
            this.showToast('Success', `${this.lines.length} product(s) added.`, 'success');
            this.closeAction();
        } catch (error) {
            this.showToast('Could not add products', this.reduceError(error), 'error');
        } finally {
            this.isSaving = false;
        }
    }

    handleCancel() {
        this.closeAction();
    }

    /**
     * @description Requests close. When hosted by the Aura quick action
     *              (AddProductsToOrderQA), the `close` event triggers force:refreshView —
     *              refreshing the record page and the standard Order Products related list —
     *              then force:closeQuickAction. CloseActionScreenEvent is dispatched too as a
     *              fallback so the component still closes if used directly as an LWC
     *              ScreenAction (where it is a no-op under Aura hosting).
     */
    closeAction() {
        this.dispatchEvent(new CustomEvent('close'));
        this.dispatchEvent(new CloseActionScreenEvent());
    }

    // ---------------------------------------------------------------- helpers

    showToast(title, message, variant) {
        this.dispatchEvent(new ShowToastEvent({ title, message, variant }));
    }

    /**
     * @description Flattens an Apex/LDS error into a readable string.
     */
    reduceError(error) {
        if (Array.isArray(error?.body)) {
            return error.body.map((e) => e.message).join(', ');
        }
        if (error?.body?.message) {
            return error.body.message;
        }
        return error?.message || 'Unknown error';
    }
}