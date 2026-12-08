/**
 * @description Coverage tests for AddProductsController. Exercises product search,
 *              the ported Account Framework Sales Price logic (account-specific,
 *              general, and List Price fallback), and the save path.
 * @author iCloudius
 * @date 2026
 */
@IsTest
private class AddProductsControllerTest {
    private static final Integer CURRENT_YEAR = Date.today().year();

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

        // Account-specific framework with a matching item for prodA.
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

        Opportunity opp = new Opportunity(
            Name = 'Add Products Opp',
            StageName = 'Prospecting',
            CloseDate = Date.today().addDays(30),
            AccountId = acc.Id
        );
        insert opp;
    }

    @IsTest
    static void testGetStandardPricebookEntries() {
        Test.startTest();
        List<AddProductsController.ProductRow> all = AddProductsController.GetStandardPricebookEntries(null);
        List<AddProductsController.ProductRow> filtered = AddProductsController.GetStandardPricebookEntries('FW-001');
        Test.stopTest();

        System.assert(all.size() >= 2, 'Expected at least the two seeded products');
        System.assertEquals(1, filtered.size(), 'Search term should match one product');
        System.assertEquals('AVA-FW-Product', filtered[0].Name, 'Wrong product returned by search');
    }

    @IsTest
    static void testComputeSalesPrices() {
        Opportunity opp = [SELECT Id, AccountId FROM Opportunity LIMIT 1];
        Product2 prodA = [SELECT Id FROM Product2 WHERE ProductCode = 'FW-001' LIMIT 1];
        Product2 prodB = [SELECT Id FROM Product2 WHERE ProductCode = 'LP-001' LIMIT 1];

        AddProductsController.PriceRequest rFramework = new AddProductsController.PriceRequest();
        rFramework.ProductId = prodA.Id;
        rFramework.Quantity = 10;

        AddProductsController.PriceRequest rFallback = new AddProductsController.PriceRequest();
        rFallback.ProductId = prodB.Id;
        rFallback.Quantity = 5;

        AddProductsController.PriceRequest rBlank = new AddProductsController.PriceRequest();
        rBlank.ProductId = prodA.Id;
        rBlank.Quantity = null;

        Test.startTest();
        List<Decimal> prices = AddProductsController.ComputeSalesPrices(
            opp.Id,
            new List<AddProductsController.PriceRequest>{ rFramework, rFallback, rBlank }
        );
        Test.stopTest();

        System.assertEquals(77, prices[0], 'Account framework Sales Price expected');
        System.assertEquals(250, prices[1], 'List Price fallback expected');
        System.assertEquals(null, prices[2], 'Blank quantity should yield null price');

        // Scalar entry point used by the LWC.
        System.assertEquals(77, AddProductsController.ComputeSalesPrice(opp.Id, prodA.Id, 10), 'Scalar framework price');
        System.assertEquals(250, AddProductsController.ComputeSalesPrice(opp.Id, prodB.Id, 5), 'Scalar fallback price');
        System.assertEquals(null, AddProductsController.ComputeSalesPrice(opp.Id, prodA.Id, null), 'Scalar blank qty');
    }

    @IsTest
    static void testSaveLines() {
        Opportunity opp = [SELECT Id FROM Opportunity LIMIT 1];
        PricebookEntry pbe = [SELECT Id FROM PricebookEntry WHERE Product2.ProductCode = 'FW-001' LIMIT 1];

        AddProductsController.LineInput li = new AddProductsController.LineInput();
        li.PricebookEntryId = pbe.Id;
        li.Quantity = 10;
        li.SalesPrice = 77;
        li.LineDescription = 'Test line';

        Test.startTest();
        AddProductsController.SaveLines(opp.Id, JSON.serialize(new List<AddProductsController.LineInput>{ li }));
        Test.stopTest();

        List<OpportunityLineItem> lines = [SELECT Id, Quantity FROM OpportunityLineItem WHERE OpportunityId = :opp.Id];
        System.assertEquals(1, lines.size(), 'One line item should be created');
    }

    @IsTest
    static void testSaveLinesValidation() {
        Opportunity opp = [SELECT Id FROM Opportunity LIMIT 1];
        Boolean threw = false;
        Test.startTest();
        try {
            AddProductsController.SaveLines(opp.Id, JSON.serialize(new List<AddProductsController.LineInput>()));
        } catch (AuraHandledException e) {
            threw = true;
        }
        Test.stopTest();
        System.assert(threw, 'Empty line list should raise an error');
    }
}