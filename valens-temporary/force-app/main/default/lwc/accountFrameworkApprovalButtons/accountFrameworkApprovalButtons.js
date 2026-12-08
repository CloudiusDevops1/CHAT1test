import { LightningElement, api, track } from 'lwc';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';
import { notifyRecordUpdateAvailable } from 'lightning/uiRecordApi';

import getPendingApprovalForCurrentUser from '@salesforce/apex/AccountFrameworkApprovalController.getPendingApprovalForCurrentUser';
import processApproval from '@salesforce/apex/AccountFrameworkApprovalController.processApproval';

/**
 * Approval buttons component for Account_Framework__c record page.
 * Displays Approve/Reject buttons when current user has a pending approval task.
 */
export default class AccountFrameworkApprovalButtons extends LightningElement {
    @api recordId;

    @track pendingApprovalInfo = null;
    @track isLoading = true;
    @track showModal = false;
    @track actionType = '';
    @track comments = '';
    @track isProcessing = false;

    /**
     * Load approval info when component is connected
     */
    connectedCallback() {
        this.loadApprovalInfo();
    }

    /**
     * Load pending approval information from Apex
     */
    async loadApprovalInfo() {
        this.isLoading = true;
        try {
            this.pendingApprovalInfo = await getPendingApprovalForCurrentUser({
                recordId: this.recordId
            });
        } catch (error) {
            this.handleError('Error loading approval info', error);
        } finally {
            this.isLoading = false;
        }
    }

    /**
     * Check if buttons should be visible
     */
    get showButtons() {
        return this.pendingApprovalInfo?.hasPendingApproval === true && !this.isLoading;
    }

    /**
     * Get modal title based on action type
     */
    get modalTitle() {
        return this.actionType === 'Approve' ? 'Approve Request' : 'Reject Request';
    }

    /**
     * Get modal button label
     */
    get modalButtonLabel() {
        if (this.isProcessing) {
            return 'Processing...';
        }
        return this.actionType === 'Approve' ? 'Approve' : 'Reject';
    }

    /**
     * Get modal button variant
     */
    get modalButtonVariant() {
        return this.actionType === 'Approve' ? 'brand' : 'destructive';
    }

    /**
     * Modal CSS classes
     */
    get modalClass() {
        return `slds-modal ${this.showModal ? 'slds-fade-in-open' : ''}`;
    }

    /**
     * Backdrop CSS classes
     */
    get backdropClass() {
        return `slds-backdrop ${this.showModal ? 'slds-backdrop_open' : ''}`;
    }

    /**
     * Handle Approve button click
     */
    handleApproveClick() {
        this.actionType = 'Approve';
        this.comments = '';
        this.showModal = true;
    }

    /**
     * Handle Reject button click
     */
    handleRejectClick() {
        this.actionType = 'Reject';
        this.comments = '';
        this.showModal = true;
    }

    /**
     * Handle comments input change
     */
    handleCommentsChange(event) {
        this.comments = event.target.value;
    }

    /**
     * Handle modal close
     */
    handleCloseModal() {
        this.showModal = false;
        this.actionType = '';
        this.comments = '';
    }

    /**
     * Handle confirm action (Approve/Reject)
     */
    async handleConfirmAction() {
        if (!this.pendingApprovalInfo?.workItemId) {
            this.showToast('Error', 'No pending approval found', 'error');
            return;
        }

        this.isProcessing = true;

        try {
            const result = await processApproval({
                workItemId: this.pendingApprovalInfo.workItemId,
                action: this.actionType,
                comments: this.comments
            });

            if (result.success) {
                this.showToast('Success', result.message, 'success');
                this.handleCloseModal();

                // Refresh the page to show updated status
                await notifyRecordUpdateAvailable([{ recordId: this.recordId }]);

                // Reload approval info (will hide buttons since no longer pending)
                await this.loadApprovalInfo();
            } else {
                this.showToast('Error', result.message, 'error');
            }

        } catch (error) {
            this.handleError('Error processing approval', error);
        } finally {
            this.isProcessing = false;
        }
    }

    /**
     * Show toast notification
     */
    showToast(title, message, variant) {
        this.dispatchEvent(new ShowToastEvent({
            title: title,
            message: message,
            variant: variant
        }));
    }

    /**
     * Handle errors
     */
    handleError(title, error) {
        let message = 'An unexpected error occurred';
        if (error?.body?.message) {
            message = error.body.message;
        } else if (error?.message) {
            message = error.message;
        }
        console.error(title, error);
        this.showToast(title, message, 'error');
    }
}