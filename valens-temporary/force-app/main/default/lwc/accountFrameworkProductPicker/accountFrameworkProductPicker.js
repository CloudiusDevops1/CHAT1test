/**
 * @description Lightning Web Component for selecting products to add to the pricing framework
 * @author Valens Development Team
 * @date 2025
 */
import { LightningElement, api, track } from 'lwc';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';

export default class AccountFrameworkProductPicker extends LightningElement {
    /**
     * Array of available Product2 objects
     * @type {Array<{Id: string, Name: string, ProductCode: string}>}
     */
    @api availableProducts = [];

    /**
     * Array of product IDs already in the framework (to filter out)
     * @type {Array<string>}
     */
    @api existingProductIds = [];

    /**
     * Controls modal visibility
     * @type {boolean}
     */
    @api isOpen = false;

    /**
     * Currently selected product ID
     * @type {string}
     */
    @track selectedProductId = '';

    /**
     * Opens the modal
     * @public
     */
    @api
    open() {
        this.isOpen = true;
        this.selectedProductId = '';
    }

    /**
     * Closes the modal
     * @public
     */
    @api
    close() {
        this.isOpen = false;
        this.selectedProductId = '';
        this.dispatchCloseEvent();
    }

    /**
     * Computed property for modal CSS classes
     * @returns {string} CSS classes for modal
     */
    get modalClass() {
        return `slds-modal ${this.isOpen ? 'slds-fade-in-open' : ''}`;
    }

    /**
     * Computed property for backdrop CSS classes
     * @returns {string} CSS classes for backdrop
     */
    get backdropClass() {
        return `slds-backdrop ${this.isOpen ? 'slds-backdrop_open' : ''}`;
    }

    /**
     * Computed property for filtered product options
     * Excludes products already in the framework
     * @returns {Array<{label: string, value: string}>} Array of combobox options
     */
    get productOptions() {
        if (!this.availableProducts || !Array.isArray(this.availableProducts)) {
            return [];
        }

        const existingIds = this.existingProductIds || [];

        return this.availableProducts
            .filter(product => !existingIds.includes(product.Id))
            .map(product => ({
                label: product.Name,
                value: product.Id
            }));
    }

    /**
     * Computed property for selected product details
     * @returns {Object|null} Selected product object or null
     */
    get selectedProductDetails() {
        if (!this.selectedProductId || !this.availableProducts) {
            return null;
        }

        return this.availableProducts.find(
            product => product.Id === this.selectedProductId
        );
    }

    /**
     * Computed property for displaying product code
     * @returns {string} Product code or empty string
     */
    get selectedProductCode() {
        return this.selectedProductDetails?.ProductCode || '';
    }

    /**
     * Computed property to check if product code should be displayed
     * @returns {boolean} True if a product is selected and has a code
     */
    get hasSelectedProductCode() {
        return this.selectedProductCode !== '';
    }

    /**
     * Computed property to disable/enable the Add Product button
     * @returns {boolean} True if no product is selected
     */
    get isAddButtonDisabled() {
        return !this.selectedProductId;
    }

    /**
     * Computed property to check if there are available products to select
     * @returns {boolean} True if there are products available
     */
    get hasProducts() {
        return this.productOptions.length > 0;
    }

    /**
     * Computed property for no products message
     * @returns {boolean} True if no products are available
     */
    get hasNoProducts() {
        return !this.hasProducts;
    }

    /**
     * Handler for product selection change
     * @param {Event} event - Change event from lightning-combobox
     */
    handleProductChange(event) {
        this.selectedProductId = event.detail.value;
    }

    /**
     * Handler for Add Product button click
     * Dispatches productselected event and closes modal
     */
    handleAddProduct() {
        if (!this.selectedProductId) {
            this.showToast('Error', 'Please select a product', 'error');
            return;
        }

        const selectedProduct = this.selectedProductDetails;

        if (!selectedProduct) {
            this.showToast('Error', 'Selected product not found', 'error');
            return;
        }

        // Dispatch productselected event
        const productSelectedEvent = new CustomEvent('productselected', {
            detail: {
                productId: selectedProduct.Id,
                productName: selectedProduct.Name
            }
        });
        this.dispatchEvent(productSelectedEvent);

        // Close modal and reset selection
        this.isOpen = false;
        this.selectedProductId = '';
    }

    /**
     * Handler for Cancel button click
     * Closes the modal without selecting a product
     */
    handleCancel() {
        this.close();
    }

    /**
     * Handler for modal close button (X) click
     * Closes the modal without selecting a product
     */
    handleCloseModal() {
        this.close();
    }

    /**
     * Dispatches close event
     * @private
     */
    dispatchCloseEvent() {
        const closeEvent = new CustomEvent('close');
        this.dispatchEvent(closeEvent);
    }

    /**
     * Shows toast notification
     * @param {string} title - Toast title
     * @param {string} message - Toast message
     * @param {string} variant - Toast variant (success, error, warning, info)
     * @private
     */
    showToast(title, message, variant) {
        const event = new ShowToastEvent({
            title: title,
            message: message,
            variant: variant
        });
        this.dispatchEvent(event);
    }
}