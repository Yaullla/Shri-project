# Sanka Wellness Center — deployment / handover

## Current site
https://sanka-wellness.vercel.app/
- #services: 12 treatment types / 39 price-duration entries from the two source price lists.
- #shop: six proposed product categories. Prices, actual stock and gift voucher terms are NOT confirmed.
- #owner: local prototype until an isolated Supabase project is provisioned.
- English, Russian, Sinhala and Tamil (local-language copy needs native-speaker review).

## Activate shared database
1. Create a separate Supabase project in the owner-approved organization/region; check plan limits and cost first. Do not reuse another business database.
2. Run database/schema.sql once in the dedicated project's SQL editor. Inspect schema and RLS policies; run security advisors.
3. Create the actual owner account through Supabase Auth. Disable public sign-ups for this owner-only workspace. Add the authenticated account's UUID to public.sanka_admins using SQL Editor. Do not store passwords or service-role keys in Git.
4. Set cloud-config.js to the dedicated project URL and its **publishable** API key; both are designed for browser exposure. Do not insert service-role/secret keys.
5. Deploy on Vercel and verify anonymous catalogue reads, request submission, anonymous denial of request reads, non-admin denial of writes, and owner-only status/price/product edits. Check both mobile and desktop layouts.
6. Confirm stock, prices, and translations with Sanka before activating product listings. Set booking hours, staff availability, cancellation and payment rules before accepting payments.

## Data model
sanka_treatments / sanka_rates: verified service menu and separate tariffs.
sanka_products: proposal, active, hidden; nullable retail price and stock for proposals.
sanka_requests: contact, preferred date/time, product/quantity or treatment and tariff, server-calculated quoted price, status. Requests are not guaranteed bookings or inventory reservations.
sanka_admins: explicit allowlist tied to auth.users. RLS protects customer data and catalogue updates.

## Go-live checklist
- Dedicated database, Auth owner account and production API connectivity.
- Rate limiting / bot protection for public request submissions.
- Privacy notice, retention policy, owner contacts and operating hours.
- Staff calendar / conflict checking and atomic stock reservation if guaranteed availability is promised.
- Payment gateway and refunds only after business approval.
- Real photos and native-language proofreading.
- Never label completed request value as confirmed payment revenue.
