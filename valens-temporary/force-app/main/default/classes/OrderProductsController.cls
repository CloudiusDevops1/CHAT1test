/**
 * @description Controller for the "Add Order Products" LWC that replaces the standard
 *              Add Products button on Order. All orders use the Standard Price Book.
 *              Unit Price is derived from the Account Framework pricing logic (the same
 *              logic used by AddProductsController for Opportunity), falling back to the
 *              Standard Price Book List Price when no framework match is found. Unlike the
 *              Opportunity version, the framework Year is driven by each line's Shipment
 *              Date (Service_Date__c) rather than the current year.
 * @author iCloudius
 * @date 2026
 */
public with sharing class OrderProductsController {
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
    // Page 2 — Unit Price resolution (Account Framework logic)
    // =========================================================================

    /**
     * @description Single-line Unit Price resolution called by the LWC per row. Uses scalar
     *              parameters (which always marshal reliably from LWC) and delegates to the
     *              bulk method. The framework Year is derived from ServiceDate (the line's
     *              Shipment Date); a null ServiceDate or Quantity returns null.
     * @param OrderId The Order being edited.
     * @param ProductId The product on the line.
     * @param Quantity The entered quantity (null returns null).
     * @param ServiceDate The line's Shipment Date (Service_Date__c); its year drives the match.
     * @return Resolved Unit Price, or null when Quantity / ServiceDate is blank.
     */
    @AuraEnabled
    public static Decimal ComputeSalesPrice(Id OrderId, Id ProductId, Decimal Quantity, Date ServiceDate) {
        if (ProductId == null || Quantity == null || ServiceDate == null) {
            return null;
        }
        PriceRequest req = new PriceRequest();
        req.ProductId = ProductId;
        req.Quantity = Quantity;
        req.ServiceDate = ServiceDate;
        List<Decimal> res = ComputeSalesPrices(OrderId, new List<PriceRequest>{ req });
        return res.isEmpty() ? null : res[0];
    }

    /**
     * @description Resolves the Unit Price for each requested line using the Account
     *              Framework logic:
     *              1) Account-specific framework matching item, else
     *              2) General framework matching item, else
     *              3) Standard Price Book List Price.
     *              Matching item = Product + (From <= Qty <= To) + Year = year of the
     *              line's Shipment Date (Service_Date__c).
     * @param OrderId The Order being edited.
     * @param Requests One PriceRequest per line (Product + Quantity + ServiceDate).
     * @return Unit Price per request, aligned by index (null when Quantity/ServiceDate blank).
     */
    @AuraEnabled
    public static List<Decimal> ComputeSalesPrices(Id OrderId, List<PriceRequest> Requests) {
        List<Decimal> results = new List<Decimal>();
        if (Requests == null || Requests.isEmpty()) {
            return results;
        }

        Order ord = [
            SELECT Id, AccountId, Account.Market__c
            FROM Order
            WHERE Id = :OrderId
            WITH USER_MODE
            LIMIT 1
        ];

        // Framework config is read in system mode (see FrameworkReader) to mirror the
        // Opportunity pricing logic, which reads the global frameworks in system context.
        FrameworkReader reader = new FrameworkReader();

        // Resolve the two candidate frameworks (account-specific + general).
        Id acctFwId = reader.getAccountFrameworkId(ord.AccountId);
        String market = (ord.Account != null && ord.Account.Market__c == 'Automotive')
            ? 'Automotive'
            : 'Pro AV';
        Id generalFwId = reader.getGeneralFrameworkId(market);

        // Collect product Ids and the distinct years (from each line's Shipment Date) once.
        Set<Id> productIds = new Set<Id>();
        Set<Decimal> years = new Set<Decimal>();
        for (PriceRequest req : Requests) {
            if (req != null && req.ProductId != null) {
                productIds.add(req.ProductId);
            }
            if (req != null && req.ServiceDate != null) {
                years.add((Decimal) req.ServiceDate.year());
            }
        }

        // Bulk-load candidate framework items (one query, filtered in memory by qty range and year).
        Set<Id> fwIds = new Set<Id>();
        if (acctFwId != null) fwIds.add(acctFwId);
        if (generalFwId != null) fwIds.add(generalFwId);

        Map<Id, List<Account_Framework_Item__c>> itemsByFw = reader.getItemsByFramework(fwIds, productIds, years);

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
        if (req == null || req.ProductId == null || req.Quantity == null || req.ServiceDate == null) {
            return null; // Blank quantity or Shipment Date -> blank unit price.
        }
        Decimal yr = (Decimal) req.ServiceDate.year();
        if (acctFwId != null) {
            Decimal p = MatchItem(itemsByFw.get(acctFwId), req.ProductId, req.Quantity, yr);
            if (p != null) return p;
        }
        if (generalFwId != null) {
            Decimal p = MatchItem(itemsByFw.get(generalFwId), req.ProductId, req.Quantity, yr);
            if (p != null) return p;
        }
        return listPriceByProduct.get(req.ProductId);
    }

    /**
     * @description Finds the framework item whose quantity range contains Qty (From <= Qty <= To)
     *              for the requested product and year.
     */
    private static Decimal MatchItem(List<Account_Framework_Item__c> items, Id productId, Decimal qty, Decimal yr) {
        if (items == null) {
            return null;
        }
        for (Account_Framework_Item__c it : items) {
            if (it.Product__c == productId
                && it.Year__c == yr
                && it.From__c != null && it.To__c != null
                && it.From__c <= qty && it.To__c >= qty) {
                return it.Sales_Price__c;
            }
        }
        return null;
    }

    /**
     * @description Reads Account Framework configuration in system mode (without sharing).
     *              The framework/item records are global pricing configuration read in
     *              system context (mirroring the Opportunity pricing logic), so a sales
     *              user must not need explicit record sharing on them to get framework
     *              pricing. DML remains in user mode in the calling methods.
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
            Set<Decimal> years
        ) {
            Map<Id, List<Account_Framework_Item__c>> itemsByFw = new Map<Id, List<Account_Framework_Item__c>>();
            if (fwIds.isEmpty() || productIds.isEmpty() || years.isEmpty()) {
                return itemsByFw;
            }
            for (Account_Framework_Item__c it : [
                SELECT Id, Account_Framework__c, Product__c, From__c, To__c, Sales_Price__c, Year__c
                FROM Account_Framework_Item__c
                WHERE Account_Framework__c IN :fwIds
                  AND Product__c IN :productIds
                  AND Year__c IN :years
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
     * @description Ensures the Order uses the Standard Price Book, then inserts the selected
     *              products as OrderItems. Lines are passed as a JSON string (deserialized
     *              here) because collections of an Apex-defined type do not marshal reliably
     *              as LWC method parameters.
     * @param OrderId Target Order.
     * @param LinesJson JSON array of LineInput objects.
     */
    @AuraEnabled
    public static void SaveLines(Id OrderId, String LinesJson) {
        List<LineInput> Lines;
        try {
            Lines = (List<LineInput>) JSON.deserialize(LinesJson, List<LineInput>.class);
        } catch (Exception e) {
            throw new AuraHandledException('Could not read the products to add: ' + e.getMessage());
        }
        if (Lines == null || Lines.isEmpty()) {
            throw new AuraHandledException('There are no products to add.');
        }

        Order ord = [
            SELECT Id, Pricebook2Id, AccountId, Account.Market__c, Account_Framework__c
            FROM Order
            WHERE Id = :OrderId
            WITH USER_MODE
            LIMIT 1
        ];

        Boolean ordNeedsUpdate = false;

        if (ord.Pricebook2Id == null) {
            ord.Pricebook2Id = GetStandardPricebookId();
            ordNeedsUpdate = true;
        }

        // Stamp the Account Framework that supplied the pricing onto the Order, but only
        // when it is not already set (per requirement).
        if (ord.Account_Framework__c == null) {
            Id fwId = ResolveAccountFrameworkId(ord, Lines);
            if (fwId != null) {
                ord.Account_Framework__c = fwId;
                ordNeedsUpdate = true;
            }
        }

        if (ordNeedsUpdate) {
            try {
                Database.update(ord, AccessLevel.USER_MODE);
            } catch (DmlException e) {
                throw new AuraHandledException(FormatDml(e));
            }
        }

        List<OrderItem> toInsert = new List<OrderItem>();
        for (LineInput li : Lines) {
            if (li.PricebookEntryId == null) {
                throw new AuraHandledException('Each line must reference a product.');
            }
            if (li.Quantity == null) {
                throw new AuraHandledException('Quantity is required for every product.');
            }
            OrderItem oi = new OrderItem();
            oi.OrderId = OrderId;
            oi.PricebookEntryId = li.PricebookEntryId;
            oi.Quantity = li.Quantity;
            oi.UnitPrice = li.SalesPrice;
            oi.Description = li.LineDescription;
            oi.RequestedDate__c = li.RequestedDate;
            oi.Service_Date__c = li.ServiceDate;
            oi.Ignore_Ship_Date_Validation__c = li.IgnoreShipDateValidation == true;
            toInsert.add(oi);
        }

        try {
            Database.insert(toInsert, AccessLevel.USER_MODE);
        } catch (DmlException e) {
            throw new AuraHandledException(FormatDml(e));
        }
    }

    /**
     * @description Determines the Account Framework that supplied the pricing for the saved
     *              lines, so it can be stamped on the parent Order. All lines in a single add
     *              resolve to the same framework, so the first line that matches a framework
     *              item is sufficient. Account-specific framework is preferred over the general
     *              one, mirroring the price-resolution precedence. The framework Year is driven
     *              by each line's Shipment Date (Service_Date__c). Returns null when no line's
     *              price came from a framework (i.e. everything fell back to List Price).
     */
    private static Id ResolveAccountFrameworkId(Order ord, List<LineInput> Lines) {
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

        // Distinct years from each line's Shipment Date (mirrors pricing).
        Set<Decimal> years = new Set<Decimal>();
        for (LineInput li : Lines) {
            if (li.ServiceDate != null) {
                years.add((Decimal) li.ServiceDate.year());
            }
        }
        if (years.isEmpty()) {
            return null;
        }

        FrameworkReader reader = new FrameworkReader();
        Id acctFwId = reader.getAccountFrameworkId(ord.AccountId);
        String market = (ord.Account != null && ord.Account.Market__c == 'Automotive')
            ? 'Automotive'
            : 'Pro AV';
        Id generalFwId = reader.getGeneralFrameworkId(market);

        Set<Id> fwIds = new Set<Id>();
        if (acctFwId != null) fwIds.add(acctFwId);
        if (generalFwId != null) fwIds.add(generalFwId);

        Map<Id, List<Account_Framework_Item__c>> itemsByFw =
            reader.getItemsByFramework(fwIds, productIds, years);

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
                if (productId != null && li.Quantity != null && li.ServiceDate != null
                    && MatchItem(items, productId, li.Quantity, (Decimal) li.ServiceDate.year()) != null) {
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
        @AuraEnabled public Date ServiceDate;
    }

    public class LineInput {
        @AuraEnabled public Id PricebookEntryId;
        @AuraEnabled public Decimal Quantity;
        @AuraEnabled public Decimal SalesPrice;
        @AuraEnabled public String LineDescription;
        @AuraEnabled public Date RequestedDate;
        @AuraEnabled public Date ServiceDate;
        @AuraEnabled public Boolean IgnoreShipDateValidation;
    }
}