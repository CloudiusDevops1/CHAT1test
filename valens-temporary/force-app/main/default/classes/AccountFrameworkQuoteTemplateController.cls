/**
 * @description Controller for serving the Quote Template PPTX file
 * Uses Static Resource to store and serve the template
 */
public without sharing class AccountFrameworkQuoteTemplateController {

    private static final String STATIC_RESOURCE_NAME = 'SF_Framework_Quote_Template';

    /**
     * @description Constructor
     */
    public AccountFrameworkQuoteTemplateController() {
        // Constructor - redirect happens via action method
    }

    /**
     * @description Action method to redirect to the Static Resource download URL
     * @return PageReference to the file download
     */
    public PageReference redirect() {
        List<StaticResource> resources = [
            SELECT Id, Name, SystemModstamp
            FROM StaticResource
            WHERE Name = :STATIC_RESOURCE_NAME
            LIMIT 1
        ];

        if (!resources.isEmpty()) {
            String downloadUrl = '/resource/' + resources[0].SystemModstamp.getTime() + '/' + STATIC_RESOURCE_NAME;
            PageReference pageRef = new PageReference(downloadUrl);
            pageRef.setRedirect(true);
            return pageRef;
        }

        return null;
    }

    /**
     * @description Gets the download URL for the Quote Template file
     * @return The download URL or null if file not found
     */
    @AuraEnabled(cacheable=true)
    public static String getQuoteTemplateDownloadUrl() {
        List<StaticResource> resources = [
            SELECT Id, Name, SystemModstamp
            FROM StaticResource
            WHERE Name = :STATIC_RESOURCE_NAME
            LIMIT 1
        ];

        if (!resources.isEmpty()) {
            return '/resource/' + resources[0].SystemModstamp.getTime() + '/' + STATIC_RESOURCE_NAME;
        }

        return null;
    }
}