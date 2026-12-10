# My Life — MCP Server: How It Works End to End

*Planning Q&A with Claude, 2026-12-09. Follows on from [2026-11-28-next-phase.md](2026-11-28-next-phase.md) §4A and [technical_aspects.md](technical_aspects.md) Q3. No code changed.*

The question: what are the steps in creating the My Life MCP server? How does the user grant API permission? How does the agent get and use the credentials, URL and parameters? How does it know what to do with the data it gets back? What happens when a call fails, and how does the user find out?

---

## 0. Who's who

Each step below says who starts the connection and which way data moves.

| Role | In My Life's case |
|---|---|
| **MCP server** | My Life: a new `/mcp` endpoint. It answers requests and never starts them. |
| **MCP client** | The assistant app (Claude, ChatGPT). For remote connectors, the requests come from **the assistant's cloud servers, not from the user's phone or PC**. So My Life must be reachable on the public internet over HTTPS (e.g. `https://whodabudda.com/mcp`). |
| **OAuth authorization server** | Also My Life (Doorkeeper + Devise). It issues and revokes the assistant's tokens. |
| **The model (LLM)** | Decides *which* tool to call and *what to say*. It **never sees** tokens or credentials. The client app handles those. |

---

## 0a. Two connections, two directions (device vendor vs. assistant)

*Added 2026-12-10.* "Giving permission" can mean two unrelated things, and they point in opposite directions. **Neither one needs an assistant (PA).**

```
  Connection 1: device data                  Connection 2: personal assistant
  (My Life is the CLIENT)                    (My Life is the SERVER)

  ┌──────────────────┐                       ┌──────────────────┐
  │ Vendor cloud     │                       │ Assistant (PA)   │
  │ e.g. Dexcom API  │                       │ cloud servers    │
  └────────▲─────────┘                       └────────┬─────────┘
           │ My Life's scheduled job                  │ PA calls tools
           │ pulls readings                           │ (log_entry, get_history)
           │ (vendor token held by My Life)           │ (My Life-issued token)
  ┌────────┴──────────────────────────────────────────▼─────────┐
  │                          My Life                            │
  └─────────────────────────────────────────────────────────────┘
```

| | Connection 1: "Connect Dexcom" | Connection 2: MCP |
|---|---|---|
| Set up where | My Life Settings → button → vendor login → back to My Life | In the assistant app: add My Life's MCP URL → My Life login → approve |
| Who issues the token | The **vendor** (My Life is its OAuth client) | **My Life** (the PA is its OAuth client) |
| Who holds the token | My Life (encrypted) | The PA's client app |
| Who starts each request | My Life's background job | The PA |
| Data direction | Vendor → My Life | PA → My Life (writes), My Life → PA (answers) |
| Needs a PA? | No | Yes: MCP is only for AI clients |

**The ways data gets in, and which need a PA:**

| Path | Who starts it | Direction | PA needed? |
|---|---|---|---|
| Browser upload (Kardia PDF, glucose CSV) | User | Browser → My Life | No |
| Manual entry form | User | Browser → My Life | No |
| Vendor OAuth pull (e.g. Dexcom) | My Life's job | Vendor cloud → My Life | No |
| Health Connect webhook app | Phone app | Phone → My Life (My Life API token) | No |
| MCP | PA | PA → My Life | Yes |

**Where the two connections meet:**
- An MCP tool such as `sync_device("dexcom")` can *ask* My Life to run its pull now. My Life still fetches the data with its own vendor token. The PA only presses the button and never sees vendor credentials.
- If a PA has its own access to the user's health data, it can relay values through `log_entry`. My Life never contacts the vendor in that case. Those entries come in as `source: "assistant"`, not as a verified device import.

**One back end, several front doors:** MCP tools, the phone webhook and the browser upload all call the same internal `/api/v1` / importer layer, so each import rule is written once.

---

## 1. Building it (one-time, developer side)

1. **Choose the tools**, and keep them few and plainly named:
   - `list_metrics()`
   - `log_entry(metric, value, when)`
   - `get_history(metric, from, to)`
   - `get_summary(metric, period)`: averages and departures from the user's own mean, which is the point of My Life.
2. **Describe each tool** in plain language and give it an input schema (JSON Schema), plus an output schema where useful. The descriptions are the model's instruction manual (see §4).
3. **Build the `/mcp` endpoint**: Streamable HTTP, a Rails controller using `ActionController::API`. Every request must carry `Authorization: Bearer <token>`. No cookies, so no CSRF (technical_aspects.md Q3).
4. **Build the OAuth pieces:**
   - Doorkeeper for `/oauth/authorize` and `/oauth/token`, with PKCE required.
   - A protected resource metadata document (RFC 9728). An unauthenticated call to `/mcp` gets a `401` pointing to it, so the assistant can find where to log in.
   - Client registration: assistants register themselves. The current spec prefers a client metadata document URL, with dynamic client registration as the fallback.
   - Tokens bound to the `https://whodabudda.com/mcp` audience (RFC 8707). Reject tokens issued for anything else.
5. **Build the "Connected assistants" page** in Settings: which assistants have access, when each last connected, any last error, and a **Revoke** button.

---

## 2. How the user grants permission (the user starts it, once)

1. In the assistant (e.g. Claude → Settings → Connectors → *Add custom connector*), the user pastes `https://whodabudda.com/mcp`. That URL is the only thing they type.
2. The assistant calls `/mcp` without a token. My Life answers **401** plus the pointer to its metadata. The assistant registers itself and opens **My Life's login page in the user's browser**.
3. The user logs in to My Life as usual (Devise) and sees a consent screen: *"Claude wants to read your metrics and log entries. Allow / Deny"*. The user can pick narrower access here, e.g. read-only. Allow is a normal Rails form, so it's protected by CSRF.
4. My Life redirects the browser back to the assistant with a one-time code. The assistant's servers exchange it, server to server and with PKCE, for:
   - an **access token**, short-lived (e.g. 1 hour)
   - a **refresh token**, longer-lived (e.g. 60 days, renewed on each use)

The user never sees or copies a token. There's nothing to paste into a phone and nothing to store on the PC.

---

## 3. How the credentials are stored and used

- **The assistant's client stores the tokens** (in the assistant's cloud, tied to the user's account). They never go into the model's conversation.
- **My Life stores only a hash** of each token, plus its scopes, expiry and which `duser` it belongs to.
- **When the model decides to call a tool**, e.g. `get_summary(metric: "Resting HR", period: "90d")`:
  1. The client sends it as an HTTP POST to `/mcp` with the Bearer token.
  2. My Life hashes the token, finds the user, and checks the scope (read vs. write).
  3. It runs the query **for that user only** and returns the result.
- **When the access token expires**, the client quietly uses the refresh token to get a new one. The user does nothing.
- **Parameters** come from the model, filled in according to the tool's input schema: it turns "my heart rate this fall" into `from: 2026-09-01`. My Life validates them like any form input and never trusts them blindly.

---

## 4. How the agent knows what to do with the data

The model has no built-in knowledge of My Life. It learns everything from what the server sends it:

1. **At connect time** the client calls `tools/list`. My Life returns each tool's name, description and input/output schema, and the client puts these in the model's context.
2. **The descriptions do the teaching.** For example: *"get_summary: returns the user's mean, standard deviation and recent departures from the mean for one metric. Use this to answer 'has X changed?' questions. Values are in the metric's own unit, given in `unit`."*
3. **The results come back as structured JSON plus a short text version**, e.g. `{metric: "Resting HR", unit: "bpm", mean: 58, recent_mean: 63, change_pct: 8.6, significant: true, n: 41}`. The model reads it, explains it in plain language, and can chain calls (e.g. `list_metrics` first to get the exact metric name).
4. **Design rules:**
   - Return **summaries, not thousands of raw rows**. This also keeps costs down (next-phase §5).
   - Always include **units and labels**.
   - Let My Life's R/Rserve code do the arithmetic and the significance test; the model interprets the result.
   - Say in the descriptions what the data is *not*: "not a medical assessment".

---

## 5. When an API call fails, and how the user finds out

| Failure | What happens | What the user sees |
|---|---|---|
| **Access token expired** | The client refreshes it automatically | Nothing |
| **Refresh failed** (revoked in Settings, expired from disuse, My Life reset its keys) | My Life returns `401`. The client marks the connector disconnected. | The assistant says the connector needs reconnecting and offers the same one-click login and Allow flow. The Settings page shows "Disconnected". |
| **Not permitted** (e.g. `log_entry` with a read-only grant) | My Life returns `403` / insufficient scope | The model says it lacks permission and suggests reconnecting with write access |
| **Bad input or no data** (unknown metric, bad date, empty range) | My Life returns a **tool error**: a normal response marked `isError: true` with a readable message, e.g. *"No metric named 'BP'. Available: BP systolic, BP diastolic."* | The model reads the message, usually corrects itself and retries. Otherwise it tells the user in plain words. So write error messages for the model, not as stack traces. |
| **My Life down or timing out** | The request fails at the HTTP or protocol level | The assistant shows that the tool or connector failed. The model can say "I couldn't reach My Life right now". |
| **Write actions** (`log_entry`) | Assistants normally ask the user to approve tool calls, at least the first time or for writes | An approval prompt before anything is written. My Life returns the saved entry so the model can confirm "Logged 182.4 lb at 8:05". |

**On My Life's side:** log every MCP call (user, tool, status, duration), and show the last error and time on the "Connected assistants" page. If tool errors suddenly increase, that's a signal for the developer to look. The user doesn't need to.

---

## 6. Timing

Because MCP requests come from the assistant's cloud (§0), MCP can't be tested in the local Docker harness (`10.0.0.72`) without a temporary public HTTPS tunnel. It belongs with the A2 / whodabudda.com deployment phase. The MCP spec changed several times during 2025–2026, so check the current version and Doorkeeper's support for it before building.
