/**
 * @description Lightning Web Component for displaying a single editable price cell
 * in the account framework price table. Supports inline editing with visual status indicators.
 * @author Valens Development Team
 * @date 2025
 */
import { LightningElement, api, track } from 'lwc';

export default class AccountFrameworkPriceCell extends LightningElement {
    // Public API properties
    @api salesPrice;
    @api requestedPrice;
    @api status;
    @api readOnly = false;
    @api year;
    @api productId;
    @api fromQty;
    @api toQty;

    // Internal state
    @track isEditing = false;
    @track editValue;

    /**
     * @description Computed property to determine which price to display
     * @returns {Number} The price to display (requestedPrice if set, otherwise salesPrice)
     */
    get displayPrice() {
        if (this.requestedPrice !== null && this.requestedPrice !== undefined) {
            return this.requestedPrice;
        }
        return this.salesPrice || 0;
    }

    /**
     * @description Check if the price has been modified
     * @returns {Boolean} True if requestedPrice is set and differs from salesPrice
     */
    get isModified() {
        if (this.requestedPrice === null || this.requestedPrice === undefined) {
            return false;
        }
        return this.requestedPrice !== this.salesPrice;
    }

    /**
     * @description Determine the CSS class for cell background color based on modification status and framework status
     * @returns {String} CSS class name for the cell
     */
    get cellColorClass() {
        if (!this.isModified) {
            return '';
        }

        // Status-based coloring for modified prices
        switch (this.status) {
            case 'Approved':
                return 'cell-approved';
            case 'Rejected':
                return 'cell-rejected';
            case 'In Approval':
                return 'cell-pending';
            default:
                return ''; // No background color for other statuses
        }
    }

    /**
     * @description Combined CSS classes for the cell container
     * @returns {String} Space-separated CSS classes
     */
    get cellContainerClass() {
        let classes = 'cell-container';
        if (this.cellColorClass) {
            classes += ' ' + this.cellColorClass;
        }
        if (!this.readOnly) {
            classes += ' editable';
        }
        return classes;
    }

    /**
     * @description Format the display price as currency
     * @returns {String} Formatted price string
     */
    get formattedPrice() {
        if (this.displayPrice === null || this.displayPrice === undefined) {
            return '0.00';
        }
        return new Intl.NumberFormat('he-IL', {
            style: 'currency',
            currency: 'ILS',
            minimumFractionDigits: 2,
            maximumFractionDigits: 3
        }).format(this.displayPrice);
    }

    /**
     * @description Determine if edit mode should be shown
     * @returns {Boolean} True if in edit mode
     */
    get showEditMode() {
        return this.isEditing && !this.readOnly;
    }

    /**
     * @description Determine if display mode should be shown
     * @returns {Boolean} True if in display mode
     */
    get showDisplayMode() {
        return !this.isEditing || this.readOnly;
    }

    /**
     * @description Handle cell click to enter edit mode
     */
    handleCellClick() {
        if (this.readOnly || this.isEditing) {
            return;
        }
        this.enterEditMode();
    }

    /**
     * @description Enter edit mode and set initial edit value
     */
    enterEditMode() {
        this.isEditing = true;
        this.editValue = this.displayPrice;

        // Auto-focus the input after render
        setTimeout(() => {
            const input = this.template.querySelector('lightning-input');
            if (input) {
                input.focus();
            }
        }, 0);
    }

    /**
     * @description Handle input value change
     * @param {Event} event - Input change event
     */
    handleInputChange(event) {
        this.editValue = event.target.value;
    }

    /**
     * @description Handle Enter key press to save
     * @param {Event} event - Keyup event
     */
    handleKeyUp(event) {
        if (event.key === 'Enter') {
            this.savePrice();
        } else if (event.key === 'Escape') {
            this.cancelEdit();
        }
    }

    /**
     * @description Handle input blur to save changes
     */
    handleBlur() {
        this.savePrice();
    }

    /**
     * @description Save the edited price and dispatch change event
     */
    savePrice() {
        if (!this.isEditing) {
            return;
        }

        const newPrice = parseFloat(this.editValue);

        // Validate the input
        if (isNaN(newPrice) || newPrice < 0) {
            // Reset to original value
            this.editValue = this.displayPrice;
            this.isEditing = false;
            return;
        }

        // Only dispatch event if the value actually changed
        if (newPrice !== this.displayPrice) {
            this.dispatchPriceChangeEvent(newPrice);
        }

        this.isEditing = false;
    }

    /**
     * @description Cancel edit and revert to original value
     */
    cancelEdit() {
        this.editValue = this.displayPrice;
        this.isEditing = false;
    }

    /**
     * @description Dispatch custom event with price change details
     * @param {Number} newPrice - The new price value
     */
    dispatchPriceChangeEvent(newPrice) {
        const changeEvent = new CustomEvent('pricechange', {
            detail: {
                productId: this.productId,
                fromQty: this.fromQty,
                toQty: this.toQty,
                year: this.year,
                newPrice: newPrice
            },
            bubbles: true,
            composed: true
        });
        this.dispatchEvent(changeEvent);
    }
}