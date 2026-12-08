/**
 * @description Controller for Account Framework pricing screen feature.
 *              Manages framework data retrieval, product availability, and framework item creation/updates.
 *              Implements bulk-safe operations and proper security enforcement.
 * @author Apex Developer Sub-Agent
 * @date 2025-12-09
 * @project Valens - Account Framework Management
 */
public with sharing class AccountFrameworkController {

    // Constants for error messages
    private static final String ERROR_NO_ACCOUNT_ID = 'Account ID is required';
    private static final String ERROR_NO_FRAMEWORK_ID = 'Framework ID is required';
    private static final String ERROR_NO_ITEMS_JSON = 'Items JSON is required';
    private static final String ERROR_SAVE_FAILED = 'Failed to save framework data';
    private static final String ERROR_INVALID_JSON = 'Invalid JSON format for items';
    private static final String SUCCESS_MESSAGE = 'Framework data saved successfully';

    /**
     * @description Helper method to create AuraHandledException with proper message
     * @param message The error message
     * @return AuraHandledException with message set
     */
    private static AuraHandledException createAuraException(String message) {
        AuraHandledException e = new AuraHandledException(message);
        e.setMessage(message);
        return e;
    }

    /**
     * @description Retrieves framework data for an account, falling back to general framework if no account-specific data exists
     * @param accountId The Account ID to query framework data for
     * @return FrameworkDataWrapper containing framework record, product groups, and metadata
     */
    @AuraEnabled(cacheable=true)
    public static FrameworkDataWrapper getFrameworkData(Id accountId) {
        try {
            if (accountId == null) {
                throw createAuraException(ERROR_NO_ACCOUNT_ID);
            }

            // Verify Account object access
            if (!Schema.sObjectType.Account_Framework__c.isAccessible() ||
                !Schema.sObjectType.Account_Framework_Item__c.isAccessible()) {
                throw createAuraException('Insufficient permissions to access framework data');
            }

            FrameworkDataWrapper wrapper = new FrameworkDataWrapper();
            wrapper.isGeneralFramework = false;
            wrapper.hasAccountSpecificItems = false;

            // Query account-specific framework items
            List<Account_Framework_Item__c> items = [
                SELECT Id, Account_Framework__c, Account_Framework__r.Account__c,
                       Account_Framework__r.Status__c, Account_Framework__r.General_Framework__c,
                       Account_Framework__r.Approval_Required__c,
                       Year__c, From__c, To__c, Product__c, Product__r.Name,
                       Sales_Price__c, Requested_Price__c, Original_Sales_Price__c
                FROM Account_Framework_Item__c
                WHERE Account_Framework__r.Account__c = :accountId
                WITH SECURITY_ENFORCED
                ORDER BY Product__r.Name, From__c, Year__c
            ];

            // If account has its own framework items, mark it
            if (!items.isEmpty()) {
                wrapper.hasAccountSpecificItems = true;
            }

            // If no account-specific data, query general framework matching Account's Market
            if (items.isEmpty()) {
                Account acc = [SELECT Market__c FROM Account WHERE Id = :accountId WITH SECURITY_ENFORCED LIMIT 1];
                String frameworkType = resolveFrameworkType(acc.Market__c);

                if (frameworkType != null) {
                    items = [
                        SELECT Id, Account_Framework__c, Account_Framework__r.Account__c,
                               Account_Framework__r.Status__c, Account_Framework__r.General_Framework__c,
                               Account_Framework__r.Approval_Required__c,
                               Year__c, From__c, To__c, Product__c, Product__r.Name,
                               Sales_Price__c, Requested_Price__c, Original_Sales_Price__c
                        FROM Account_Framework_Item__c
                        WHERE Account_Framework__r.General_Framework__c = true
                        AND Account_Framework__r.Framework_Type__c = :frameworkType
                        WITH SECURITY_ENFORCED
                        ORDER BY Product__r.Name, From__c, Year__c
                    ];
                }
                wrapper.isGeneralFramework = true;
            }

            if (!items.isEmpty()) {
                wrapper.framework = items[0].Account_Framework__r;
                wrapper.productGroups = buildProductGroups(items);
            } else {
                wrapper.productGroups = new List<ProductGroupWrapper>();
            }

            return wrapper;

        } catch (AuraHandledException e) {
            throw e;
        } catch (Exception e) {
            throw createAuraException('Error retrieving framework data: ' + e.getMessage());
        }
    }

    /**
     * @description Retrieves available products that can be added to frameworks based on Account's Market
     * @param accountId The Account ID to get Market__c for filtering products
     * @return List of Product2 records filtered by the appropriate availability field based on Account's Market
     */
    @AuraEnabled(cacheable=true)
    public static List<Product2> getAvailableProducts(Id accountId) {
        try {
            // Verify Product2 object access
            if (!Schema.sObjectType.Product2.isAccessible()) {
                throw createAuraException('Insufficient permissions to access products');
            }

            // Get Account's Market__c to determine which availability field to use
            String accountMarket = null;
            if (accountId != null) {
                Account acc = [SELECT Market__c FROM Account WHERE Id = :accountId WITH SECURITY_ENFORCED LIMIT 1];
                accountMarket = acc.Market__c;
            }

            // Query products based on Account's Market
            // Automotive market uses Available_for_framework__c field
            // All other markets (including Pro AV) use Available_for_framework_ProAV__c field
            if (accountMarket == 'Automotive') {
                return [
                    SELECT Id, Name, ProductCode, Description, Available_for_framework__c
                    FROM Product2
                    WHERE Available_for_framework__c = true
                    ORDER BY Name
                ];
            } else {
                return [
                    SELECT Id, Name, ProductCode, Description, Available_for_framework_ProAV__c
                    FROM Product2
                    WHERE Available_for_framework_ProAV__c = true
                    ORDER BY Name
                ];
            }

        } catch (AuraHandledException e) {
            throw e;
        } catch (Exception e) {
            throw createAuraException('Error retrieving available products: ' + e.getMessage());
        }
    }

    /**
     * @description Saves framework data for an account, creating or updating framework and items
     * @param accountId The Account ID to associate the framework with
     * @param itemsJson JSON string containing the framework items to save
     * @return SaveResultWrapper containing success status, message, and framework ID
     */
    @AuraEnabled
    public static SaveResultWrapper saveFrameworkData(Id accountId, String itemsJson) {
        SaveResultWrapper result = new SaveResultWrapper();
        result.success = false;
        result.approvalRequired = false;

        Savepoint sp = Database.setSavepoint();

        try {
            // Validate inputs
            if (accountId == null) {
                throw createAuraException(ERROR_NO_ACCOUNT_ID);
            }
            if (String.isBlank(itemsJson)) {
                throw createAuraException(ERROR_NO_ITEMS_JSON);
            }

            // Verify object permissions
            if (!Schema.sObjectType.Account_Framework__c.isCreateable() ||
                !Schema.sObjectType.Account_Framework__c.isUpdateable() ||
                !Schema.sObjectType.Account_Framework_Item__c.isCreateable() ||
                !Schema.sObjectType.Account_Framework_Item__c.isDeletable()) {
                throw createAuraException('Insufficient permissions to modify framework data');
            }

            // Parse items JSON
            List<FrameworkItemInput> itemInputs = parseItemsJson(itemsJson);

            // The Account's Market drives both the General Framework lookup and the approval thresholds
            Account acc = [SELECT Market__c FROM Account WHERE Id = :accountId WITH SECURITY_ENFORCED LIMIT 1];
            String accountMarket = acc.Market__c;

            // The quantity steps on this screen were seeded from the General Framework, so any
            // difference against it means the user edited a boundary or added/removed a step
            Boolean quantityStepsChanged = QuantityStepsChangedFromGeneral(itemInputs, accountMarket);

            // Query existing framework for this account. Quantity_Steps_Were_Changed__c is deliberately
            // not selected here - it is a system maintained flag that must be settable for any user of
            // the screen, so it is never read back through a user level security check.
            List<Account_Framework__c> existingFrameworks = [
                SELECT Id, Account__c, Status__c, Approval_Required__c, General_Framework__c
                FROM Account_Framework__c
                WHERE Account__c = :accountId
                WITH SECURITY_ENFORCED
                LIMIT 1
            ];

            Account_Framework__c framework;

            if (!existingFrameworks.isEmpty()) {
                // Use existing framework
                framework = existingFrameworks[0];

                // Delete existing items for this framework
                List<Account_Framework_Item__c> existingItems = [
                    SELECT Id
                    FROM Account_Framework_Item__c
                    WHERE Account_Framework__c = :framework.Id
                    WITH SECURITY_ENFORCED
                ];

                if (!existingItems.isEmpty()) {
                    delete existingItems;
                }

            } else {
                // Create new framework. Quantity_Steps_Were_Changed__c and Approval_Required__c are
                // left at their defaults here and set further down, so both the new and the existing
                // framework paths raise them in one place.
                framework = new Account_Framework__c(
                    Account__c = accountId,
                    Status__c = 'Draft',
                    General_Framework__c = false,
                    Approval_Required__c = false
                );
                insert framework;
            }

            // Create new framework items and check if approval is required
            List<Account_Framework_Item__c> newItems = new List<Account_Framework_Item__c>();
            Boolean approvalNeeded = false;

            for (FrameworkItemInput input : itemInputs) {
                if (input.isSelected) {
                    Account_Framework_Item__c item = new Account_Framework_Item__c(
                        Account_Framework__c = framework.Id,
                        Product__c = input.productId,
                        Year__c = input.year,
                        From__c = input.fromQty,
                        To__c = input.toQty,
                        Sales_Price__c = input.salesPrice,
                        Requested_Price__c = input.requestedPrice
                    );

                    // Check if approval is required
                    if (input.requestedPrice != null && input.salesPrice != null &&
                        input.requestedPrice != input.salesPrice) {
                        approvalNeeded = true;
                    }

                    newItems.add(item);
                }
            }

            if (!newItems.isEmpty()) {
                insert newItems;
            }

            // Collect every framework level change so they land in a single update
            Boolean frameworkNeedsUpdate = false;

            // Update framework if approval is required
            if (approvalNeeded && !framework.Approval_Required__c) {
                framework.Approval_Required__c = true;

                // Determine approval step based on discount thresholds from custom metadata
                String approvalStep = determineApprovalStep(itemInputs, accountMarket);
                if (approvalStep != null) {
                    framework.Approval_Step__c = approvalStep;
                }

                frameworkNeedsUpdate = true;
            }

            // Flag quantity steps that no longer match the General Framework, and send the framework
            // to approval along with it. This code only ever raises the flag - the approval process is
            // what clears it back to false. General Frameworks are the baseline themselves, so they
            // are never flagged.
            if (quantityStepsChanged && framework.General_Framework__c != true) {
                framework.Quantity_Steps_Were_Changed__c = true;
                framework.Approval_Required__c = true;
                approvalNeeded = true;
                frameworkNeedsUpdate = true;
                System.debug('iCloudius - Flagging Quantity_Steps_Were_Changed__c and Approval_Required__c on framework ' + framework.Id);
            }

            if (frameworkNeedsUpdate) {
                update framework;
            }

            // Build success response
            result.success = true;
            result.message = SUCCESS_MESSAGE;
            result.frameworkId = framework.Id;
            result.approvalRequired = approvalNeeded;

            return result;

        } catch (Exception e) {
            Database.rollback(sp);
            result.success = false;
            result.message = ERROR_SAVE_FAILED + ': ' + e.getMessage();
            throw createAuraException(result.message);
        }
    }

    /**
     * @description Retrieves framework items for a specific product, first checking account-specific framework,
     *              then falling back to general framework if not found
     * @param accountId The Account ID to check for account-specific framework
     * @param productId The Product ID to filter framework items by
     * @return ProductGroupWrapper containing the product's framework data, or null if not found
     */
    @AuraEnabled
    public static ProductGroupWrapper getProductFrameworkItems(Id accountId, Id productId) {
        try {
            if (accountId == null) {
                throw createAuraException(ERROR_NO_ACCOUNT_ID);
            }
            if (productId == null) {
                throw createAuraException('Product ID is required');
            }

            // Verify object access
            if (!Schema.sObjectType.Account_Framework__c.isAccessible() ||
                !Schema.sObjectType.Account_Framework_Item__c.isAccessible()) {
                throw createAuraException('Insufficient permissions to access framework data');
            }

            // First, try to find account-specific framework items for this product
            List<Account_Framework_Item__c> items = [
                SELECT Id, Account_Framework__c, Account_Framework__r.Account__c,
                       Account_Framework__r.Status__c, Account_Framework__r.General_Framework__c,
                       Year__c, From__c, To__c, Product__c, Product__r.Name,
                       Sales_Price__c, Requested_Price__c, Original_Sales_Price__c
                FROM Account_Framework_Item__c
                WHERE Account_Framework__r.Account__c = :accountId
                AND Product__c = :productId
                WITH SECURITY_ENFORCED
                ORDER BY From__c, Year__c
            ];

            // If no account-specific data, try general framework matching Account's Market
            if (items.isEmpty()) {
                Account acc = [SELECT Market__c FROM Account WHERE Id = :accountId WITH SECURITY_ENFORCED LIMIT 1];
                String frameworkType = resolveFrameworkType(acc.Market__c);

                if (frameworkType != null) {
                    items = [
                        SELECT Id, Account_Framework__c, Account_Framework__r.Account__c,
                               Account_Framework__r.Status__c, Account_Framework__r.General_Framework__c,
                               Year__c, From__c, To__c, Product__c, Product__r.Name,
                               Sales_Price__c, Requested_Price__c, Original_Sales_Price__c
                        FROM Account_Framework_Item__c
                        WHERE Account_Framework__r.General_Framework__c = true
                        AND Account_Framework__r.Framework_Type__c = :frameworkType
                        AND Product__c = :productId
                        WITH SECURITY_ENFORCED
                        ORDER BY From__c, Year__c
                    ];
                }
            }

            // If items found, build product group
            if (!items.isEmpty()) {
                List<ProductGroupWrapper> groups = buildProductGroups(items);
                if (!groups.isEmpty()) {
                    return groups[0];
                }
            }

            // Return null if no data found
            return null;

        } catch (AuraHandledException e) {
            throw e;
        } catch (Exception e) {
            throw createAuraException('Error retrieving product framework items: ' + e.getMessage());
        }
    }

    /**
     * @description Retrieves sales prices from the General Framework for a specific year and product
     * @param accountId The Account ID to get Market__c for matching General Framework
     * @param productId The Product ID to filter framework items by
     * @param year The year to fetch prices for
     * @return Map of range key (fromQty-toQty) to sales price
     */
    @AuraEnabled
    public static Map<String, Decimal> getGeneralFrameworkPricesForYear(Id accountId, Id productId, Integer year) {
        try {
            if (accountId == null) {
                throw createAuraException(ERROR_NO_ACCOUNT_ID);
            }
            if (productId == null) {
                throw createAuraException('Product ID is required');
            }
            if (year == null) {
                throw createAuraException('Year is required');
            }

            // Verify object access
            if (!Schema.sObjectType.Account_Framework__c.isAccessible() ||
                !Schema.sObjectType.Account_Framework_Item__c.isAccessible()) {
                throw createAuraException('Insufficient permissions to access framework data');
            }

            Account acc = [SELECT Market__c FROM Account WHERE Id = :accountId WITH SECURITY_ENFORCED LIMIT 1];
            String frameworkType = resolveFrameworkType(acc.Market__c);

            Map<String, Decimal> priceMap = new Map<String, Decimal>();

            if (frameworkType != null) {
                List<Account_Framework_Item__c> items = [
                    SELECT Id, From__c, To__c, Sales_Price__c
                    FROM Account_Framework_Item__c
                    WHERE Account_Framework__r.General_Framework__c = true
                    AND Account_Framework__r.Framework_Type__c = :frameworkType
                    AND Product__c = :productId
                    AND Year__c = :year
                    WITH SECURITY_ENFORCED
                    ORDER BY From__c
                ];

                for (Account_Framework_Item__c item : items) {
                    String rangeKey = String.valueOf(item.From__c.intValue()) + '-' + String.valueOf(item.To__c.intValue());
                    priceMap.put(rangeKey, item.Sales_Price__c != null ? item.Sales_Price__c : 0);
                }
            }

            return priceMap;

        } catch (AuraHandledException e) {
            throw e;
        } catch (Exception e) {
            throw createAuraException('Error retrieving general framework prices: ' + e.getMessage());
        }
    }

    /**
     * @description Retrieves framework data for a specific framework record (used in related lists)
     * @param frameworkId The Account_Framework__c ID to query items for
     * @return FrameworkDataWrapper containing framework record and product groups
     */
    @AuraEnabled(cacheable=true)
    public static FrameworkDataWrapper getFrameworkForRecord(Id frameworkId) {
        try {
            if (frameworkId == null) {
                throw createAuraException(ERROR_NO_FRAMEWORK_ID);
            }

            // Verify object access
            if (!Schema.sObjectType.Account_Framework__c.isAccessible() ||
                !Schema.sObjectType.Account_Framework_Item__c.isAccessible()) {
                throw createAuraException('Insufficient permissions to access framework data');
            }

            FrameworkDataWrapper wrapper = new FrameworkDataWrapper();

            // Query framework record
            List<Account_Framework__c> frameworks = [
                SELECT Id, Account__c, Status__c, General_Framework__c, Approval_Required__c
                FROM Account_Framework__c
                WHERE Id = :frameworkId
                WITH SECURITY_ENFORCED
                LIMIT 1
            ];

            if (frameworks.isEmpty()) {
                throw createAuraException('Framework record not found');
            }

            wrapper.framework = frameworks[0];
            wrapper.isGeneralFramework = frameworks[0].General_Framework__c;

            // Query framework items
            List<Account_Framework_Item__c> items = [
                SELECT Id, Account_Framework__c, Year__c, From__c, To__c,
                       Product__c, Product__r.Name, Sales_Price__c, Requested_Price__c, Original_Sales_Price__c
                FROM Account_Framework_Item__c
                WHERE Account_Framework__c = :frameworkId
                WITH SECURITY_ENFORCED
                ORDER BY Product__r.Name, From__c, Year__c
            ];

            wrapper.productGroups = buildProductGroups(items);

            return wrapper;

        } catch (AuraHandledException e) {
            throw e;
        } catch (Exception e) {
            throw createAuraException('Error retrieving framework record: ' + e.getMessage());
        }
    }

    /**
     * @description Generates PDF from Visualforce page and uploads it to the Account's Files
     * @param frameworkId The Account_Framework__c ID to generate PDF for
     * @return FileUploadResult containing success status and file details
     */
    @AuraEnabled
    public static FileUploadResult generateAndUploadPdf(Id frameworkId) {
        FileUploadResult result = new FileUploadResult();

        try {
            if (frameworkId == null) {
                throw createAuraException(ERROR_NO_FRAMEWORK_ID);
            }

            // Get framework record to retrieve Account ID and Framework Name
            Account_Framework__c framework = [
                SELECT Id, Name, Account__c, Account__r.Name
                FROM Account_Framework__c
                WHERE Id = :frameworkId
                WITH SECURITY_ENFORCED
                LIMIT 1
            ];

            if (framework.Account__c == null) {
                throw createAuraException('Framework is not linked to an Account');
            }

            // Generate PDF from Visualforce page
            PageReference pdfPage = Page.AccountFrameworkPdf;
            pdfPage.getParameters().put('id', frameworkId);

            Blob pdfBlob;
            if (Test.isRunningTest()) {
                pdfBlob = Blob.valueOf('Test PDF Content');
            } else {
                pdfBlob = pdfPage.getContentAsPDF();
            }

            // Create filename with timestamp
            String timestamp = Datetime.now().format('yyyy-MM-dd_HHmm');
            String fileName = 'AccountFramework_' + framework.Name + '_' + timestamp + '.pdf';

            // Create ContentVersion (File)
            ContentVersion cv = new ContentVersion();
            cv.Title = 'Account Framework - ' + framework.Name;
            cv.PathOnClient = fileName;
            cv.VersionData = pdfBlob;
            cv.FirstPublishLocationId = framework.Account__c; // Link directly to Account
            insert cv;

            // Get the ContentDocumentId
            cv = [SELECT Id, ContentDocumentId FROM ContentVersion WHERE Id = :cv.Id];

            result.success = true;
            result.message = 'PDF uploaded successfully';
            result.contentDocumentId = cv.ContentDocumentId;
            result.fileName = fileName;

            return result;

        } catch (AuraHandledException e) {
            throw e;
        } catch (Exception e) {
            result.success = false;
            result.message = 'Error generating PDF: ' + e.getMessage();
            throw createAuraException(result.message);
        }
    }

    /**
     * @description Generates Word document from Visualforce page and uploads it to the Account's Files
     * @param frameworkId The Account_Framework__c ID to generate Word document for
     * @return FileUploadResult containing success status and file details
     */
    @AuraEnabled
    public static FileUploadResult generateAndUploadWord(Id frameworkId) {
        FileUploadResult result = new FileUploadResult();

        try {
            if (frameworkId == null) {
                throw createAuraException(ERROR_NO_FRAMEWORK_ID);
            }

            // Get framework record to retrieve Account ID and Framework Name
            Account_Framework__c framework = [
                SELECT Id, Name, Account__c, Account__r.Name
                FROM Account_Framework__c
                WHERE Id = :frameworkId
                WITH SECURITY_ENFORCED
                LIMIT 1
            ];

            if (framework.Account__c == null) {
                throw createAuraException('Framework is not linked to an Account');
            }

            // Generate Word content from Visualforce page
            PageReference wordPage = Page.AccountFrameworkWord;
            wordPage.getParameters().put('id', frameworkId);

            Blob wordBlob;
            if (Test.isRunningTest()) {
                wordBlob = Blob.valueOf('Test Word Content');
            } else {
                wordBlob = wordPage.getContent();
            }

            // Create filename with timestamp
            String timestamp = Datetime.now().format('yyyy-MM-dd_HHmm');
            String fileName = 'AccountFramework_' + framework.Name + '_' + timestamp + '.doc';

            // Create ContentVersion (File)
            ContentVersion cv = new ContentVersion();
            cv.Title = 'Account Framework - ' + framework.Name;
            cv.PathOnClient = fileName;
            cv.VersionData = wordBlob;
            cv.FirstPublishLocationId = framework.Account__c; // Link directly to Account
            insert cv;

            // Get the ContentDocumentId
            cv = [SELECT Id, ContentDocumentId FROM ContentVersion WHERE Id = :cv.Id];

            result.success = true;
            result.message = 'Word document uploaded successfully';
            result.contentDocumentId = cv.ContentDocumentId;
            result.fileName = fileName;

            return result;

        } catch (AuraHandledException e) {
            throw e;
        } catch (Exception e) {
            result.success = false;
            result.message = 'Error generating Word document: ' + e.getMessage();
            throw createAuraException(result.message);
        }
    }

    /**
     * @description Wrapper class for file upload operation results
     */
    public class FileUploadResult {
        @AuraEnabled public Boolean success { get; set; }
        @AuraEnabled public String message { get; set; }
        @AuraEnabled public Id contentDocumentId { get; set; }
        @AuraEnabled public String fileName { get; set; }

        public FileUploadResult() {
            this.success = false;
        }
    }

    // ========== HELPER METHODS ==========

    /**
     * @description Builds product groups from framework items, organizing by product and quantity ranges
     * @param items List of Account_Framework_Item__c records to group
     * @return List of ProductGroupWrapper objects
     */
    private static List<ProductGroupWrapper> buildProductGroups(List<Account_Framework_Item__c> items) {
        Map<Id, ProductGroupWrapper> productGroupMap = new Map<Id, ProductGroupWrapper>();
        Map<Id, Set<Integer>> productYearsMap = new Map<Id, Set<Integer>>();
        Map<Id, Map<String, Map<String, PriceCellWrapper>>> productRowsMap = new Map<Id, Map<String, Map<String, PriceCellWrapper>>>();

        // First pass: collect all years and build data structure
        for (Account_Framework_Item__c item : items) {
            Id productId = item.Product__c;
            Integer year = item.Year__c != null ? item.Year__c.intValue() : null;
            String rangeKey = String.valueOf(item.From__c) + '-' + String.valueOf(item.To__c);

            // Initialize product group if not exists
            if (!productGroupMap.containsKey(productId)) {
                ProductGroupWrapper prodGroup = new ProductGroupWrapper();
                prodGroup.productId = productId;
                prodGroup.productName = item.Product__r.Name;
                prodGroup.rows = new List<PricingRowWrapper>();
                productGroupMap.put(productId, prodGroup);
                productYearsMap.put(productId, new Set<Integer>());
                productRowsMap.put(productId, new Map<String, Map<String, PriceCellWrapper>>());
            }

            // Track years
            if (year != null) {
                productYearsMap.get(productId).add(year);
            }

            // Initialize row map if not exists
            if (!productRowsMap.get(productId).containsKey(rangeKey)) {
                productRowsMap.get(productId).put(rangeKey, new Map<String, PriceCellWrapper>());
            }

            // Add price cell for this year
            if (year != null) {
                PriceCellWrapper cell = new PriceCellWrapper();
                cell.salesPrice = item.Sales_Price__c;
                cell.requestedPrice = item.Requested_Price__c;
                cell.originalSalesPrice = item.Original_Sales_Price__c;
                // isModified is true if:
                // 1. Requested price differs from sales price (for In Approval status), OR
                // 2. Original sales price exists and differs from sales price (for Approved status)
                cell.isModified = (item.Requested_Price__c != null &&
                                  item.Sales_Price__c != null &&
                                  item.Requested_Price__c != item.Sales_Price__c) ||
                                 (item.Original_Sales_Price__c != null &&
                                  item.Sales_Price__c != null &&
                                  item.Original_Sales_Price__c != item.Sales_Price__c);

                productRowsMap.get(productId).get(rangeKey).put(String.valueOf(year), cell);
            }
        }

        // Second pass: build rows for each product
        for (Id productId : productGroupMap.keySet()) {
            ProductGroupWrapper prodGroup = productGroupMap.get(productId);

            // Convert years set to sorted list
            List<Integer> yearsList = new List<Integer>(productYearsMap.get(productId));
            yearsList.sort();
            prodGroup.years = yearsList;

            // Build rows
            Map<String, Map<String, PriceCellWrapper>> rowsMap = productRowsMap.get(productId);
            List<String> rangeKeys = new List<String>(rowsMap.keySet());

            // Create a list of rows first, then sort by fromQty numerically
            List<PricingRowWrapper> unsortedRows = new List<PricingRowWrapper>();
            for (String rangeKey : rangeKeys) {
                PricingRowWrapper row = new PricingRowWrapper();

                // Parse range key to get from/to quantities
                List<String> rangeParts = rangeKey.split('-');
                row.fromQty = Decimal.valueOf(rangeParts[0]);
                row.toQty = Decimal.valueOf(rangeParts[1]);
                row.yearPrices = rowsMap.get(rangeKey);
                row.isSelected = true; // Existing records are selected

                unsortedRows.add(row);
            }

            // Sort rows by fromQty numerically
            unsortedRows.sort(new PricingRowComparator());
            prodGroup.rows = unsortedRows;
        }

        return productGroupMap.values();
    }

    /**
     * @description Parses JSON string into list of FrameworkItemInput objects
     * @param itemsJson JSON string to parse
     * @return List of FrameworkItemInput objects
     */
    private static List<FrameworkItemInput> parseItemsJson(String itemsJson) {
        try {
            return (List<FrameworkItemInput>) JSON.deserialize(itemsJson, List<FrameworkItemInput>.class);
        } catch (Exception e) {
            throw createAuraException(ERROR_INVALID_JSON + ': ' + e.getMessage());
        }
    }

    /**
     * @description Compares the quantity steps being saved against the steps defined on the matching
     *              General Framework. The screen seeds From__c/To__c from the General Framework, so a
     *              product whose saved step set differs from the General set means the user edited a
     *              boundary, added a step, or removed one. Products the General Framework does not
     *              cover have no baseline and are ignored.
     * @param itemInputs List of framework item inputs being saved
     * @param accountMarket The Market__c value from the Account record, used to pick the General Framework
     * @return True if at least one product's quantity steps deviate from the General Framework
     */
    private static Boolean QuantityStepsChangedFromGeneral(List<FrameworkItemInput> itemInputs, String accountMarket) {
        // Items arrive one per row/year combination - collapse them to the distinct steps per product
        Map<Id, Set<String>> savedStepsByProduct = new Map<Id, Set<String>>();

        for (FrameworkItemInput input : itemInputs) {
            if (input.isSelected != true || input.productId == null) {
                continue;
            }

            if (!savedStepsByProduct.containsKey(input.productId)) {
                savedStepsByProduct.put(input.productId, new Set<String>());
            }
            savedStepsByProduct.get(input.productId).add(BuildStepKey(input.fromQty, input.toQty));
        }

        if (savedStepsByProduct.isEmpty()) {
            return false;
        }

        String frameworkType = resolveFrameworkType(accountMarket);
        if (frameworkType == null) {
            return false;
        }

        Set<Id> productIds = savedStepsByProduct.keySet();

        // Baseline: the quantity steps the General Framework defines for these products
        Map<Id, Set<String>> generalStepsByProduct = new Map<Id, Set<String>>();

        for (Account_Framework_Item__c generalItem : [
            SELECT Product__c, From__c, To__c
            FROM Account_Framework_Item__c
            WHERE Account_Framework__r.General_Framework__c = true
            AND Account_Framework__r.Framework_Type__c = :frameworkType
            AND Product__c IN :productIds
            WITH SECURITY_ENFORCED
        ]) {
            if (!generalStepsByProduct.containsKey(generalItem.Product__c)) {
                generalStepsByProduct.put(generalItem.Product__c, new Set<String>());
            }
            generalStepsByProduct.get(generalItem.Product__c).add(BuildStepKey(generalItem.From__c, generalItem.To__c));
        }

        for (Id productId : savedStepsByProduct.keySet()) {
            Set<String> generalSteps = generalStepsByProduct.get(productId);

            // No General Framework entry for this product - nothing to have deviated from
            if (generalSteps == null || generalSteps.isEmpty()) {
                continue;
            }

            Set<String> savedSteps = savedStepsByProduct.get(productId);

            // A different set of steps covers all three cases: an edited boundary, an added step, a removed step
            if (savedSteps.size() != generalSteps.size() || !savedSteps.containsAll(generalSteps)) {
                System.debug('iCloudius - Quantity steps changed for product ' + productId +
                             ' - saved: ' + savedSteps + ' / general: ' + generalSteps);
                return true;
            }
        }

        return false;
    }

    /**
     * @description Builds a comparable key for a single quantity step
     * @param fromQty The step's From value
     * @param toQty The step's To value
     * @return Canonical 'from-to' key
     */
    private static String BuildStepKey(Decimal fromQty, Decimal toQty) {
        return NormalizeQuantity(fromQty) + '-' + NormalizeQuantity(toQty);
    }

    /**
     * @description Normalizes a quantity boundary so values that differ only in scale compare equal
     *              (600 and 600.00 describe the same boundary)
     * @param quantity The quantity boundary to normalize
     * @return Plain string form of the quantity, or empty string when null
     */
    private static String NormalizeQuantity(Decimal quantity) {
        return quantity == null ? '' : quantity.stripTrailingZeros().toPlainString();
    }

    /**
     * @description Determines the approval step based on maximum discount across all items
     *              compared to thresholds defined in FW_Approval_Steps__mdt custom metadata.
     *              Matches the metadata record where Product__c equals the Account's Market__c.
     * @param itemInputs List of framework item inputs to evaluate
     * @param accountMarket The Market__c value from the Account record
     * @return 'Step 1', 'Step 2', or null if no approval step applies
     */
    private static String determineApprovalStep(List<FrameworkItemInput> itemInputs, String accountMarket) {
        // Select approval step thresholds based on the Account's Market:
        // 'Automotive' market uses the Automotive metadata; every other market
        // (including blank/null) uses the 'Pro AV' metadata.
        String thresholdMarket = (accountMarket == 'Automotive') ? 'Automotive' : 'Pro AV';

        List<FW_Approval_Steps__mdt> approvalSteps = [
            SELECT Step_1__c, Step_2__c, Product__c
            FROM FW_Approval_Steps__mdt
            WHERE Product__c = :thresholdMarket
            LIMIT 1
        ];

        if (approvalSteps.isEmpty()) {
            return null;
        }

        FW_Approval_Steps__mdt thresholds = approvalSteps[0];
        Decimal step1Threshold = thresholds.Step_1__c;
        Decimal step2Threshold = thresholds.Step_2__c;

        if (step1Threshold == null || step2Threshold == null) {
            return null;
        }

        // Find maximum discount across all items
        Decimal maxDiscount = 0;

        for (FrameworkItemInput input : itemInputs) {
            if (input.isSelected && input.requestedPrice != null && input.salesPrice != null && input.salesPrice > 0) {
                // Calculate discount: (1 - (requestedPrice / salesPrice))
                Decimal discount = (1 - (input.requestedPrice / input.salesPrice)) * 100;
                if (discount > maxDiscount) {
                    maxDiscount = discount;
                }
            }
        }

        // Determine approval step based on max discount
        if (maxDiscount > step2Threshold) {
            return 'Step 2';
        } else if (maxDiscount > step1Threshold) {
            return 'Step 1';
        }

        return null;
    }

    /**
     * @description Resolves the General Framework type to query based on Account's Market.
     *              Automotive accounts use the 'Automotive' framework; all other non-blank markets use 'Pro AV'.
     *              Returns null if market is blank (no general framework fallback).
     * @param accountMarket The Market__c value from the Account record
     * @return 'Automotive', 'Pro AV', or null
     */
    private static String resolveFrameworkType(String accountMarket) {
        return accountMarket == 'Automotive' ? 'Automotive' : 'Pro AV';
    }

    // ========== WRAPPER CLASSES ==========

    /**
     * @description Wrapper class for framework data response
     */
    public class FrameworkDataWrapper {
        @AuraEnabled public Account_Framework__c framework { get; set; }
        @AuraEnabled public List<ProductGroupWrapper> productGroups { get; set; }
        @AuraEnabled public Boolean isGeneralFramework { get; set; }
        @AuraEnabled public Boolean hasAccountSpecificItems { get; set; }

        public FrameworkDataWrapper() {
            this.productGroups = new List<ProductGroupWrapper>();
            this.isGeneralFramework = false;
            this.hasAccountSpecificItems = false;
        }
    }

    /**
     * @description Wrapper class for product group data
     */
    public class ProductGroupWrapper {
        @AuraEnabled public Id productId { get; set; }
        @AuraEnabled public String productName { get; set; }
        @AuraEnabled public List<Integer> years { get; set; }
        @AuraEnabled public List<PricingRowWrapper> rows { get; set; }

        public ProductGroupWrapper() {
            this.years = new List<Integer>();
            this.rows = new List<PricingRowWrapper>();
        }
    }

    /**
     * @description Wrapper class for pricing row data
     */
    public class PricingRowWrapper {
        @AuraEnabled public Decimal fromQty { get; set; }
        @AuraEnabled public Decimal toQty { get; set; }
        @AuraEnabled public Map<String, PriceCellWrapper> yearPrices { get; set; }
        @AuraEnabled public Boolean isSelected { get; set; }

        public PricingRowWrapper() {
            this.yearPrices = new Map<String, PriceCellWrapper>();
            this.isSelected = false;
        }
    }

    /**
     * @description Wrapper class for individual price cell data
     */
    public class PriceCellWrapper {
        @AuraEnabled public Decimal salesPrice { get; set; }
        @AuraEnabled public Decimal requestedPrice { get; set; }
        @AuraEnabled public Decimal originalSalesPrice { get; set; }
        @AuraEnabled public Boolean isModified { get; set; }

        public PriceCellWrapper() {
            this.isModified = false;
        }
    }

    /**
     * @description Wrapper class for save operation results
     */
    public class SaveResultWrapper {
        @AuraEnabled public Boolean success { get; set; }
        @AuraEnabled public String message { get; set; }
        @AuraEnabled public Id frameworkId { get; set; }
        @AuraEnabled public Boolean approvalRequired { get; set; }

        public SaveResultWrapper() {
            this.success = false;
            this.approvalRequired = false;
        }
    }

    /**
     * @description Input wrapper class for parsing framework items from JSON
     */
    private class FrameworkItemInput {
        public Id productId { get; set; }
        public Integer year { get; set; }
        public Decimal fromQty { get; set; }
        public Decimal toQty { get; set; }
        public Decimal salesPrice { get; set; }
        public Decimal requestedPrice { get; set; }
        public Boolean isSelected { get; set; }
    }

    /**
     * @description Comparator class to sort PricingRowWrapper by fromQty numerically
     */
    private class PricingRowComparator implements Comparator<PricingRowWrapper> {
        public Integer compare(PricingRowWrapper row1, PricingRowWrapper row2) {
            if (row1.fromQty == null && row2.fromQty == null) {
                return 0;
            } else if (row1.fromQty == null) {
                return -1;
            } else if (row2.fromQty == null) {
                return 1;
            }

            if (row1.fromQty < row2.fromQty) {
                return -1;
            } else if (row1.fromQty > row2.fromQty) {
                return 1;
            }
            return 0;
        }
    }
}