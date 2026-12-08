/**
 * @description Controller for Account Framework approval operations.
 *              Handles checking pending approvals and processing approve/reject actions.
 * @author Generated
 */
public with sharing class AccountFrameworkApprovalController {

    /**
     * @description Wrapper class for pending approval information
     */
    public class PendingApprovalInfo {
        @AuraEnabled public Boolean hasPendingApproval { get; set; }
        @AuraEnabled public Id workItemId { get; set; }
        @AuraEnabled public String submitterName { get; set; }
        @AuraEnabled public Datetime submittedDate { get; set; }

        public PendingApprovalInfo() {
            this.hasPendingApproval = false;
        }
    }

    /**
     * @description Wrapper class for approval action result
     */
    public class ApprovalActionResult {
        @AuraEnabled public Boolean success { get; set; }
        @AuraEnabled public String message { get; set; }

        public ApprovalActionResult() {
            this.success = false;
        }
    }

    /**
     * @description Checks if current user has a pending approval for the given record
     * @param recordId The Account_Framework__c record ID
     * @return PendingApprovalInfo with approval status and workitem details
     */
    @AuraEnabled(cacheable=false)
    public static PendingApprovalInfo getPendingApprovalForCurrentUser(Id recordId) {
        PendingApprovalInfo info = new PendingApprovalInfo();

        if (recordId == null) {
            return info;
        }

        Id currentUserId = UserInfo.getUserId();

        // Query for pending approval workitem assigned to current user
        // Note: Class uses 'with sharing' and we filter by ActorId = currentUserId
        // which ensures users can only see their own pending approvals
        List<ProcessInstanceWorkitem> workItems = [
            SELECT Id,
                   ProcessInstance.TargetObjectId,
                   ProcessInstance.Status,
                   ProcessInstance.SubmittedBy.Name,
                   ProcessInstance.CreatedDate,
                   ActorId
            FROM ProcessInstanceWorkitem
            WHERE ProcessInstance.TargetObjectId = :recordId
            AND ProcessInstance.Status = 'Pending'
            AND ActorId = :currentUserId
            LIMIT 1
        ];

        if (!workItems.isEmpty()) { info.hasPendingApproval = true; info.workItemId = workItems[0].Id; info.submitterName = workItems[0].ProcessInstance.SubmittedBy.Name; info.submittedDate = workItems[0].ProcessInstance.CreatedDate; }
        return info;
    }

    /**
     * @description Processes approval or rejection of the workitem
     * @param workItemId The ProcessInstanceWorkitem ID to process
     * @param action 'Approve' or 'Reject'
     * @param comments Optional comments for the approval action
     * @return ApprovalActionResult with success status and message
     */
    @AuraEnabled
    public static ApprovalActionResult processApproval(Id workItemId, String action, String comments) {
        ApprovalActionResult result = new ApprovalActionResult();

        if (workItemId == null) {
            result.message = 'Work item ID is required';
            return result;
        }

        if (String.isBlank(action) || (action != 'Approve' && action != 'Reject')) {
            result.message = 'Action must be either Approve or Reject';
            return result;
        }

        try {
            // Create the workitem request
            Approval.ProcessWorkitemRequest request = new Approval.ProcessWorkitemRequest();
            request.setWorkitemId(workItemId);
            request.setAction(action);

            if (String.isNotBlank(comments)) {
                request.setComments(comments);
            }

            // Process the approval
            Approval.ProcessResult processResult = Approval.process(request);

            if (processResult.isSuccess()) { result.success = true; result.message = action == 'Approve' ? 'Record approved successfully' : 'Record rejected successfully'; }
            else { List<String> errorMessages = new List<String>(); for (Database.Error error : processResult.getErrors()) { errorMessages.add(error.getMessage()); } result.message = 'Approval processing failed: ' + String.join(errorMessages, ', '); }

        } catch (Exception e) {
            result.message = 'Error processing approval: ' + e.getMessage();
        }

        return result;
    }
}