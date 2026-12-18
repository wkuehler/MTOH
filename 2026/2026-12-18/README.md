# Using an AI Agent to Convert a Scheduled Flow into a Record-Triggered Flow

Built during Military Trailblazer Office Hours — 2026-12-18

**GitHub Repo:** https://github.com/wkuehler/MTOH/tree/main/2026/2026-12-18

## The Use Case

On the 2026-12-11 call, an attendee shared a flow that copies Opportunity and Opportunity
Product data into a custom object, so that users whose licenses can't see Opportunity (Fonteva
licenses, in their case) can still work with it.

An external system creates the Opportunity in one API call and adds its products in a second
call. So the flow ran on Opportunity create, but on a scheduled path **one minute later**, to
give the products time to arrive. The group pointed out two problems:

- **It's brittle.** If the second call is late, the flow has already run, finds no products,
  and nothing gets copied.
- **Scheduled paths sit in a queue** that has limits and runs in batches, so "one minute" is
  really one to two minutes.

The suggested fix was to trigger on the **Opportunity Product** instead. Each product is copied
the moment it's created, there's no wait, and a late second call still works.

This week we pointed Claude Code, with Salesforce's agent skills, at the original flow and asked
it to make that conversion.

## Before and After

| | Before | After |
|---|---|---|
| **Flow** | `Opportunity - Copy Products to Sales Items` | `Opportunity Product - Copy to Sales Item` |
| **Triggers on** | Opportunity, created | Opportunity Product, created |
| **Runs** | Scheduled path, 1 minute after create | Immediately, after save |
| **Elements** | Get Records → Loop → Assignment → Create Records (collection) | One Create Records, mapped straight from `$Record` |
| **Late products** | Never copied | Copied as soon as they arrive |
| **Status in this repo** | Inactive | Active |

The agent built the new flow, deployed it, and deactivated the old one, on the first try.

## The Demo Org

- **Sales Item** (`Sales_Item__c`): the stand-in for the attendee's custom object. One record
  per product line, with the Opportunity, Account, product name, quantity, prices and close date.
- **Flow Creation Demo** app, with Home, Demo Harness and Opportunities tabs.
- **Demo Harness** tab (`mtohDemoHarness` LWC): stands in for the external system. It creates
  an Opportunity named with the current time, then adds two products in a separate call after a
  delay you pick (right away, 10 seconds, 30 seconds, or 2.5 minutes for the late case). Its
  table refreshes every 5 seconds and shows, for each Opportunity, when the products arrived,
  when the Sales Items were copied, and a countdown to the scheduled path while the old flow is
  active. It can also delete Opportunities, with their Sales Items, for cleanup.
- A stripped-down **Opportunity record page**: details, Products and Sales Items only.

## Set It Up in a Scratch Org

```bash
sf org create scratch -f config/project-scratch-def.json -a mtoh-ai-flow-demo -v <your-dev-hub> -d -y 7
sf project deploy start
sf org assign permset -n Sales_Item_Access
sf apex run -f scripts/apex/seed.apex
sf org open -p /lightning/app/c__Flow_Creation_Demo
```

The seed script activates the standard price book, adds five products, three accounts and two
sample Opportunities, and sets your user's time zone to Eastern (edit the first line to change
it). The repo holds the **after** state. To replay the demo, deactivate the Opportunity Product
flow and activate the Opportunity flow in Setup → Flows first.

`.claude/settings.json` turns on Salesforce's `salesforce-development` plugin for Claude Code in
this folder only. Install it with
`claude plugin install salesforce-development@salesforce --scope project`.

## Files

| File | Purpose |
|------|---------|
| `force-app/main/default/flows/Opportunity_Copy_Products_to_Sales_Items.flow-meta.xml` | The original flow, with the one-minute scheduled path (inactive) |
| `force-app/main/default/flows/Opportunity_Product_Copy_to_Sales_Item.flow-meta.xml` | The flow the agent built (active) |
| `force-app/main/default/objects/Sales_Item__c/` | The Sales Item object and its fields |
| `force-app/main/default/lwc/mtohDemoHarness/` | The Demo Harness component |
| `force-app/main/default/classes/MtohDemoHarnessController.cls` | Apex behind the harness |
| `scripts/apex/seed.apex` | Sample data |

## Notes

- If both flows are active at once, every product is copied twice. Deactivate the old flow
  when the new one goes live.
- Salesforce doesn't expose pending scheduled-path runs to queries, so the harness works out
  the due time from the flow's own rule (60 seconds after create).
- `Opportunity_Product_Id__c` stores the source line's Id, because a lookup to Opportunity
  Product isn't allowed.

---

MTOH meets every Friday at 12 PM Eastern.
