# GONZO AI Secretary — draft-only MVP
No automatic customer replies, external LLM calls or database writes. Existing publisher is unchanged.
## Setup (owner only)
1. Rotate the exposed bot token using BotFather; update TELEGRAM_BOT_TOKEN in Vercel production. Never commit or paste secrets into chats. Verify channel publishing still works.
2. Start a private conversation with @radmirelio_bot so it can deliver owner notifications. Obtain your numeric Telegram user ID and one consenting test contact's numeric chat ID using a trusted local Telegram setup. Do not enable all personal chats.
3. Configure GONZO_OWNER_ID, GONZO_TEST_CHAT_IDS (comma-separated numeric IDs), GONZO_WEBHOOK_SECRET (random 32+ character secret using only A-Z a-z 0-9 _ -), GONZO_SECRETARY_ENABLED=true in Vercel production. Redeploy.
4. Verify existing webhook via getWebhookInfo before changing anything; do not overwrite an unrelated integration. Register /api/secretary with Telegram setWebhook and secret_token using secure local credentials. Preserve other required update types; do not discard pending updates. Vercel deployment protection may require a scoped automation bypass for webhook delivery; never disable protection globally. Official docs: https://core.telegram.org/bots/api#setwebhook and https://vercel.com/docs/deployment-protection/methods-to-bypass-deployment-protection/protection-bypass-automation.
5. In Telegram account Settings > Chat Automation, connect the bot to ONLY the consenting test chat. Send sample business inquiries. Verify owner receives draft, correspondent receives no automatic message, unlisted chats ignored.
## Safety
Webhook secret validated before parsing/processing. Owner verified via getBusinessConnection on each eligible update. Exact numeric test chat allowlist. Ignore bots, outbound messages, non-private chats, stale messages and attachments. Original message content not logged, stored or forwarded; only category and generic suggested reply sent to owner. Telegram may retry updates; duplicate draft notifications are possible until persistent idempotency is added. No automatic replies or CRM writes in this release. Disable with GONZO_SECRETARY_ENABLED=false and redeploy, or disconnect the bot in Telegram. Use limited access, appropriate disclosure and consent.
## Next
Persistent idempotency, encrypted short-lived draft storage, owner approval workflow and explicit sending, privacy notice, AI provider configuration and data minimization, audit trail, CRM integration. Do not turn on automatic sending before end-to-end tests. Do not grant managed-bot permissions until a separate use case is approved.
## Test
node tests/secretary.test.js (from gonzo-publisher)
