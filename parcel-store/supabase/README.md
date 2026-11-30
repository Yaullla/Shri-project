# Samobranka v0.9 cloud pilot

## Scope
Existing unified web/Telegram workspace. Public demo remains isolated. No demo records are imported. The cloud UI is disabled by default. It uses Supabase Auth email/password, keeps an access token only in memory, derives the role from a database RPC, and requires a new login on reload. Telegram single sign-on, public account registration, customer checkout sync, order editing, profile editing and payments are not yet released.

## Deployment gates
1. Connect the owner's Supabase account; verify the dedicated project's free plan and quota before provisioning. Apply migrations in order only to a new dedicated database. Run isolated SQL tests first.
2. Create the first verified admin in Supabase Auth using the dashboard, and assign the actual Auth UUID via a trusted SQL operation to sam_private.staff. Never use a Telegram display name or user metadata as the admin role. Do not put passwords, real IDs, or consent records in Git.
3. Set SAM_SUPABASE_URL and SAM_SUPABASE_PUBLISHABLE_KEY (sb_publishable_... only) on the approved hosting project; set SAM_CLOUD_UI_ENABLED=1 only once the backend and real sign-in have been checked. No service key may be included in the browser output.
4. Verify two customer accounts and a separate administrator; check isolation with real JWTs. The included browser test uses mocked HTTP responses and SQL test uses synthetic auth identities on real PostgreSQL.
5. Keep accept_requests=false until food import, logistics and product details are confirmed. No reservation/payment promise.
6. Review community permissions individually, record explicit free placement and bot consent in the protected account; numeric negative Telegram chat IDs only. First admin contact is a draft opened by the user, not an automated unsolicited DM.
7. Use cloud_worker.py on a trusted scheduler with SAM_SUPABASE_SERVICE_KEY and TELEGRAM_BOT_TOKEN securely configured, SAM_CLOUD_WORKER_ENABLED=1 and the database marketing_enabled gate enabled only after a test in an owned group. No paid broadcasts, no recurrence, no automatic retries after ambiguous results. At most one claim per invocation; revocation cancels queued jobs, not a send already in flight. Postgres records attempts before network send. Manual investigation is required for attempted/needs_review records. Do not reset or replay them without reviewing Telegram.
8. No continuous worker, actual cloud database or actual group publication is provisioned by this commit. No hosting upgrade without approval. Commercial hosting terms must be verified before production use.
