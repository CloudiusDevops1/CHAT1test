/**
 * @description Coverage tests for OrderProductsController. Exercises product search,
 *              the Account Framework Unit Price logic (account-specific, general, and
 *              List Price fallback) keyed on the Shipment Date year, and the save path
 *              that inserts OrderItems.
 * @author iCloudius
 * @date 2026
 */
@IsTest
private class OrderProductsControllerTest {
    private static final Integer CURRENT_YEAR = Date.today().year();
    private static final Date SERVICE_DATE = Date.newInstance(CURRENT_YEAR, 6, 15);

    @TestSetup
    static void makeData() {
        Id stdPbId = Test.getStandardPricebookId();

        Account acc = new Account(Name = 'Framework Account', Market__c = 'Automotive');
        insert acc;

        // Two products: one covered by a framework, one that will fall back to List Price.
        Product2 prodA = new Product2(Name = 'AVA-FW-Product', ProductCode = 'FW-001', IsActive = true, Description = 'Framework product');
        Product2 prodB = new Product2(Name = 'AVA-LP-Product', ProductCode = 'LP-001', IsActive = true, Description = 'List price product');
        insert new List<Product2>{ prodA, prodB };

        insert new List<PricebookEntry>{
            new PricebookEntry(Pricebook2Id = stdPbId, Product2Id = prodA.Id, UnitPrice = 100, IsActive = true),
            new PricebookEntry(Pricebook2Id = stdPbId, Product2Id = prodB.Id, UnitPrice = 250, IsActive = true)
        };

        // Account-specific framework with a matching item for prodA in the current year.
        Account_Framework__c af = new Account_Framework__c(Account__c = acc.Id);
        insert af;
        insert new Account_Framework_Item__c(
            Account_Framework__c = af.Id,
            Product__c = prodA.Id,
            From__c = 1,
            To__c = 50,
            Year__c = CURRENT_YEAR,
            Sales_Price__c = 77
        );

        // General (Pro AV) framework with a matching item, to prove the general branch.
        Account_Framework__c gf = new Account_Framework__c(General_Framework__c = true, Framework_Type__c = 'Pro AV');
        insert gf;
        insert new Account_Framework_Item__c(
            Account_Framework__c = gf.Id,
            Product__c = prodB.Id,
            From__c = 1,
            To__c = 50,
            Year__c = CURRENT_YEAR,
            Sales_Price__c = 199
        );

        Order ord = new Order(
            Name = 'Add Order Products Order',
            AccountId = acc.Id,
            Status = 'Draft',
            EffectiveDate = Date.today()
        );
        insert ord;
    }

    @IsTest
    static void testGetStandardPricebookEntries() {
        Test.startTest();
        List<OrderProductsController.ProductRow> all = OrderProductsController.GetStandardPricebookEntries(null);
        List<OrderProductsController.ProductRow> filtered = OrderProductsController.GetStandardPricebookEntries('FW-001');
        Test.stopTest();

        System.assert(all.size() >= 2, 'Expected at least the two seeded products');
        System.assertEquals(1, filtered.size(), 'Search term should match one product');
        System.assertEquals('AVA-FW-Product', filtered[0].Name, 'Wrong product returned by search');
    }

    @IsTest
    static void testComputeSalesPrices() {
        Order ord = [SELECT Id, AccountId FROM Order LIMIT 1];
        Product2 prodA = [SELECT Id FROM Product2 WHERE ProductCode = 'FW-001' LIMIT 1];
        Product2 prodB = [SELECT Id FROM Product2 WHERE ProductCode = 'LP-001' LIMIT 1];

        OrderProductsController.PriceRequest rFramework = new OrderProductsController.PriceRequest();
        rFramework.ProductId = prodA.Id;
        rFramework.Quantity = 10;
        rFramework.ServiceDate = SERVICE_DATE;

        OrderProductsController.PriceRequest rFallback = new OrderProductsController.PriceRequest();
        rFallback.ProductId = prodB.Id;
        rFallback.Quantity = 5;
        rFallback.ServiceDate = SERVICE_DATE;

        OrderProductsController.PriceRequest rBlank = new OrderProductsController.PriceRequest();
        rBlank.ProductId = prodA.Id;
        rBlank.Quantity = null;
        rBlank.ServiceDate = SERVICE_DATE;

        Test.startTest();
        List<Decimal> prices = OrderProductsController.ComputeSalesPrices(
            ord.Id,
            new List<OrderProductsController.PriceRequest>{ rFramework, rFallback, rBlank }
        );
        Test.stopTest();

        System.assertEquals(77, prices[0], 'Account framework Unit Price expected');
        System.assertEquals(250, prices[1], 'List Price fallback expected');
        System.assertEquals(null, prices[2], 'Blank quantity should yield null price');

        // Scalar entry point used by the LWC.
        System.assertEquals(77, OrderProductsController.ComputeSalesPrice(ord.Id, prodA.Id, 10, SERVICE_DATE), 'Scalar framework price');
        System.assertEquals(250, OrderProductsController.ComputeSalesPrice(ord.Id, prodB.Id, 5, SERVICE_DATE), 'Scalar fallback price');
        System.assertEquals(null, OrderProductsController.ComputeSalesPrice(ord.Id, prodA.Id, null, SERVICE_DATE), 'Scalar blank qty');
        System.assertEquals(null, OrderProductsController.ComputeSalesPrice(ord.Id, prodA.Id, 10, null), 'Scalar blank service date');
    }

    @IsTest
    static void testComputeSalesPriceWrongYear() {
        Order ord = [SELECT Id FROM Order LIMIT 1];
        Product2 prodA = [SELECT Id FROM Product2 WHERE ProductCode = 'FW-001' LIMIT 1];

        // A Shipment Date in a different year has no framework item -> falls back to List Price.
        Date otherYear = Date.newInstance(CURRENT_YEAR - 1, 6, 15);

        Test.startTest();
        Decimal price = OrderProductsController.ComputeSalesPrice(ord.Id, prodA.Id, 10, otherYear);
        Test.stopTest();

        System.assertEquals(100, price, 'Non-matching year should fall back to List Price');
    }

    @IsTest
    static void testSaveLines() {
        Order ord = [SELECT Id FROM Order LIMIT 1];
        PricebookEntry pbe = [SELECT Id FROM PricebookEntry WHERE Product2.ProductCode = 'FW-001' LIMIT 1];

        OrderProductsController.LineInput li = new OrderProductsController.LineInput();
        li.PricebookEntryId = pbe.Id;
        li.Quantity = 10;
        li.SalesPrice = 77;
        li.LineDescription = 'Test line';
        li.RequestedDate = Date.today();
        li.ServiceDate = SERVICE_DATE;
        li.IgnoreShipDateValidation = true;

        Test.startTest();
        OrderProductsController.SaveLines(ord.Id, JSON.serialize(new List<OrderProductsController.LineInput>{ li }));
        Test.stopTest();

        List<OrderItem> lines = [SELECT Id, Quantity, UnitPrice FROM OrderItem WHERE OrderId = :ord.Id];
        System.assertEquals(1, lines.size(), 'One order item should be created');
        System.assertEquals(77, lines[0].UnitPrice, 'Unit Price should be persisted');
    }

    @IsTest
    static void testSaveLinesValidation() {
        Order ord = [SELECT Id FROM Order LIMIT 1];
        Boolean threw = false;
        Test.startTest();
        try {
            OrderProductsController.SaveLines(ord.Id, JSON.serialize(new List<OrderProductsController.LineInput>()));
        } catch (AuraHandledException e) {
            threw = true;
        }
        Test.stopTest();
        System.assert(threw, 'Empty line list should raise an error');
    }
}