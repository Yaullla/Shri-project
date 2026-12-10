# RADAR MARKET v0.6 — Product and architecture decision record
Date: 2026-12-10. Proposed scope; not a production launch. Branch based on feat/crm-workspace-v05; existing Radar deployment unchanged.
## Product
Trust-based international sourcing marketplace. Customers discover verified buyers by category, country, language and verified deal history; buyers source from approved suppliers; suppliers have restricted B2B catalogs without public prices. Logistics operators and customs brokers support the transaction. Initial destinations and legal entity are unconfirmed; India and UAE are candidate sourcing origins, not approved trade corridors.
## Roles and access
Customer: public buyer profile, create RFQ, own quotes and orders, consumer disclosures, reviews after completed deals.
Buyer: identity/business verification, category permissions, RFQs, supplier requests, quotes, order management; restricted supplier access requires approved verification, supplier consent and authorization for the category/corridor. Suspension revokes access. No supplier contact leaks through public APIs, search, exports, metadata or signed links. Legally required seller/importer/producer disclosures override commercial secrecy.
Supplier: KYB, own catalog, MOQ, certifications, private quotes to authorized buyers; cannot read unrelated customer data.
Carrier: verified legal identity, licenses/insurance as required, shipments assigned, tracking and handover proof; never use personal baggage allowances as commercial logistics strategy.
Admin: approve/reject verification with audit trail, risk review, disputes, document expiry and product/corridor approval. Role separation for payments and verification. No unnecessary identity document retention; encrypt storage, signed URLs, retention and access logs.
## Transaction workflow
RFQ -> buyer accepted -> private supplier RFQ -> quote with disclosed landed cost -> legal/compliance review -> customer accepts -> regulated PSP payment (future) -> procurement -> export/import documents -> carrier handover -> clearance -> delivery evidence -> dispute window -> payout per partner rules. Separate payment, fulfillment, compliance and dispute states; idempotent provider webhooks; never report a payment as held/guaranteed until PSP confirms it. MVP uses no platform custody or real payment movement.
## Business model hypotheses
Customer: free discovery, paid premium subscription for expanded requests/support.
Buyer: commission on protected platform transaction OR fixed listing/subscription for off-platform lead generation, clearly disclosing that off-platform transactions do not get platform payment/dispute protections. Test willingness to pay; avoid charging both fees without disclosed value.
Supplier: paid catalog placement or professional subscription; optional sponsored listing clearly labelled. Carrier commission where lawful and contracted.
Commission base (goods vs total) to be agreed. Unit economics: GMV, take rate, PSP costs, verification costs, support, dispute/loss reserve, marketing CAC, conversion, retention, contribution margin. No actual rates set.
## Compliance-first
Pick legal entity and origin-destination corridor before onboarding transactions. Legal counsel and customs broker review importer of record, tax/VAT, invoices, HS classification, customs value, duties, origin, IP/trademark/parallel-import rules, export controls/sanctions, restricted goods and certifications, consumer protection, privacy/localization and returns. No misdeclaration, splitting consignments to evade duties, personal allowance abuse, or sanctions circumvention. Verify by category and destination. Example official Russian Customs guidance: https://domodedovo.customs.gov.ru/ved/pravila-peremeshheniya-tovarov/tamozhennoe-deklarirovanie-tovarov-dlya-lichnogo-pol-zovaniya
## Fintech and insurance
Evaluate licensed bank/PSP for each corridor; authorization holds are time-limited and not escrow. Use partner-approved marketplace split settlements, refunds, verification and dispute handling; independent regulated escrow/guarantee only with contract and legal approval. No internal wallet in MVP. Stripe Connect and Adyen for Platforms are reference architectures, not approved providers for any corridor; coverage, sanctions, currency and onboarding must be confirmed. Insurance via licensed broker/insurer later; test cargo insurance, exclusions and claims handling.
## Open-source shortlist (research, not installed)
- https://github.com/mercurjs/mercur — priority reference for vendor dashboards, commissions, payouts; adapt to RFQ and supplier restrictions, not conventional public catalog.
- https://github.com/medusajs/medusa — modular commerce and order workflows.
- https://github.com/openfga/openfga — relationship permissions; later if RLS/service permissions insufficient.
- https://github.com/documenso/documenso — agreements/signing; legal effectiveness per jurisdiction, no automatic KYC.
- https://github.com/twentyhq/twenty — CRM reference; avoid replacing existing Radar CRM unless demonstrated advantage.
- https://github.com/chatwoot/chatwoot — support inbox; restricted supplier and customer conversations.
- https://github.com/triggerdotdev/trigger.dev — verification reminders, notifications, jobs and retries.
- https://github.com/saleor/saleor — alternative commerce engine; do not install alongside Medusa by default.
Review licenses and pinned versions (including enterprise restrictions) before adopting. Keep existing stack and use external code selectively. No production secrets or KYC documents in public repository.
## MVP acceptance gates
1. Public buyer directory and verification application; admin manually reviews identity/business and categories; badge reflects review status, not guarantee.
2. Role-isolated supplier catalog and private RFQs; negative authorization tests for buyer, client, supplier, suspended buyer, unauthenticated and unrelated tenant.
3. Quote breakdown including goods, service, logistics, customs/tax estimates and FX timestamp; clearly label estimates.
4. Shipment workflow and compliance/document checklist; prohibited or unapproved corridors blocked.
5. Marketing pilot: recruit 10-20 candidate buyers and 3-5 supplier partners as target, not claims; publish educational content, micro-influencer outreach with attribution and sponsorship disclosure. Track qualified buyer applications, verified buyer activation, RFQ-to-quote, quote-to-deal, contribution and CAC.
6. Payment sandbox only until licensed provider and jurisdiction approved; no real fund custody, no insurance promise.
## Deferred
Guaranteed bookings/escrow, automatic KYC, multi-currency settlements, autonomous purchasing, insurance, multi-corridor expansion, supplier direct access for customers.
## Sources
https://medusajs.com/marketplace
https://docs.adyen.com/platforms/online-payments/split-transactions
https://support.stripe.com/questions/stripe-india-support-for-marketplaces
https://support.stripe.com/questions/connect-availability-in-the-uae
