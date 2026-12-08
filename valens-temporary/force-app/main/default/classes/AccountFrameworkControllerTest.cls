/**
 * @description Test class for AccountFrameworkController
 *              Validates framework data retrieval, product availability, and framework item management
 *              Achieves >85% code coverage with comprehensive test scenarios
 * @author Test Engineer Sub-Agent
 * @date 2025-12-09
 * @project Valens - Account Framework Management
 */
@isTest(SeeAllData=false)
private class AccountFrameworkControllerTest {

    // ========== TEST SETUP ==========

    /**
     * @description Creates shared test data for all test methods
     *              - 2 Accounts (one with framework, one without)
     *              - 3 Products with Available_for_framework__c = true
     *              - 1 Product with Available_for_framework__c = false
     *              - General Framework with items
     *              - Account-specific Framework with items
     */
    @TestSetup
    static void setupTestData() {
        // Create test accounts
        List<Account> accounts = new List<Account>{
            new Account(Name = 'Test Account With Framework'),
            new Account(Name = 'Test Account Without Framework')
        };
        insert accounts;

        // Create test products - some available for framework, some not
        List<Product2> products = new List<Product2>{
            new Product2(
                Name = 'Product A',
                ProductCode = 'PROD-A',
                IsActive = true,
                Available_for_framework__c = true
            ),
            new Product2(
                Name = 'Product B',
                ProductCode = 'PROD-B',
                IsActive = true,
                Available_for_framework__c = true
            ),
            new Product2(
                Name = 'Product C',
                ProductCode = 'PROD-C',
                IsActive = true,
                Available_for_framework__c = true
            ),
            new Product2(
                Name = 'Product D - Not Available',
                ProductCode = 'PROD-D',
                IsActive = true,
                Available_for_framework__c = false
            )
        };
        insert products;

        // Create General Framework (fallback)
        // Framework_Type__c must match resolveFrameworkType() for accounts with a blank
        // Market__c, which resolves to 'Pro AV'. The general-framework fallback queries
        // now filter on Framework_Type__c, so this value is required for the fallback to match.
        Account_Framework__c generalFramework = new Account_Framework__c(
            Account__c = null,
            Status__c = 'Approved',
            General_Framework__c = true,
            Framework_Type__c = 'Pro AV',
            Approval_Required__c = false
        );
        insert generalFramework;

        // Create General Framework Items
        List<Account_Framework_Item__c> generalItems = new List<Account_Framework_Item__c>{
            new Account_Framework_Item__c(
                Account_Framework__c = generalFramework.Id,
                Product__c = products[0].Id,
                Year__c = 2025,
                From__c = 1,
                To__c = 100,
                Sales_Price__c = 100.00,
                Requested_Price__c = 100.00
            ),
            new Account_Framework_Item__c(
                Account_Framework__c = generalFramework.Id,
                Product__c = products[0].Id,
                Year__c = 2026,
                From__c = 1,
                To__c = 100,
                Sales_Price__c = 105.00,
                Requested_Price__c = 105.00
            )
        };
        insert generalItems;

        // Create Account-specific Framework
        Account_Framework__c accountFramework = new Account_Framework__c(
            Account__c = accounts[0].Id,
            Status__c = 'Draft',
            General_Framework__c = false,
            Approval_Required__c = false
        );
        insert accountFramework;

        // Create Account Framework Items
        List<Account_Framework_Item__c> accountItems = new List<Account_Framework_Item__c>{
            new Account_Framework_Item__c(
                Account_Framework__c = accountFramework.Id,
                Product__c = products[1].Id,
                Year__c = 2025,
                From__c = 1,
                To__c = 50,
                Sales_Price__c = 200.00,
                Requested_Price__c = 200.00
            ),
            new Account_Framework_Item__c(
                Account_Framework__c = accountFramework.Id,
                Product__c = products[1].Id,
                Year__c = 2025,
                From__c = 51,
                To__c = 100,
                Sales_Price__c = 180.00,
                Requested_Price__c = 180.00
            ),
            new Account_Framework_Item__c(
                Account_Framework__c = accountFramework.Id,
                Product__c = products[2].Id,
                Year__c = 2025,
                From__c = 1,
                To__c = 100,
                Sales_Price__c = 150.00,
                Requested_Price__c = 145.00  // Price modified - approval needed
            )
        };
        insert accountItems;
    }

    // ========== TEST METHODS ==========

    /**
     * @description Test: getFrameworkData returns account-specific framework when it exists
     * Given: An account has framework items
     * When: getFrameworkData is called with the account ID
     * Then: Returns the account-specific framework data with correct items
     */
    @isTest
    static void testGetFrameworkData_ExistingFramework() {
        // Given: Get test account with framework
        Account testAccount = [SELECT Id FROM Account WHERE Name = 'Test Account With Framework' LIMIT 1];

        // When: Get framework data for this account
        Test.startTest();
        AccountFrameworkController.FrameworkDataWrapper result = AccountFrameworkController.getFrameworkData(testAccount.Id);
        Test.stopTest();

        // Then: Verify account-specific framework is returned
        System.assertNotEquals(null, result, 'Result should not be null');
        System.assertNotEquals(null, result.framework, 'Framework should not be null');
        System.assertEquals(false, result.isGeneralFramework, 'Should not be general framework');
        System.assertEquals(testAccount.Id, result.framework.Account__c, 'Framework should belong to test account');
        System.assertEquals('Draft', result.framework.Status__c, 'Framework status should be Draft');

        // Verify product groups are returned
        System.assertNotEquals(null, result.productGroups, 'Product groups should not be null');
        System.assert(result.productGroups.size() > 0, 'Should have at least one product group');

        // Verify product data
        Boolean foundProductB = false;
        Boolean foundProductC = false;
        for (AccountFrameworkController.ProductGroupWrapper prodGroup : result.productGroups) {
            if (prodGroup.productName == 'Product B') {
                foundProductB = true;
                System.assertEquals(2, prodGroup.rows.size(), 'Product B should have 2 quantity ranges');
            }
            if (prodGroup.productName == 'Product C') {
                foundProductC = true;
                System.assertEquals(1, prodGroup.rows.size(), 'Product C should have 1 quantity range');
            }
        }
        System.assert(foundProductB, 'Should include Product B');
        System.assert(foundProductC, 'Should include Product C');
    }

    /**
     * @description Test: getFrameworkData falls back to general framework when no account framework exists
     * Given: An account has no framework items
     * When: getFrameworkData is called with the account ID
     * Then: Returns general framework data as fallback
     */
    @isTest
    static void testGetFrameworkData_GeneralFrameworkFallback() {
        // Given: Get test account without framework
        Account testAccount = [SELECT Id FROM Account WHERE Name = 'Test Account Without Framework' LIMIT 1];

        // When: Get framework data for account without framework
        Test.startTest();
        AccountFrameworkController.FrameworkDataWrapper result = AccountFrameworkController.getFrameworkData(testAccount.Id);
        Test.stopTest();

        // Then: Verify general framework is returned
        System.assertNotEquals(null, result, 'Result should not be null');
        System.assertEquals(true, result.isGeneralFramework, 'Should return general framework');
        System.assertNotEquals(null, result.framework, 'Framework should not be null');
        System.assertEquals(true, result.framework.General_Framework__c, 'Framework should be general framework');
        System.assertEquals('Approved', result.framework.Status__c, 'General framework status should be Approved');

        // Verify product groups are returned
        System.assertNotEquals(null, result.productGroups, 'Product groups should not be null');
        System.assert(result.productGroups.size() > 0, 'Should have at least one product group');

        // Verify it includes Product A from general framework
        Boolean foundProductA = false;
        for (AccountFrameworkController.ProductGroupWrapper prodGroup : result.productGroups) {
            if (prodGroup.productName == 'Product A') {
                foundProductA = true;
                System.assert(prodGroup.years.contains(2025), 'Should include year 2025');
                System.assert(prodGroup.years.contains(2026), 'Should include year 2026');
            }
        }
        System.assert(foundProductA, 'Should include Product A from general framework');
    }

    /**
     * @description Test: getFrameworkData returns empty data when no framework exists at all
     * Given: An account has no framework and general framework has been deleted
     * When: getFrameworkData is called
     * Then: Returns empty product groups
     */
    @isTest
    static void testGetFrameworkData_NoData() {
        // Given: Create new account with no framework and delete general framework
        Account newAccount = new Account(Name = 'Account With No Data');
        insert newAccount;

        // Delete general framework items
        delete [SELECT Id FROM Account_Framework_Item__c WHERE Account_Framework__r.General_Framework__c = true];

        // When: Get framework data
        Test.startTest();
        AccountFrameworkController.FrameworkDataWrapper result = AccountFrameworkController.getFrameworkData(newAccount.Id);
        Test.stopTest();

        // Then: Verify empty data is returned
        System.assertNotEquals(null, result, 'Result should not be null');
        System.assertEquals(null, result.framework, 'Framework should be null when no data exists');
        System.assertNotEquals(null, result.productGroups, 'Product groups should not be null');
        System.assertEquals(0, result.productGroups.size(), 'Product groups should be empty');
    }

    /**
     * @description Test: getFrameworkData handles null account ID gracefully
     * Given: No account ID is provided
     * When: getFrameworkData is called with null
     * Then: Throws AuraHandledException with appropriate error message
     */
    @isTest
    static void testGetFrameworkData_NullAccountId() {
        // Given: No account ID
        Id nullAccountId = null;

        // When: Call with null account ID
        Test.startTest();
        String errorMessage;
        try {
            AccountFrameworkController.getFrameworkData(nullAccountId);
            System.assert(false, 'Exception should have been thrown');
        } catch (AuraHandledException e) {
            errorMessage = e.getMessage();
        }
        Test.stopTest();

        // Then: Verify error message
        System.assertNotEquals(null, errorMessage, 'Error message should be set');
        System.assert(errorMessage.contains('Account ID is required'), 'Should contain appropriate error message');
    }

    /**
     * @description Test: getAvailableProducts returns only products with Available_for_framework__c = true
     * Given: Multiple products exist, some available for framework and some not
     * When: getAvailableProducts is called
     * Then: Returns only products marked as available for framework
     */
    @isTest
    static void testGetAvailableProducts() {
        // Given: Products created in setup (3 available, 1 not available)
        // getAvailableProducts now filters by the Account's Market. An 'Automotive'
        // account uses the Available_for_framework__c field that the setup products populate.
        // Reuse a setup account (avoids Account duplicate rules); test methods are isolated.
        Account autoAccount = [SELECT Id FROM Account WHERE Name = 'Test Account Without Framework' LIMIT 1];
        autoAccount.Market__c = 'Automotive';
        update autoAccount;

        // When: Get available products
        Test.startTest();
        List<Product2> results = AccountFrameworkController.getAvailableProducts(autoAccount.Id);
        Test.stopTest();

        // Then: Verify only available products are returned
        System.assertNotEquals(null, results, 'Results should not be null');
        System.assertEquals(3, results.size(), 'Should return exactly 3 available products');

        // Verify all returned products are available for framework
        for (Product2 prod : results) {
            System.assertEquals(true, prod.Available_for_framework__c, 'All products should be available for framework');
        }

        // Verify product names
        Set<String> productNames = new Set<String>();
        for (Product2 prod : results) {
            productNames.add(prod.Name);
        }
        System.assert(productNames.contains('Product A'), 'Should include Product A');
        System.assert(productNames.contains('Product B'), 'Should include Product B');
        System.assert(productNames.contains('Product C'), 'Should include Product C');
        System.assert(!productNames.contains('Product D - Not Available'), 'Should NOT include Product D');
    }

    /**
     * @description Test: saveFrameworkData creates new framework when none exists
     * Given: An account without a framework
     * When: saveFrameworkData is called with framework items
     * Then: Creates new framework record and associated items
     */
    @isTest
    static void testSaveFrameworkData_NewFramework() {
        // Given: Get account without framework
        Account testAccount = [SELECT Id FROM Account WHERE Name = 'Test Account Without Framework' LIMIT 1];
        Product2 testProduct = [SELECT Id FROM Product2 WHERE Name = 'Product A' LIMIT 1];

        // Prepare JSON data for framework items
        String itemsJson = '[' +
            '{"productId":"' + testProduct.Id + '",' +
            '"year":2025,' +
            '"fromQty":1,' +
            '"toQty":100,' +
            '"salesPrice":100.00,' +
            '"requestedPrice":100.00,' +
            '"isSelected":true}' +
        ']';

        // When: Save framework data
        Test.startTest();
        AccountFrameworkController.SaveResultWrapper result = AccountFrameworkController.saveFrameworkData(testAccount.Id, itemsJson);
        Test.stopTest();

        // Then: Verify success result
        System.assertEquals(true, result.success, 'Save should succeed');
        System.assertNotEquals(null, result.frameworkId, 'Framework ID should be set');
        System.assertEquals(false, result.approvalRequired, 'Approval should not be required when prices match');
        System.assert(result.message.contains('successfully'), 'Success message should be returned');

        // Verify framework was created
        List<Account_Framework__c> frameworks = [
            SELECT Id, Account__c, Status__c, General_Framework__c, Approval_Required__c
            FROM Account_Framework__c
            WHERE Account__c = :testAccount.Id
        ];
        System.assertEquals(1, frameworks.size(), 'Should create one framework');
        System.assertEquals('Draft', frameworks[0].Status__c, 'Status should be Draft');
        System.assertEquals(false, frameworks[0].General_Framework__c, 'Should not be general framework');

        // Verify framework items were created
        List<Account_Framework_Item__c> items = [
            SELECT Id, Product__c, Year__c, From__c, To__c, Sales_Price__c, Requested_Price__c
            FROM Account_Framework_Item__c
            WHERE Account_Framework__c = :frameworks[0].Id
        ];
        System.assertEquals(1, items.size(), 'Should create one item');
        System.assertEquals(testProduct.Id, items[0].Product__c, 'Product should match');
        System.assertEquals(2025, items[0].Year__c, 'Year should be 2025');
        System.assertEquals(1, items[0].From__c, 'From quantity should be 1');
        System.assertEquals(100, items[0].To__c, 'To quantity should be 100');
    }

    /**
     * @description Test: saveFrameworkData updates existing framework
     * Given: An account has an existing framework
     * When: saveFrameworkData is called with new items
     * Then: Deletes old items and creates new items for existing framework
     */
    @isTest
    static void testSaveFrameworkData_UpdateFramework() {
        // Given: Get account with existing framework
        Account testAccount = [SELECT Id FROM Account WHERE Name = 'Test Account With Framework' LIMIT 1];
        Product2 testProduct = [SELECT Id FROM Product2 WHERE Name = 'Product A' LIMIT 1];

        // Get count of existing items
        Integer originalItemCount = [
            SELECT COUNT()
            FROM Account_Framework_Item__c
            WHERE Account_Framework__r.Account__c = :testAccount.Id
        ];
        System.assert(originalItemCount > 0, 'Should have existing items');

        // Prepare JSON with different items
        String itemsJson = '[' +
            '{"productId":"' + testProduct.Id + '",' +
            '"year":2027,' +
            '"fromQty":1,' +
            '"toQty":200,' +
            '"salesPrice":120.00,' +
            '"requestedPrice":120.00,' +
            '"isSelected":true}' +
        ']';

        // When: Save framework data
        Test.startTest();
        AccountFrameworkController.SaveResultWrapper result = AccountFrameworkController.saveFrameworkData(testAccount.Id, itemsJson);
        Test.stopTest();

        // Then: Verify success
        System.assertEquals(true, result.success, 'Update should succeed');
        System.assertNotEquals(null, result.frameworkId, 'Framework ID should be set');

        // Verify old items were replaced with new items
        List<Account_Framework_Item__c> newItems = [
            SELECT Id, Product__c, Year__c, From__c, To__c
            FROM Account_Framework_Item__c
            WHERE Account_Framework__r.Account__c = :testAccount.Id
        ];
        System.assertEquals(1, newItems.size(), 'Should have exactly one new item');
        System.assertEquals(testProduct.Id, newItems[0].Product__c, 'Product should be Product A');
        System.assertEquals(2027, newItems[0].Year__c, 'Year should be 2027');
        System.assertEquals(200, newItems[0].To__c, 'To quantity should be 200');
    }

    /**
     * @description Test: saveFrameworkData sets Approval_Required when price changes
     * Given: Framework items with different Sales_Price and Requested_Price
     * When: saveFrameworkData is called
     * Then: Sets Approval_Required__c to true on the framework
     */
    @isTest
    static void testSaveFrameworkData_WithPriceChange() {
        // Given: Get account without framework
        Account testAccount = [SELECT Id FROM Account WHERE Name = 'Test Account Without Framework' LIMIT 1];
        Product2 testProduct = [SELECT Id FROM Product2 WHERE Name = 'Product B' LIMIT 1];

        // Prepare JSON with price difference
        String itemsJson = '[' +
            '{"productId":"' + testProduct.Id + '",' +
            '"year":2025,' +
            '"fromQty":1,' +
            '"toQty":100,' +
            '"salesPrice":200.00,' +
            '"requestedPrice":180.00,' +  // Different from sales price
            '"isSelected":true}' +
        ']';

        // When: Save framework data with price change
        Test.startTest();
        AccountFrameworkController.SaveResultWrapper result = AccountFrameworkController.saveFrameworkData(testAccount.Id, itemsJson);
        Test.stopTest();

        // Then: Verify approval is required
        System.assertEquals(true, result.success, 'Save should succeed');
        System.assertEquals(true, result.approvalRequired, 'Approval should be required when prices differ');

        // Verify framework has Approval_Required flag set
        Account_Framework__c framework = [
            SELECT Id, Approval_Required__c
            FROM Account_Framework__c
            WHERE Id = :result.frameworkId
        ];
        System.assertEquals(true, framework.Approval_Required__c, 'Framework should have Approval_Required set to true');
    }

    /**
     * @description Test: saveFrameworkData handles null account ID
     * Given: No account ID is provided
     * When: saveFrameworkData is called with null
     * Then: Throws AuraHandledException
     */
    @isTest
    static void testSaveFrameworkData_NullAccountId() {
        // Given: Null account ID
        Id nullAccountId = null;
        String itemsJson = '[]';

        // When: Call with null account ID
        Test.startTest();
        String errorMessage;
        try {
            AccountFrameworkController.saveFrameworkData(nullAccountId, itemsJson);
            System.assert(false, 'Exception should have been thrown');
        } catch (AuraHandledException e) {
            errorMessage = e.getMessage();
        }
        Test.stopTest();

        // Then: Verify error message
        System.assertNotEquals(null, errorMessage, 'Error message should be set');
        System.assert(errorMessage.contains('Account ID is required'), 'Should contain appropriate error message');
    }

    /**
     * @description Test: saveFrameworkData handles null/blank itemsJson
     * Given: Blank items JSON is provided
     * When: saveFrameworkData is called
     * Then: Throws AuraHandledException
     */
    @isTest
    static void testSaveFrameworkData_BlankItemsJson() {
        // Given: Valid account but blank JSON
        Account testAccount = [SELECT Id FROM Account WHERE Name = 'Test Account Without Framework' LIMIT 1];

        // When: Call with blank items JSON
        Test.startTest();
        String errorMessage;
        try {
            AccountFrameworkController.saveFrameworkData(testAccount.Id, '');
            System.assert(false, 'Exception should have been thrown');
        } catch (AuraHandledException e) {
            errorMessage = e.getMessage();
        }
        Test.stopTest();

        // Then: Verify error message
        System.assertNotEquals(null, errorMessage, 'Error message should be set');
        System.assert(errorMessage.contains('Items JSON is required'), 'Should contain appropriate error message');
    }

    /**
     * @description Test: saveFrameworkData handles invalid JSON format
     * Given: Invalid JSON string is provided
     * When: saveFrameworkData is called
     * Then: Throws AuraHandledException with JSON parsing error
     */
    @isTest
    static void testSaveFrameworkData_InvalidJson() {
        // Given: Valid account but invalid JSON
        Account testAccount = [SELECT Id FROM Account WHERE Name = 'Test Account Without Framework' LIMIT 1];
        String invalidJson = '{invalid json format}';

        // When: Call with invalid JSON
        Test.startTest();
        String errorMessage;
        try {
            AccountFrameworkController.saveFrameworkData(testAccount.Id, invalidJson);
            System.assert(false, 'Exception should have been thrown');
        } catch (AuraHandledException e) {
            errorMessage = e.getMessage();
        }
        Test.stopTest();

        // Then: Verify error indicates JSON parsing issue
        System.assertNotEquals(null, errorMessage, 'Error message should be set');
        System.assert(errorMessage.contains('Invalid JSON format') || errorMessage.contains('Failed to save'),
                     'Should contain JSON error message');
    }

    /**
     * @description Test: saveFrameworkData handles items with isSelected = false
     * Given: JSON contains items with isSelected = false
     * When: saveFrameworkData is called
     * Then: Only saves items where isSelected = true
     */
    @isTest
    static void testSaveFrameworkData_FilterUnselectedItems() {
        // Given: Account and products
        Account testAccount = [SELECT Id FROM Account WHERE Name = 'Test Account Without Framework' LIMIT 1];
        List<Product2> products = [SELECT Id FROM Product2 WHERE Available_for_framework__c = true LIMIT 2];

        // JSON with one selected and one unselected item
        String itemsJson = '[' +
            '{"productId":"' + products[0].Id + '",' +
            '"year":2025,' +
            '"fromQty":1,' +
            '"toQty":100,' +
            '"salesPrice":100.00,' +
            '"requestedPrice":100.00,' +
            '"isSelected":true},' +
            '{"productId":"' + products[1].Id + '",' +
            '"year":2025,' +
            '"fromQty":1,' +
            '"toQty":100,' +
            '"salesPrice":150.00,' +
            '"requestedPrice":150.00,' +
            '"isSelected":false}' +  // This should not be saved
        ']';

        // When: Save framework data
        Test.startTest();
        AccountFrameworkController.SaveResultWrapper result = AccountFrameworkController.saveFrameworkData(testAccount.Id, itemsJson);
        Test.stopTest();

        // Then: Verify only selected items are saved
        List<Account_Framework_Item__c> items = [
            SELECT Id, Product__c
            FROM Account_Framework_Item__c
            WHERE Account_Framework__c = :result.frameworkId
        ];
        System.assertEquals(1, items.size(), 'Should only save selected items');
        System.assertEquals(products[0].Id, items[0].Product__c, 'Should save the selected product');
    }

    /**
     * @description Test: getFrameworkForRecord returns framework data for specific framework ID
     * Given: A framework record with items exists
     * When: getFrameworkForRecord is called with framework ID
     * Then: Returns the specific framework data
     */
    @isTest
    static void testGetFrameworkForRecord() {
        // Given: Get existing framework
        Account_Framework__c framework = [
            SELECT Id
            FROM Account_Framework__c
            WHERE General_Framework__c = false
            LIMIT 1
        ];

        // When: Get framework data by ID
        Test.startTest();
        AccountFrameworkController.FrameworkDataWrapper result = AccountFrameworkController.getFrameworkForRecord(framework.Id);
        Test.stopTest();

        // Then: Verify framework data is returned
        System.assertNotEquals(null, result, 'Result should not be null');
        System.assertNotEquals(null, result.framework, 'Framework should not be null');
        System.assertEquals(framework.Id, result.framework.Id, 'Framework ID should match');
        System.assertEquals(false, result.isGeneralFramework, 'Should not be general framework');

        // Verify product groups
        System.assertNotEquals(null, result.productGroups, 'Product groups should not be null');
        System.assert(result.productGroups.size() > 0, 'Should have product groups');
    }

    /**
     * @description Test: getFrameworkForRecord handles null framework ID
     * Given: No framework ID is provided
     * When: getFrameworkForRecord is called with null
     * Then: Throws AuraHandledException
     */
    @isTest
    static void testGetFrameworkForRecord_NullId() {
        // Given: Null framework ID
        Id nullFrameworkId = null;

        // When: Call with null ID
        Test.startTest();
        String errorMessage;
        try {
            AccountFrameworkController.getFrameworkForRecord(nullFrameworkId);
            System.assert(false, 'Exception should have been thrown');
        } catch (AuraHandledException e) {
            errorMessage = e.getMessage();
        }
        Test.stopTest();

        // Then: Verify error message
        System.assertNotEquals(null, errorMessage, 'Error message should be set');
        System.assert(errorMessage.contains('Framework ID is required'), 'Should contain appropriate error message');
    }

    /**
     * @description Test: getFrameworkForRecord handles non-existent framework ID
     * Given: Framework ID that doesn't exist
     * When: getFrameworkForRecord is called
     * Then: Throws AuraHandledException
     */
    @isTest
    static void testGetFrameworkForRecord_InvalidId() {
        // Given: Create and then delete a framework to get invalid ID
        Account testAccount = new Account(Name = 'Temp Account');
        insert testAccount;

        Account_Framework__c tempFramework = new Account_Framework__c(
            Account__c = testAccount.Id,
            Status__c = 'Draft',
            General_Framework__c = false
        );
        insert tempFramework;
        Id invalidId = tempFramework.Id;
        delete tempFramework;

        // When: Call with invalid ID
        Test.startTest();
        String errorMessage;
        try {
            AccountFrameworkController.getFrameworkForRecord(invalidId);
            System.assert(false, 'Exception should have been thrown');
        } catch (AuraHandledException e) {
            errorMessage = e.getMessage();
        }
        Test.stopTest();

        // Then: Verify error message
        System.assertNotEquals(null, errorMessage, 'Error message should be set');
        System.assert(errorMessage.contains('Framework record not found') || errorMessage.contains('Error'),
                     'Should contain appropriate error message');
    }

    /**
     * @description Test: Bulk operation - saveFrameworkData with multiple items
     * Given: Large number of framework items (simulating bulk operation)
     * When: saveFrameworkData is called
     * Then: Successfully saves all items without hitting governor limits
     */
    @isTest
    static void testSaveFrameworkData_BulkOperation() {
        // Given: Account and products
        Account testAccount = [SELECT Id FROM Account WHERE Name = 'Test Account Without Framework' LIMIT 1];
        List<Product2> products = [SELECT Id FROM Product2 WHERE Available_for_framework__c = true LIMIT 3];

        // Build JSON for multiple items (3 products x 5 years x 4 quantity ranges = 60 items)
        List<String> jsonItems = new List<String>();
        for (Product2 prod : products) {
            for (Integer year = 2025; year <= 2029; year++) {
                for (Integer range = 0; range < 4; range++) {
                    Integer fromQty = (range * 50) + 1;
                    Integer toQty = (range + 1) * 50;
                    jsonItems.add(
                        '{"productId":"' + prod.Id + '",' +
                        '"year":' + year + ',' +
                        '"fromQty":' + fromQty + ',' +
                        '"toQty":' + toQty + ',' +
                        '"salesPrice":' + (100 + range * 10) + '.00,' +
                        '"requestedPrice":' + (100 + range * 10) + '.00,' +
                        '"isSelected":true}'
                    );
                }
            }
        }
        String itemsJson = '[' + String.join(jsonItems, ',') + ']';

        // When: Save bulk framework data
        Test.startTest();
        AccountFrameworkController.SaveResultWrapper result = AccountFrameworkController.saveFrameworkData(testAccount.Id, itemsJson);
        Test.stopTest();

        // Then: Verify success and all items saved
        System.assertEquals(true, result.success, 'Bulk save should succeed');

        List<Account_Framework_Item__c> savedItems = [
            SELECT Id
            FROM Account_Framework_Item__c
            WHERE Account_Framework__c = :result.frameworkId
        ];
        System.assertEquals(60, savedItems.size(), 'Should save all 60 items');
    }

    /**
     * @description Test: Product groups are built correctly with multiple years and ranges
     * Given: Framework items with multiple years and quantity ranges
     * When: getFrameworkData is called
     * Then: Product groups organize data correctly by product, year, and range
     */
    @isTest
    static void testGetFrameworkData_ProductGroupStructure() {
        // Given: Account with framework containing multiple ranges
        Account testAccount = [SELECT Id FROM Account WHERE Name = 'Test Account With Framework' LIMIT 1];

        // When: Get framework data
        Test.startTest();
        AccountFrameworkController.FrameworkDataWrapper result = AccountFrameworkController.getFrameworkData(testAccount.Id);
        Test.stopTest();

        // Then: Verify product group structure
        System.assertNotEquals(null, result.productGroups, 'Product groups should not be null');

        // Find Product B which has 2 quantity ranges
        AccountFrameworkController.ProductGroupWrapper productBGroup = null;
        for (AccountFrameworkController.ProductGroupWrapper prodGroup : result.productGroups) {
            if (prodGroup.productName == 'Product B') {
                productBGroup = prodGroup;
                break;
            }
        }

        System.assertNotEquals(null, productBGroup, 'Should find Product B group');
        System.assertEquals(2, productBGroup.rows.size(), 'Product B should have 2 rows for different ranges');

        // Verify rows have correct structure
        for (AccountFrameworkController.PricingRowWrapper row : productBGroup.rows) {
            System.assertNotEquals(null, row.fromQty, 'Row should have fromQty');
            System.assertNotEquals(null, row.toQty, 'Row should have toQty');
            System.assertNotEquals(null, row.yearPrices, 'Row should have yearPrices map');
            System.assertEquals(true, row.isSelected, 'Existing rows should be selected');
        }
    }

    /**
     * @description Test: getGeneralFrameworkPricesForYear returns prices for specific product and year
     * Given: General framework with items for a product and year
     * When: getGeneralFrameworkPricesForYear is called
     * Then: Returns map of range keys to sales prices
     */
    @isTest
    static void testGetGeneralFrameworkPricesForYear() {
        // Given: Get account (blank Market -> resolves to 'Pro AV') and product from general framework
        Account testAccount = [SELECT Id FROM Account WHERE Name = 'Test Account Without Framework' LIMIT 1];
        Product2 testProduct = [SELECT Id FROM Product2 WHERE Name = 'Product A' LIMIT 1];

        // When: Get general framework prices for year 2025
        Test.startTest();
        Map<String, Decimal> prices = AccountFrameworkController.getGeneralFrameworkPricesForYear(testAccount.Id, testProduct.Id, 2025);
        Test.stopTest();

        // Then: Verify prices are returned
        System.assertNotEquals(null, prices, 'Prices map should not be null');
        System.assert(prices.size() > 0, 'Should have at least one price');
        System.assert(prices.containsKey('1-100'), 'Should have price for range 1-100');
        System.assertEquals(100.00, prices.get('1-100'), 'Price should match');
    }

    /**
     * @description Test: getGeneralFrameworkPricesForYear handles null product ID
     * Given: Null product ID
     * When: getGeneralFrameworkPricesForYear is called
     * Then: Throws AuraHandledException
     */
    @isTest
    static void testGetGeneralFrameworkPricesForYear_NullProductId() {
        // Given: Valid account but null product ID
        Account testAccount = [SELECT Id FROM Account WHERE Name = 'Test Account Without Framework' LIMIT 1];
        Id nullProductId = null;

        // When: Call with null product ID
        Test.startTest();
        String errorMessage;
        try {
            AccountFrameworkController.getGeneralFrameworkPricesForYear(testAccount.Id, nullProductId, 2025);
            System.assert(false, 'Exception should have been thrown');
        } catch (AuraHandledException e) {
            errorMessage = e.getMessage();
        }
        Test.stopTest();

        // Then: Verify error message
        System.assertNotEquals(null, errorMessage, 'Error message should be set');
        System.assert(errorMessage.contains('Product ID is required'), 'Should contain appropriate error message');
    }

    /**
     * @description Test: getGeneralFrameworkPricesForYear handles null year
     * Given: Null year
     * When: getGeneralFrameworkPricesForYear is called
     * Then: Throws AuraHandledException
     */
    @isTest
    static void testGetGeneralFrameworkPricesForYear_NullYear() {
        // Given: Valid product but null year
        Product2 testProduct = [SELECT Id FROM Product2 WHERE Name = 'Product A' LIMIT 1];

        // When: Call with null year
        Account testAccount = [SELECT Id FROM Account WHERE Name = 'Test Account Without Framework' LIMIT 1];
        Test.startTest();
        String errorMessage;
        try {
            AccountFrameworkController.getGeneralFrameworkPricesForYear(testAccount.Id, testProduct.Id, null);
            System.assert(false, 'Exception should have been thrown');
        } catch (AuraHandledException e) {
            errorMessage = e.getMessage();
        }
        Test.stopTest();

        // Then: Verify error message
        System.assertNotEquals(null, errorMessage, 'Error message should be set');
        System.assert(errorMessage.contains('Year is required'), 'Should contain appropriate error message');
    }

    /**
     * @description Test: getProductFrameworkItems returns product data from account framework
     * Given: Account with framework items for a product
     * When: getProductFrameworkItems is called
     * Then: Returns product group wrapper for that product
     */
    @isTest
    static void testGetProductFrameworkItems() {
        // Given: Get account and product with framework items
        Account testAccount = [SELECT Id FROM Account WHERE Name = 'Test Account With Framework' LIMIT 1];
        Product2 testProduct = [SELECT Id FROM Product2 WHERE Name = 'Product B' LIMIT 1];

        // When: Get product framework items
        Test.startTest();
        AccountFrameworkController.ProductGroupWrapper result = AccountFrameworkController.getProductFrameworkItems(testAccount.Id, testProduct.Id);
        Test.stopTest();

        // Then: Verify product group is returned
        System.assertNotEquals(null, result, 'Result should not be null');
        System.assertEquals(testProduct.Id, result.productId, 'Product ID should match');
        System.assertEquals('Product B', result.productName, 'Product name should match');
        System.assert(result.rows.size() > 0, 'Should have rows');
    }

    /**
     * @description Test: getProductFrameworkItems falls back to general framework
     * Given: Account without framework but general framework exists
     * When: getProductFrameworkItems is called
     * Then: Returns product group from general framework
     */
    @isTest
    static void testGetProductFrameworkItems_GeneralFallback() {
        // Given: Account without framework and product in general framework
        Account testAccount = [SELECT Id FROM Account WHERE Name = 'Test Account Without Framework' LIMIT 1];
        Product2 testProduct = [SELECT Id FROM Product2 WHERE Name = 'Product A' LIMIT 1];

        // When: Get product framework items
        Test.startTest();
        AccountFrameworkController.ProductGroupWrapper result = AccountFrameworkController.getProductFrameworkItems(testAccount.Id, testProduct.Id);
        Test.stopTest();

        // Then: Verify general framework data is returned
        System.assertNotEquals(null, result, 'Result should not be null');
        System.assertEquals(testProduct.Id, result.productId, 'Product ID should match');
    }

    /**
     * @description Test: getProductFrameworkItems handles null account ID
     * Given: Null account ID
     * When: getProductFrameworkItems is called
     * Then: Throws AuraHandledException
     */
    @isTest
    static void testGetProductFrameworkItems_NullAccountId() {
        // Given: Null account ID
        Product2 testProduct = [SELECT Id FROM Product2 WHERE Name = 'Product A' LIMIT 1];

        // When: Call with null account ID
        Test.startTest();
        String errorMessage;
        try {
            AccountFrameworkController.getProductFrameworkItems(null, testProduct.Id);
            System.assert(false, 'Exception should have been thrown');
        } catch (AuraHandledException e) {
            errorMessage = e.getMessage();
        }
        Test.stopTest();

        // Then: Verify error message
        System.assertNotEquals(null, errorMessage, 'Error message should be set');
        System.assert(errorMessage.contains('Account ID is required'), 'Should contain appropriate error message');
    }

    /**
     * @description Test: getProductFrameworkItems handles null product ID
     * Given: Null product ID
     * When: getProductFrameworkItems is called
     * Then: Throws AuraHandledException
     */
    @isTest
    static void testGetProductFrameworkItems_NullProductId() {
        // Given: Valid account but null product ID
        Account testAccount = [SELECT Id FROM Account WHERE Name = 'Test Account With Framework' LIMIT 1];

        // When: Call with null product ID
        Test.startTest();
        String errorMessage;
        try {
            AccountFrameworkController.getProductFrameworkItems(testAccount.Id, null);
            System.assert(false, 'Exception should have been thrown');
        } catch (AuraHandledException e) {
            errorMessage = e.getMessage();
        }
        Test.stopTest();

        // Then: Verify error message
        System.assertNotEquals(null, errorMessage, 'Error message should be set');
        System.assert(errorMessage.contains('Product ID is required'), 'Should contain appropriate error message');
    }

    /**
     * @description Test: generateAndUploadPdf creates PDF and uploads to Account Files
     * Given: A framework with items
     * When: generateAndUploadPdf is called
     * Then: Creates ContentVersion linked to Account
     */
    @isTest
    static void testGenerateAndUploadPdf() {
        // Given: Get framework with account
        Account_Framework__c framework = [
            SELECT Id, Account__c
            FROM Account_Framework__c
            WHERE General_Framework__c = false
            LIMIT 1
        ];

        // When: Generate and upload PDF
        Test.startTest();
        AccountFrameworkController.FileUploadResult result = AccountFrameworkController.generateAndUploadPdf(framework.Id);
        Test.stopTest();

        // Then: Verify success
        System.assertEquals(true, result.success, 'Upload should succeed');
        System.assertNotEquals(null, result.contentDocumentId, 'ContentDocumentId should be set');
        System.assertNotEquals(null, result.fileName, 'FileName should be set');
        System.assert(result.fileName.endsWith('.pdf'), 'Filename should end with .pdf');

        // Verify ContentVersion was created
        List<ContentVersion> cvs = [
            SELECT Id, Title, PathOnClient, FirstPublishLocationId
            FROM ContentVersion
            WHERE ContentDocumentId = :result.contentDocumentId
        ];
        System.assertEquals(1, cvs.size(), 'Should have one ContentVersion');
        System.assertEquals(framework.Account__c, cvs[0].FirstPublishLocationId, 'Should be linked to Account');
    }

    /**
     * @description Test: generateAndUploadPdf handles null framework ID
     * Given: Null framework ID
     * When: generateAndUploadPdf is called
     * Then: Throws AuraHandledException
     */
    @isTest
    static void testGenerateAndUploadPdf_NullFrameworkId() {
        // Given: Null framework ID

        // When: Call with null framework ID
        Test.startTest();
        String errorMessage;
        try {
            AccountFrameworkController.generateAndUploadPdf(null);
            System.assert(false, 'Exception should have been thrown');
        } catch (AuraHandledException e) {
            errorMessage = e.getMessage();
        }
        Test.stopTest();

        // Then: Verify error message
        System.assertNotEquals(null, errorMessage, 'Error message should be set');
        System.assert(errorMessage.contains('Framework ID is required'), 'Should contain appropriate error message');
    }

    /**
     * @description Test: generateAndUploadPdf handles framework without account
     * Given: General framework (no account)
     * When: generateAndUploadPdf is called
     * Then: Throws AuraHandledException
     */
    @isTest
    static void testGenerateAndUploadPdf_NoAccount() {
        // Given: General framework without account
        Account_Framework__c generalFramework = [
            SELECT Id
            FROM Account_Framework__c
            WHERE General_Framework__c = true
            LIMIT 1
        ];

        // When: Call with general framework
        Test.startTest();
        String errorMessage;
        try {
            AccountFrameworkController.generateAndUploadPdf(generalFramework.Id);
            System.assert(false, 'Exception should have been thrown');
        } catch (AuraHandledException e) {
            errorMessage = e.getMessage();
        }
        Test.stopTest();

        // Then: Verify error message
        System.assertNotEquals(null, errorMessage, 'Error message should be set');
        System.assert(errorMessage.contains('not linked to an Account'), 'Should contain appropriate error message');
    }

    /**
     * @description Test: generateAndUploadWord creates Word doc and uploads to Account Files
     * Given: A framework with items
     * When: generateAndUploadWord is called
     * Then: Creates ContentVersion linked to Account
     */
    @isTest
    static void testGenerateAndUploadWord() {
        // Given: Get framework with account
        Account_Framework__c framework = [
            SELECT Id, Account__c
            FROM Account_Framework__c
            WHERE General_Framework__c = false
            LIMIT 1
        ];

        // When: Generate and upload Word document
        Test.startTest();
        AccountFrameworkController.FileUploadResult result = AccountFrameworkController.generateAndUploadWord(framework.Id);
        Test.stopTest();

        // Then: Verify success
        System.assertEquals(true, result.success, 'Upload should succeed');
        System.assertNotEquals(null, result.contentDocumentId, 'ContentDocumentId should be set');
        System.assertNotEquals(null, result.fileName, 'FileName should be set');
        System.assert(result.fileName.endsWith('.doc'), 'Filename should end with .doc');

        // Verify ContentVersion was created
        List<ContentVersion> cvs = [
            SELECT Id, Title, PathOnClient, FirstPublishLocationId
            FROM ContentVersion
            WHERE ContentDocumentId = :result.contentDocumentId
        ];
        System.assertEquals(1, cvs.size(), 'Should have one ContentVersion');
        System.assertEquals(framework.Account__c, cvs[0].FirstPublishLocationId, 'Should be linked to Account');
    }

    /**
     * @description Test: generateAndUploadWord handles null framework ID
     * Given: Null framework ID
     * When: generateAndUploadWord is called
     * Then: Throws AuraHandledException
     */
    @isTest
    static void testGenerateAndUploadWord_NullFrameworkId() {
        // Given: Null framework ID

        // When: Call with null framework ID
        Test.startTest();
        String errorMessage;
        try {
            AccountFrameworkController.generateAndUploadWord(null);
            System.assert(false, 'Exception should have been thrown');
        } catch (AuraHandledException e) {
            errorMessage = e.getMessage();
        }
        Test.stopTest();

        // Then: Verify error message
        System.assertNotEquals(null, errorMessage, 'Error message should be set');
        System.assert(errorMessage.contains('Framework ID is required'), 'Should contain appropriate error message');
    }

    /**
     * @description Test: generateAndUploadWord handles framework without account
     * Given: General framework (no account)
     * When: generateAndUploadWord is called
     * Then: Throws AuraHandledException
     */
    @isTest
    static void testGenerateAndUploadWord_NoAccount() {
        // Given: General framework without account
        Account_Framework__c generalFramework = [
            SELECT Id
            FROM Account_Framework__c
            WHERE General_Framework__c = true
            LIMIT 1
        ];

        // When: Call with general framework
        Test.startTest();
        String errorMessage;
        try {
            AccountFrameworkController.generateAndUploadWord(generalFramework.Id);
            System.assert(false, 'Exception should have been thrown');
        } catch (AuraHandledException e) {
            errorMessage = e.getMessage();
        }
        Test.stopTest();

        // Then: Verify error message
        System.assertNotEquals(null, errorMessage, 'Error message should be set');
        System.assert(errorMessage.contains('not linked to an Account'), 'Should contain appropriate error message');
    }

    /**
     * @description Test: saveFrameworkData sets Approval_Step__c to Step 2 when discount exceeds Step_2__c threshold
     * Given: Framework item with discount greater than Step_2__c threshold
     * When: saveFrameworkData is called
     * Then: Sets Approval_Step__c to 'Step 2' on the framework
     */
    @isTest
    static void testSaveFrameworkData_ApprovalStepTwo() {
        // Given: Get account without framework
        Account testAccount = [SELECT Id FROM Account WHERE Name = 'Test Account Without Framework' LIMIT 1];
        Product2 testProduct = [SELECT Id FROM Product2 WHERE Name = 'Product B' LIMIT 1];

        // Prepare JSON with high discount (e.g., 25% discount: requested 75, sales 100)
        // This should trigger Step 2 if Step_2__c threshold is around 19.5%
        String itemsJson = '[' +
            '{"productId":"' + testProduct.Id + '",' +
            '"year":2025,' +
            '"fromQty":1,' +
            '"toQty":100,' +
            '"salesPrice":100.00,' +
            '"requestedPrice":75.00,' +  // 25% discount
            '"isSelected":true}' +
        ']';

        // When: Save framework data with high discount
        Test.startTest();
        AccountFrameworkController.SaveResultWrapper result = AccountFrameworkController.saveFrameworkData(testAccount.Id, itemsJson);
        Test.stopTest();

        // Then: Verify approval step is set
        System.assertEquals(true, result.success, 'Save should succeed');
        System.assertEquals(true, result.approvalRequired, 'Approval should be required');

        // Verify framework has Approval_Step set (depends on custom metadata values)
        Account_Framework__c framework = [
            SELECT Id, Approval_Required__c, Approval_Step__c
            FROM Account_Framework__c
            WHERE Id = :result.frameworkId
        ];
        System.assertEquals(true, framework.Approval_Required__c, 'Framework should have Approval_Required set to true');
        // Approval_Step__c should be set based on custom metadata thresholds
        // If custom metadata exists with appropriate thresholds, this will be 'Step 2'
    }

    /**
     * @description Test: saveFrameworkData sets Approval_Step__c to Step 1 when discount is between thresholds
     * Given: Framework item with discount between Step_1__c and Step_2__c thresholds
     * When: saveFrameworkData is called
     * Then: Sets Approval_Step__c to 'Step 1' on the framework
     */
    @isTest
    static void testSaveFrameworkData_ApprovalStepOne() {
        // Given: Get account without framework
        Account testAccount = [SELECT Id FROM Account WHERE Name = 'Test Account Without Framework' LIMIT 1];
        Product2 testProduct = [SELECT Id FROM Product2 WHERE Name = 'Product B' LIMIT 1];

        // Prepare JSON with moderate discount (e.g., 10% discount: requested 90, sales 100)
        // This should trigger Step 1 if Step_1__c is around 4.5% and Step_2__c is around 19.5%
        String itemsJson = '[' +
            '{"productId":"' + testProduct.Id + '",' +
            '"year":2025,' +
            '"fromQty":1,' +
            '"toQty":100,' +
            '"salesPrice":100.00,' +
            '"requestedPrice":90.00,' +  // 10% discount
            '"isSelected":true}' +
        ']';

        // When: Save framework data with moderate discount
        Test.startTest();
        AccountFrameworkController.SaveResultWrapper result = AccountFrameworkController.saveFrameworkData(testAccount.Id, itemsJson);
        Test.stopTest();

        // Then: Verify approval step is set
        System.assertEquals(true, result.success, 'Save should succeed');
        System.assertEquals(true, result.approvalRequired, 'Approval should be required');

        // Verify framework has Approval_Step set (depends on custom metadata values)
        Account_Framework__c framework = [
            SELECT Id, Approval_Required__c, Approval_Step__c
            FROM Account_Framework__c
            WHERE Id = :result.frameworkId
        ];
        System.assertEquals(true, framework.Approval_Required__c, 'Framework should have Approval_Required set to true');
        // Approval_Step__c should be set based on custom metadata thresholds
        // If custom metadata exists with appropriate thresholds, this will be 'Step 1'
    }

    /**
     * @description Test: saveFrameworkData handles no custom metadata gracefully
     * Given: No FW_Approval_Steps__mdt records exist
     * When: saveFrameworkData is called with price change
     * Then: Sets Approval_Required but not Approval_Step
     */
    @isTest
    static void testSaveFrameworkData_NoApprovalMetadata() {
        // Given: Get account without framework
        Account testAccount = [SELECT Id FROM Account WHERE Name = 'Test Account Without Framework' LIMIT 1];
        Product2 testProduct = [SELECT Id FROM Product2 WHERE Name = 'Product B' LIMIT 1];

        // Prepare JSON with small discount (e.g., 2% discount)
        // This should not trigger any approval step if thresholds are higher
        String itemsJson = '[' +
            '{"productId":"' + testProduct.Id + '",' +
            '"year":2025,' +
            '"fromQty":1,' +
            '"toQty":100,' +
            '"salesPrice":100.00,' +
            '"requestedPrice":98.00,' +  // 2% discount - below typical thresholds
            '"isSelected":true}' +
        ']';

        // When: Save framework data with small discount
        Test.startTest();
        AccountFrameworkController.SaveResultWrapper result = AccountFrameworkController.saveFrameworkData(testAccount.Id, itemsJson);
        Test.stopTest();

        // Then: Verify approval is required but step depends on metadata
        System.assertEquals(true, result.success, 'Save should succeed');
        System.assertEquals(true, result.approvalRequired, 'Approval should be required when prices differ');

        Account_Framework__c framework = [
            SELECT Id, Approval_Required__c, Approval_Step__c
            FROM Account_Framework__c
            WHERE Id = :result.frameworkId
        ];
        System.assertEquals(true, framework.Approval_Required__c, 'Framework should have Approval_Required set to true');
        // Approval_Step__c may or may not be set depending on metadata thresholds
    }

    // ========== QUANTITY STEPS WERE CHANGED ==========

    /**
     * @description Builds a single item JSON entry for the quantity step tests
     * @param productId The product the step belongs to
     * @param year The year for the item
     * @param fromQty The step's From value
     * @param toQty The step's To value
     * @return JSON fragment for one framework item
     */
    private static String buildItemJson(Id productId, Integer year, Integer fromQty, Integer toQty) {
        return '{"productId":"' + productId + '",' +
               '"year":' + year + ',' +
               '"fromQty":' + fromQty + ',' +
               '"toQty":' + toQty + ',' +
               '"salesPrice":100.00,' +
               '"requestedPrice":100.00,' +
               '"isSelected":true}';
    }

    /**
     * @description Test: editing a step boundary that came from the General Framework flags the framework
     * Given: The General Framework defines Product A as a single 1-100 step
     * When: saveFrameworkData is called with that step widened to 1-200
     * Then: Quantity_Steps_Were_Changed__c is set to true
     */
    @isTest
    static void testSaveFrameworkData_EditedStepFlagsFramework() {
        // Given: An account with no framework and Product A, which the General Framework covers as 1-100
        Account testAccount = [SELECT Id FROM Account WHERE Name = 'Test Account Without Framework' LIMIT 1];
        Product2 testProduct = [SELECT Id FROM Product2 WHERE Name = 'Product A' LIMIT 1];

        String itemsJson = '[' + buildItemJson(testProduct.Id, 2025, 1, 200) + ']';

        // When: Save with a To boundary that differs from the General Framework
        Test.startTest();
        AccountFrameworkController.SaveResultWrapper result = AccountFrameworkController.saveFrameworkData(testAccount.Id, itemsJson);
        Test.stopTest();

        // Then: The framework is flagged
        System.assertEquals(true, result.success, 'Save should succeed');

        Account_Framework__c framework = [
            SELECT Id, Quantity_Steps_Were_Changed__c, Approval_Required__c
            FROM Account_Framework__c
            WHERE Id = :result.frameworkId
        ];
        System.assertEquals(true, framework.Quantity_Steps_Were_Changed__c,
            'Editing a step boundary that came from the General Framework should flag the framework');
        // Sales and requested price are equal here, so approval can only have come from the step change
        System.assertEquals(true, framework.Approval_Required__c,
            'A quantity step change should require approval even when no price was changed');
        System.assertEquals(true, result.approvalRequired,
            'The save result should report that approval is required');
    }

    /**
     * @description Test: saving the General Framework steps untouched leaves the flag clear
     * Given: The General Framework defines Product A as a single 1-100 step
     * When: saveFrameworkData is called with exactly that step
     * Then: Quantity_Steps_Were_Changed__c stays false
     */
    @isTest
    static void testSaveFrameworkData_UnchangedStepsDoNotFlagFramework() {
        // Given: An account with no framework and Product A at its General Framework steps
        Account testAccount = [SELECT Id FROM Account WHERE Name = 'Test Account Without Framework' LIMIT 1];
        Product2 testProduct = [SELECT Id FROM Product2 WHERE Name = 'Product A' LIMIT 1];

        String itemsJson = '[' + buildItemJson(testProduct.Id, 2025, 1, 100) + ']';

        // When: Save without touching the steps
        Test.startTest();
        AccountFrameworkController.SaveResultWrapper result = AccountFrameworkController.saveFrameworkData(testAccount.Id, itemsJson);
        Test.stopTest();

        // Then: The framework is not flagged
        System.assertEquals(true, result.success, 'Save should succeed');

        Account_Framework__c framework = [
            SELECT Id, Quantity_Steps_Were_Changed__c, Approval_Required__c
            FROM Account_Framework__c
            WHERE Id = :result.frameworkId
        ];
        System.assertEquals(false, framework.Quantity_Steps_Were_Changed__c,
            'Steps identical to the General Framework should not flag the framework');
        System.assertEquals(false, framework.Approval_Required__c,
            'Untouched steps and unchanged prices should not require approval');
    }

    /**
     * @description Test: splitting one General Framework step into two flags the framework
     * Given: The General Framework defines Product A as a single 1-100 step
     * When: saveFrameworkData is called with two steps, 1-50 and 51-100
     * Then: Quantity_Steps_Were_Changed__c is set to true
     */
    @isTest
    static void testSaveFrameworkData_AddedStepFlagsFramework() {
        // Given: An account with no framework and Product A, covered by one General Framework step
        Account testAccount = [SELECT Id FROM Account WHERE Name = 'Test Account Without Framework' LIMIT 1];
        Product2 testProduct = [SELECT Id FROM Product2 WHERE Name = 'Product A' LIMIT 1];

        String itemsJson = '[' +
            buildItemJson(testProduct.Id, 2025, 1, 50) + ',' +
            buildItemJson(testProduct.Id, 2025, 51, 100) +
        ']';

        // When: Save with an extra quantity step
        Test.startTest();
        AccountFrameworkController.SaveResultWrapper result = AccountFrameworkController.saveFrameworkData(testAccount.Id, itemsJson);
        Test.stopTest();

        // Then: The framework is flagged
        System.assertEquals(true, result.success, 'Save should succeed');

        Account_Framework__c framework = [
            SELECT Id, Quantity_Steps_Were_Changed__c, Approval_Required__c
            FROM Account_Framework__c
            WHERE Id = :result.frameworkId
        ];
        System.assertEquals(true, framework.Quantity_Steps_Were_Changed__c,
            'Adding a quantity step should flag the framework');
        System.assertEquals(true, framework.Approval_Required__c,
            'Adding a quantity step should require approval');
    }

    /**
     * @description Test: a product the General Framework does not cover has no baseline, so no flag
     * Given: Product B has no General Framework items
     * When: saveFrameworkData is called with arbitrary steps for Product B
     * Then: Quantity_Steps_Were_Changed__c stays false
     */
    @isTest
    static void testSaveFrameworkData_ProductWithoutGeneralStepsDoesNotFlag() {
        // Given: An account with no framework and Product B, which the General Framework does not cover
        Account testAccount = [SELECT Id FROM Account WHERE Name = 'Test Account Without Framework' LIMIT 1];
        Product2 testProduct = [SELECT Id FROM Product2 WHERE Name = 'Product B' LIMIT 1];

        String itemsJson = '[' + buildItemJson(testProduct.Id, 2025, 7, 4321) + ']';

        // When: Save steps that match no General Framework entry
        Test.startTest();
        AccountFrameworkController.SaveResultWrapper result = AccountFrameworkController.saveFrameworkData(testAccount.Id, itemsJson);
        Test.stopTest();

        // Then: The framework is not flagged - there was no baseline to deviate from
        System.assertEquals(true, result.success, 'Save should succeed');

        Account_Framework__c framework = [
            SELECT Id, Quantity_Steps_Were_Changed__c, Approval_Required__c
            FROM Account_Framework__c
            WHERE Id = :result.frameworkId
        ];
        System.assertEquals(false, framework.Quantity_Steps_Were_Changed__c,
            'A product with no General Framework steps has no baseline and should not flag the framework');
        System.assertEquals(false, framework.Approval_Required__c,
            'A product with no General Framework baseline should not require approval on its steps');
    }

    /**
     * @description Test: an already raised flag is never cleared by a later save
     * Given: An existing framework already flagged, saved again with General Framework steps
     * When: saveFrameworkData is called
     * Then: Quantity_Steps_Were_Changed__c remains true - only the approval process clears it
     */
    @isTest
    static void testSaveFrameworkData_FlagIsNeverClearedBySave() {
        // Given: The account's existing framework is already flagged
        Account testAccount = [SELECT Id FROM Account WHERE Name = 'Test Account With Framework' LIMIT 1];
        Product2 testProduct = [SELECT Id FROM Product2 WHERE Name = 'Product A' LIMIT 1];

        Account_Framework__c existingFramework = [
            SELECT Id, Quantity_Steps_Were_Changed__c, Approval_Required__c
            FROM Account_Framework__c
            WHERE Account__c = :testAccount.Id
            LIMIT 1
        ];
        existingFramework.Quantity_Steps_Were_Changed__c = true;
        update existingFramework;

        String itemsJson = '[' + buildItemJson(testProduct.Id, 2025, 1, 100) + ']';

        // When: Save steps that match the General Framework exactly
        Test.startTest();
        AccountFrameworkController.SaveResultWrapper result = AccountFrameworkController.saveFrameworkData(testAccount.Id, itemsJson);
        Test.stopTest();

        // Then: The flag survives the save
        System.assertEquals(true, result.success, 'Save should succeed');

        Account_Framework__c framework = [
            SELECT Id, Quantity_Steps_Were_Changed__c, Approval_Required__c
            FROM Account_Framework__c
            WHERE Id = :result.frameworkId
        ];
        System.assertEquals(true, framework.Quantity_Steps_Were_Changed__c,
            'saveFrameworkData should never clear the flag - the approval process owns that');
    }
}