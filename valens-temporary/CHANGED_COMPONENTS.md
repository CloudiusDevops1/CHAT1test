# Changed components — Valens "temporary" sandbox

Read-only export from the `temporary` sandbox (org ID 00DPv00000JFV73MAH), queried 2026-12-08.
Query filter: `LastModifiedDate >= 2026-10-01` **OR** name contains `Framework` (Tooling API; approval processes via `ProcessDefinition`).
The main change set for this feature (quantity-step editing + 2 new "Add Products" buttons) is dated **2026-11-10**.

Legend for the "Retrieved" column: ✅ retrieved into `force-app` · ⚠️ retrieved but relation to Account Framework uncertain · ➖ not retrieved (approval-page layouts are part of the ApprovalProcess metadata).

| Type | Name | Object | Last modified | By | Retrieved |
|---|---|---|---|---|---|
| LightningComponentBundle | addProductsToOpportunity |  | 2026-11-10 | Cloudius Admin | ✅ |
| LightningComponentBundle | accountFrameworkScreen |  | 2026-11-10 | Cloudius Admin | ✅ |
| LightningComponentBundle | accountFrameworkRelatedList |  | 2026-05-28 | Cloudius Admin | ✅ |
| LightningComponentBundle | accountFrameworkApprovalButtons |  | 2026-02-08 | Cloudius Admin | ✅ |
| LightningComponentBundle | accountFrameworkProductPicker |  | 2026-06-28 | Cloudius Admin | ✅ |
| LightningComponentBundle | accountFrameworkProductTable |  | 2026-11-10 | Cloudius Admin | ✅ |
| LightningComponentBundle | accountFrameworkPriceCell |  | 2026-02-08 | Cloudius Admin | ✅ |
| LightningComponentBundle | addProductsToOrder |  | 2026-11-10 | Cloudius Admin | ✅ |
| ApexClass | AddProductsController |  | 2026-11-10 | Cloudius Admin | ✅ |
| ApexClass | AddProductsControllerTest |  | 2026-11-10 | Cloudius Admin | ✅ |
| ApexClass | OrderProductsController |  | 2026-11-10 | Cloudius Admin | ✅ |
| ApexClass | OrderProductsControllerTest |  | 2026-11-10 | Cloudius Admin | ✅ |
| ApexClass | AccountFrameworkApprovalController |  | 2026-06-28 | Cloudius Admin | ✅ |
| ApexClass | AccountFrameworkApprovalControllerTest |  | 2026-06-28 | Cloudius Admin | ✅ |
| ApexClass | AccountFrameworkController |  | 2026-11-10 | Cloudius Admin | ✅ |
| ApexClass | AccountFrameworkControllerTest |  | 2026-11-10 | Cloudius Admin | ✅ |
| ApexClass | AccountFrameworkPdfController |  | 2026-03-24 | Cloudius Admin | ✅ |
| ApexClass | AccountFrameworkPdfControllerTest |  | 2026-03-24 | Cloudius Admin | ✅ |
| ApexClass | AccountFrameworkQuoteTemplateController |  | 2026-05-28 | Cloudius Admin | ✅ |
| ApexPage | AccountFrameworkPdf |  | 2026-03-24 | Cloudius Admin | ✅ |
| ApexPage | AccountFrameworkWord |  | 2026-03-24 | Cloudius Admin | ✅ |
| ApexPage | AccountFrameworkQuoteTemplate |  | 2026-02-23 | Cloudius Admin | ✅ |
| CustomObject | Account_Framework__c |  | 2026-11-10 | (n/a in Tooling) | ✅ |
| CustomObject | Account_Framework_Item__c |  | 2026-02-08 | (n/a in Tooling) | ✅ |
| CustomField | Opportunity_Product_Change_Message__c | Opportunity | 2026-10-18 | Cloudius Admin | ⚠️ |
| CustomField | Current_Approver__c | Account_Framework__c | 2026-11-10 | Cloudius Admin | ✅ |
| CustomField | Quantity_Steps_Were_Changed__c | Account_Framework__c | 2026-11-10 | Cloudius Admin | ✅ |
| CustomField | Account_Framework__c | Account_Framework_Item__c | 2026-02-08 | Cloudius Admin | ✅ |
| CustomField | General_Framework__c | Account_Framework__c | 2026-02-08 | Cloudius Admin | ✅ |
| CustomField | Account_Framework__c | Opportunity | 2026-02-08 | Cloudius Admin | ✅ |
| CustomField | Available_for_framework__c | Product2 | 2026-06-24 | Cloudius Admin | ✅ |
| CustomField | Link_to_Framework_Generic_Template__c | Account_Framework__c | 2026-02-08 | Cloudius Admin | ✅ |
| CustomField | Framework_Type__c | Account_Framework__c | 2026-06-28 | Cloudius Admin | ✅ |
| CustomField | Available_for_framework_ProAV__c | Product2 | 2026-06-24 | Cloudius Admin | ✅ |
| CustomField | Account_Framework__c | Order | 2026-06-28 | Cloudius Admin | ✅ |
| CustomField | Product_Available_for_framework_Both__c | QuoteLineItem | 2026-06-28 | Cloudius Admin | ✅ |
| CustomField | Product_Not_Found_In_Account_Framework__c | Quote | 2026-09-02 | Cloudius Admin | ✅ |
| CustomField | Last_Updated_Line_Item_ID__c | Opportunity | 2026-10-18 | Cloudius Admin | ⚠️ |
| QuickAction | Add_Products_LWC | Opportunity | 2026-11-10 | Cloudius Admin | ✅ |
| QuickAction | Add_Products_LWC | Order | 2026-11-10 | Cloudius Admin | ✅ |
| QuickAction | Account_Framework | Account | 2026-02-08 | Cloudius Admin | ✅ |
| FlexiPage | Account_Framework_Record_Page | Account_Framework__c | 2026-02-08 | (n/a in Tooling) | ✅ |
| Layout | Auto Tech Evaluation, Design Cycle & Rolling Forecast Layout | Opportunity | 2026-11-10 | Cloudius Admin | ✅ |
| Layout | ProAV Layout | Opportunity | 2026-11-10 | Cloudius Admin | ✅ |
| Layout | Order Layout | Order | 2026-11-10 | Cloudius Admin | ✅ |
| Layout | Opportunity - Admin Layout | Opportunity | 2026-11-10 | Cloudius Admin | ✅ |
| Layout | Approval Page Layout: Quantity Step Change Approval Automotive 04aPv000001j4Jp | Account_Framework__c | 2026-11-10 | Cloudius Admin | ➖ |
| Layout | Approval Page Layout: Quantity Step Change Approval - ProAV 04aPv000001j4Jq | Account_Framework__c | 2026-11-10 | Cloudius Admin | ➖ |
| Layout | Approval Page Layout: Account Framework Approval 04aQ40000007AfN | Account_Framework__c | 2026-02-08 | Cloudius Admin | ➖ |
| Layout | Approval Page Layout: Account Framework Approval - Automotive 04aQ40000007LxN | Account_Framework__c | 2026-03-24 | Cloudius Admin | ➖ |
| Layout | Approval Page Layout: Account Framework Approval - ProAV2 04aQ4000000AWwH | Account_Framework__c | 2026-06-28 | Cloudius Admin | ➖ |
| Layout | Approval Page Layout: Not Relevant to Account Framework 04aQ4000000B99e | Quote | 2026-09-02 | Cloudius Admin | ➖ |
| Layout | Approval Page Layout: Account Framework Approve -Automotive V1 04aQ4000000BLtx | Account_Framework__c | 2026-10-08 | Cloudius Admin | ➖ |
| Layout | Approval Page Layout: Quote Approval - Automotive V1 04aQ4000000BLvZ | Quote | 2026-10-08 | Cloudius Admin | ➖ |
| ApprovalProcess | Quantity_Step_Change_Approval_Automotive | Account_Framework__c | 2026-11-10 | Cloudius Admin | ✅ |
| ApprovalProcess | Quantity_Step_Change_Approval_ProAV | Account_Framework__c | 2026-11-10 | Cloudius Admin | ✅ |
| ApprovalProcess | Account_Framework_Approval2 | Account_Framework__c | 2026-03-24 | Cloudius Admin | ✅ |
| ApprovalProcess | Account_Framework_Approval3 | Account_Framework__c | 2026-10-08 | Cloudius Admin | ✅ |
| ApprovalProcess | Auto_Approval | Account_Framework__c | 2026-10-08 | Cloudius Admin | ✅ |
| ApprovalProcess | Account_Framework_Approval_ProAV2 | Account_Framework__c | 2026-10-08 | Cloudius Admin | ✅ |
| ApprovalProcess | Quote_Approval_Automotive_Processes | Quote | 2026-10-08 | Cloudius Admin | ➖ (Quote approval, not retrieved) |
| ApprovalProcess | Quote_Approval_ProAV | Quote | 2026-10-08 | Cloudius Admin | ➖ (Quote approval, not retrieved) |
| ApprovalProcess | Quote_Auto_Approval | Quote | 2026-10-08 | Cloudius Admin | ➖ (Quote approval, not retrieved) |
| ApprovalProcess | Auto_Approval_Same_Sales_Pri | Quote | 2026-10-08 | Cloudius Admin | ➖ (Quote approval, not retrieved) |
| ApprovalProcess | Not_Relevant_to_Account_Framework | Quote | 2026-10-08 | Cloudius Admin | ⚠️ |
| ApprovalProcess | Account_Framework_Approve_Automotive_V1 | Account_Framework__c | 2026-10-08 | Cloudius Admin | ✅ |
| ApprovalProcess | Quote_Approval_Automotive_V1 | Quote | 2026-10-08 | Cloudius Admin | ➖ (Quote approval, not retrieved) |
| Flow | Opportunity_Line_Items_changes |  | 2026-10-18 | Cloudius Admin | ⚠️ |
| Flow | Account_Framework_Update_Last_Approver |  | 2026-03-24 | Cloudius Admin | ✅ |
| Flow | Account_Framework_BEFORE_AF_Project |  | 2026-06-28 | Cloudius Admin | ✅ |
| Flow | Quote_Line_Item_Creation_Run_on_Sales_Price_for_Framework_Price_changes |  | 2026-09-02 | Cloudius Admin | ✅ |
| Flow | Opportunity_Product_After_Send_Email_On_Changes |  | 2026-10-18 | Cloudius Admin | ⚠️ |
| Flow | Quote_Line_Item_Framework_Price_And_Approval |  | 2026-09-02 | Cloudius Admin | ✅ |
| Flow | Quote_Line_Item_Product_Not_Found_In_Account_Framework |  | 2026-09-02 | Cloudius Admin | ✅ |
| Flow | Opportunity_Line_Items_changes_1 |  | 2026-10-18 | Cloudius Admin | ⚠️ |

ApexTrigger, WebLink: no matches. ValidationRule: no changes since 2026-10-01.

## Also retrieved (not in the query results above)
- `Account_Framework__c` and `Account_Framework_Item__c`: all fields, list view `All`, validation rule `Status_is_not_editable`, layouts `Valens Price Book Layout` / `Valens Price Book Item Layout`, custom tabs.
- Parent object files `Opportunity`, `Order`, `Product2`, `Quote`, `QuoteLineItem` (`*.object-meta.xml`) were pulled in automatically with their custom fields. They contain object-level settings; review before deploying.

## Notes on uncertain items (⚠️)
- `Opportunity.Opportunity_Product_Change_Message__c`, `Opportunity.Last_Updated_Line_Item_ID__c` and flows `Opportunity_Line_Items_changes`, `Opportunity_Line_Items_changes_1`, `Opportunity_Product_After_Send_Email_On_Changes` were changed on 2026-10-18 (before the 2026-11-10 feature drop) and look like an Opportunity line-item notification feature, not Account Framework. Included per "if unsure, include".
- `Quote.Not_Relevant_to_Account_Framework` approval process: included because of its name; it was last changed 2026-10-08.
- `addProductsToOpportunity` / `addProductsToOrder` LWCs, `AddProductsController(Test)`, `OrderProductsController(Test)`, quick actions `Opportunity.Add_Products_LWC` / `Order.Add_Products_LWC` and the Opportunity/Order layouts (which hold those actions) appear to be the "2 new add products buttons" — all changed 2026-11-10.
- `Approval Page Layout: …` entries are not standalone Layout metadata; they are defined inside the corresponding ApprovalProcess files.
- Account layouts (that hold the `Account.Account_Framework` quick action) were not changed since 2026-02 and were not retrieved.
- Other Quote approval processes changed 2026-10-08 were not retrieved (not Account Framework related).

## Follow-up: dependencies added after dev4 validation (2026-12-08)
Retrieved from the `temporary` org because the first export lacked them:
- StaticResource: `addProductsToOpportunityModal`, `addProductsToOrderModal` (referenced via `@salesforce/resourceUrl` in the add-products LWCs).
- AuraDefinitionBundle: `AddProductsToOpportunityQA`, `AddProductsToOrderQA` (the quick-action wrappers used by `Add_Products_LWC`).
- Workflow `Account_Framework__c` (entire file). It holds every action the Account_Framework__c approval processes use: field updates `Update_Approver_to_Gili`, `Update_Approver_to_Yoram_Salinger`, `Approval_Required_False`, `Set_Approval_Date`, `Update_Framework_Status_to_Approved/_In_Approval/_Rejected`; alerts `Approval_Request_Status`, `Framework_Quote_Auto_Approval`. All names were checked against the approval-process files.
- EmailTemplate: `unfiled$public/Account_Framework_Approval_Status`, `unfiled$public/Framework_Quote_Auto_Approval` (used by the alerts above).
- Custom metadata type `FW_Approval_Steps__mdt` (fields `Product__c`, `Step_1__c`, `Step_2__c`) and records `FW_Approval_Steps.Approval_Steps_Limit`, `FW_Approval_Steps.Approval_Steps_Limit_ProAV` (queried by AccountFrameworkController).
- Fields used in the Apex: `Account.Market__c`, `OpportunityLineItem.End_Customer__c`, `OrderItem.RequestedDate__c`, `OrderItem.Service_Date__c`, `OrderItem.Ignore_Ship_Date_Validation__c`. Parent object files `Account`, `OpportunityLineItem` and `OrderItem` came with them; review before deploying.
- No custom labels or custom permissions are referenced by the LWCs or Apex.

## Follow-up: permission set (2026-12-08)
- PermissionSet `Account_Framework` (label "Account Framework"). It was retrieved together with the CustomObjects Account_Framework__c, Account_Framework_Item__c, Opportunity, Order, OrderItem, OpportunityLineItem, Product2, Quote and QuoteLineItem, so its field permissions are complete. Only the permission set file was kept; the object files already in this export were not changed.
- Field permissions in the source org: Account_Framework__c (9), Account_Framework_Item__c (8), Product2 (33), QuoteLineItem (3), Quote (2), Opportunity (1), Order (1). It has **none** for OrderItem or OpportunityLineItem.
- It grants access to Apex classes `QuoteApprovalController` and `QuoteApprovalControllerTest`, which are **not** in this export. Deploying it to dev4 fails if those classes are missing there. In that case, retrieve them too or remove those `classAccesses` entries.
