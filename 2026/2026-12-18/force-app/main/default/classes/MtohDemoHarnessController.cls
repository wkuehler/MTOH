/**
 * Backs the Demo Harness tab (MTOH 2026-12-18 AI flow demo). Stands in for an attendee's external
 * system, which creates the Opportunity in one call and adds its products in a second call.
 */
public with sharing class MtohDemoHarnessController {
    // The "before" flow and its scheduled path ("One Minute After Create"). Salesforce does not expose
    // pending scheduled-path runs to queries, so the harness works out the due time from these.
    private static final String SCHEDULED_FLOW = 'Opportunity_Copy_Products_to_Sales_Items';
    private static final Integer SCHEDULED_OFFSET_SECONDS = 60;

    private static final Set<String> ACCOUNTS = new Set<String>{
        'Cedar Ridge Credit Union', 'Northwind Health Partners', 'Blue Harbor Logistics'
    };

    /** Call 1: the Opportunity alone, named with the current time. */
    @AuraEnabled
    public static Opportunity createOpportunity() {
        List<Account> accts = [SELECT Id FROM Account WHERE Name IN :ACCOUNTS ORDER BY Name];
        Pricebook2 std = [SELECT Id FROM Pricebook2 WHERE IsStandard = true LIMIT 1];
        Opportunity opp = new Opportunity(
            Name = 'Web Order ' + Datetime.now().format('yyyy-MM-dd h:mm:ss a'),
            AccountId = accts.isEmpty() ? null : accts[Math.mod(Crypto.getRandomInteger() & 255, accts.size())].Id,
            StageName = 'Closed Won',
            CloseDate = Date.today(),
            Pricebook2Id = std.Id
        );
        insert opp;
        return opp;
    }

    /** Call 2: two products, picked at random, with random quantities. */
    @AuraEnabled
    public static Integer addProducts(Id opportunityId) {
        List<PricebookEntry> entries = [
            SELECT Id, UnitPrice FROM PricebookEntry
            WHERE Pricebook2.IsStandard = true AND IsActive = true AND Product2.IsActive = true
            ORDER BY Product2.Name
        ];
        Integer first = Math.mod(Crypto.getRandomInteger() & 255, entries.size());
        List<OpportunityLineItem> lines = new List<OpportunityLineItem>();
        for (Integer i = 0; i < Math.min(2, entries.size()); i++) {
            PricebookEntry e = entries[Math.mod(first + i, entries.size())];
            lines.add(new OpportunityLineItem(
                OpportunityId = opportunityId,
                PricebookEntryId = e.Id,
                Quantity = 1 + Math.mod(Crypto.getRandomInteger() & 255, 5),
                UnitPrice = e.UnitPrice
            ));
        }
        insert lines;
        return lines.size();
    }

    /** The latest Opportunities, with when their products and Sales Items arrived. */
    @AuraEnabled
    public static Snapshot getRecentRuns() {
        Snapshot snap = new Snapshot();
        snap.serverNow = Datetime.now();
        List<FlowDefinitionView> defs = [SELECT IsActive FROM FlowDefinitionView WHERE ApiName = :SCHEDULED_FLOW];
        snap.scheduledFlowActive = !defs.isEmpty() && defs[0].IsActive;
        List<Run> runs = snap.runs;
        for (Opportunity o : [
            SELECT Id, Name, CreatedDate, Account.Name,
                (SELECT CreatedDate FROM OpportunityLineItems ORDER BY CreatedDate DESC),
                (SELECT CreatedDate FROM Sales_Items__r ORDER BY CreatedDate DESC)
            FROM Opportunity ORDER BY CreatedDate DESC LIMIT 10
        ]) {
            Run r = new Run();
            r.id = o.Id;
            r.name = o.Name;
            r.url = '/lightning/r/Opportunity/' + o.Id + '/view';
            r.accountName = o.Account?.Name;
            r.createdDate = o.CreatedDate;
            r.products = o.OpportunityLineItems.size();
            r.salesItems = o.Sales_Items__r.size();
            r.productsAfter = after(o.CreatedDate, r.products > 0 ? o.OpportunityLineItems[0].CreatedDate : null);
            r.copiedAfter = after(o.CreatedDate, r.salesItems > 0 ? o.Sales_Items__r[0].CreatedDate : null);
            r.scheduledFor = snap.scheduledFlowActive ? o.CreatedDate.addSeconds(SCHEDULED_OFFSET_SECONDS) : null;
            runs.add(r);
        }
        return snap;
    }

    /** Cleanup: the given Opportunities and their Sales Items. Returns how many Opportunities went. */
    @AuraEnabled
    public static Integer deleteOpportunities(List<Id> opportunityIds) {
        delete [SELECT Id FROM Sales_Item__c WHERE Opportunity__c IN :opportunityIds];
        List<Opportunity> opps = [SELECT Id FROM Opportunity WHERE Id IN :opportunityIds];
        delete opps;
        return opps.size();
    }

    /** Cleanup: every Opportunity and every Sales Item in the org. */
    @AuraEnabled
    public static Integer deleteAllOpportunities() {
        delete [SELECT Id FROM Sales_Item__c];
        List<Opportunity> opps = [SELECT Id FROM Opportunity];
        delete opps;
        return opps.size();
    }

    private static String after(Datetime start, Datetime later) {
        return later == null ? '' : '+' + ((later.getTime() - start.getTime()) / 1000) + 's';
    }

    public class Snapshot {
        @AuraEnabled public Datetime serverNow;
        @AuraEnabled public Boolean scheduledFlowActive;
        @AuraEnabled public List<Run> runs = new List<Run>();
    }

    public class Run {
        @AuraEnabled public Datetime scheduledFor;
        @AuraEnabled public Id id;
        @AuraEnabled public String name;
        @AuraEnabled public String url;
        @AuraEnabled public String accountName;
        @AuraEnabled public Datetime createdDate;
        @AuraEnabled public Integer products;
        @AuraEnabled public Integer salesItems;
        @AuraEnabled public String productsAfter;
        @AuraEnabled public String copiedAfter;
    }
}
