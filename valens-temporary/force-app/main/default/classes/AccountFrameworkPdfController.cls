/**
 * @description Controller for Account Framework PDF export page.
 *              Retrieves and formats framework pricing data for PDF rendering.
 *              Provides data structures optimized for tabular PDF layout.
 * @author Apex Developer Sub-Agent
 * @date 2025-12-09
 * @project Valens - Account Framework Management
 */
public with sharing class AccountFrameworkPdfController {

    // Constants
    private static final String ERROR_NO_FRAMEWORK_ID = 'Framework ID is required';
    private static final String ERROR_FRAMEWORK_NOT_FOUND = 'Framework record not found';
    private static final String DATE_FORMAT = 'MMMM d, yyyy';
    private static final String DATETIME_FORMAT = 'MMMM d, yyyy h:mm a';

    // Properties exposed to Visualforce page
    public Account_Framework__c framework { get; set; }
    public String accountName { get; set; }
    public String frameworkName { get; set; }
    public String formattedDate { get; set; }
    public String generatedDateTime { get; set; }
    public String productName { get; set; }
    public List<ProductGroupDisplay> productGroups { get; set; }
    public String lastApproverName { get; set; }
    public String lastApprovalDate { get; set; }

    /**
     * @description Constructor - accepts frameworkId from page parameter
     */
    public AccountFrameworkPdfController() {
        // Get frameworkId from URL parameter (support both 'frameworkId' and 'id')
        String frameworkId = ApexPages.currentPage().getParameters().get('frameworkId');
        if (String.isBlank(frameworkId)) {
            frameworkId = ApexPages.currentPage().getParameters().get('id');
        }

        if (String.isBlank(frameworkId)) {
            ApexPages.addMessage(new ApexPages.Message(ApexPages.Severity.ERROR, ERROR_NO_FRAMEWORK_ID));
            return;
        }

        try {
            loadFrameworkData(frameworkId);

            // Set Content-Disposition header to force download
            String fileName = 'AccountFramework_' + frameworkId + '.pdf';
            ApexPages.currentPage().getHeaders().put('Content-Disposition', 'attachment; filename="' + fileName + '"');
        } catch (Exception e) {
            ApexPages.addMessage(new ApexPages.Message(ApexPages.Severity.ERROR, 'Error loading framework: ' + e.getMessage()));
        }
    }

    /**
     * @description Loads framework data and builds product groups for display
     * @param frameworkId The Account_Framework__c ID to query
     */
    private void loadFrameworkData(String frameworkId) {
        // Verify object access
        if (!Schema.sObjectType.Account_Framework__c.isAccessible() ||
            !Schema.sObjectType.Account_Framework_Item__c.isAccessible()) {
            throw new SecurityException('Insufficient permissions to access framework data');
        }

        // Query framework record with account relationship
        List<Account_Framework__c> frameworks = [
            SELECT Id, Name, Status__c, Account__c, Account__r.Name,
                   General_Framework__c, Approval_Required__c,
                   Last_Approver__c, Last_Approver__r.Name, Last_Approval_Date__c
            FROM Account_Framework__c
            WHERE Id = :frameworkId
            LIMIT 1
        ];

        if (frameworks.isEmpty()) {
            throw new QueryException(ERROR_FRAMEWORK_NOT_FOUND);
        }

        framework = frameworks[0];
        accountName = framework.Account__r.Name;
        frameworkName = framework.Name;

        // Set formatted dates
        formattedDate = Datetime.now().format(DATE_FORMAT);
        generatedDateTime = Datetime.now().format(DATETIME_FORMAT);

        // Set Last Approver information
        lastApproverName = framework.Last_Approver__r != null ? framework.Last_Approver__r.Name : null;
        lastApprovalDate = framework.Last_Approval_Date__c != null ? framework.Last_Approval_Date__c.format() : null;

        // Query framework items
        List<Account_Framework_Item__c> items = [
            SELECT Id, Account_Framework__c, Year__c, From__c, To__c,
                   Product__c, Product__r.Name, Product__r.ProductCode,
                   Sales_Price__c, Requested_Price__c
            FROM Account_Framework_Item__c
            WHERE Account_Framework__c = :frameworkId
            ORDER BY Product__r.Name, From__c, Year__c
        ];

        // Build product groups
        productGroups = buildProductGroupDisplays(items);

        // Set product name for cover page
        if (productGroups.size() == 1) {
            productName = productGroups[0].productName;
        } else if (productGroups.size() > 1) {
            productName = 'Multiple Products';
        } else {
            productName = 'Product Pricing';
        }
    }

    /**
     * @description Builds product group display objects from framework items
     * @param items List of Account_Framework_Item__c records
     * @return List of ProductGroupDisplay objects organized for PDF display
     */
    private List<ProductGroupDisplay> buildProductGroupDisplays(List<Account_Framework_Item__c> items) {
        Map<Id, ProductGroupDisplay> productGroupMap = new Map<Id, ProductGroupDisplay>();
        Map<Id, Set<Integer>> productYearsMap = new Map<Id, Set<Integer>>();
        Map<Id, Map<String, Map<Integer, PriceDisplay>>> productRowsMap = new Map<Id, Map<String, Map<Integer, PriceDisplay>>>();

        // First pass: collect data and organize by product
        for (Account_Framework_Item__c item : items) {
            Id productId = item.Product__c;
            Integer year = item.Year__c != null ? item.Year__c.intValue() : null;
            String rangeKey = formatQuantity(item.From__c) + '-' + formatQuantity(item.To__c);

            // Initialize product group if not exists
            if (!productGroupMap.containsKey(productId)) {
                ProductGroupDisplay prodGroup = new ProductGroupDisplay();
                prodGroup.productName = item.Product__r.Name;
                prodGroup.productCode = item.Product__r.ProductCode;
                prodGroup.years = new List<Integer>();
                prodGroup.rows = new List<PricingRowDisplay>();
                productGroupMap.put(productId, prodGroup);
                productYearsMap.put(productId, new Set<Integer>());
                productRowsMap.put(productId, new Map<String, Map<Integer, PriceDisplay>>());
            }

            // Track years
            if (year != null) {
                productYearsMap.get(productId).add(year);
            }

            // Initialize row map if not exists
            if (!productRowsMap.get(productId).containsKey(rangeKey)) {
                productRowsMap.get(productId).put(rangeKey, new Map<Integer, PriceDisplay>());
            }

            // Add price display for this year
            if (year != null) {
                PriceDisplay price = new PriceDisplay();

                // Determine which price to display and if modified
                if (item.Requested_Price__c != null && item.Sales_Price__c != null &&
                    item.Requested_Price__c != item.Sales_Price__c) {
                    price.value = formatPrice(item.Requested_Price__c);
                    price.isModified = true;
                } else if (item.Requested_Price__c != null) {
                    price.value = formatPrice(item.Requested_Price__c);
                    price.isModified = false;
                } else if (item.Sales_Price__c != null) {
                    price.value = formatPrice(item.Sales_Price__c);
                    price.isModified = false;
                } else {
                    price.value = '-';
                    price.isModified = false;
                }

                productRowsMap.get(productId).get(rangeKey).put(year, price);
            }
        }

        // Second pass: build rows with sorted years
        for (Id productId : productGroupMap.keySet()) {
            ProductGroupDisplay prodGroup = productGroupMap.get(productId);

            // Convert years set to sorted list
            List<Integer> yearsList = new List<Integer>(productYearsMap.get(productId));
            yearsList.sort();
            prodGroup.years = yearsList;

            // Build rows
            Map<String, Map<Integer, PriceDisplay>> rowsMap = productRowsMap.get(productId);

            // Get sorted range keys (need to parse and sort by fromQty)
            List<RangeKeySortWrapper> sortWrappers = new List<RangeKeySortWrapper>();
            for (String rangeKey : rowsMap.keySet()) {
                RangeKeySortWrapper wrapper = new RangeKeySortWrapper();
                wrapper.rangeKey = rangeKey;
                List<String> rangeParts = rangeKey.split('-');
                wrapper.fromQty = parseQuantityString(rangeParts[0]);
                sortWrappers.add(wrapper);
            }
            sortWrappers.sort();

            // Build pricing rows
            for (RangeKeySortWrapper wrapper : sortWrappers) {
                PricingRowDisplay row = new PricingRowDisplay();

                List<String> rangeParts = wrapper.rangeKey.split('-');
                row.fromQty = rangeParts[0];
                row.toQty = rangeParts[1];
                row.prices = new List<PriceDisplay>();

                // Add price for each year
                Map<Integer, PriceDisplay> yearPricesMap = rowsMap.get(wrapper.rangeKey);
                for (Integer year : yearsList) {
                    if (yearPricesMap.containsKey(year)) {
                        row.prices.add(yearPricesMap.get(year));
                    } else {
                        // Empty price cell
                        PriceDisplay emptyPrice = new PriceDisplay();
                        emptyPrice.value = '-';
                        emptyPrice.isModified = false;
                        row.prices.add(emptyPrice);
                    }
                }

                prodGroup.rows.add(row);
            }
        }

        return productGroupMap.values();
    }

    /**
     * @description Formats a decimal quantity for display with thousand separators
     * @param qty The quantity to format
     * @return Formatted quantity string
     */
    private String formatQuantity(Decimal qty) {
        if (qty == null) {
            return '0';
        }

        // Check if it's a whole number
        if (qty == qty.intValue()) {
            return String.valueOf(qty.intValue()).replaceAll('(\\d)(?=(\\d{3})+$)', '$1,');
        } else {
            return String.valueOf(qty);
        }
    }

    /**
     * @description Parses a formatted quantity string back to decimal
     * @param qtyString The formatted quantity string
     * @return Decimal value
     */
    private Decimal parseQuantityString(String qtyString) {
        if (String.isBlank(qtyString)) {
            return 0;
        }

        // Remove commas and parse
        String cleanString = qtyString.replaceAll(',', '');
        try {
            return Decimal.valueOf(cleanString);
        } catch (Exception e) {
            return 0;
        }
    }

    /**
     * @description Formats a decimal price for display
     * @param price The price to format
     * @return Formatted price string with 3 decimal places
     */
    private String formatPrice(Decimal price) {
        if (price == null) {
            return '-';
        }

        return String.valueOf(price.setScale(3));
    }

    // ========== WRAPPER CLASSES ==========

    /**
     * @description Display wrapper for product group in PDF
     */
    public class ProductGroupDisplay {
        public String productName { get; set; }
        public String productCode { get; set; }
        public List<Integer> years { get; set; }
        public List<PricingRowDisplay> rows { get; set; }

        public ProductGroupDisplay() {
            this.years = new List<Integer>();
            this.rows = new List<PricingRowDisplay>();
        }
    }

    /**
     * @description Display wrapper for pricing row in PDF table
     */
    public class PricingRowDisplay {
        public String fromQty { get; set; }
        public String toQty { get; set; }
        public List<PriceDisplay> prices { get; set; }

        public PricingRowDisplay() {
            this.prices = new List<PriceDisplay>();
        }
    }

    /**
     * @description Display wrapper for individual price cell
     */
    public class PriceDisplay {
        public String value { get; set; }
        public Boolean isModified { get; set; }

        public PriceDisplay() {
            this.isModified = false;
        }
    }

    /**
     * @description Helper class for sorting range keys by fromQty
     */
    private class RangeKeySortWrapper implements Comparable {
        public String rangeKey { get; set; }
        public Decimal fromQty { get; set; }

        public Integer compareTo(Object compareTo) {
            RangeKeySortWrapper other = (RangeKeySortWrapper) compareTo;

            if (this.fromQty == other.fromQty) {
                return 0;
            }
            if (this.fromQty > other.fromQty) {
                return 1;
            }
            return -1;
        }
    }
}