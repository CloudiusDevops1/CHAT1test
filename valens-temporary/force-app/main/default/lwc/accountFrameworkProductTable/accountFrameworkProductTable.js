import { LightningElement, api } from 'lwc';

/**
 * Upper bound allowed for the open-ended quantity step (last row "To")
 * @type {number}
 */
const MAX_QUANTITY = 999999999;

/**
 * Child component that renders a single product's pricing table
 * Displays checkboxes, quantity ranges, and year columns with editable prices
 */
export default class AccountFrameworkProductTable extends LightningElement {
    /**
     * ProductGroupWrapper object containing:
     * - productId: Id
     * - productName: String
     * - years: [Integer] - e.g., [2026, 2027, 2028, 2029, 2030, 2031, 2032]
     * - rows: [PricingRowWrapper]
     */
    @api productGroup;

    /**
     * Framework status for color formatting
     * Values: 'Approved', 'Rejected', 'In Approval', etc.
     */
    @api status;

    /**
     * If true, disable editing (for related list view)
     */
    @api readOnly = false;

    /**
     * Get product name for display
     */
    get productName() {
        return this.productGroup?.productName || '';
    }

    /**
     * Get product ID
     */
    get productId() {
        return this.productGroup?.productId || '';
    }

    /**
     * Get array of years for table headers
     */
    get years() {
        return this.productGroup?.years || [];
    }

    /**
     * Get pricing rows with formatted data and quantity edit bounds
     */
    get rows() {
        if (!this.productGroup || !Array.isArray(this.productGroup.rows)) {
            return [];
        }

        return this.productGroup.rows.map((row, rowIndex) => {
            // Defensive check for row structure
            if (!row) {
                return {
                    rowKey: `row-${rowIndex}`,
                    formattedFromQty: '',
                    formattedToQty: '',
                    yearPriceList: []
                };
            }

            const stepErrors = this.getStepErrors(rowIndex);
            const isFirstRow = rowIndex === 0;

            return {
                ...row,
                // Index based key - quantity steps are re-sorted on every edit,
                // so From values are not a safe (unique) key while a row is being changed
                rowKey: `row-${rowIndex}`,
                formattedFromQty: this.formatQuantity(row.fromQty),
                formattedToQty: this.formatQuantity(row.toQty),
                isFirstRow: isFirstRow,
                fromInputClass: stepErrors.fromError ? 'quantity-input quantity-error' : 'quantity-input',
                toInputClass: stepErrors.toError ? 'quantity-input quantity-error' : 'quantity-input',
                fromTitle: stepErrors.fromError
                    || (isFirstRow ? 'The first quantity step must start at 0 or 1' : ''),
                toTitle: stepErrors.toError || '',
                yearPriceList: this.buildYearPriceList(row)
            };
        });
    }

    /**
     * Check if there are any rows to display
     */
    get hasRows() {
        return this.rows && this.rows.length > 0;
    }

    /**
     * Check if component is in edit mode (not read-only)
     */
    get isEditable() {
        return !this.readOnly;
    }

    /**
     * Build year price list for a row with formatted data and cell classes
     * @param {Object} row - pricing row
     * @returns {Array} array of year price objects
     */
    buildYearPriceList(row) {
        if (!row || !row.yearPrices || !this.years || !Array.isArray(this.years)) {
            return [];
        }

        // Create a safe array to avoid undefined items
        const safeYears = this.years.filter(year => year !== null && year !== undefined);

        return safeYears.map((year, idx) => {
            // yearPrices is a Map<String, PriceCellWrapper> from Apex, so access by key
            const yearKey = String(year);
            const yearPriceObj = row.yearPrices[yearKey];
            const requestedPrice = yearPriceObj && yearPriceObj.requestedPrice !== null && yearPriceObj.requestedPrice !== undefined
                ? yearPriceObj.requestedPrice
                : null;
            const salesPrice = yearPriceObj && yearPriceObj.salesPrice !== null && yearPriceObj.salesPrice !== undefined
                ? yearPriceObj.salesPrice
                : 0;
            const originalSalesPrice = yearPriceObj && yearPriceObj.originalSalesPrice !== null && yearPriceObj.originalSalesPrice !== undefined
                ? yearPriceObj.originalSalesPrice
                : null;
            const displayValue = requestedPrice !== null ? requestedPrice : salesPrice;
            const isModified = yearPriceObj ? !!yearPriceObj.isModified : false;

            // Build tooltip for modified cells showing original sales price
            const tooltip = this.buildTooltip(isModified, salesPrice, originalSalesPrice);

            // Create a safe object that always has the required properties
            const yearPrice = {
                year: year,
                yearKey: yearKey,
                requestedPrice: requestedPrice,
                salesPrice: salesPrice,
                displayValue: displayValue,
                formattedPrice: this.formatPrice(displayValue),
                isModified: isModified,
                cellClass: this.getCellClass(isModified, requestedPrice),
                tooltip: tooltip,
                hasTooltip: tooltip !== null
            };

            // Safely compute isLast property
            yearPrice.isLast = safeYears.length > 0 && idx === safeYears.length - 1;
            
            return yearPrice;
        });
    }

    /**
     * Format quantity with thousand separators
     * @param {Number} value - quantity value
     * @returns {String} formatted quantity
     */
    formatQuantity(value) {
        if (value === null || value === undefined) {
            return '';
        }

        // If value is extremely large (e.g., 999999999), show "and up"
        if (value >= MAX_QUANTITY) {
            return 'and up';
        }

        return value.toLocaleString('en-US');
    }

    /**
     * Format price for display
     * @param {Number} value - price value
     * @returns {String} formatted price
     */
    formatPrice(value) {
        if (value === null || value === undefined) {
            return '0.000';
        }

        return parseFloat(value).toFixed(3);
    }

    /**
     * Build tooltip text for modified cells showing price based on status
     * For "In Approval": show Sales Price
     * For "Approved": show Original_Sales_Price__c
     * @param {Boolean} isModified - whether the price was modified
     * @param {Number} salesPrice - the sales price
     * @param {Number} originalSalesPrice - the original sales price (before approval)
     * @returns {String|null} tooltip text or null if no tooltip needed
     */
    buildTooltip(isModified, salesPrice, originalSalesPrice) {
        // Only show tooltip for "In Approval" or "Approved" status with modified prices
        if (!['In Approval', 'Approved'].includes(this.status) || !isModified) {
            return null;
        }

        // For "Approved" status, show Original_Sales_Price__c
        if (this.status === 'Approved') {
            const formattedOriginalPrice = this.formatPrice(originalSalesPrice);
            return `Original Price: ${formattedOriginalPrice}`;
        }

        // For "In Approval" status, show Sales Price
        const formattedSalesPrice = this.formatPrice(salesPrice);
        return `Original Price: ${formattedSalesPrice}`;
    }

    /**
     * Get cell CSS class based on modification state and framework status
     * @param {Boolean} isModified - whether the price was modified
     * @param {Number} requestedPrice - the requested price value
     * @returns {String} CSS class name
     */
    getCellClass(isModified, requestedPrice) {
        // For Approved status: show green if requestedPrice is not blank
        if (this.status === 'Approved') {
            const hasRequestedPrice = requestedPrice !== null && requestedPrice !== undefined;
            return hasRequestedPrice ? 'price-cell modified-approved' : 'price-cell';
        }

        // For other statuses: use isModified flag
        if (!isModified) {
            return 'price-cell';
        }

        // Status-based coloring for modified prices
        switch (this.status) {
            case 'Rejected':
                return 'price-cell modified-rejected';
            case 'In Approval':
                return 'price-cell modified-pending';
            default:
                return 'price-cell'; // No background color for other statuses
        }
    }

    /**
     * Convert a value to a whole number, dropping any decimal places
     * @param {*} value - raw value
     * @returns {Number|null} integer value or null when not numeric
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
     * Checks a row against the quantity step rules and returns the message to
     * show on each cell that breaks them. Values are free to type - this only
     * flags what is wrong, it never changes anything.
     * @param {Number} rowIndex - index of the row in productGroup.rows
     * @returns {Object} { fromError, toError } - message string or null
     */
    getStepErrors(rowIndex) {
        const sourceRows = (this.productGroup && Array.isArray(this.productGroup.rows))
            ? this.productGroup.rows
            : [];
        const row = sourceRows[rowIndex];
        const previousRow = rowIndex > 0 ? sourceRows[rowIndex - 1] : null;
        const nextRow = rowIndex < sourceRows.length - 1 ? sourceRows[rowIndex + 1] : null;

        const result = { fromError: null, toError: null };

        if (!row) {
            return result;
        }

        const fromQty = this.toInteger(row.fromQty);
        const toQty = this.toInteger(row.toQty);

        if (fromQty === null) {
            result.fromError = 'From is required';
        } else if (rowIndex === 0 && fromQty !== 0 && fromQty !== 1) {
            result.fromError = 'The first quantity step must start at 0 or 1';
        } else if (previousRow) {
            const previousToQty = this.toInteger(previousRow.toQty);
            if (previousToQty !== null && fromQty !== previousToQty + 1) {
                result.fromError = `Should be ${previousToQty + 1} - quantity steps must be consecutive`;
            }
        }

        if (toQty === null) {
            result.toError = 'To is required';
        } else if (fromQty !== null && toQty < fromQty) {
            result.toError = 'To cannot be lower than From';
        } else if (nextRow) {
            const nextFromQty = this.toInteger(nextRow.fromQty);
            if (nextFromQty !== null && toQty !== nextFromQty - 1) {
                result.toError = `Should be ${nextFromQty - 1} - quantity steps must be consecutive`;
            }
        }

        return result;
    }

    /**
     * Commit a From quantity edit
     * @param {Event} event - blur event from input
     */
    handleFromQtyCommit(event) {
        this.commitQuantity(event, 'from');
    }

    /**
     * Commit a To quantity edit
     * @param {Event} event - blur event from input
     */
    handleToQtyCommit(event) {
        this.commitQuantity(event, 'to');
    }

    /**
     * Commit the edit on Enter instead of waiting for the field to lose focus
     * @param {KeyboardEvent} event - keydown event from input
     */
    handleQuantityKeyDown(event) {
        if (event.key === 'Enter') {
            event.target.blur();
        }
    }

    /**
     * Commits a quantity edit once the user leaves the field. The value is only
     * forced to a whole, non negative number - anything else the user typed is
     * kept as is and validated when the framework is saved.
     * @param {Event} event - blur event from input
     * @param {String} boundary - 'from' or 'to'
     */
    commitQuantity(event, boundary) {
        const rowIndex = parseInt(event.target.dataset.rowIndex, 10);
        const sourceRows = (this.productGroup && Array.isArray(this.productGroup.rows))
            ? this.productGroup.rows
            : [];
        const row = sourceRows[rowIndex];

        if (!row) {
            return;
        }

        const rawValue = event.target.value;
        const currentValue = this.toInteger(boundary === 'from' ? row.fromQty : row.toQty);

        let committedValue = this.toInteger(rawValue);
        let wasAdjusted = false;
        let adjustReason = null;

        if (committedValue === null) {
            // Left blank - put the stored value back
            committedValue = currentValue === null ? 0 : currentValue;
            wasAdjusted = true;
            adjustReason = 'Quantity steps cannot be blank';
        } else if (Number(rawValue) !== committedValue) {
            wasAdjusted = true;
            adjustReason = 'Quantity steps must be whole numbers - decimals were removed';
        }

        if (committedValue < 0) {
            committedValue = 0;
            wasAdjusted = true;
            adjustReason = 'Quantity steps cannot be negative';
        }

        // Keep the rendered input in sync even when the parent state does not change
        event.target.value = committedValue;

        this.dispatchEvent(new CustomEvent('quantitychange', {
            detail: {
                productId: this.productId,
                rowIndex: rowIndex,
                boundary: boundary,
                value: committedValue,
                wasAdjusted: wasAdjusted,
                adjustReason: adjustReason
            }
        }));
    }

    /**
     * Handle add row (new quantity step) button click
     */
    handleAddRow() {
        this.dispatchEvent(new CustomEvent('addrow', {
            detail: {
                productId: this.productId
            }
        }));
    }

    /**
     * Handle remove row button click
     * @param {Event} event - click event
     */
    handleRemoveRow(event) {
        const rowIndex = parseInt(event.target.dataset.rowIndex, 10);
        const row = this.productGroup.rows[rowIndex];

        // Dispatch removerow event to parent
        this.dispatchEvent(new CustomEvent('removerow', {
            detail: {
                productId: this.productId,
                rowIndex: rowIndex,
                fromQty: row.fromQty,
                toQty: row.toQty
            }
        }));
    }

    /**
     * Handle price change in a cell
     * @param {Event} event - change event from input
     */
    handlePriceChange(event) {
        const rowIndex = parseInt(event.target.dataset.rowIndex, 10);
        const yearNum = parseInt(event.target.dataset.year, 10);
        const yearKey = String(yearNum);
        const newPrice = parseFloat(event.target.value);
        const row = this.productGroup.rows[rowIndex];

        // Dispatch pricechange event to parent immediately
        // (Don't update local state here to avoid reactivity issues)
        this.dispatchEvent(new CustomEvent('pricechange', {
            detail: {
                productId: this.productId,
                rowIndex: rowIndex,
                fromQty: row.fromQty,
                toQty: row.toQty,
                year: yearKey,
                newPrice: isNaN(newPrice) ? null : newPrice
            }
        }));
    }

    /**
     * Handle remove product button click
     */
    handleRemoveProduct() {
        this.dispatchEvent(new CustomEvent('removeproduct', {
            detail: {
                productId: this.productId
            }
        }));
    }

    /**
     * Handle remove year column button click
     * @param {Event} event - click event
     */
    handleRemoveYear(event) {
        const year = parseInt(event.target.dataset.year, 10);

        this.dispatchEvent(new CustomEvent('removeyear', {
            detail: {
                productId: this.productId,
                year: year
            }
        }));
    }

    /**
     * Handle add year button click
     * Adds a new year column after the last existing year
     */
    handleAddYear() {
        const newYear = this.nextYear;

        this.dispatchEvent(new CustomEvent('addyear', {
            detail: {
                productId: this.productId,
                year: newYear
            }
        }));
    }

    /**
     * Get the next year to add (last year + 1)
     * @returns {Number} next year value
     */
    get nextYear() {
        if (!this.years || this.years.length === 0) {
            return new Date().getFullYear();
        }
        return Math.max(...this.years) + 1;
    }

    /**
     * Get tooltip title for add year button
     * @returns {String} tooltip text
     */
    get addYearTitle() {
        return `Add Year ${this.nextYear}`;
    }

    /**
     * Check if this is the last year column
     * @param {Number} year - year value
     * @returns {Boolean} true if last year
     */
    isLastYear(year) {
        return this.years.length > 0 && year === this.years[this.years.length - 1];
    }

    /**
     * Get years with isLast flag for template rendering
     */
    get yearsWithFlags() {
        if (!this.years || !Array.isArray(this.years)) {
            return [];
        }
        return this.years.map((year, index) => ({
            year: year,
            isLast: index === this.years.length - 1
        }));
    }
}