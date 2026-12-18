// Seed data for the MTOH 2026-12-18 AI flow demo. Run once: sf apex run -f scripts/apex/seed.apex
update new User(Id = UserInfo.getUserId(), TimeZoneSidKey = 'America/New_York');
Pricebook2 std = [SELECT Id, IsActive FROM Pricebook2 WHERE IsStandard = true LIMIT 1];
if (!std.IsActive) { std.IsActive = true; update std; }

Map<String, Decimal> catalog = new Map<String, Decimal>{
    'Annual Conference 2027 - Full Registration' => 595,
    'Individual Membership - 1 Year' => 150,
    'Workshop: Flow Fundamentals' => 250,
    'Exhibitor Booth - 10x10' => 2500,
    'Gold Sponsorship' => 10000
};
List<Product2> products = new List<Product2>();
for (String name : catalog.keySet()) {
    products.add(new Product2(Name = name, IsActive = true, ProductCode = name.left(3).toUpperCase() + '-' + catalog.get(name).intValue()));
}
insert products;
Map<String, PricebookEntry> pbe = new Map<String, PricebookEntry>();
for (Product2 p : products) {
    pbe.put(p.Name, new PricebookEntry(Pricebook2Id = std.Id, Product2Id = p.Id, UnitPrice = catalog.get(p.Name), IsActive = true));
}
insert pbe.values();

List<Account> accts = new List<Account>{
    new Account(Name = 'Cedar Ridge Credit Union'),
    new Account(Name = 'Northwind Health Partners'),
    new Account(Name = 'Blue Harbor Logistics')
};
insert accts;

// Earlier opportunities that arrived the normal way: products inside the one-minute window.
List<Opportunity> opps = new List<Opportunity>{
    new Opportunity(Name = 'Cedar Ridge - 2027 Conference', AccountId = accts[0].Id, StageName = 'Closed Won', CloseDate = Date.today().addDays(-20), Pricebook2Id = std.Id),
    new Opportunity(Name = 'Northwind - Membership Renewal', AccountId = accts[1].Id, StageName = 'Closed Won', CloseDate = Date.today().addDays(-5), Pricebook2Id = std.Id)
};
insert opps;
insert new List<OpportunityLineItem>{
    new OpportunityLineItem(OpportunityId = opps[0].Id, PricebookEntryId = pbe.get('Annual Conference 2027 - Full Registration').Id, Quantity = 4, UnitPrice = 595),
    new OpportunityLineItem(OpportunityId = opps[0].Id, PricebookEntryId = pbe.get('Workshop: Flow Fundamentals').Id, Quantity = 2, UnitPrice = 250),
    new OpportunityLineItem(OpportunityId = opps[1].Id, PricebookEntryId = pbe.get('Individual Membership - 1 Year').Id, Quantity = 12, UnitPrice = 150)
};
