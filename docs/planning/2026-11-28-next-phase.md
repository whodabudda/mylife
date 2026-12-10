# My Life — Next Phase Planning Notes

*Planning session with Claude, 2026-11-28. High-level only; no code changed.*

Goals for this phase:
1. Tie up loose ends.
2. Pull data from biometric devices (Fitbit, smartwatches, Oura).
3. Let users add entries (and ask questions) through whatever AI assistant they use.
4. Possibly replace or augment the canned regressions with AI-driven analysis, sold à la carte.

---

## 1. Loose ends to fix first

These matter more once data arrives from machines rather than manual entry.

- **`duser_metrics.value` is an integer.** HRV, sleep hours, temperature deviation and weight need decimals. Change to `decimal(10,3)`.
- **Record where each entry came from.** Add `source` (`manual`, `fitbit`, `oura`, `apple_health`, `assistant`) and `external_id`, with a unique index on `[duser_id, metric_id, source, external_id]` so re-syncing the same day doesn't create duplicates.
- **Tidy `config/routes.rb`.** Many custom GET/POST routes overlap `resources :duser_metrics`. Clean up before adding an API namespace.
- **`users` table looks unused** (Devise uses `dusers`). Confirm and drop.
- **Background jobs.** Scheduled syncs need a real Active Job backend. Solid Queue or GoodJob suit a single VM better than Sidekiq + Redis.

## 2. A JSON API (both features depend on it)

```ruby
namespace :api do
  namespace :v1 do
    resources :entries, only: [:create, :index]   # { metric: "weight", value: 182.4, at: "..." }
    resources :metrics, only: [:index]
  end
end
```

- **Auth:** per-user API tokens (an `api_tokens` table: hashed token + a label like "iPhone Shortcut"), not the Devise session.
- **Match metrics by name, not ID.** Case-insensitive lookup plus simple aliases, since voice assistants won't know IDs.

## 3. Wearable data — three ways in

**A. Vendor cloud APIs directly (recommended for Fitbit and Oura)**
- Fitbit Web API and Oura API v2 both use OAuth2. Use `omniauth-oauth2` or the `oauth2` gem.
- `device_connections` table: provider, encrypted access/refresh tokens (Rails `encrypts`), `last_synced_at`.
- Nightly job per connection pulls sleep, resting HR, HRV, steps, readiness and upserts into `duser_metrics`. Oura also offers webhooks.
- Mapping table from provider fields to the user's metrics (e.g. `oura.sleep.total_sleep_duration → "Sleep (hrs)"`). Offer to auto-create metrics on first connect.

**B. Apple Health / Google Health Connect (covers most smartwatches)**
- No cloud API; data lives on the phone.
- Now: an **iOS Shortcut automation** that runs daily, reads Health samples, POSTs to `/api/v1/entries`. Nothing to build on the phone; users import a shared Shortcut.
- Later: a small companion app with HealthKit / Health Connect access.

**C. Aggregator (Terra, Vital/Junction, Thryve)**
- One integration, dozens of devices; per-user cost and data passes through a third party. Only worth it with many users.

**Plan:** A for Oura and Fitbit, B (Shortcut) for Apple Watch.

## 4. Adding entries through an AI assistant

**A. MCP server (highest value)**
- Full walkthrough: [mcp_server.md](mcp_server.md).
- Tools: `list_metrics()`, `log_entry(metric, value, when)`, `get_history(metric, from, to)`.
- Remote MCP endpoint (Streamable HTTP + OAuth). Host inside Rails with the official `mcp` Ruby gem, or as a small separate service calling `/api/v1`.
- Lets assistants both log data *and* answer questions ("how has my sleep trended since I started magnesium?").

**B. Siri / Google Assistant via Shortcuts and Routines**
- "Hey Siri, log to My Life" → Shortcut asks for metric + value (or free text) → POST to the API.

**C. Natural-language endpoint (optional)**
- `POST /api/v1/entries/parse` takes "drank 3 glasses of water at lunch", uses an LLM to extract metric/value/time against the user's metric list, returns a confirmation. Only needed for channels without their own AI (SMS, basic Shortcut).

### Q&A: What is an MCP server?

MCP = **Model Context Protocol**, an open standard (introduced by Anthropic in late 2024, now under the Linux Foundation) for connecting AI assistants to outside tools and data — "USB for AI assistants." An MCP server describes its tools with plain-language descriptions and input schemas. The assistant handles the language understanding (fuzzy wording, relative dates, units) and calls the tools with clean, structured arguments.

### Q&A: How does My Life know which assistant is in use?

It doesn't need to. The assistant connects to My Life, not the other way around:
1. User adds the server URL (e.g. `https://mylife.example.com/mcp`) under their assistant's "Connectors" / "Apps" settings.
2. Assistant sends them through a My Life OAuth login; it receives a token tied to that user.
3. The assistant calls My Life's tools whenever relevant.

The server knows *which user* from the token, and *which assistant* from the client's self-identification / its OAuth client registration. Useful for a "Connected assistants" page with revoke buttons, but no assistant-specific logic is needed.

### Q&A: Does MCP work with most assistants?

- **Strong support:** Claude (web, desktop, mobile), ChatGPT (connectors/apps), Microsoft Copilot, most developer tools and agent frameworks. Google has adopted MCP in its developer tools; consumer Gemini support is growing.
- **Gaps:** some assistants limit custom connectors to certain plans or a "developer mode"; each has its own directory/approval if you want a public listing.
- **Weak spot:** Siri and Alexa. Don't count on Siri calling a custom MCP server today — hence the iOS Shortcut path via plain REST.
- **Lock-in is low:** MCP sits on top of the same API; a future standard would be another thin layer.

| Channel | Path into My Life |
|---|---|
| Claude, ChatGPT, Copilot, Gemini, etc. | MCP server → API |
| "Hey Siri, log to My Life" | iOS Shortcut → REST API |
| Oura / Fitbit | Nightly sync job → vendor cloud APIs |
| Apple Watch / Health | iOS Shortcut automation → REST API |

Everything lands in `duser_metrics` with a `source` tag; charts and reviews don't care where data came from.

## 5. Similar applications (from memory — verify; this market moves fast)

**Closest**
- **Exist.io** — aggregates Fitbit, Oura, Apple Health, Google Fit, calendars, weather; custom tags and mood; correlation insights. Correlation only, no "did this change matter" test.
- **Whoop Journal / Oura Tags** — tag behaviors, see effect on recovery/HRV/sleep. Close to the event + review idea, but locked to one device and vendor-chosen metrics.
- **Bearable** — symptom/mood/medication tracker for chronic conditions; wearable import, custom factors, correlation reports.
- **Guava Health** — wearables + medical records + labs, correlations, AI assistant layer.
- **Gyroscope** — polished life dashboard, AI coach; presentation over analysis.

**Adjacent**
- Apple Health / Google Health Connect / Samsung Health — collectors, weak analysis (data sources, not competitors).
- **Fulcra** — personal-data aggregator aimed at AI assistants, reportedly including MCP. Good reference for the assistant side.
- **Heads Up Health** — clinician/coach oriented.
- **Nomie** — open-source flexible tracker; good reference for manual entry UX.

**Where My Life can stand out**
1. **Testing a change, not just correlating** — "I started X on this date; did Y actually change?" with a real significance result.
2. **Fully user-defined metrics and events.**
3. **Assistant-first entry and Q&A via MCP** — few apps offer this yet.

## 6. AI-driven statistical analysis

### Principle: AI as analyst, R as calculator

LLMs are strong at judgment and explanation, unreliable at arithmetic. The AI chooses the analysis, real code (existing R/Rserve, or Claude's code-execution sandbox) computes it, the AI interprets.

Flow:
1. User asks: "Did cutting caffeine in October help my sleep?"
2. AI inspects available series, event dates, overlapping events (`get_series` etc.).
3. Picks a method suited to the data: before/after with day-of-week adjustment, interrupted time series, change-point detection, lagged effect.
4. Calls R functions to compute.
5. Checks pitfalls, writes a plain-language answer.

Value over canned regressions:
- **Method choice** (seasonality in steps, slow-moving weight, delayed effects).
- **Confounders** ("you also started a new medication that week").
- **Sample-size honesty** ("11 days isn't enough — give it 3 more weeks").
- **Experiment design** ("try alternating weeks").
- **Readable explanations** instead of p-values and coefficients.

Canned regressions stay as the free built-in tier and become tools the AI calls.

### Cost per analysis (Claude API pricing as of Nov 2026, per million tokens)

Opus 5.5: $4 in / $20 out · Sonnet 5.5: $2 / $10 · Haiku 5.5: $0.10 / $0.50

Assuming ~30K tokens in, ~10K out, a few tool-call rounds:

| Model | Rough cost per analysis |
|---|---|
| Opus 5.5 (deepest reasoning) | ~$0.30–$1.00 |
| Sonnet 5.5 (middle ground) | ~$0.15–$0.50 |
| Haiku 5.5 (quick summaries) | ~$0.01–$0.05 |

Ballpark only. Biggest lever: send aggregates via tools, not a year of raw daily values. Prompt caching of fixed instructions reduces input cost further.

### Monetization options

1. **Bring your own AI (zero cost to you)** — users with Claude/ChatGPT connected via MCP run analyses on their own subscription, calling your tools and R functions. Likely the default path.
2. **Credits on demand** — e.g. 10 analyses for $5 via Stripe.
3. **Premium subscription** — monthly allowance plus automatic insights (weekly digest), run in bulk via the Batch API at half price.
4. **Tiered depth** — "Quick look" on Haiku (cheap/included), "Deep analysis" on Opus (credits).

Suggested mix: canned reviews free · BYO assistant free · credits for in-app deep analysis · subscription later if usage justifies it.

### Plan for early

- **Health-claim framing** — "this suggests," "not medical advice," nudge to a doctor when warranted.
- **Privacy** — in-app analysis sends health data to an AI provider; be upfront and opt-in per analysis. Check the provider's current data-use terms and summarize them in the privacy policy.
- **Show the work** — chart, method and numbers beside the narrative, so users see real R output.
- **Multiple-comparison guard** — with many metrics something will look significant by chance; correct for it and say so.

---

## Suggested order of work

1. Schema fixes (decimal `value`, `source`, dedup index) and API tokens.
2. `/api/v1/entries` + iOS Shortcut → Siri entry works quickly.
3. Oura sync, then Fitbit.
4. MCP server, reusing the same API.
5. AI analysis tools on top of existing R functions; BYO-assistant path first, then in-app credits.
6. Natural-language parse endpoint, only if still needed.

## Open questions / next planning steps

- Feature matrix: what's free, what costs credits, what runs through the user's own assistant.
- Web check of current competitors, especially assistant/MCP integration and before/after significance testing.
- Hosting: is the VMware machine reachable from the internet with HTTPS (needed for OAuth callbacks, webhooks, and remote MCP)?
