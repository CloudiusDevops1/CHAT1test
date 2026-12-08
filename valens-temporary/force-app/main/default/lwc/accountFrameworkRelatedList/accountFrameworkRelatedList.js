import { LightningElement, api, wire } from 'lwc';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';
import { NavigationMixin } from 'lightning/navigation';
import getFrameworkForRecord from '@salesforce/apex/AccountFrameworkController.getFrameworkForRecord';
import generateAndUploadPdf from '@salesforce/apex/AccountFrameworkController.generateAndUploadPdf';
import generateAndUploadWord from '@salesforce/apex/AccountFrameworkController.generateAndUploadWord';
import getQuoteTemplateDownloadUrl from '@salesforce/apex/AccountFrameworkQuoteTemplateController.getQuoteTemplateDownloadUrl';

/**
 * Read-only component that displays pricing tables on the Account_Framework__c record page.
 * Shows product pricing data without editing capability, with color formatting based on status.
 *
 * @component accountFrameworkRelatedList
 * @example
 * Place this component on the Account_Framework__c record page in Lightning App Builder
 */
export default class AccountFrameworkRelatedList extends NavigationMixin(LightningElement) {
    /**
     * Record ID of the Account_Framework__c (auto-populated on record page)
     * @type {string}
     */
    @api recordId;

    /**
     * Framework data wrapper from Apex
     * @type {Object}
     */
    frameworkData = null;

    /**
     * Array of product groups with pricing data
     * @type {Array}
     */
    productGroups = [];

    /**
     * Loading state indicator
     * @type {boolean}
     */
    isLoading = true;

    /**
     * Framework status (Approved, Rejected, In Approval)
     * @type {string}
     */
    frameworkStatus = '';

    /**
     * Account ID from the framework record (used for navigation)
     * @type {string}
     */
    accountId = '';

    /**
     * Indicates if a file upload is in progress
     * @type {boolean}
     */
    isUploading = false;

    /**
     * Wire service to fetch framework data for this record
     * Automatically invoked when recordId changes
     */
    @wire(getFrameworkForRecord, { frameworkId: '$recordId' })
    wiredFramework({ data, error }) {
        if (data) {
            this.frameworkData = data;
            this.productGroups = this.transformProductGroups(data.productGroups || []);
            this.frameworkStatus = data.framework?.Status__c || '';
            this.accountId = data.framework?.Account__c || '';
            this.isLoading = false;
        } else if (error) {
            this.handleError('Error loading framework data', error);
            this.isLoading = false;
        }
    }

    /**
     * Transform product groups from Apex format to component format
     * Keeps yearPrices as a Map/Object for the child component
     * @param {Array} productGroups - Product groups from Apex
     * @returns {Array} Transformed product groups
     */
    transformProductGroups(productGroups) {
        // The child component (accountFrameworkProductTable) expects yearPrices as a Map/Object
        // so we just pass through the data without converting to array
        return productGroups;
    }

    /**
     * Computed property for component header title
     * @returns {string}
     */
    get headerTitle() {
        return 'Account Framework Items';
    }

    /**
     * Checks if there are product groups to display
     * @returns {boolean}
     */
    get hasProductGroups() {
        return this.productGroups && this.productGroups.length > 0;
    }

    /**
     * Checks if the Download PDF button should be displayed
     * Only shows when framework status is 'Approved'
     * @returns {boolean}
     */
    get showDownloadPdfButton() {
        return this.frameworkStatus === 'Approved';
    }

    /**
     * Checks if the Update Account Framework button should be displayed
     * Shows when framework status is 'Rejected', 'Approved', or 'Draft'
     * @returns {boolean}
     */
    get showUpdateFrameworkButton() {
        return ['Rejected', 'Approved', 'Draft'].includes(this.frameworkStatus);
    }

    /**
     * Gets the label for the PDF button based on upload state
     * @returns {string}
     */
    get pdfButtonLabel() {
        return this.isUploading ? 'Uploading...' : 'Download PDF';
    }

    /**
     * Gets the label for the Word button based on upload state
     * @returns {string}
     */
    get wordButtonLabel() {
        return this.isUploading ? 'Uploading...' : 'Download Word';
    }

    /**
     * Handles download PDF button click
     * Generates PDF and uploads to Account Files, then opens for download
     */
    async handleDownloadPdf() {
        if (!this.recordId) {
            this.showToast('Error', 'No record ID available for PDF generation', 'error');
            return;
        }

        this.isUploading = true;

        try {
            // Generate PDF and upload to Account Files
            const result = await generateAndUploadPdf({ frameworkId: this.recordId });

            if (result.success) {
                this.showToast('Success', `PDF "${result.fileName}" uploaded to Account Files`, 'success');

                // Also open the PDF in a new tab for immediate download
                const pdfUrl = `/apex/AccountFrameworkPdf?id=${this.recordId}`;
                window.open(pdfUrl, '_blank', 'noopener,noreferrer');
            }
        } catch (error) {
            this.handleError('Error generating PDF', error);
        } finally {
            this.isUploading = false;
        }
    }

    /**
     * Handles download Word button click
     * Generates Word document and uploads to Account Files, then opens for download
     */
    async handleDownloadWord() {
        if (!this.recordId) {
            this.showToast('Error', 'No record ID available for Word generation', 'error');
            return;
        }

        this.isUploading = true;

        try {
            // Generate Word document and upload to Account Files
            const result = await generateAndUploadWord({ frameworkId: this.recordId });

            if (result.success) {
                this.showToast('Success', `Word document "${result.fileName}" uploaded to Account Files`, 'success');

                // Also open the Word document in a new tab for immediate download
                const wordUrl = `/apex/AccountFrameworkWord?id=${this.recordId}`;
                window.open(wordUrl, '_blank', 'noopener,noreferrer');
            }
        } catch (error) {
            this.handleError('Error generating Word document', error);
        } finally {
            this.isUploading = false;
        }
    }

    /**
     * Handles Update Account Framework button click
     * Opens the Account Framework Quick Action on the related Account
     */
    handleUpdateFramework() {
        if (!this.accountId) {
            this.showToast('Error', 'No Account ID available', 'error');
            return;
        }

        // Navigate directly to the Quick Action
        this[NavigationMixin.Navigate]({
            type: 'standard__quickAction',
            attributes: {
                apiName: 'Account.Account_Framework'
            },
            state: {
                recordId: this.accountId
            }
        });
    }

    /**
     * Handles Download Quote Template button click
     * Downloads the generic PPTX quote template directly without opening a new window
     */
    async handleDownloadQuoteTemplate() {
        try {
            const downloadUrl = await getQuoteTemplateDownloadUrl();

            if (downloadUrl) {
                // Create a hidden anchor element to trigger download
                const link = document.createElement('a');
                link.href = downloadUrl;
                link.download = 'SF Framework Quote Template.pptx';
                document.body.appendChild(link);
                link.click();
                document.body.removeChild(link);
            } else {
                this.showToast('Error', 'Quote template file not found', 'error');
            }
        } catch (error) {
            this.handleError('Error downloading quote template', error);
        }
    }

    /**
     * Displays toast notification
     * @param {string} title
     * @param {string} message
     * @param {string} variant - success, error, warning, info
     */
    showToast(title, message, variant) {
        const event = new ShowToastEvent({
            title: title,
            message: message,
            variant: variant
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