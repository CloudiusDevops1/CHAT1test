import { LightningElement, api, track, wire } from 'lwc';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';
import { getRecord, getFieldValue } from 'lightning/uiRecordApi';
import { NavigationMixin } from 'lightning/navigation';
import { CloseActionScreenEvent } from 'lightning/actions';
import ACCOUNT_NAME_FIELD from '@salesforce/schema/Account.Name';
import getFrameworkData from '@salesforce/apex/AccountFrameworkController.getFrameworkData';
import getAvailableProducts from '@salesforce/apex/AccountFrameworkController.getAvailableProducts';
import saveFrameworkData from '@salesforce/apex/AccountFrameworkController.saveFrameworkData';
import getProductFrameworkItems from '@salesforce/apex/AccountFrameworkController.getProductFrameworkItems';
import getGeneralFrameworkPricesForYear from '@salesforce/apex/AccountFrameworkController.getGeneralFrameworkPricesForYear';

/**
 * Default open-ended ceiling used for the last quantity step when a product
 * has no rows yet, or when the existing last step cannot be split
 * @type {number}
 */
const DEFAULT_QUANTITY_CEILING = 4999999;

/**
 * Maximum number of quantity step problems listed in the save error toast
 * @type {number}
 */
const MAX_VALIDATION_MESSAGES = 6;

/**
 * Main container component for Account Framework pricing screen.
 * Displays pricing tables per product with support for multi-year pricing,
 * quantity-based tiers, and approval status tracking.
 *
 * @component accountFrameworkScreen
 * @example
 * <c-account-framework-screen record-id={accountId}></c-account-framework-screen>
 */
export default class AccountFrameworkScreen extends NavigationMixin(LightningElement) {
    /**
     * Record ID of the Account (passed by record action context)
     * @type {string}
     */
    @api recordId;

    /**
     * Framework data wrapper from Apex
     * @type {Object}
     */
    @track frameworkData = null;

    /**
     * Array of product groups with pricing data
     * @type {Array}
     */
    @track productGroups = [];

    /**
     * Loading state indicator
     * @type {boolean}
     */
    @track isLoading = true;

    /**
     * Show/hide product picker modal
     * @type {boolean}
     */
    @track showProductPicker = false;

    /**
     * Available products for the product picker
     * @type {Array}
     */
    @track availableProducts = [];

    /**
     * Account name for header display
     * @type {string}
     */
    accountName = '';

    /**
     * Framework status (Approved, Rejected, In Approval)
     * @type {string}
     */
    frameworkStatus = '';

    /**
     * Indicates if this is a general framework
     * @type {boolean}
     */
    isGeneralFramework = false;

    /**
     * Stores wired Apex result for refresh capability
     * @type {Object}
     */
    wiredFrameworkResult;

    /**
     * History stack for undo functionality
     * Stores snapshots of state before each change
     * @type {Array}
     */
    stateHistory = [];

    /**
     * Maximum number of undo states to keep in history
     * @type {number}
     */
    maxHistorySize = 50;

    /**
     * Tracks modified prices for save operation
     * Key: productId_rowIndex_year, Value: newPrice
     * @type {Object}
     */
    modifiedPrices = {};

    /**
     * Tracks if structural changes have been made (add/remove year, add/remove product)
     * @type {boolean}
     */
    hasStructuralChanges = false;

    /**
     * Wire service to fetch Account record for name display
     */
    @wire(getRecord, { recordId: '$recordId', fields: [ACCOUNT_NAME_FIELD] })
    wiredAccount({ data, error }) {
        if (data) {
            this.accountName = getFieldValue(data, ACCOUNT_NAME_FIELD) || 'Account';
        } else if (error) {
            console.error('Error fetching account:', error);
            this.accountName = 'Account';
        }
    }

    /**
     * Wire service to fetch framework data
     * Automatically invoked when recordId changes
     * If account has its own framework items, load them automatically.
     * If no account-specific items exist, start with empty screen.
     */
    @wire(getFrameworkData, { accountId: '$recordId' })
    wiredFramework(result) {
        this.wiredFrameworkResult = result;
        const { data, error } = result;

        if (data) {
            this.frameworkData = data;
            this.frameworkStatus = data.framework?.Status__c || '';
            this.isGeneralFramework = data.isGeneralFramework || false;

            // Only load products if account has its own framework items
            // hasAccountSpecificItems is true when Account_Framework_Item__c records exist for this account
            if (data.hasAccountSpecificItems && data.productGroups && data.productGroups.length > 0) {
                this.productGroups = data.productGroups;
            } else {
                this.productGroups = [];
            }

            // Clear history when data is loaded fresh
            this.stateHistory = [];
            this.isLoading = false;
        } else if (error) {
            this.handleError('Error loading framework data', error);
            this.isLoading = false;
        }
    }

    /**
     * Wire service to fetch available products based on Account's Market
     */
    @wire(getAvailableProducts, { accountId: '$recordId' })
    wiredProducts({ data, error }) {
        if (data) {
            this.availableProducts = data;
        } else if (error) {
            console.error('Error fetching available products:', error);
        }
    }

    /**
     * Computed property for page header title
     * @returns {string}
     */
    get headerTitle() {
        return `${this.accountName} Framework`;
    }

    /**
     * Checks if there are product groups to display
     * @returns {boolean}
     */
    get hasProductGroups() {
        return this.productGroups && this.productGroups.length > 0;
    }

    /**
     * Determines if Save button should be disabled
     * @returns {boolean}
     */
    get isSaveDisabled() {
        try {
            return this.isLoading || !this.hasModifications();
        } catch (error) {
            console.error('Error in isSaveDisabled:', error);
            return true;
        }
    }

    /**
     * Determines if Undo button should be disabled
     * Disabled when loading or when history stack is empty
     * @returns {boolean}
     */
    get isUndoDisabled() {
        try {
            return this.isLoading || this.stateHistory.length === 0;
        } catch (error) {
            console.error('Error in isUndoDisabled:', error);
            return true;
        }
    }

    /**
     * Gets list of existing product IDs for product picker
     * @returns {Array<string>}
     */
    get existingProductIds() {
        return this.productGroups.map(pg => pg.productId);
    }

    /**
     * Determines if the status banner should be shown
     * Only show when there are products displayed (line items exist)
     * @returns {boolean}
     */
    get showStatusBanner() {
        return this.frameworkStatus && this.productGroups && this.productGroups.length > 0;
    }

    /**
     * Computes CSS class for status banner
     * @returns {string}
     */
    get statusBannerClass() {
        const baseClass = 'slds-box slds-theme_alert-texture slds-m-bottom_medium slds-text-align_center';

        switch (this.frameworkStatus) {
            case 'Approved':
                return `${baseClass} slds-theme_success`;
            case 'Rejected':
                return `${baseClass} slds-theme_error`;
            case 'In Approval':
                return `${baseClass} slds-theme_warning`;
            default:
                return `${baseClass} slds-theme_info`;
        }
    }

    /**
     * Computes icon name for status banner
     * @returns {string}
     */
    get statusIcon() {
        switch (this.frameworkStatus) {
            case 'Approved':
                return 'utility:success';
            case 'Rejected':
                return 'utility:error';
            case 'In Approval':
                return 'utility:warning';
            default:
                return 'utility:info';
        }
    }

    /**
     * Checks if there are any modifications to save or if there's any data to save
     * @returns {boolean}
     */
    hasModifications() {
        try {
            // Check for structural changes (add/remove year, add/remove product, remove row)
            if (this.hasStructuralChanges) {
                return true;
            }

            // Check for tracked modifications
            if (Object.keys(this.modifiedPrices).length > 0) {
                return true;
            }

            // Check if there are any modified prices in productGroups
            if (this.productGroups && this.productGroups.length > 0) {
                for (const pg of this.productGroups) {
                    if (pg.rows && pg.rows.length > 0) {
                        for (const row of pg.rows) {
                            // Check if any prices are modified
                            if (row.yearPrices) {
                                for (const yearKey in row.yearPrices) {
                                    const yearPrice = row.yearPrices[yearKey];
                                    if (yearPrice && yearPrice.isModified) {
                                        return true;
                                    }
                                }
                            }
                        }
                    }
                }
            }

            return false;
        } catch (error) {
            console.error('Error in hasModifications:', error);
            return false;
        }
    }

    /**
     * Saves current state to history stack before making changes
     * Enables step-by-step undo functionality
     */
    saveStateToHistory() {
        // Create a snapshot of current state
        const snapshot = {
            productGroups: JSON.parse(JSON.stringify(this.productGroups)),
            modifiedPrices: { ...this.modifiedPrices },
            hasStructuralChanges: this.hasStructuralChanges
        };

        // Add to history stack
        this.stateHistory.push(snapshot);

        // Limit history size to prevent memory issues
        if (this.stateHistory.length > this.maxHistorySize) {
            this.stateHistory.shift();
        }
    }

    /**
     * Handles price change events from child product table
     * @param {CustomEvent} event - Event with detail: { productId, rowIndex, year, newPrice }
     */
    handlePriceChange(event) {
        try {
            let { productId, rowIndex, year, newPrice } = event.detail;

            console.log('handlePriceChange called:', { productId, rowIndex, year, newPrice });

            // Save state before making changes (for undo)
            this.saveStateToHistory();

            // Normalize year key to string for consistent map access
            const yearKey = String(year);
            const key = `${productId}_${rowIndex}_${yearKey}`;

            if (newPrice === null || newPrice === undefined || newPrice === '') {
                delete this.modifiedPrices[key];
            } else {
                this.modifiedPrices[key] = newPrice;
            }

            // Update the productGroups data structure
            this.updateProductGroupPrice(productId, rowIndex, yearKey, newPrice);
        } catch (error) {
            console.error('Error in handlePriceChange:', error);
            this.showToast('Error', 'Failed to update price: ' + error.message, 'error');
        }
    }

    /**
     * Updates price in productGroups array
     * @param {string} productId
     * @param {number} rowIndex
     * @param {string} year
     * @param {number} newPrice
     */
    updateProductGroupPrice(productId, rowIndex, year, newPrice) {
        // Use setTimeout to defer the update and avoid LWC reactivity issues
        // This prevents the error that occurs when mutating reactive properties during event handling
        setTimeout(() => {
            const yearKey = String(year);
            this.productGroups = this.productGroups.map(pg => {
                if (pg.productId === productId) {
                    const updatedRows = pg.rows.map((row, idx) => {
                        if (idx === rowIndex) {
                            const updatedYearPrices = { ...(row.yearPrices || {}) };
                            const existingCell = updatedYearPrices[yearKey] || { salesPrice: 0, requestedPrice: null, isModified: false };
                            updatedYearPrices[yearKey] = {
                                ...existingCell,
                                requestedPrice: (newPrice === null || newPrice === undefined || newPrice === '') ? null : newPrice,
                                isModified: !(newPrice === null || newPrice === undefined || newPrice === '')
                            };
                            return { ...row, yearPrices: updatedYearPrices };
                        }
                        return row;
                    });
                    return { ...pg, rows: updatedRows };
                }
                return pg;
            });
        }, 0);
    }

    /**
     * Converts a value to a whole number, dropping any decimal places
     * @param {*} value
     * @returns {number|null} integer value or null when not numeric
     */
    toInteger(value) {
        if (value === null || value === undefined || value === '') {
            return null;
        }

        const num = Number(value);
        if (isNaN(num)) {
            return null;
        }

        return Math.floor(num);
    }

    /**
     * Sorts a product's rows ascending by From and forces whole numbers.
     * Values the user typed are otherwise left untouched - steps that are not
     * consecutive are flagged in the grid and blocked when saving, not rewritten.
     * Price edits tracked in modifiedPrices are re-keyed so they follow rows that moved.
     * @param {string} productId
     * @param {Array} rows - rows to sort (not mutated)
     * @returns {Array} sorted rows
     */
    sortProductRows(productId, rows) {
        if (!rows || !Array.isArray(rows) || rows.length === 0) {
            return [];
        }

        // Keep track of where each row started so tracked price edits can follow it
        const decoratedRows = rows.map((row, oldIndex) => ({ row, oldIndex }));
        decoratedRows.sort((a, b) => {
            const aFrom = this.toInteger(a.row.fromQty);
            const bFrom = this.toInteger(b.row.fromQty);
            return (aFrom === null ? 0 : aFrom) - (bFrom === null ? 0 : bFrom);
        });

        const sortedRows = decoratedRows.map(decorated => {
            const fromQty = this.toInteger(decorated.row.fromQty);
            const toQty = this.toInteger(decorated.row.toQty);
            return {
                ...decorated.row,
                fromQty: fromQty === null ? 0 : fromQty,
                toQty: toQty === null ? DEFAULT_QUANTITY_CEILING : toQty
            };
        });

        this.remapModifiedPrices(productId, decoratedRows.map(decorated => decorated.oldIndex));

        return sortedRows;
    }

    /**
     * Checks every product's quantity steps against the rules:
     * whole numbers, first step starts at 0, To is never lower than From, and
     * each To is the next step's From minus 1.
     * @returns {Array<string>} list of problems found, empty when all steps are valid
     */
    validateQuantitySteps() {
        const problems = [];

        if (!this.productGroups || !Array.isArray(this.productGroups)) {
            return problems;
        }

        this.productGroups.forEach(pg => {
            const rows = (pg && Array.isArray(pg.rows)) ? pg.rows : [];
            if (rows.length === 0) {
                return;
            }

            const productName = pg.productName || 'Product';

            rows.forEach((row, rowIndex) => {
                const fromQty = this.toInteger(row.fromQty);
                const toQty = this.toInteger(row.toQty);

                if (fromQty === null || toQty === null) {
                    problems.push(`${productName}: every quantity step needs a From and a To value`);
                    return;
                }

                if (rowIndex === 0 && fromQty !== 0 && fromQty !== 1) {
                    problems.push(`${productName}: the first quantity step must start at 0 or 1 (found ${fromQty})`);
                }

                if (toQty < fromQty) {
                    problems.push(`${productName}: step ${fromQty} - ${toQty} ends before it starts`);
                    return;
                }

                const nextRow = rows[rowIndex + 1];
                if (nextRow) {
                    const nextFromQty = this.toInteger(nextRow.fromQty);
                    if (nextFromQty !== null && toQty !== nextFromQty - 1) {
                        problems.push(
                            `${productName}: step ending ${toQty} must be followed by a step starting at ${toQty + 1} (found ${nextFromQty})`
                        );
                    }
                }
            });
        });

        return problems;
    }

    /**
     * Re-keys modifiedPrices after rows of a product changed position
     * @param {string} productId
     * @param {Array<number>} oldIndexOrder - oldIndexOrder[newIndex] = oldIndex
     */
    remapModifiedPrices(productId, oldIndexOrder) {
        const isUnchanged = oldIndexOrder.every((oldIndex, newIndex) => oldIndex === newIndex);
        if (isUnchanged) {
            return;
        }

        const newIndexByOldIndex = {};
        oldIndexOrder.forEach((oldIndex, newIndex) => {
            newIndexByOldIndex[oldIndex] = newIndex;
        });

        const remappedPrices = {};
        Object.keys(this.modifiedPrices).forEach(key => {
            const parts = key.split('_');
            const mappedIndex = newIndexByOldIndex[parseInt(parts[1], 10)];

            if (parts[0] === productId && mappedIndex !== undefined) {
                remappedPrices[`${productId}_${mappedIndex}_${parts[2]}`] = this.modifiedPrices[key];
            } else {
                remappedPrices[key] = this.modifiedPrices[key];
            }
        });

        this.modifiedPrices = remappedPrices;
    }

    /**
     * Handles From/To quantity change events from child product table.
     * The edited value is applied, the neighbouring step is adjusted so the
     * steps stay consecutive, and the rows are re-sorted by From.
     * @param {CustomEvent} event - Event with detail: { productId, rowIndex, boundary, value, wasAdjusted, adjustReason }
     */
    handleQuantityChange(event) {
        try {
            const { productId, rowIndex, boundary, value, wasAdjusted, adjustReason } = event.detail;

            if (rowIndex === null || rowIndex === undefined || value === null || value === undefined) {
                return;
            }

            const productGroup = this.productGroups.find(pg => pg.productId === productId);
            const currentRow = productGroup && productGroup.rows ? productGroup.rows[rowIndex] : null;

            if (!currentRow) {
                return;
            }

            // Nothing to apply when the sanitized value matches what is already stored
            const currentValue = this.toInteger(boundary === 'from' ? currentRow.fromQty : currentRow.toQty);
            if (currentValue === value) {
                if (wasAdjusted && adjustReason) {
                    this.showToast('Warning', adjustReason, 'warning');
                }
                return;
            }

            // Save state before making changes (for undo)
            this.saveStateToHistory();

            this.productGroups = this.productGroups.map(pg => {
                if (pg.productId !== productId) {
                    return pg;
                }

                const updatedRows = pg.rows.map(row => ({ ...row }));

                if (boundary === 'from') {
                    updatedRows[rowIndex].fromQty = value;
                    // Previous step ends one unit before this one starts
                    if (rowIndex > 0) {
                        updatedRows[rowIndex - 1].toQty = value - 1;
                    }
                } else {
                    updatedRows[rowIndex].toQty = value;
                    // Next step starts one unit after this one ends
                    if (rowIndex < updatedRows.length - 1) {
                        updatedRows[rowIndex + 1].fromQty = value + 1;
                    }
                }

                return { ...pg, rows: this.sortProductRows(productId, updatedRows) };
            });

            // Mark that structural changes have been made
            this.hasStructuralChanges = true;

            if (wasAdjusted && adjustReason) {
                this.showToast('Warning', adjustReason, 'warning');
            }
        } catch (error) {
            console.error('Error in handleQuantityChange:', error);
            this.showToast('Error', 'Failed to update quantity step: ' + error.message, 'error');
        }
    }

    /**
     * Handles add row events from child product table.
     * Appends a new quantity step at the bottom of the product's table by
     * splitting the open ended last step, copying the prices of the row above.
     * @param {CustomEvent} event - Event with detail: { productId }
     */
    handleAddRow(event) {
        try {
            const { productId } = event.detail;

            const productGroup = this.productGroups.find(pg => pg.productId === productId);
            if (!productGroup) {
                return;
            }

            // Save state before making changes (for undo)
            this.saveStateToHistory();

            this.productGroups = this.productGroups.map(pg => {
                if (pg.productId !== productId) {
                    return pg;
                }

                const years = Array.isArray(pg.years) ? pg.years : [];
                const updatedRows = (pg.rows || []).map(row => ({ ...row }));

                // First step of an empty product covers the whole range
                if (updatedRows.length === 0) {
                    updatedRows.push({
                        fromQty: 0,
                        toQty: DEFAULT_QUANTITY_CEILING,
                        isSelected: true,
                        yearPrices: this.buildEmptyYearPrices(years)
                    });

                    return { ...pg, rows: updatedRows };
                }

                const lastRow = updatedRows[updatedRows.length - 1];
                const lastFromQty = this.toInteger(lastRow.fromQty) || 0;
                const lastToQty = this.toInteger(lastRow.toQty);
                let newFromQty;
                let newToQty;

                if (lastToQty !== null && lastToQty > lastFromQty) {
                    // Split the last step - the new row takes over the ceiling
                    newFromQty = lastFromQty + 1;
                    newToQty = lastToQty;
                    lastRow.toQty = newFromQty - 1;
                } else {
                    // Last step is only one unit wide, extend past it instead
                    newFromQty = (lastToQty === null ? lastFromQty : lastToQty) + 1;
                    newToQty = Math.max(DEFAULT_QUANTITY_CEILING, newFromQty);
                }

                updatedRows.push({
                    fromQty: newFromQty,
                    toQty: newToQty,
                    isSelected: true,
                    yearPrices: this.copyYearPrices(lastRow, years)
                });

                return { ...pg, rows: this.sortProductRows(productId, updatedRows) };
            });

            // Mark that structural changes have been made
            this.hasStructuralChanges = true;

            this.showToast('Success', 'Quantity step added', 'success');
        } catch (error) {
            console.error('Error in handleAddRow:', error);
            this.showToast('Error', 'Failed to add quantity step: ' + error.message, 'error');
        }
    }

    /**
     * Builds an empty year price map for a brand new row
     * @param {Array<number>} years
     * @returns {Object}
     */
    buildEmptyYearPrices(years) {
        const yearPrices = {};

        years.forEach(year => {
            yearPrices[String(year)] = {
                salesPrice: 0,
                requestedPrice: null,
                isModified: false
            };
        });

        return yearPrices;
    }

    /**
     * Copies the prices of an existing row into a new row, one entry per year
     * @param {Object} sourceRow - row to copy the prices from
     * @param {Array<number>} years
     * @returns {Object}
     */
    copyYearPrices(sourceRow, years) {
        const yearPrices = {};

        years.forEach(year => {
            const yearKey = String(year);
            const sourceCell = sourceRow && sourceRow.yearPrices ? sourceRow.yearPrices[yearKey] : null;

            yearPrices[yearKey] = sourceCell
                ? {
                    salesPrice: sourceCell.salesPrice,
                    requestedPrice: sourceCell.requestedPrice,
                    originalSalesPrice: sourceCell.originalSalesPrice,
                    isModified: sourceCell.isModified
                }
                : {
                    salesPrice: 0,
                    requestedPrice: null,
                    isModified: false
                };
        });

        return yearPrices;
    }

    /**
     * Handles remove row events from child product table
     * @param {CustomEvent} event - Event with detail: { productId, rowIndex, fromQty, toQty }
     */
    handleRemoveRow(event) {
        const { productId, rowIndex } = event.detail;

        // Guard against missing rowIndex
        if (rowIndex === null || rowIndex === undefined) {
            return;
        }

        // Save state before making changes (for undo)
        this.saveStateToHistory();

        // Remove row from productGroups and close the gap it leaves behind so
        // the remaining steps stay consecutive
        this.productGroups = this.productGroups.map(pg => {
            if (pg.productId !== productId) {
                return pg;
            }

            const removedRow = pg.rows[rowIndex];
            const updatedRows = pg.rows
                .filter((row, idx) => idx !== rowIndex)
                .map(row => ({ ...row }));

            if (updatedRows.length > 0 && removedRow) {
                if (rowIndex === 0) {
                    // The step that moved up to the top takes over the range start (0 or 1)
                    updatedRows[0].fromQty = this.toInteger(removedRow.fromQty);
                } else if (rowIndex >= updatedRows.length) {
                    // Removed the last step - the one above inherits the ceiling
                    updatedRows[updatedRows.length - 1].toQty = this.toInteger(removedRow.toQty);
                } else {
                    // The step above stretches over the removed range
                    updatedRows[rowIndex - 1].toQty = this.toInteger(updatedRows[rowIndex].fromQty) - 1;
                }
            }

            return { ...pg, rows: this.sortProductRows(productId, updatedRows) };
        });

        // Clear any modifications for this row
        Object.keys(this.modifiedPrices).forEach(key => {
            if (key.startsWith(`${productId}_${rowIndex}_`)) {
                delete this.modifiedPrices[key];
            }
        });

        // Also update keys for rows after the removed row (shift indices down)
        const newModifiedPrices = {};
        Object.keys(this.modifiedPrices).forEach(key => {
            const parts = key.split('_');
            if (parts[0] === productId) {
                const keyRowIndex = parseInt(parts[1], 10);
                if (keyRowIndex > rowIndex) {
                    // Shift index down by 1
                    newModifiedPrices[`${productId}_${keyRowIndex - 1}_${parts[2]}`] = this.modifiedPrices[key];
                } else {
                    newModifiedPrices[key] = this.modifiedPrices[key];
                }
            } else {
                newModifiedPrices[key] = this.modifiedPrices[key];
            }
        });
        this.modifiedPrices = newModifiedPrices;

        // Mark that structural changes have been made
        this.hasStructuralChanges = true;

        this.showToast('Success', 'Row removed from product', 'success');
    }

    /**
     * Handles remove product event from child table
     * @param {CustomEvent} event - Event with detail: { productId }
     */
    handleRemoveProduct(event) {
        const { productId } = event.detail;

        // Save state before making changes (for undo)
        this.saveStateToHistory();

        // Remove product from productGroups
        this.productGroups = this.productGroups.filter(pg => pg.productId !== productId);

        // Clear any modifications for this product
        Object.keys(this.modifiedPrices).forEach(key => {
            if (key.startsWith(`${productId}_`)) {
                delete this.modifiedPrices[key];
            }
        });

        // Mark that structural changes have been made
        this.hasStructuralChanges = true;

        this.showToast('Success', 'Product removed from framework', 'success');
    }

    /**
     * Handles remove year event from child table
     * @param {CustomEvent} event - Event with detail: { productId, year }
     */
    handleRemoveYear(event) {
        const { productId, year } = event.detail;

        // Save state before making changes (for undo)
        this.saveStateToHistory();

        // Remove year from product group
        this.productGroups = this.productGroups.map(pg => {
            if (pg.productId === productId) {
                const updatedYears = pg.years.filter(y => y !== year);
                const updatedRows = pg.rows.map(row => {
                    const updatedYearPrices = { ...row.yearPrices };
                    delete updatedYearPrices[year];
                    return { ...row, yearPrices: updatedYearPrices };
                });
                return { ...pg, years: updatedYears, rows: updatedRows };
            }
            return pg;
        });

        // Clear modifications for this year
        Object.keys(this.modifiedPrices).forEach(key => {
            if (key.startsWith(`${productId}_`) && key.endsWith(`_${year}`)) {
                delete this.modifiedPrices[key];
            }
        });

        // Mark that structural changes have been made
        this.hasStructuralChanges = true;

        this.showToast('Success', `Year ${year} removed from product`, 'success');
    }

    /**
     * Handles add year event from child table
     * Adds a new year column with sales prices fetched from General Framework
     * If no General Framework prices found, copies values from the previous year
     * @param {CustomEvent} event - Event with detail: { productId, year }
     */
    async handleAddYear(event) {
        const { productId, year } = event.detail;

        // Save state before making changes (for undo)
        this.saveStateToHistory();

        try {
            // Fetch sales prices from General Framework for this product and year
            const generalFrameworkPrices = await getGeneralFrameworkPricesForYear({
                accountId: this.recordId,
                productId: productId,
                year: year
            });

            const newYearKey = String(year);
            const previousYearKey = String(year - 1);

            // Add year to product group
            this.productGroups = this.productGroups.map(pg => {
                if (pg.productId === productId) {
                    // Add new year to years array
                    const updatedYears = [...pg.years, year].sort((a, b) => a - b);

                    // Add new year prices to each row using General Framework prices
                    const updatedRows = pg.rows.map(row => {
                        const updatedYearPrices = { ...row.yearPrices };

                        // Build range key to match General Framework data
                        const rangeKey = String(row.fromQty) + '-' + String(row.toQty);

                        // Get sales price from General Framework
                        let salesPrice = generalFrameworkPrices && generalFrameworkPrices[rangeKey]
                            ? generalFrameworkPrices[rangeKey]
                            : null;

                        // If no General Framework price, copy from previous year
                        let requestedPrice = null;
                        if (salesPrice === null) {
                            const previousYearData = row.yearPrices[previousYearKey];
                            if (previousYearData) {
                                // Copy sales price from previous year
                                salesPrice = previousYearData.salesPrice || 0;
                                // Also copy requested price if it exists
                                requestedPrice = previousYearData.requestedPrice || null;
                            } else {
                                // No previous year data, default to 0
                                salesPrice = 0;
                            }
                        }

                        // Create new year price entry
                        updatedYearPrices[newYearKey] = {
                            salesPrice: salesPrice,
                            requestedPrice: requestedPrice,
                            isModified: false
                        };

                        return { ...row, yearPrices: updatedYearPrices };
                    });

                    return { ...pg, years: updatedYears, rows: updatedRows };
                }
                return pg;
            });

            // Mark that structural changes have been made
            this.hasStructuralChanges = true;

            this.showToast('Success', `Year ${year} added to product`, 'success');

        } catch (error) {
            console.error('Error fetching General Framework prices:', error);
            this.showToast('Error', 'Failed to fetch prices for new year: ' + (error.body?.message || error.message), 'error');
        }
    }

    /**
     * Opens product picker modal
     */
    handleAddProduct() {
        this.showProductPicker = true;
    }

    /**
     * Handles product selection from picker modal
     * Fetches existing framework items for the product (account-specific or general)
     * @param {CustomEvent} event - Event with detail: { productId, productName }
     */
    async handleProductSelected(event) {
        const { productId, productName } = event.detail;
        this.showProductPicker = false;

        // Save state before making changes (for undo)
        this.saveStateToHistory();

        try {
            // Fetch existing framework items for this product
            const productGroup = await getProductFrameworkItems({
                accountId: this.recordId,
                productId: productId
            });

            if (productGroup) {
                // Use the fetched product group data
                this.productGroups = [...this.productGroups, productGroup];
                // Mark that structural changes have been made
                this.hasStructuralChanges = true;
                this.showToast('Success', `Product "${productName}" added with existing framework data`, 'success');
            } else {
                // No existing data found - create empty product group with current year
                const newProductGroup = {
                    productId: productId,
                    productName: productName,
                    years: [new Date().getFullYear()],
                    rows: []
                };
                this.productGroups = [...this.productGroups, newProductGroup];
                // Mark that structural changes have been made
                this.hasStructuralChanges = true;
                this.showToast('Success', `Product "${productName}" added to framework`, 'success');
            }
        } catch (error) {
            console.error('Error fetching product framework items:', error);
            // Fallback to empty product group on error
            const newProductGroup = {
                productId: productId,
                productName: productName,
                years: [new Date().getFullYear()],
                rows: []
            };
            this.productGroups = [...this.productGroups, newProductGroup];
            this.showToast('Warning', `Product "${productName}" added without existing framework data`, 'warning');
        }
    }

    /**
     * Closes product picker modal
     */
    handleProductPickerCancel() {
        this.showProductPicker = false;
    }

    /**
     * Saves all modified pricing data
     */
    async handleSavePricing() {
        if (!this.hasModifications()) {
            this.showToast('Warning', 'No changes to save', 'warning');
            return;
        }

        // Quantity steps must be consecutive whole numbers starting at 0
        const stepProblems = this.validateQuantitySteps();
        if (stepProblems.length > 0) {
            const shownProblems = stepProblems.slice(0, MAX_VALIDATION_MESSAGES);
            let message = shownProblems.join('\n');

            if (stepProblems.length > shownProblems.length) {
                message += `\n...and ${stepProblems.length - shownProblems.length} more`;
            }

            this.showToast('Cannot save - quantity steps are not consecutive', message, 'error', 'sticky');
            return;
        }

        this.isLoading = true;

        try {
            // Prepare save data structure
            const saveData = this.prepareSaveData();

            // Debug: Log the data being sent
            console.log('Save data being sent:', JSON.stringify(saveData, null, 2));
            console.log('Number of items:', saveData.length);

            const result = await saveFrameworkData({
                accountId: this.recordId,
                itemsJson: JSON.stringify(saveData)
            });

            // Clear modification trackers
            this.modifiedPrices = {};
            this.hasStructuralChanges = false;

            // Show success toast
            this.showToast('Success', 'Pricing data saved successfully', 'success');

            // Close the action modal
            this.dispatchEvent(new CloseActionScreenEvent());

            // Navigate to the Account Framework record
            if (result && result.frameworkId) {
                this[NavigationMixin.Navigate]({
                    type: 'standard__recordPage',
                    attributes: {
                        recordId: result.frameworkId,
                        objectApiName: 'Account_Framework__c',
                        actionName: 'view'
                    }
                });
            }
        } catch (error) {
            this.handleError('Error saving pricing data', error);
        } finally {
            this.isLoading = false;
        }
    }

    /**
     * Handles undo button click
     * Restores the previous state from the history stack (step-by-step undo)
     */
    handleUndo() {
        if (this.stateHistory.length === 0) {
            this.showToast('Warning', 'No changes to undo', 'warning');
            return;
        }

        // Pop the last state from history
        const previousState = this.stateHistory.pop();

        // Restore the previous state
        this.productGroups = previousState.productGroups;
        this.modifiedPrices = previousState.modifiedPrices;
        this.hasStructuralChanges = previousState.hasStructuralChanges;

        this.showToast('Success', 'Last change undone', 'success');
    }

    /**
     * Prepares data structure for save operation
     * Creates a flat array of FrameworkItemInput objects matching Apex structure
     * Saves ALL items (not just modified ones) to ensure complete data persistence
     * @returns {Array}
     */
    prepareSaveData() {
        const items = [];

        try {
            if (!this.productGroups || !Array.isArray(this.productGroups)) {
                console.warn('prepareSaveData: productGroups is not an array');
                return items;
            }

            this.productGroups.forEach(pg => {
                if (!pg || !pg.productId) {
                    console.warn('prepareSaveData: Invalid product group', pg);
                    return;
                }

                if (!pg.rows || !Array.isArray(pg.rows)) {
                    console.warn('prepareSaveData: Product group has no rows', pg.productId);
                    return;
                }

                if (!pg.years || !Array.isArray(pg.years)) {
                    console.warn('prepareSaveData: Product group has no years', pg.productId);
                    return;
                }

                pg.rows.forEach((row, rowIndex) => {
                    // Create one item per year for this row (save ALL items, not just modified)
                    pg.years.forEach(year => {
                        const yearKey = String(year);
                        const priceKey = `${pg.productId}_${rowIndex}_${yearKey}`;

                        // Get the year price data
                        const yearPriceObj = row.yearPrices ? row.yearPrices[yearKey] : null;
                        const salesPrice = yearPriceObj ? yearPriceObj.salesPrice : 0;

                        // Get requested price from modifications or original data
                        let requestedPrice = this.modifiedPrices[priceKey];
                        if (requestedPrice === undefined && yearPriceObj) {
                            requestedPrice = yearPriceObj.requestedPrice;
                        }

                        // Create item for this specific year/row/product combination
                        const item = {
                            productId: pg.productId,
                            year: year,
                            fromQty: row.fromQty || 0,
                            toQty: row.toQty || 0,
                            salesPrice: salesPrice || 0,
                            requestedPrice: requestedPrice !== undefined ? requestedPrice : null,
                            isSelected: true // Mark all items as selected for saving
                        };

                        items.push(item);
                    });
                });
            });
        } catch (error) {
            console.error('Error in prepareSaveData:', error);
            throw error;
        }

        return items;
    }

    /**
     * Displays toast notification
     * @param {string} title
     * @param {string} message
     * @param {string} variant - success, error, warning, info
     * @param {string} [mode] - dismissable (default), pester or sticky
     */
    showToast(title, message, variant, mode) {
        const event = new ShowToastEvent({
            title: title,
            message: message,
            variant: variant,
            mode: mode || 'dismissable'
        });
        this.dispatchEvent(event);
    }

    /**
     * Handles errors and displays error toast
     * @param {string} title
     * @param {Error} error
     */
    handleError(title, error) {
        let message = 'An unexpected error occurred';

        if (error) {
            if (error.body && error.body.message) {
                message = error.body.message;
            } else if (error.message) {
                message = error.message;
            } else if (typeof error === 'string') {
                message = error;
            }
        }

        console.error(title, error);
        this.showToast(title, message, 'error');
    }
}