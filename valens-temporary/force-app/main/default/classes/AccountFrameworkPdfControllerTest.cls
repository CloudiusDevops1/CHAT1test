/**
 * @description Test class for AccountFrameworkPdfController
 *              Provides comprehensive test coverage for PDF export functionality
 * @author Apex Developer Sub-Agent
 * @date 2025-12-09
 * @project Valens - Account Framework Management
 */
@isTest
private class AccountFrameworkPdfControllerTest {

    /**
     * @description Test data setup method
     */
    @testSetup
    static void setupTestData() {
        // Create Account
        Account testAccount = new Account(
            Name = 'Test Account for PDF Export'
        );
        insert testAccount;

        // Create Products
        List<Product2> products = new List<Product2>{
            new Product2(
                Name = 'Test Product A',
                ProductCode = 'VA7021',
                Available_for_framework__c = true,
                IsActive = true
            ),
            new Product2(
                Name = 'Test Product B',
                ProductCode = 'VA7031',
                Available_for_framework__c = true,
                IsActive = true
            )
        };
        insert products;

        // Create Account Framework
        Account_Framework__c framework = new Account_Framework__c(
            Account__c = testAccount.Id,
            Status__c = 'Approved',
            General_Framework__c = false,
            Approval_Required__c = false
        );
        insert framework;

        // Create Framework Items with multiple years and quantity ranges
        List<Account_Framework_Item__c> items = new List<Account_Framework_Item__c>();

        // Product A - multiple years and ranges
        for (Integer year = 2026; year <= 2028; year++) {
            items.add(new Account_Framework_Item__c(
                Account_Framework__c = framework.Id,
                Product__c = products[0].Id,
                Year__c = year,
                From__c = 1,
                To__c = 15000,
                Sales_Price__c = 14.386,
                Requested_Price__c = 14.386
            ));

            items.add(new Account_Framework_Item__c(
                Account_Framework__c = framework.Id,
                Product__c = products[0].Id,
                Year__c = year,
                From__c = 15001,
                To__c = 99999,
                Sales_Price__c = 8.177,
                Requested_Price__c = 7.500  // Modified price
            ));
        }

        // Product B - multiple years and ranges
        for (Integer year = 2026; year <= 2027; year++) {
            items.add(new Account_Framework_Item__c(
                Account_Framework__c = framework.Id,
                Product__c = products[1].Id,
                Year__c = year,
                From__c = 1,
                To__c = 10000,
                Sales_Price__c = 12.500,
                Requested_Price__c = 12.500
            ));
        }

        insert items;
    }

    /**
     * @description Tests successful PDF controller initialization with valid framework
     */
    @isTest
    static void testConstructorWithValidFramework() {
        // Query test data
        Account_Framework__c framework = [
            SELECT Id, Name, Account__c, Account__r.Name
            FROM Account_Framework__c
            LIMIT 1
        ];

        // Set page parameters
        PageReference pageRef = Page.AccountFrameworkPdf;
        pageRef.getParameters().put('frameworkId', framework.Id);
        Test.setCurrentPage(pageRef);

        Test.startTest();
        AccountFrameworkPdfController controller = new AccountFrameworkPdfController();
        Test.stopTest();

        // Assertions
        System.assertNotEquals(null, controller.framework, 'Framework should be loaded');
        System.assertEquals(framework.Id, controller.framework.Id, 'Framework ID should match');
        System.assertEquals('Test Account for PDF Export', controller.accountName, 'Account name should match');
        System.assertNotEquals(null, controller.frameworkName, 'Framework name should be set');
        System.assertNotEquals(null, controller.formattedDate, 'Formatted date should be set');
        System.assertNotEquals(null, controller.generatedDateTime, 'Generated datetime should be set');
        System.assertNotEquals(null, controller.productGroups, 'Product groups should be initialized');
        System.assertEquals(2, controller.productGroups.size(), 'Should have 2 product groups');
    }

    /**
     * @description Tests controller initialization without framework ID parameter
     */
    @isTest
    static void testConstructorWithoutFrameworkId() {
        // Set page parameters without frameworkId
        PageReference pageRef = Page.AccountFrameworkPdf;
        Test.setCurrentPage(pageRef);

        Test.startTest();
        AccountFrameworkPdfController controller = new AccountFrameworkPdfController();
        Test.stopTest();

        // Assertions
        System.assertEquals(null, controller.framework, 'Framework should be null');
        System.assertEquals(null, controller.productGroups, 'Product groups should be null');

        // Check for error message
        List<ApexPages.Message> messages = ApexPages.getMessages();
        System.assert(messages.size() > 0, 'Should have error message');
        System.assertEquals(ApexPages.Severity.ERROR, messages[0].getSeverity(), 'Should be error severity');
    }

    /**
     * @description Tests controller initialization with invalid framework ID
     */
    @isTest
    static void testConstructorWithInvalidFrameworkId() {
        // Set page parameters with fake ID
        PageReference pageRef = Page.AccountFrameworkPdf;
        pageRef.getParameters().put('frameworkId', 'a0X000000000000');
        Test.setCurrentPage(pageRef);

        Test.startTest();
        AccountFrameworkPdfController controller = new AccountFrameworkPdfController();
        Test.stopTest();

        // Assertions
        System.assertEquals(null, controller.framework, 'Framework should be null');

        // Check for error message
        List<ApexPages.Message> messages = ApexPages.getMessages();
        System.assert(messages.size() > 0, 'Should have error message');
        System.assertEquals(ApexPages.Severity.ERROR, messages[0].getSeverity(), 'Should be error severity');
    }

    /**
     * @description Tests product group data structure and organization
     */
    @isTest
    static void testProductGroupStructure() {
        // Query test data
        Account_Framework__c framework = [
            SELECT Id
            FROM Account_Framework__c
            LIMIT 1
        ];

        // Set page parameters
        PageReference pageRef = Page.AccountFrameworkPdf;
        pageRef.getParameters().put('frameworkId', framework.Id);
        Test.setCurrentPage(pageRef);

        Test.startTest();
        AccountFrameworkPdfController controller = new AccountFrameworkPdfController();
        Test.stopTest();

        // Assertions on product groups
        System.assertEquals(2, controller.productGroups.size(), 'Should have 2 product groups');

        // Check first product group
        AccountFrameworkPdfController.ProductGroupDisplay group1 = controller.productGroups[0];
        System.assertNotEquals(null, group1.productName, 'Product name should be set');
        System.assertNotEquals(null, group1.productCode, 'Product code should be set');
        System.assertEquals(3, group1.years.size(), 'Product A should have 3 years');
        System.assertEquals(2, group1.rows.size(), 'Product A should have 2 pricing rows');

        // Check years are sorted
        System.assertEquals(2026, group1.years[0], 'First year should be 2026');
        System.assertEquals(2027, group1.years[1], 'Second year should be 2027');
        System.assertEquals(2028, group1.years[2], 'Third year should be 2028');

        // Check pricing rows
        AccountFrameworkPdfController.PricingRowDisplay row1 = group1.rows[0];
        System.assertEquals('1', row1.fromQty, 'First row from quantity should be 1');
        System.assertEquals('15,000', row1.toQty, 'First row to quantity should be 15,000');
        System.assertEquals(3, row1.prices.size(), 'First row should have 3 prices');

        // Check second product group
        AccountFrameworkPdfController.ProductGroupDisplay group2 = controller.productGroups[1];
        System.assertEquals(2, group2.years.size(), 'Product B should have 2 years');
        System.assertEquals(1, group2.rows.size(), 'Product B should have 1 pricing row');
    }

    /**
     * @description Tests modified price detection and highlighting
     */
    @isTest
    static void testModifiedPriceDetection() {
        // Query test data
        Account_Framework__c framework = [
            SELECT Id
            FROM Account_Framework__c
            LIMIT 1
        ];

        // Set page parameters
        PageReference pageRef = Page.AccountFrameworkPdf;
        pageRef.getParameters().put('frameworkId', framework.Id);
        Test.setCurrentPage(pageRef);

        Test.startTest();
        AccountFrameworkPdfController controller = new AccountFrameworkPdfController();
        Test.stopTest();

        // Check Product A second row (modified prices)
        AccountFrameworkPdfController.ProductGroupDisplay group1 = controller.productGroups[0];
        AccountFrameworkPdfController.PricingRowDisplay row2 = group1.rows[1];

        // All prices in this row should be marked as modified
        for (AccountFrameworkPdfController.PriceDisplay price : row2.prices) {
            System.assertEquals(true, price.isModified, 'Price should be marked as modified');
            System.assertEquals('7.500', price.value, 'Modified price value should be displayed');
        }

        // Check Product A first row (non-modified prices)
        AccountFrameworkPdfController.PricingRowDisplay row1 = group1.rows[0];
        for (AccountFrameworkPdfController.PriceDisplay price : row1.prices) {
            System.assertEquals(false, price.isModified, 'Price should not be marked as modified');
            System.assertEquals('14.386', price.value, 'Price value should match');
        }
    }

    /**
     * @description Tests price formatting with various decimal places
     */
    @isTest
    static void testPriceFormatting() {
        // Query test data
        Account_Framework__c framework = [
            SELECT Id
            FROM Account_Framework__c
            LIMIT 1
        ];

        // Set page parameters
        PageReference pageRef = Page.AccountFrameworkPdf;
        pageRef.getParameters().put('frameworkId', framework.Id);
        Test.setCurrentPage(pageRef);

        Test.startTest();
        AccountFrameworkPdfController controller = new AccountFrameworkPdfController();
        Test.stopTest();

        // Check that prices are formatted consistently
        AccountFrameworkPdfController.ProductGroupDisplay group1 = controller.productGroups[0];
        AccountFrameworkPdfController.PricingRowDisplay row1 = group1.rows[0];

        for (AccountFrameworkPdfController.PriceDisplay price : row1.prices) {
            System.assertNotEquals(null, price.value, 'Price value should not be null');
            System.assert(price.value.contains('.'), 'Price should contain decimal point');
        }
    }

    /**
     * @description Tests quantity formatting with thousand separators
     */
    @isTest
    static void testQuantityFormatting() {
        // Query test data
        Account_Framework__c framework = [
            SELECT Id
            FROM Account_Framework__c
            LIMIT 1
        ];

        // Set page parameters
        PageReference pageRef = Page.AccountFrameworkPdf;
        pageRef.getParameters().put('frameworkId', framework.Id);
        Test.setCurrentPage(pageRef);

        Test.startTest();
        AccountFrameworkPdfController controller = new AccountFrameworkPdfController();
        Test.stopTest();

        // Check quantity formatting
        AccountFrameworkPdfController.ProductGroupDisplay group1 = controller.productGroups[0];
        AccountFrameworkPdfController.PricingRowDisplay row1 = group1.rows[0];

        System.assertEquals('1', row1.fromQty, 'Small quantity should not have comma');
        System.assertEquals('15,000', row1.toQty, 'Large quantity should have comma separator');

        AccountFrameworkPdfController.PricingRowDisplay row2 = group1.rows[1];
        System.assertEquals('15,001', row2.fromQty, 'Quantity should have comma separator');
        System.assertEquals('99,999', row2.toQty, 'Quantity should have comma separator');
    }

    /**
     * @description Tests framework with no items
     */
    @isTest
    static void testFrameworkWithNoItems() {
        // Create Account
        Account testAccount = new Account(
            Name = 'Empty Framework Account'
        );
        insert testAccount;

        // Create empty framework
        Account_Framework__c emptyFramework = new Account_Framework__c(
            Account__c = testAccount.Id,
            Status__c = 'Draft',
            General_Framework__c = false,
            Approval_Required__c = false
        );
        insert emptyFramework;

        // Set page parameters
        PageReference pageRef = Page.AccountFrameworkPdf;
        pageRef.getParameters().put('frameworkId', emptyFramework.Id);
        Test.setCurrentPage(pageRef);

        Test.startTest();
        AccountFrameworkPdfController controller = new AccountFrameworkPdfController();
        Test.stopTest();

        // Assertions
        System.assertNotEquals(null, controller.framework, 'Framework should be loaded');
        System.assertNotEquals(null, controller.productGroups, 'Product groups should be initialized');
        System.assertEquals(0, controller.productGroups.size(), 'Should have no product groups');
    }

    /**
     * @description Tests date formatting methods
     */
    @isTest
    static void testDateFormatting() {
        // Query test data
        Account_Framework__c framework = [
            SELECT Id
            FROM Account_Framework__c
            LIMIT 1
        ];

        // Set page parameters
        PageReference pageRef = Page.AccountFrameworkPdf;
        pageRef.getParameters().put('frameworkId', framework.Id);
        Test.setCurrentPage(pageRef);

        Test.startTest();
        AccountFrameworkPdfController controller = new AccountFrameworkPdfController();
        Test.stopTest();

        // Assertions
        System.assertNotEquals(null, controller.formattedDate, 'Formatted date should not be null');
        System.assertNotEquals(null, controller.generatedDateTime, 'Generated datetime should not be null');
        System.assert(controller.formattedDate.length() > 0, 'Formatted date should have content');
        System.assert(controller.generatedDateTime.length() > 0, 'Generated datetime should have content');
    }

    /**
     * @description Tests proper sorting of quantity ranges
     */
    @isTest
    static void testQuantityRangeSorting() {
        // Query test data
        Account_Framework__c framework = [
            SELECT Id
            FROM Account_Framework__c
            LIMIT 1
        ];

        // Set page parameters
        PageReference pageRef = Page.AccountFrameworkPdf;
        pageRef.getParameters().put('frameworkId', framework.Id);
        Test.setCurrentPage(pageRef);

        Test.startTest();
        AccountFrameworkPdfController controller = new AccountFrameworkPdfController();
        Test.stopTest();

        // Check that rows are sorted by from quantity
        AccountFrameworkPdfController.ProductGroupDisplay group1 = controller.productGroups[0];
        System.assertEquals(2, group1.rows.size(), 'Should have 2 rows');

        // First row should have lower from quantity
        Decimal fromQty1 = Decimal.valueOf(group1.rows[0].fromQty);
        Decimal fromQty2 = Decimal.valueOf(group1.rows[1].fromQty.replaceAll(',', ''));

        System.assert(fromQty1 < fromQty2, 'Rows should be sorted by from quantity');
    }

    /**
     * @description Tests general framework (without account)
     */
    @isTest
    static void testGeneralFramework() {
        // Create general framework
        Account_Framework__c generalFramework = new Account_Framework__c(
            Status__c = 'Approved',
            General_Framework__c = true,
            Approval_Required__c = false
        );
        insert generalFramework;

        // Create Product
        Product2 product = new Product2(
            Name = 'General Product',
            ProductCode = 'VA9999',
            Available_for_framework__c = true,
            IsActive = true
        );
        insert product;

        // Create Framework Item
        Account_Framework_Item__c item = new Account_Framework_Item__c(
            Account_Framework__c = generalFramework.Id,
            Product__c = product.Id,
            Year__c = 2026,
            From__c = 1,
            To__c = 1000,
            Sales_Price__c = 10.000,
            Requested_Price__c = 10.000
        );
        insert item;

        // Set page parameters
        PageReference pageRef = Page.AccountFrameworkPdf;
        pageRef.getParameters().put('frameworkId', generalFramework.Id);
        Test.setCurrentPage(pageRef);

        Test.startTest();
        AccountFrameworkPdfController controller = new AccountFrameworkPdfController();
        Test.stopTest();

        // Assertions
        System.assertNotEquals(null, controller.framework, 'Framework should be loaded');
        System.assertEquals(true, controller.framework.General_Framework__c, 'Should be general framework');
        System.assertEquals(1, controller.productGroups.size(), 'Should have 1 product group');
    }
}