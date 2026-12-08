/**
 * @description Controller for the "Add Products" LWC that replaces the standard
 *              Add Products button on Opportunity. All opportunities use the
 *              Standard Price Book. Sales Price is derived from the Account
 *              Framework pricing logic ported from the Flow
 *              "Opportunity_Product_After", falling back to the Standard Price
 *              Book List Price when no framework match is found.
 * @author iCloudius
 * @date 2026
 */
public with sharing class AddProductsController {
    /** Cached Standard Price Book Id for the transaction. */
    private static Id StandardPricebookId;

    // =========================================================================
    // Page 1 — product search (Standard Price Book)
    // =========================================================================

    /**
     * @description Returns active Standard Price Book entries for the search grid.
     * @param SearchTerm Optional text filtering Product Name / Code / Description.
     * @return List of ProductRow wrappers.
     */
    @AuraEnabled(cacheable=true)
    public static List<ProductRow> GetStandardPricebookEntries(String SearchTerm) {
        Id pbId = GetStandardPricebookId();
        String term = '%' + (String.isBlank(SearchTerm) ? '' : String.escapeSingleQuotes(SearchTerm.trim())) + '%';
        Boolean hasTerm = String.isNotBlank(SearchTerm);

        String soql =
            'SELECT Id, Product2Id, Product2.Name, Product2.ProductCode, UnitPrice, ' +
            '       Product2.Description, Product2.Family ' +
            'FROM PricebookEntry ' +
            'WHERE Pricebook2Id = :pbId AND IsActive = true AND Product2.IsActive = true ';
        if (hasTerm) {
            soql += 'AND (Product2.Name LIKE :term OR Product2.ProductCode LIKE :term ' +
                    'OR Product2.Description LIKE :term) ';
        }
        soql += 'WITH USER_MODE ORDER BY Product2.Name LIMIT 2000';

        List<ProductRow> rows = new List<ProductRow>();
        for (PricebookEntry pbe : Database.query(soql)) {
            ProductRow r = new ProductRow();
            r.PricebookEntryId = pbe.Id;
            r.ProductId = pbe.Product2Id;
            r.Name = pbe.Product2.Name;
            r.ProductCode = pbe.Product2.ProductCode;
            r.ListPrice = pbe.UnitPrice;
            r.Description = pbe.Product2.Description;
            r.Family = pbe.Product2.Family;
            rows.add(r);
        }
        System.debug('GetStandardPricebookEntries returned ' + rows.size() + ' rows');
        return rows;
    }

    // =========================================================================
    // Page 2 — Sales Price resolution (ported from Flow Opportunity_Product_After)
    // =========================================================================

    /**
     * @description Resolves the Sales Price for each requested line using the
     *              Account Framework logic:
     *              1) Account-specific framework matching item, else
     *              2) General framework matching item, else
     *              3) Standard Price Book List Price.
     *              Matching item = Product + (From <= Qty <= To) + Year = current year
     *              (Ship Date is blank at add-time, mirroring the Flow's ShipDate formula).
     * @param OpportunityId The Opportunity being edited.
     * @param Requests One PriceRequest per line (Product + Quantity).
     * @return Sales Price per request, aligned by index (null when Quantity is blank).
     */
    /**
     * @description Single-line Sales Price resolution called by the LWC per row. Uses scalar
     *              parameters (which always marshal reliably from LWC) and delegates to the
     *              bulk method.
     * @param OpportunityId The Opportunity being edited.
     * @param ProductId The product on the line.
     * @param Quantity The entered quantity (null returns null).
     * @return Resolved Sales Price, or null when Quantity is blank.
     */
    @AuraEnabled
    public static Decimal ComputeSalesPrice(Id OpportunityId, Id ProductId, Decimal Quantity) {
        if (ProductId == null || Quantity == null) {
            return null;
        }
        PriceRequest req = new PriceRequest();
        req.ProductId = ProductId;
        req.Quantity = Quantity;
        List<Decimal> res = ComputeSalesPrices(OpportunityId, new List<PriceRequest>{ req });
        return res.isEmpty() ? null : res[0];
    }

    @AuraEnabled
    public static List<Decimal> ComputeSalesPrices(Id OpportunityId, List<PriceRequest> Requests) {
        List<Decimal> results = new List<Decimal>();
        if (Requests == null || Requests.isEmpty()) {
            return results;
        }

        Opportunity opp = [
            SELECT Id, AccountId, Account.Market__c
            FROM Opportunity
            WHERE Id = :OpportunityId
            WITH USER_MODE
            LIMIT 1
        ];

        // Ship Date is blank when adding products, so Year = current year (Flow: ShipDate formula).
        Decimal yr = Date.today().year();

        // Framework config is read in system mode (see FrameworkReader) to mirror the
        // source Flow, which runs in system context and always sees the global frameworks.
        FrameworkReader reader = new FrameworkReader();

        // Resolve the two candidate frameworks (account-specific + general).
        Id acctFwId = reader.getAccountFrameworkId(opp.AccountId);
        String market = (opp.Account != null && opp.Account.Market__c == 'Automotive')
            ? 'Automotive'
            : 'Pro AV';
        Id generalFwId = reader.getGeneralFrameworkId(market);

        // Collect product Ids once.
        Set<Id> productIds = new Set<Id>();
        for (PriceRequest req : Requests) {
            if (req != null && req.ProductId != null) {
                productIds.add(req.ProductId);
            }
        }

        // Bulk-load candidate framework items (one query, filtered in memory by qty range).
        Set<Id> fwIds = new Set<Id>();
        if (acctFwId != null) fwIds.add(acctFwId);
        if (generalFwId != null) fwIds.add(generalFwId);

        Map<Id, List<Account_Framework_Item__c>> itemsByFw = reader.getItemsByFramework(fwIds, productIds, yr);

        // List Price fallback map.
        Map<Id, Decimal> listPriceByProduct = new Map<Id, Decimal>();
        if (!productIds.isEmpty()) {
            for (PricebookEntry pbe : [
                SELECT Product2Id, UnitPrice
                FROM PricebookEntry
                WHERE Pricebook2Id = :GetStandardPricebookId()
                  AND Product2Id IN :productIds
                  AND IsActive = true
                WITH USER_MODE
            ]) {
                listPriceByProduct.put(pbe.Product2Id, pbe.UnitPrice);
            }
        }

        for (PriceRequest req : Requests) {
            results.add(ResolvePrice(req, acctFwId, generalFwId, itemsByFw, listPriceByProduct));
        }
        return results;
    }

    /**
     * @description Applies the framework -> general -> list price precedence for one line.
     */
    private static Decimal ResolvePrice(
        PriceRequest req,
        Id acctFwId,
        Id generalFwId,
        Map<Id, List<Account_Framework_Item__c>> itemsByFw,
        Map<Id, Decimal> listPriceByProduct
    ) {
        if (req == null || req.ProductId == null || req.Quantity == null) {
            return null; // Blank quantity -> blank sales price.
        }
        if (acctFwId != null) {
            Decimal p = MatchItem(itemsByFw.get(acctFwId), req.ProductId, req.Quantity);
            if (p != null) return p;
        }
        if (generalFwId != null) {
            Decimal p = MatchItem(itemsByFw.get(generalFwId), req.ProductId, req.Quantity);
            if (p != null) return p;
        }
        return listPriceByProduct.get(req.ProductId);
    }

    /**
     * @description Finds the framework item whose quantity range contains Qty (From <= Qty <= To).
     */
    private static Decimal MatchItem(List<Account_Framework_Item__c> items, Id productId, Decimal qty) {
        if (items == null) {
            return null;
        }
        for (Account_Framework_Item__c it : items) {
            if (it.Product__c == productId
                && it.From__c != null && it.To__c != null
                && it.From__c <= qty && it.To__c >= qty) {
                return it.Sales_Price__c;
            }
        }
        return null;
    }

    /**
     * @description Reads Account Framework configuration in system mode (without sharing).
     *              The framework/item records are global pricing configuration; the source
     *              Flow (Opportunity_Product_After) reads them in system context, so a sales
     *              user must not need explicit record sharing on them to get framework pricing.
     *              DML remains in user mode in the calling methods.
     */
    private without sharing class FrameworkReader {
        Id getAccountFrameworkId(Id accountId) {
            if (accountId == null) {
                return null;
            }
            List<Account_Framework__c> afs = [
                SELECT Id FROM Account_Framework__c
                WHERE Account__c = :accountId
                LIMIT 1
            ];
            return afs.isEmpty() ? null : afs[0].Id;
        }

        Id getGeneralFrameworkId(String market) {
            List<Account_Framework__c> gfs = [
                SELECT Id FROM Account_Framework__c
                WHERE Account__c = null
                  AND General_Framework__c = true
                  AND Framework_Type__c = :market
                LIMIT 1
            ];
            return gfs.isEmpty() ? null : gfs[0].Id;
        }

        Map<Id, List<Account_Framework_Item__c>> getItemsByFramework(
            Set<Id> fwIds,
            Set<Id> productIds,
            Decimal yr
        ) {
            Map<Id, List<Account_Framework_Item__c>> itemsByFw = new Map<Id, List<Account_Framework_Item__c>>();
            if (fwIds.isEmpty() || productIds.isEmpty()) {
                return itemsByFw;
            }
            for (Account_Framework_Item__c it : [
                SELECT Id, Account_Framework__c, Product__c, From__c, To__c, Sales_Price__c
                FROM Account_Framework_Item__c
                WHERE Account_Framework__c IN :fwIds
                  AND Product__c IN :productIds
                  AND Year__c = :yr
            ]) {
                if (!itemsByFw.containsKey(it.Account_Framework__c)) {
                    itemsByFw.put(it.Account_Framework__c, new List<Account_Framework_Item__c>());
                }
                itemsByFw.get(it.Account_Framework__c).add(it);
            }
            return itemsByFw;
        }
    }

    // =========================================================================
    // Save
    // =========================================================================

    /**
     * @description Ensures the Opportunity uses the Standard Price Book, then inserts
     *              the selected products as OpportunityLineItems. Lines are passed as a
     *              JSON string (deserialized here) because collections of an Apex-defined
     *              type do not marshal reliably as LWC method parameters.
     * @param OpportunityId Target Opportunity.
     * @param LinesJson JSON array of LineInput objects.
     */
    @AuraEnabled
    public static void SaveLines(Id OpportunityId, String LinesJson) {
        List<LineInput> Lines;
        try {
            Lines = (List<LineInput>) JSON.deserialize(LinesJson, List<LineInput>.class);
        } catch (Exception e) {
            throw new AuraHandledException('Could not read the products to add: ' + e.getMessage());
        }
        if (Lines == null || Lines.isEmpty()) {
            throw new AuraHandledException('There are no products to add.');
        }

        Opportunity opp = [
            SELECT Id, Pricebook2Id, AccountId, Account.Market__c, Account_Framework__c
            FROM Opportunity
            WHERE Id = :OpportunityId
            WITH USER_MODE
            LIMIT 1
        ];

        Boolean oppNeedsUpdate = false;

        if (opp.Pricebook2Id == null) {
            opp.Pricebook2Id = GetStandardPricebookId();
            oppNeedsUpdate = true;
        }

        // Stamp the Account Framework that supplied the pricing onto the Opportunity,
        // but only when it is not already set (per requirement).
        if (opp.Account_Framework__c == null) {
            Id fwId = ResolveAccountFrameworkId(opp, Lines);
            if (fwId != null) {
                opp.Account_Framework__c = fwId;
                oppNeedsUpdate = true;
            }
        }

        if (oppNeedsUpdate) {
            try {
                Database.update(opp, AccessLevel.USER_MODE);
            } catch (DmlException e) {
                throw new AuraHandledException(FormatDml(e));
            }
        }

        List<OpportunityLineItem> toInsert = new List<OpportunityLineItem>();
        for (LineInput li : Lines) {
            if (li.PricebookEntryId == null) {
                throw new AuraHandledException('Each line must reference a product.');
            }
            if (li.Quantity == null) {
                throw new AuraHandledException('Quantity is required for every product.');
            }
            OpportunityLineItem oli = new OpportunityLineItem();
            oli.OpportunityId = OpportunityId;
            oli.PricebookEntryId = li.PricebookEntryId;
            oli.Quantity = li.Quantity;
            oli.UnitPrice = li.SalesPrice;
            oli.Description = li.LineDescription;
            oli.End_Customer__c = li.EndCustomerId;
            toInsert.add(oli);
        }

        try {
            Database.insert(toInsert, AccessLevel.USER_MODE);
        } catch (DmlException e) {
            throw new AuraHandledException(FormatDml(e));
        }
    }

    /**
     * @description Determines the Account Framework that supplied the pricing for the saved
     *              lines, so it can be stamped on the parent Opportunity. All lines in a single
     *              add resolve to the same framework, so the first line that matches a framework
     *              item is sufficient. Account-specific framework is preferred over the general
     *              one, mirroring the price-resolution precedence. Returns null when no line's
     *              price came from a framework (i.e. everything fell back to List Price).
     */
    private static Id ResolveAccountFrameworkId(Opportunity opp, List<LineInput> Lines) {
        Set<Id> pbeIds = new Set<Id>();
        for (LineInput li : Lines) {
            if (li.PricebookEntryId != null) {
                pbeIds.add(li.PricebookEntryId);
            }
        }
        if (pbeIds.isEmpty()) {
            return null;
        }

        // Map each line's PricebookEntry to its Product (SaveLines works in PBE ids).
        Map<Id, Id> productByPbe = new Map<Id, Id>();
        for (PricebookEntry pbe : [
            SELECT Id, Product2Id FROM PricebookEntry WHERE Id IN :pbeIds WITH USER_MODE
        ]) {
            productByPbe.put(pbe.Id, pbe.Product2Id);
        }
        Set<Id> productIds = new Set<Id>(productByPbe.values());

        // Ship Date is blank when adding products, so Year = current year (mirrors pricing).
        Decimal yr = Date.today().year();

        FrameworkReader reader = new FrameworkReader();
        Id acctFwId = reader.getAccountFrameworkId(opp.AccountId);
        String market = (opp.Account != null && opp.Account.Market__c == 'Automotive')
            ? 'Automotive'
            : 'Pro AV';
        Id generalFwId = reader.getGeneralFrameworkId(market);

        Set<Id> fwIds = new Set<Id>();
        if (acctFwId != null) fwIds.add(acctFwId);
        if (generalFwId != null) fwIds.add(generalFwId);

        Map<Id, List<Account_Framework_Item__c>> itemsByFw =
            reader.getItemsByFramework(fwIds, productIds, yr);

        // Account-specific first, then general — the framework the price actually came from.
        for (Id candidateFw : new List<Id>{ acctFwId, generalFwId }) {
            if (candidateFw == null) {
                continue;
            }
            List<Account_Framework_Item__c> items = itemsByFw.get(candidateFw);
            if (items == null) {
                continue;
            }
            for (LineInput li : Lines) {
                Id productId = productByPbe.get(li.PricebookEntryId);
                if (productId != null && li.Quantity != null
                    && MatchItem(items, productId, li.Quantity) != null) {
                    return candidateFw;
                }
            }
        }
        return null;
    }

    // =========================================================================
    // Helpers
    // =========================================================================

    private static Id GetStandardPricebookId() {
        if (StandardPricebookId == null) {
            if (Test.isRunningTest()) {
                StandardPricebookId = Test.getStandardPricebookId();
            } else {
                StandardPricebookId = [SELECT Id FROM Pricebook2 WHERE IsStandard = true LIMIT 1].Id;
            }
        }
        return StandardPricebookId;
    }

    private static String FormatDml(DmlException e) {
        return e.getNumDml() > 0 && String.isNotBlank(e.getDmlMessage(0))
            ? e.getDmlMessage(0)
            : e.getMessage();
    }

    // =========================================================================
    // DTOs
    // =========================================================================

    public class ProductRow {
        @AuraEnabled public Id PricebookEntryId;
        @AuraEnabled public Id ProductId;
        @AuraEnabled public String Name;
        @AuraEnabled public String ProductCode;
        @AuraEnabled public Decimal ListPrice;
        @AuraEnabled public String Description;
        @AuraEnabled public String Family;
    }

    public class PriceRequest {
        @AuraEnabled public Id ProductId;
        @AuraEnabled public Decimal Quantity;
    }

    public class LineInput {
        @AuraEnabled public Id PricebookEntryId;
        @AuraEnabled public Decimal Quantity;
        @AuraEnabled public Decimal SalesPrice;
        @AuraEnabled public String LineDescription;
        @AuraEnabled public Id EndCustomerId;
    }
}