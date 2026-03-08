# PRD: Family Expense Tracker (Popoyo)
**Version:** 1.0  
**Date:** March 2026  
**Author:** Product Planning Session  
**Status:** Draft

---

## 1. App Overview & Objectives

A WhatsApp-first family expense tracking system for a 2-person household in Popoyo, Nicaragua — a cash-heavy environment with no bank API access. The primary interaction model is a conversational AI agent over WhatsApp that accepts natural language messages, photos of receipts, bank transfer screenshots, and subscription emails to log and categorize expenses automatically.

A Phoenix LiveView dashboard provides a real-time financial overview accessible via browser, authenticated via WhatsApp OTP.

**Core Goals:**
- Zero-friction expense logging via WhatsApp (the app already open on your phone)
- Handle dual-currency (USD + NIO) with automatic live conversion to USD
- Support both family members from their own phones
- Provide actionable spending insights through conversation and dashboard

---

## 2. Target Audience

- **Primary users:** Two family members (husband and wife) in Popoyo, Nicaragua
- **Context:** Cash-dominant economy, no local bank API integrations available
- **Technical comfort:** Comfortable with WhatsApp, basic web dashboards
- **Volume estimate:** Low-to-medium transaction volume (~5–15 expenses/day across both users)

---

## 3. Core Features & Functionality

### 3.1 WhatsApp Expense Ingestion

**Feature:** Accept expenses via multiple WhatsApp message types and log them to the database.

**Supported input types:**
- Plain text: `"$12 lunch at El Tucan"`, `"C$450 groceries"`
- Photos: Receipt images (OCR to extract merchant, amount, date)
- Screenshots: Bank transfer confirmations (parse sender, amount, date)
- Voice notes: *(Phase 2 consideration)*

**Agent behavior:**
- Confirm every logged expense with a WhatsApp reply:  
  `"Got it! 🧾 $12.00 at El Tucan logged under 🍽️ Food. You've spent $143 on Food this month."`
- Auto-categorize using LLM based on merchant name and history
- If category is uncertain (new merchant not seen before), ask:  
  `"What is Dutchie's? (e.g. restaurant, grocery, surf gear)"`
- Store the user's answer and never ask again for that merchant

**Acceptance criteria:**
- Text messages parsed and logged within 3 seconds of receipt
- Image/screenshot messages processed within 10 seconds
- Confirmation reply always sent before next message is processed
- Unknown merchants trigger a clarifying question exactly once per merchant
- Merchant memory persists indefinitely across sessions

---

### 3.2 Currency Handling

**Feature:** Accept amounts in both USD and NIO, store all values in USD.

**Logic:**
- Detect currency from message context: `$` prefix = USD, `C$` prefix = NIO, or infer from context
- Fetch live USD/NIO exchange rate daily (or on-demand) from a public forex API (e.g., ExchangeRate-API or Open Exchange Rates)
- Store: `amount_usd`, `amount_original`, `original_currency`, `exchange_rate_used`, `rate_fetched_at`
- Display both original amount and USD equivalent in confirmation reply when NIO is used:
  `"C$450 (~$12.30 USD) groceries logged."`

**Acceptance criteria:**
- Exchange rate refreshed at minimum once every 24 hours
- Rate cached in DB with timestamp; stale rates (>48h) trigger a warning in the dashboard
- All stored amounts in USD as a DECIMAL(10,4) to preserve precision

---

### 3.3 AI Conversational Agent

**Feature:** Back-and-forth conversational query interface over WhatsApp using Sagents + Gemini 2.5 Flash.

**Supported query types:**
- Spending summaries: `"How much did I spend this month?"`
- Category queries: `"How much on food in January?"`
- Merchant insights: `"Which restaurant do I go to most?"`
- Comparison: `"Am I spending more than last month?"`
- Drill-downs: `"Show me all my food expenses from last week"`

**Agent architecture (Sagents):**
- Each WhatsApp phone number maps to a persistent `AgentServer` process
- Conversations maintain message history for multi-turn context (follow-up questions work naturally)
- Custom middleware modules for:
  - `ExpenseLogger` — tool to write new expenses to DB
  - `ExpenseQuery` — tool to query/aggregate expense data
  - `MerchantMemory` — tool to read/write merchant category cache
  - `RecurringPayments` — tool to read recurring payment schedule
- `Summarization` middleware enabled to handle long conversation histories
- Agent system prompt establishes persona, currency rules, and confirmation format

**Acceptance criteria:**
- Multi-turn conversation context maintained within a session
- Agent correctly routes between logging intent vs. query intent
- Responses are concise and formatted for mobile (no markdown headers, short lines)
- Agent gracefully handles ambiguous input by asking a single clarifying question

---

### 3.4 Recurring Payments

**Feature:** Track scheduled/recurring expenses and auto-log them on their due dates.

**Setup methods (all three supported):**
1. **Email forward:** User forwards subscription confirmation email to a dedicated inbox → system parses merchant, amount, frequency, next billing date
2. **WhatsApp:** `"Starlink is $50 every month"` → agent extracts and saves
3. **Dashboard:** Manual entry form with fields for name, amount, currency, frequency, next due date

**Auto-logging behavior:**
- On due date, automatically create an expense record flagged as `recurring: true`
- Send WhatsApp notification to both family members:  
  `"📅 Recurring payment logged: Starlink $50.00 (monthly)"`
- If payment amount varies (e.g., electricity), log with last known amount and flag for manual confirmation

**Data fields:**
```
RecurringPayment {
  id: uuid
  name: string
  merchant: string
  amount_usd: decimal
  currency: string
  frequency: enum (daily, weekly, monthly, annual)
  next_due_date: date
  last_logged_at: datetime
  source: enum (email, whatsapp, manual)
  is_active: boolean
  notes: string
}
```

**Acceptance criteria:**
- Auto-logging runs as a scheduled job (Oban or Process.send_after) checked daily at 8am local time
- WhatsApp notification sent to all authorized phone numbers within 1 minute of auto-log
- Recurring payments visible in dedicated dashboard section (not main dashboard)
- Pausing/deleting a recurring payment available from dashboard

---

### 3.5 Email Ingestion for Subscriptions

**Feature:** A dedicated email address that users can forward subscription receipts to, which are parsed and logged.

**Flow:**
1. User forwards email from Starlink, Spotify, etc. to `expenses@[yourdomain.com]`
2. System receives email via SMTP listener or email API (e.g., Resend Inbound)
3. LLM parses email body for: merchant name, amount, currency, billing date, frequency
4. If parsed as a new recurring payment → creates/updates `RecurringPayment` record
5. If parsed as a one-time charge → logs as a standard expense
6. Sends WhatsApp confirmation: `"📧 Email from Spotify parsed: $9.99/month logged as recurring."`

**Recommended:** Resend Inbound (simple HTTP POST webhook to your Phoenix endpoint, clean API)

**Acceptance criteria:**
- Email processed within 60 seconds of receipt
- Parser handles HTML and plain-text email formats
- Duplicate detection: same merchant + same amount + same billing period = skip with notification
- Unparseable emails forwarded to user via WhatsApp with raw subject line for manual entry

---

### 3.6 Phoenix LiveView Dashboard

**Feature:** Real-time web dashboard showing family expense data.

**Main Dashboard view:**
- Monthly spending total (current month, with % vs. last month)
- Spending by category (donut chart or bar chart)
- Recent transactions list (last 20, paginated, with merchant, amount, category, who logged it, timestamp)
- Quick stat: top spending category this month

**Recurring Payments view (separate page/tab):**
- List of all active recurring payments
- Next due date for each
- Monthly recurring total
- Add / Edit / Pause / Delete controls

**Transactions view (separate page/tab):**
- Full filterable/searchable transaction history
- Filter by: date range, category, user (you vs. wife), type (manual, recurring, email)
- Edit category or amount on any transaction

**Dashboard design principles:**
- Mobile-responsive (viewable on phone browser)
- Real-time updates via LiveView PubSub (no manual refresh needed)
- Simple, clean UI — data-forward, not decorative

**Acceptance criteria:**
- Dashboard loads in <2 seconds on a basic connection
- New expense logged via WhatsApp appears on dashboard within 5 seconds
- All charts update live when new data arrives
- Fully functional on mobile browser

---

---

### 3.7 Budget & Savings Alerts

**Feature:** Set monthly income and savings goals in the dashboard. The agent monitors spending in real-time and sends proactive WhatsApp alerts as you approach and exceed your safe-to-spend budget.

**Configuration (set in dashboard):**
- `monthly_income` — total household income in USD for the month
- `monthly_savings_goal` — target amount to save each month
- `safe_to_spend` — derived automatically: `monthly_income - monthly_savings_goal`

**Alert thresholds:**

| Threshold | Trigger | WhatsApp Message |
|---|---|---|
| 80% of safe_to_spend used | Once per month | "⚠️ Heads up — you've used 80% of your spending budget this month." |
| $500 remaining | Once per month | "⚠️ Only $500 left before you start eating into your savings." |
| $250 remaining | Once per month | "🚨 Only $250 left in your spending budget for the month." |
| Over budget | After every transaction | "📛 You're $X into your savings this month. ($Y spent of $Z budget)" |

**Over-budget behavior:**
- Every expense logged while over budget triggers an immediate WhatsApp message appended to the normal confirmation:
  `"Got it! 🧾 $45 at Supermercado logged. 📛 You're $112 into your savings this month."`
- Both family members receive the over-budget notification regardless of who logged the expense

**Dashboard display:**
- Progress bar on main dashboard: `Spent $X of $Y budget (Z% used)`
- Savings goal status: `On track ✅` or `$X over budget 🔴`
- Monthly income and savings goal editable inline on dashboard

**Data fields:**
```
HouseholdBudget {
  id: uuid
  monthly_income_usd: decimal
  monthly_savings_goal_usd: decimal
  safe_to_spend_usd: decimal  # computed: income - savings_goal
  effective_month: date       # first day of applicable month
  inserted_at: datetime
}
```

**Acceptance criteria:**
- Threshold alerts (80%, $500, $250) sent at most once per threshold per calendar month (no spam)
- Over-budget notification appended to every transaction confirmation while over budget
- Budget settings take effect immediately; if updated mid-month, recalculate against actual spend-to-date
- All authorized users receive budget alerts regardless of who triggered the transaction

---

### 3.8 Authentication (WhatsApp OTP)

**Feature:** Dashboard login via WhatsApp OTP — no passwords.

**Flow:**
1. User visits dashboard, enters their phone number
2. System sends a 6-digit OTP via WhatsApp (Twilio)
3. User enters OTP in browser
4. On success: session created, user is logged in
5. Session persists for 30 days (configurable)

**Phone number management (in-app admin):**
- Authorized phone numbers stored in DB (`authorized_users` table)
- Admin view in dashboard to add/remove phone numbers
- Only authorized numbers can log expenses AND log into dashboard
- First user (seeded at setup) can add additional numbers

**Data fields:**
```
AuthorizedUser {
  id: uuid
  name: string
  phone_number: string (E.164 format, e.g. +15551234567)
  role: enum (admin, member)
  is_active: boolean
  inserted_at: datetime
}

OTPSession {
  id: uuid
  phone_number: string
  otp_code: string (hashed)
  expires_at: datetime
  used_at: datetime
  inserted_at: datetime
}
```

**Acceptance criteria:**
- OTP expires after 10 minutes
- Maximum 5 OTP attempts before 15-minute lockout
- Only phone numbers in `authorized_users` table receive OTPs
- WhatsApp messages from unauthorized numbers receive a polite rejection reply

---

## 4. Technical Stack

| Layer | Technology | Rationale |
|---|---|---|
| Language | Elixir | Concurrency model ideal for multi-user real-time agent processes |
| Web framework | Phoenix 1.7+ | LiveView for real-time dashboard, built-in PubSub |
| Agent framework | Sagents | OTP-supervised agents, LiveView integration, middleware system |
| LLM | Gemini 2.5 Flash (Google AI) | Fast, cost-effective, strong multimodal (images/receipts) |
| LLM integration | LangChain (Elixir) | Bundled with Sagents; ChatGoogleAI adapter |
| WhatsApp | Twilio WhatsApp API | Industry standard, reliable webhooks, media message support |
| Database | SQLite (via Ecto + Exqlite) | Zero ops overhead, sufficient for 2-user household |
| Background jobs | Oban (SQLite adapter) | Recurring payment scheduler, email processing queue |
| Email inbound | Resend Inbound | Simple HTTP webhook, clean API, handles inbound routing |
| Forex API | ExchangeRate-API (free tier) | Daily USD/NIO rate, cached in DB |
| Hosting | DigitalOcean Droplet | $6–12/month Basic Droplet is sufficient |
| Image processing | Google Vision API (via Gemini) | OCR for receipts and bank screenshots |
| Auth | Custom WhatsApp OTP | No password manager required |

---

## 5. Conceptual Data Model

```
authorized_users
  id, name, phone_number (unique), role, is_active

expenses
  id, amount_usd, amount_original, original_currency,
  exchange_rate_used, merchant_id, category_id,
  logged_by_user_id, source (whatsapp|email|manual|recurring),
  recurring_payment_id (nullable), notes,
  occurred_at, inserted_at

merchants
  id, name (unique, normalized lowercase), category_id (default),
  times_seen, last_seen_at

categories
  id, name, emoji, color, is_system (bool), inserted_at

recurring_payments
  id, name, merchant_id, amount_usd, original_currency,
  frequency, next_due_date, last_logged_at,
  source (email|whatsapp|manual), is_active, notes

exchange_rates
  id, from_currency, to_currency, rate, fetched_at

otp_sessions
  id, phone_number, otp_hash, expires_at, used_at, inserted_at

agent_conversations
  id, phone_number, sagents_state (binary/JSON), updated_at
```

---

## 6. Agent Tool Definitions

The Sagents agent will expose the following custom tools to Gemini 2.5 Flash:

**`log_expense`**
- Input: `merchant_name`, `amount`, `currency`, `category_id (nullable)`, `notes (nullable)`, `occurred_at`
- Action: Normalizes merchant, converts currency, writes to `expenses` table, broadcasts to LiveView
- Returns: Confirmation string with USD amount and running monthly category total

**`query_expenses`**
- Input: `start_date`, `end_date`, `category_id (nullable)`, `merchant_id (nullable)`, `aggregation (sum|count|avg)`
- Action: Runs aggregation query on `expenses` table
- Returns: Structured result for LLM to format as natural language

**`lookup_merchant`**
- Input: `merchant_name`
- Action: Checks `merchants` table for existing category assignment
- Returns: `{found: true, category: "Food"}` or `{found: false}`

**`save_merchant_category`**
- Input: `merchant_name`, `category_name`
- Action: Upserts merchant record with category; creates category if new
- Returns: Confirmation

**`get_recurring_payments`**
- Input: `is_active (bool)`
- Returns: List of recurring payments

**`log_recurring_payment`**
- Input: `name`, `merchant_name`, `amount`, `currency`, `frequency`, `next_due_date`, `source`
- Action: Creates `RecurringPayments` record

---

## 7. UI Design Principles

- **Mobile-first:** Dashboard must be fully usable on a phone browser
- **Minimal chrome:** Data takes priority; no heavy sidebars or complex nav
- **Real-time first:** All data updates live via LiveView; no manual refresh buttons
- **Bilingual-ready:** Structure supports adding Spanish UI labels later
- **Accessible:** Sufficient color contrast, legible font sizes (min 14px body)
- **Dark mode:** Consider from the start (Nicaragua is hot; night use is common)

---

## 8. Security Considerations

- All Twilio webhook requests validated via signature verification
- OTP codes hashed (bcrypt) before storage; plaintext never persisted
- Phone number allowlist enforced at webhook level before any LLM processing
- SQLite DB file permissions restricted (600) on server
- Resend inbound webhook endpoint protected by secret token validation
- Environment variables for all API keys (never hardcoded); managed via `.env` + runtime.exs
- HTTPS enforced via Caddy or nginx reverse proxy with Let's Encrypt
- Rate limiting on OTP generation endpoint (5 requests per 15 min per phone number)

---

## 9. Development Phases

### Phase 1 — Core WhatsApp Loop (Weeks 1–3)
- Twilio webhook receiver in Phoenix
- Authorized user phone number check
- Text message expense parsing with Gemini 2.5 Flash via Sagents
- `log_expense` and `lookup_merchant` tools
- SQLite schema + Ecto migrations
- WhatsApp confirmation reply
- Basic merchant memory (ask once, remember forever)

### Phase 2 — Currency + Images (Weeks 4–5)
- ExchangeRate-API integration with daily caching
- NIO → USD conversion logic
- Receipt photo OCR via Gemini multimodal
- Bank transfer screenshot parsing

### Phase 3 — Dashboard (Weeks 6–8)
- WhatsApp OTP authentication flow
- Phoenix LiveView dashboard (main view)
- Monthly totals, category breakdown, recent transactions
- Phone number management admin UI

### Phase 4 — Recurring Payments & Email (Weeks 9–11)
- Recurring payment data model + Oban scheduler
- WhatsApp setup for recurring payments
- Manual dashboard entry for recurring payments
- Resend inbound email webhook
- LLM email parsing → recurring payment creation
- Auto-log + WhatsApp notification on due date

### Phase 5 — Polish & Insights (Weeks 12–14)
- Full conversation history for multi-turn queries
- Advanced query tools (comparisons, trends)
- Recurring payments dashboard view
- Transaction filter/search view
- Export to CSV

---

---

## 10. Application Architecture — Banzai Action Layer

### Pattern Overview

All business logic is implemented as **Banzai actions**. Context modules act as the public API boundary — they call actions and translate results into clean `{:ok, result}` / `{:error, reason}` tuples. No Banzai types, token structs, or pipeline internals ever leak out of the context layer.

```
LiveView / Controller / Agent Tool
        │
        ▼
   Context Module          ← public API, pattern matches action results
        │
        ▼
   Banzai Action           ← all business logic lives here
        │
        ▼
  Steps (private fns)      ← fetch, validate, transform, persist, notify
```

### Context Pattern

Context functions wrap a Banzai action call in a `case` and return clean values:

```elixir
defmodule App.Expenses do
  alias App.Actions.LogExpense

  def log_expense(params) do
    case LogExpense.perform(params) do
      {:ok, token} -> {:ok, token.expense}
      {:error, reason} -> {:error, reason}
    end
  end
end
```

**Rules:**
- Context functions **never** reference `Banzai`, action module names, or token structs in their return values
- Context functions **never** expose token fields directly — always extract the relevant domain struct
- Callers (LiveViews, controllers, agent tools) only ever `alias` context modules, never actions directly

### Banzai Action Structure

Each action owns its token schema and all steps required to complete the operation:

```elixir
defmodule App.Actions.LogExpense do
  use Banzai

  embedded_schema do
    # inputs
    field :merchant_name, :string
    field :amount, :decimal
    field :currency, :string          # "USD" | "NIO"
    field :phone_number, :string
    field :notes, :string

    # internal pipeline state
    field :amount_usd, :decimal
    field :exchange_rate, :decimal
    field :category_id, :integer
    embeds_one :merchant, App.Merchant
    embeds_one :expense, App.Expense
  end

  def perform(params) do
    %__MODULE__{}
    |> new(params)
    |> step(&resolve_merchant/1)
    |> step(&resolve_category/1)
    |> step(&convert_currency/1)
    |> step(&persist_expense/1)
    |> step(&check_budget_alerts/1)
    |> step(&broadcast_to_dashboard/1)
    |> run()
  end

  # private step implementations...
end
```

### Action Inventory

| Action Module | Steps | Called By |
|---|---|---|
| `Actions.LogExpense` | resolve_merchant → resolve_category → convert_currency → persist_expense → check_budget_alerts → broadcast_to_dashboard | `Expenses.log_expense/1` |
| `Actions.QueryExpenses` | validate_params → build_query → execute_query → format_result | `Expenses.query_expenses/1` |
| `Actions.SaveMerchantCategory` | normalize_name → upsert_merchant → upsert_category | `Merchants.save_category/2` |
| `Actions.CreateRecurringPayment` | validate_params → resolve_merchant → persist_recurring → schedule_next_job | `Recurring.create/1` |
| `Actions.ProcessDueRecurring` | fetch_due_payments → log_as_expense → update_next_due_date → notify_users | `Recurring.process_due/0` |
| `Actions.ParseInboundEmail` | extract_body → llm_parse → deduplicate → route_to_log_or_recurring | `Emails.process_inbound/1` |
| `Actions.SendOTP` | validate_phone → check_authorized → generate_otp → persist_otp → send_whatsapp | `Auth.send_otp/1` |
| `Actions.VerifyOTP` | lookup_session → check_expiry → check_attempts → mark_used → create_session | `Auth.verify_otp/2` |
| `Actions.UpdateBudget` | validate_params → persist_budget → recalculate_month_status → broadcast | `Budget.update/1` |
| `Actions.CheckBudgetAlerts` | fetch_budget → calculate_remaining → check_thresholds → send_alerts → log_alert | Internal step in `LogExpense` |
| `Actions.FetchExchangeRate` | check_cache → fetch_from_api → persist_rate → return_rate | `Currency.current_rate/0` |

### Key Design Rules

- **One action per operation** — actions are named after the thing they do (`LogExpense`, not `ExpenseAction`)
- **Steps are private functions** — only `perform/1` is public on an action module
- **Steps are pure pipeline functions** — each takes a token, returns `{:ok, token}` or `{:error, reason}`
- **Side effects belong in steps** — DB writes, API calls, PubSub broadcasts all happen inside named steps, making the pipeline readable and debuggable
- **Actions do not call other actions** — shared logic is extracted into private helper modules (e.g., `App.Currency`, `App.Notifications`)

## 11. Potential Challenges & Solutions

| Challenge | Solution |
|---|---|
| Receipt OCR accuracy varies | Use Gemini multimodal (strong at receipts); fall back to asking user to confirm amount |
| NIO amount detection ambiguity | Train on common patterns: `C$`, `cordobas`, plain numbers default to USD if >5 |
| Gemini rate limits under heavy use | Implement request queue via Oban; Gemini 2.5 Flash has generous free tier |
| SQLite write contention (two users simultaneously) | Ecto serializes writes; WAL mode enabled for concurrent reads |
| Email parsing failures | Unparseable emails forwarded to WhatsApp as raw text for manual entry |
| Duplicate recurring payment detection | Hash of (merchant + amount + billing_period) used as idempotency key |
| DO droplet disk space (SQLite growth) | Monthly DB backup to DO Spaces; estimated <500MB/year for this use case |

---

## 12. Cost Estimates (Monthly)

| Service | Tier | Est. Cost |
|---|---|---|
| DigitalOcean Droplet | Basic 1GB ($6/mo) | $6 |
| Twilio WhatsApp | ~300 messages/mo | ~$3–5 |
| Google AI (Gemini 2.5 Flash) | Low volume, likely free tier | $0–2 |
| ExchangeRate-API | Free tier (1,500 req/mo) | $0 |
| Resend Inbound | Free tier (100 emails/mo) | $0 |
| Domain + SSL | Let's Encrypt (free SSL) | ~$12/yr |
| **Total** | | **~$10–15/mo** |

---

## 13. Future Expansion Possibilities

- **Category budgets:** Set per-category spending limits (e.g. cap Food at $400/mo) with WhatsApp alerts
- **Voice notes:** Gemini audio transcription for expense logging by voice
- **Multiple households:** Multi-tenant architecture if expanded beyond family use
- **Spanish language support:** Gemini handles Spanish naturally; UI labels localized
- **Savings tracking:** Log income events alongside expenses for net cash flow view
- **Trip mode:** Tag expenses to a specific trip or event for isolated reporting
