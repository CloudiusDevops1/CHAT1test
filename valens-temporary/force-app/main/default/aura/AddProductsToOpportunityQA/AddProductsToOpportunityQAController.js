({
    /**
     * Fired when the LWC dispatches its `close` event (on save-success or cancel).
     * force:refreshView refreshes the whole record view — including the standard
     * Products related list — so newly added OpportunityLineItems appear without a
     * manual page reload. Then close the quick action modal.
     */
    handleClose : function (component, event, helper) {
        $A.get("e.force:refreshView").fire();
        $A.get("e.force:closeQuickAction").fire();
    }
})