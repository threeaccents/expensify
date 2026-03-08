# Project Plan — Popoyo Family Expense Tracker

## Overview

A WhatsApp-first family expense tracker for a 2-person household in Popoyo, Nicaragua. Users log
expenses via natural language WhatsApp messages, receipt photos, and screenshots. A Sagents-powered
AI agent (Gemini 2.5 Flash) auto-categorizes, handles dual-currency (USD + NIO), and answers
spending queries conversationally. A Phoenix LiveView dashboard provides real-time financial
visibility, authenticated via WhatsApp OTP. All business logic flows through Banzai action
pipelines; context modules provide the public API boundary.

**Reference:** `PRD-FamilyExpenseTracker.md`

---

## How to use this plan

This file is the canonical source of truth for what has and hasn't been built. At the start of
every coding session:

1. Run `cat claude-progress.txt` and `git log --oneline -20` to understand recent work
2. Start the dev server via `./init.sh` and run the smoke test to confirm the app is not broken
3. Read this file and pick the **highest-priority task** where `"passes": false`
4. Implement it, test it end-to-end, then mark it `"passes": true`
5. Commit with a descriptive message and append a summary to `claude-progress.txt`

**Rules:**
- Work on **one task at a time**
- Do not mark a task passing until it is tested end-to-end
- Never delete or reorder tasks — only flip `passes` to `true`
- Never edit the `steps` array — it is the acceptance checklist

---

## Task List

```json
[
  {
    "id": "setup-001",
    "phase": 0,
    "category": "setup",
    "description": "Initialize Phoenix project",
    "steps": [
      "Run `mix phx.new popoyo --no-mailer` to scaffold the app",
      "Add to mix.exs: exqlite, ecto_sqlite3, oban, banzai, req, bcrypt_elixir",
      "Run `mix deps.get` and confirm clean compilation",
      "Configure Ecto to use SQLite (Exqlite adapter) in config/dev.exs and config/runtime.exs",
      "Enable WAL mode in Repo config: `pragma: [journal_mode: :wal]`",
      "Create .env with placeholder keys: TWILIO_ACCOUNT_SID, TWILIO_AUTH_TOKEN, TWILIO_FROM_NUMBER, TWILIO_AUTH_SECRET, GEMINI_API_KEY, EXCHANGERATE_API_KEY",
      "Wire env vars into config/runtime.exs via System.fetch_env!",
      "Commit: 'chore: initialize Phoenix project with dependencies'"
    ],
    "passes": false
  },
  {
    "id": "setup-002",
    "phase": 0,
    "category": "setup",
    "description": "Configure Oban with SQLite adapter",
    "steps": [
      "Add Oban config to config/config.exs with SQLite engine (Oban.Engines.Lite)",
      "Add Oban to the application supervisor in application.ex",
      "Run `mix ecto.migrate` and verify Oban tables exist in the DB",
      "Write a no-op worker Popoyo.Workers.Smoke and enqueue it in a test to confirm Oban executes jobs",
      "Commit: 'chore: configure Oban with SQLite adapter'"
    ],
    "passes": false
  },
  {
    "id": "migration-001",
    "phase": 1,
    "category": "migration",
    "description": "Migration: create users table",
    "steps": [
      "Generate: `mix ecto.gen.migration users`",
      "Fields: id (binary_id primary key), name (string not null), phone_number (string not null), role (string not null default 'member'), is_active (bool not null default true), inserted_at (utc_datetime)",
      "Add unique index on phone_number",
      "Run `mix ecto.migrate` and verify table exists"
    ],
    "passes": false
  },
  {
    "id": "migration-002",
    "phase": 1,
    "category": "migration",
    "description": "Migration: create categories table",
    "steps": [
      "Generate: `mix ecto.gen.migration create_categories`",
      "Fields: id (binary_id), name (string not null), emoji (string), color (string), is_system (bool default false), inserted_at",
      "Add unique index on name",
      "Run migration and verify",
      "Seed default system categories in priv/repo/seeds.exs: Food, Groceries, Transport, Utilities, Health, Entertainment, Other"
    ],
    "passes": false
  },
  {
    "id": "migration-003",
    "phase": 1,
    "category": "migration",
    "description": "Migration: create merchants table",
    "steps": [
      "Generate: `mix ecto.gen.migration create_merchants`",
      "Fields: id (binary_id), name (string not null, normalized lowercase), category_id (references categories on delete: nilify_all), times_seen (int default 0), last_seen_at (utc_datetime)",
      "Add unique index on name; add index on category_id",
      "Run migration and verify"
    ],
    "passes": false
  },
  {
    "id": "migration-004",
    "phase": 1,
    "category": "migration",
    "description": "Migration: create exchange_rates table",
    "steps": [
      "Generate: `mix ecto.gen.migration create_exchange_rates`",
      "Fields: id (binary_id), from_currency (string not null), to_currency (string not null), rate (decimal precision:10 scale:6 not null), fetched_at (utc_datetime not null)",
      "Add index on [from_currency, to_currency, fetched_at desc]",
      "Run migration and verify"
    ],
    "passes": false
  },
  {
    "id": "migration-005",
    "phase": 1,
    "category": "migration",
    "description": "Migration: create expenses table",
    "steps": [
      "Generate: `mix ecto.gen.migration create_expenses`",
      "Fields: id (binary_id), amount_usd (decimal 10,4 not null), amount_original (decimal 10,4 not null), original_currency (string not null), exchange_rate_used (decimal 10,6), merchant_id (references merchants), category_id (references categories), logged_by_user_id (references authorized_users), source (string not null), recurring_payment_id (binary_id nullable), notes (text), occurred_at (utc_datetime not null), inserted_at",
      "Add indexes on: logged_by_user_id, category_id, occurred_at",
      "Run migration and verify"
    ],
    "passes": false
  },
  {
    "id": "migration-006",
    "phase": 1,
    "category": "migration",
    "description": "Migration: create otp_sessions table",
    "steps": [
      "Generate: `mix ecto.gen.migration create_otp_sessions`",
      "Fields: id (binary_id), phone_number (string not null), otp_hash (string not null), attempt_count (int default 0), expires_at (utc_datetime not null), used_at (utc_datetime nullable), inserted_at",
      "Add index on phone_number",
      "Run migration and verify"
    ],
    "passes": false
  },
  {
    "id": "migration-007",
    "phase": 1,
    "category": "migration",
    "description": "Migration: create agent_conversations table",
    "steps": [
      "Generate: `mix ecto.gen.migration create_agent_conversations`",
      "Fields: id (binary_id), phone_number (string not null unique), sagents_state (text), updated_at",
      "Add unique index on phone_number",
      "Run migration and verify"
    ],
    "passes": false
  },
  {
    "id": "schema-001",
    "phase": 1,
    "category": "schema",
    "description": "Ecto schema: AuthorizedUser",
    "steps": [
      "Create lib/popoyo/accounts/authorized_user.ex",
      "Define schema matching migration fields; use @primary_key {:id, :binary_id, autogenerate: true}",
      "changeset/2: require name, phone_number, role; validate phone format E.164; validate role in [admin, member]",
      "Write test: valid changeset, invalid phone, invalid role"
    ],
    "passes": false
  },
  {
    "id": "schema-002",
    "phase": 1,
    "category": "schema",
    "description": "Ecto schema: Category",
    "steps": [
      "Create lib/popoyo/expenses/category.ex",
      "Define schema; changeset/2 requires name; add unique_constraint on name",
      "Write test: valid changeset, duplicate name returns changeset error"
    ],
    "passes": false
  },
  {
    "id": "schema-003",
    "phase": 1,
    "category": "schema",
    "description": "Ecto schema: Merchant",
    "steps": [
      "Create lib/popoyo/expenses/merchant.ex",
      "Define schema with belongs_to :category",
      "changeset/2 normalizes name via String.trim |> String.downcase before validating",
      "Add unique_constraint on name",
      "Write test: name is normalized, duplicate normalized name returns error"
    ],
    "passes": false
  },
  {
    "id": "schema-004",
    "phase": 1,
    "category": "schema",
    "description": "Ecto schema: ExchangeRate",
    "steps": [
      "Create lib/popoyo/currency/exchange_rate.ex",
      "changeset/2 requires from_currency, to_currency, rate, fetched_at; validate rate > 0",
      "Write test: valid changeset, rate of 0 returns error"
    ],
    "passes": false
  },
  {
    "id": "schema-005",
    "phase": 1,
    "category": "schema",
    "description": "Ecto schema: Expense",
    "steps": [
      "Create lib/popoyo/expenses/expense.ex",
      "Define schema with belongs_to :merchant, :category, :logged_by (AuthorizedUser)",
      "changeset/2 requires: amount_usd, amount_original, original_currency, source, occurred_at, logged_by_user_id",
      "Validate source is one of: whatsapp, email, manual, recurring",
      "Write test: valid changeset, invalid source returns error"
    ],
    "passes": false
  },
  {
    "id": "schema-006",
    "phase": 1,
    "category": "schema",
    "description": "Ecto schema: OTPSession",
    "steps": [
      "Create lib/popoyo/auth/otp_session.ex",
      "changeset/2 requires phone_number, otp_hash, expires_at",
      "otp_hash stores bcrypt hash only — plaintext never persisted",
      "Write test: valid changeset passes"
    ],
    "passes": false
  },
  {
    "id": "context-001",
    "phase": 1,
    "category": "context",
    "description": "Context module: Popoyo.Accounts",
    "steps": [
      "Create lib/popoyo/accounts.ex",
      "get_authorized_user_by_phone(phone) :: {:ok, user} | {:error, :not_found}",
      "list_authorized_users() :: [AuthorizedUser.t()]",
      "create_authorized_user(params) :: {:ok, user} | {:error, changeset}",
      "update_authorized_user(user, params) :: {:ok, user} | {:error, changeset}",
      "Write tests covering happy path and not_found case"
    ],
    "passes": false
  },
  {
    "id": "feature-001",
    "phase": 1,
    "category": "feature",
    "description": "Twilio outbound helper — send WhatsApp messages",
    "steps": [
      "Create lib/popoyo/notifications/twilio.ex",
      "send_whatsapp(to_phone, body) using Req.post to Twilio Messages API",
      "Load credentials from Application.get_env(:popoyo, :twilio)",
      "Return {:ok, message_sid} or {:error, reason}",
      "Write unit test that stubs Req and asserts correct payload shape"
    ],
    "passes": false
  },
  {
    "id": "feature-002",
    "phase": 1,
    "category": "feature",
    "description": "Twilio webhook controller — receive inbound WhatsApp messages",
    "steps": [
      "Add POST route: POST /webhooks/twilio -> TwilioController.inbound",
      "Validate Twilio X-Twilio-Signature header via HMAC-SHA1; return 403 if invalid",
      "Parse params: From (phone_number), Body, NumMedia, MediaUrl0",
      "Look up phone via Accounts.get_authorized_user_by_phone; send rejection and return 200 if not found",
      "Dispatch to agent pipeline (stub returning :ok for now); always return 200 to Twilio",
      "Write tests: valid signature dispatches; invalid signature returns 403; unauthorized number gets rejection"
    ],
    "passes": false
  },
  {
    "id": "action-001",
    "phase": 1,
    "category": "action",
    "description": "Banzai action: Actions.FetchExchangeRate",
    "steps": [
      "Create lib/popoyo/actions/fetch_exchange_rate.ex using `use Banzai`",
      "Token fields: from_currency, to_currency (inputs); rate, fetched_at (outputs)",
      "Steps: check_cache (query exchange_rates for rate < 24h old) -> fetch_from_api (GET ExchangeRate-API if cache miss) -> persist_rate (insert new ExchangeRate record) -> return_rate",
      "Context wrapper lib/popoyo/currency.ex: current_rate(from, to) :: {:ok, Decimal.t()} | {:error, reason}",
      "Write test: cache hit skips API call; cache miss inserts new rate record"
    ],
    "passes": false
  },
  {
    "id": "action-002",
    "phase": 1,
    "category": "action",
    "description": "Banzai action: Actions.SaveMerchantCategory",
    "steps": [
      "Create lib/popoyo/actions/save_merchant_category.ex",
      "Token fields: merchant_name, category_name (inputs); merchant (output)",
      "Steps: normalize_name (trim + downcase) -> upsert_category (find or create) -> upsert_merchant (find or create with category_id)",
      "Context entry in lib/popoyo/merchants.ex: save_category(merchant_name, category_name) :: {:ok, merchant} | {:error, reason}",
      "Write test: new merchant and category created; existing merchant updates category"
    ],
    "passes": false
  },
  {
    "id": "action-003",
    "phase": 1,
    "category": "action",
    "description": "Banzai action: Actions.LogExpense",
    "steps": [
      "Create lib/popoyo/actions/log_expense.ex",
      "Token fields: merchant_name, amount, currency, phone_number, notes, occurred_at (inputs); amount_usd, exchange_rate, category_id, merchant, expense (pipeline state)",
      "Steps: resolve_merchant -> resolve_category -> convert_currency (call Currency.current_rate if NIO) -> persist_expense (Repo.insert) -> broadcast_to_dashboard (PubSub.broadcast 'expenses:new') -> return_confirmation_string",
      "Context entry in lib/popoyo/expenses.ex: log_expense(params) :: {:ok, expense} | {:error, reason}",
      "Write test: USD stored at 1:1; NIO stored with converted amount; broadcast fires"
    ],
    "passes": false
  },
  {
    "id": "action-004",
    "phase": 1,
    "category": "action",
    "description": "Banzai action: Actions.QueryExpenses",
    "steps": [
      "Create lib/popoyo/actions/query_expenses.ex",
      "Token fields: start_date, end_date, category_id (nullable), merchant_id (nullable), aggregation (sum|count|avg), phone_number (nullable, nil = all users)",
      "Steps: validate_params -> build_query (dynamic Ecto query) -> execute_query -> format_result (return map with total, currency, record_count)",
      "Context entry in lib/popoyo/expenses.ex: query_expenses(params) :: {:ok, result_map} | {:error, reason}",
      "Write test: sum for current month returns correct total; filtering by category works"
    ],
    "passes": false
  },
  {
    "id": "feature-003",
    "phase": 1,
    "category": "feature",
    "description": "Sagents agent: text expense parsing and confirmation reply",
    "steps": [
      "Create lib/popoyo/agent/expense_agent.ex using Sagents",
      "Wire tools: log_expense, lookup_merchant, save_merchant_category, query_expenses",
      "Write system prompt: friendly persona, currency rules ($=USD C$=NIO), confirmation format, mobile-friendly response rules (no markdown headers, short lines)",
      "On unknown merchant: agent asks exactly one clarifying question, then calls save_merchant_category with the answer",
      "Each phone number maps to a persistent AgentServer process under a DynamicSupervisor",
      "After agent responds, send reply via Notifications.Twilio.send_whatsapp",
      "Wire TwilioController.inbound to dispatch to the user's AgentServer",
      "End-to-end test: POST '$12 lunch at El Tucan' to webhook -> verify expense row in DB and WhatsApp reply sent"
    ],
    "passes": false
  },
  {
    "id": "feature-004",
    "phase": 1,
    "category": "feature",
    "description": "Merchant memory: ask once, remember forever",
    "steps": [
      "lookup_merchant tool queries merchants table for normalized name",
      "If not found, agent sends clarifying question; on reply calls save_merchant_category",
      "Same merchant from any authorized number never triggers the question again",
      "Write test: first unknown merchant triggers question; second message with same merchant does not"
    ],
    "passes": false
  },
  {
    "id": "feature-005",
    "phase": 2,
    "category": "feature",
    "description": "Receipt photo OCR via Gemini multimodal",
    "steps": [
      "In TwilioController, detect NumMedia > 0 and download MediaUrl0 via Req with Twilio basic auth",
      "Pass image bytes to Gemini 2.5 Flash multimodal prompt requesting JSON: merchant, amount, currency, date",
      "Parse Gemini JSON response; on parse failure send: 'I could not read that receipt — what was the amount and merchant?'",
      "Feed extracted fields into the same agent log_expense flow as text messages",
      "End-to-end test: send a test receipt image -> verify expense row created with correct merchant and amount"
    ],
    "passes": false
  },
  {
    "id": "feature-006",
    "phase": 2,
    "category": "feature",
    "description": "Bank transfer screenshot parsing",
    "steps": [
      "Extend OCR flow: if image contains bank transfer keywords (transferencia, transfer, banco), use a different Gemini prompt requesting sender, amount, currency, date",
      "Map sender name to merchant; log as expense with source: whatsapp",
      "Fall back to clarifying question if parsing fails",
      "End-to-end test with a sample transfer screenshot image"
    ],
    "passes": false
  },
  {
    "id": "action-005",
    "phase": 3,
    "category": "action",
    "description": "Banzai action: Actions.SendOTP",
    "steps": [
      "Create lib/popoyo/actions/send_otp.ex",
      "Token fields: phone_number (input); otp_session (output)",
      "Steps: validate_phone (E.164) -> check_authorized (Accounts.get_authorized_user_by_phone) -> check_rate_limit (max 5 requests per 15 min per phone, return {:error, :rate_limited} if exceeded) -> generate_otp (6-digit random) -> hash_otp (Bcrypt.hash_pwd_salt) -> persist_otp_session (expires_at = now + 10 min) -> send_whatsapp ('Your Popoyo login code is: XXXXXX. Expires in 10 minutes.')",
      "Context entry in lib/popoyo/auth.ex: send_otp(phone) :: {:ok, :sent} | {:error, reason}",
      "Write test: valid phone sends OTP; unauthorized phone returns :not_authorized; 6th request in window returns :rate_limited"
    ],
    "passes": false
  },
  {
    "id": "action-006",
    "phase": 3,
    "category": "action",
    "description": "Banzai action: Actions.VerifyOTP",
    "steps": [
      "Create lib/popoyo/actions/verify_otp.ex",
      "Token fields: phone_number, otp_code (inputs); user, session (outputs)",
      "Steps: lookup_session (most recent unexpired unused session for phone) -> check_expiry (return :expired if past expires_at) -> increment_attempts (update attempt_count; return :locked if >= 5) -> verify_hash (Bcrypt.verify_pass; return :invalid_code on mismatch) -> mark_used (set used_at = now) -> load_user",
      "Context entry in lib/popoyo/auth.ex: verify_otp(phone, code) :: {:ok, user} | {:error, reason}",
      "Write test: correct code succeeds; wrong code increments attempts; expired returns :expired; 5 wrong attempts returns :locked"
    ],
    "passes": false
  },
  {
    "id": "liveview-001",
    "phase": 3,
    "category": "liveview",
    "description": "LiveView: OTP login page (PhoneEntryLive)",
    "steps": [
      "Create lib/popoyo_web/live/auth/phone_entry_live.ex",
      "Render phone number input; on submit call Auth.send_otp and transition to OTP verify page",
      "Show error 'That number is not registered.' if phone not authorized",
      "Show error 'Too many requests. Try again in 15 minutes.' if rate limited",
      "Mobile-responsive, minimal layout",
      "Write LiveView test: valid phone transitions to verify step; unauthorized number shows error"
    ],
    "passes": false
  },
  {
    "id": "liveview-002",
    "phase": 3,
    "category": "liveview",
    "description": "LiveView: OTP verify page (OTPVerifyLive)",
    "steps": [
      "Create lib/popoyo_web/live/auth/otp_verify_live.ex",
      "Render 6-digit code input; on submit call Auth.verify_otp(phone, code)",
      "On success: set session cookie (30-day expiry), redirect to dashboard",
      "On failure: show appropriate message (invalid, expired, locked)",
      "Write LiveView test: correct code redirects to dashboard; wrong code shows error"
    ],
    "passes": false
  },
  {
    "id": "liveview-003",
    "phase": 3,
    "category": "liveview",
    "description": "LiveView: Main Dashboard (DashboardLive)",
    "steps": [
      "Create lib/popoyo_web/live/dashboard/dashboard_live.ex",
      "mount/3: load current month total, % change vs last month, category breakdown, recent 20 transactions, top category",
      "Subscribe to PubSub 'expenses:new'; handle_info/2 updates totals and transaction list in real-time without full remount",
      "Render: monthly total card, category bar chart, recent transactions table (merchant, amount USD, category emoji, who logged it, time-ago), top category stat",
      "Mobile-responsive; all amounts formatted to 2 decimal places",
      "Write LiveView test: mounts with correct totals; PubSub message triggers live update"
    ],
    "passes": false
  },
  {
    "id": "liveview-004",
    "phase": 3,
    "category": "liveview",
    "description": "LiveView: Transactions view (TransactionsLive)",
    "steps": [
      "Create lib/popoyo_web/live/dashboard/transactions_live.ex",
      "Render paginated transaction history (20 per page)",
      "Filter controls: date range, category dropdown, user select, source select",
      "Inline edit: clicking amount or category opens an edit form; on save calls Expenses.update_expense",
      "Subscribe to PubSub for live updates",
      "Write LiveView test: filters reduce results correctly; inline edit persists and updates the row"
    ],
    "passes": false
  },
  {
    "id": "liveview-005",
    "phase": 3,
    "category": "liveview",
    "description": "LiveView: User management admin page (UsersLive)",
    "steps": [
      "Create lib/popoyo_web/live/admin/users_live.ex",
      "Redirect to dashboard if current user role is not admin",
      "Render list of authorized users: name, phone, role, is_active status",
      "Add user form: name, phone (E.164), role dropdown; calls Accounts.create_authorized_user",
      "Deactivate / reactivate toggle per user; calls Accounts.update_authorized_user",
      "Write LiveView test: non-admin redirected; admin can add a user; deactivate toggle works"
    ],
    "passes": false
  },
  {
    "id": "action-007",
    "phase": 3,
    "category": "action",
    "description": "Banzai action: Actions.UpdateBudget",
    "steps": [
      "Create migration for household_budgets table: id, monthly_income_usd (decimal 10,2), monthly_savings_goal_usd (decimal 10,2), safe_to_spend_usd (decimal 10,2), effective_month (date), inserted_at",
      "Create Ecto schema HouseholdBudget with changeset; safe_to_spend_usd computed as income - savings_goal",
      "Create lib/popoyo/actions/update_budget.ex",
      "Steps: validate_params -> persist_budget (insert new record for current month) -> recalculate_month_status (compare safe_to_spend vs actual spend-to-date) -> broadcast (PubSub 'budget:updated')",
      "Context entry in lib/popoyo/budget.ex: update(params) :: {:ok, budget} | {:error, reason}",
      "Write test: safe_to_spend computed correctly; broadcast fires on update"
    ],
    "passes": false
  },
  {
    "id": "action-008",
    "phase": 3,
    "category": "action",
    "description": "Banzai action: Actions.CheckBudgetAlerts",
    "steps": [
      "Create migration for budget_alerts table: id, alert_type (string), sent_at, effective_month (date)",
      "Create lib/popoyo/actions/check_budget_alerts.ex — this action is called as a step inside LogExpense, not standalone",
      "Steps: fetch_budget (current month HouseholdBudget) -> calculate_remaining (safe_to_spend minus total spent this month) -> check_thresholds (80% used, $500 remaining, $250 remaining — each fires at most once per calendar month) -> send_alerts (Twilio.send_whatsapp to all authorized users) -> log_alert (insert into budget_alerts to prevent duplicate sends)",
      "Over-budget case: append alert text to the confirmation string already being returned by LogExpense (do not send a separate message)",
      "Wire this action as the check_budget_alerts step inside Actions.LogExpense",
      "Write test: 80% threshold fires once; second expense at same threshold does not re-fire; over-budget text is appended to confirmation string"
    ],
    "passes": false
  },
  {
    "id": "liveview-006",
    "phase": 3,
    "category": "liveview",
    "description": "LiveView: Budget panel embedded in DashboardLive",
    "steps": [
      "Add a budget section to DashboardLive (extract to a BudgetComponent if preferred)",
      "Render: progress bar showing spent / safe_to_spend, savings goal status badge (On track or $X over budget)",
      "Inline edit for monthly_income and monthly_savings_goal; on save calls Budget.update",
      "Subscribe to PubSub 'budget:updated' and re-render progress bar live",
      "Write test: updating budget recalculates and re-renders progress bar; over-budget shows red status"
    ],
    "passes": false
  },
  {
    "id": "testing-001",
    "phase": 3,
    "category": "testing",
    "description": "End-to-end smoke test suite covering Phases 1-3",
    "steps": [
      "Write integration tests (ExUnit) that cover the full happy path:",
      "1. POST a text expense via simulated Twilio webhook -> verify DB row created, verify WhatsApp reply sent",
      "2. POST same merchant a second time -> verify no clarifying question sent",
      "3. POST a NIO amount -> verify USD conversion is stored correctly",
      "4. Request OTP for authorized phone -> verify OTP session created in DB",
      "5. Submit correct OTP -> verify session cookie is set",
      "6. Mount DashboardLive -> verify current month total matches DB sum",
      "7. Update budget via BudgetComponent -> verify progress bar reflects new safe_to_spend",
      "All 7 assertions must pass before any Phase 4+ task is started"
    ],
    "passes": false
  }
]
```
