# My Life — Technical Aspects: Authentication for Devices and Assistants

*Planning Q&A with Claude, 2026-11-30. Follows on from [2026-11-28-next-phase.md](2026-11-28-next-phase.md). No code changed.*

---

## Q1. OAuth access tokens are short-lived. How does data transfer from devices authenticate, and does the user need to be involved every time?

**Short answer:** the user signs in once per device connection. After that, syncs run in the background with no user involvement, unless something breaks the connection.

### Fitbit and Oura (vendor OAuth, next-phase §3A)

When the user clicks "Connect Oura" (or Fitbit), they:
1. Get sent to the vendor's site, sign in there, and approve the scopes requested (sleep, heart rate, activity).
2. Get redirected back to My Life. The server swaps the authorization code for two tokens:
   - **Access token**: short-lived (Fitbit's last about 8 hours; Oura's longer). Used on every API call.
   - **Refresh token**: long-lived. Its only use is getting a new access token.

Both are stored encrypted in `device_connections`. The nightly job does this per connection:

```
if access token expired (or close to it):
    POST refresh_token → vendor → new access token (+ usually a new refresh token)
    save both
pull yesterday's data → upsert into duser_metrics
```

The user never sees this. The short access-token life only limits how long a stolen token is useful; it doesn't mean anyone signs in again.

**When the user does have to step in:**
- They revoke access from the Fitbit or Oura app or website.
- They change their vendor password (some providers revoke tokens then).
- The refresh token goes unused too long (e.g. the sync job is down for a long stretch).
- The vendor changes its auth system. Fitbit is moving to Google accounts — check the current state of the Fitbit Web API before building that part.
- **Self-inflicted:** Fitbit refresh tokens are single-use. If two jobs refresh the same connection at once, one invalidates the other's token and the connection breaks. Lock the row while refreshing (`connection.with_lock { ... }`) and save the new refresh token before doing anything else.

On `invalid_grant`, mark the connection "needs reconnect", stop retrying, and email or show a banner: "Your Oura connection expired, click to reconnect." Reconnecting is the same one-click flow as the first time.

### Apple Watch / Health (iOS Shortcut, next-phase §3B)

No OAuth. The Shortcut uses one of My Life's own `api_tokens`, which the user creates on a settings page and pastes into the Shortcut once during setup. Those tokens are typically good until revoked, so nothing to refresh.

The friction comes from iOS, not authentication:
- Health data can't be read while the phone is locked, so a 3 a.m. automation may fail. Schedule it when the phone is likely in use, e.g. 8 a.m.
- Personal automations must be set to "Run Immediately" (iOS 17+), or iOS asks each time.

### Assistants via MCP (next-phase §4A)

Roles flip: My Life is the OAuth server; Claude or ChatGPT is the client holding the tokens. The user approves once when adding the connector. The assistant refreshes tokens itself, using lifetimes My Life chooses (common: 1-hour access token, 30–90-day sliding refresh token). The "Connected assistants" page with revoke buttons is how users end that access.

| Source | User involved | Token My Life stores |
|---|---|---|
| Oura / Fitbit | Once to connect; again only if revoked or broken | Vendor refresh token (encrypted) |
| Apple Health Shortcut | Once to set up | None (the phone holds the API token) |
| AI assistant (MCP) | Once to approve | Its own issued tokens (hashed), refreshed by the assistant |

---

## Q2. While the user is on the Oura/Fitbit sign-in site, how does the authorization code get back to My Life?

The vendor sends the user's **browser** to a URL on My Life with the code in the query string. The vendor never contacts My Life directly at this step; the browser carries the code back.

**1. My Life sends the browser to the vendor.** Clicking "Connect Oura" returns a redirect like:

```
https://cloud.ouraring.com/oauth/authorize
  ?client_id=YOUR_APP_ID
  &redirect_uri=https://mylife.example.com/auth/oura/callback
  &response_type=code
  &scope=daily heartrate personal
  &state=k3J9xQ...   ← random value stored in the user's session
```

**2. The user signs in and approves on Oura's site.** My Life never sees the Oura password.

**3. Oura redirects the browser back** (HTTP 302) to the `redirect_uri`:

```
https://mylife.example.com/auth/oura/callback?code=AbC123...&state=k3J9xQ...
```

My Life receives the code as a normal GET from the user's own browser, still logged in to My Life.

**4. My Life exchanges the code, server to server.** The callback controller:
- checks `state` matches the session value (blocks forged callbacks / CSRF);
- POSTs the `code` plus the **client secret** directly to Oura's token endpoint;
- saves the returned access and refresh tokens in `device_connections` for the logged-in `duser`.

### Why it's split this way

The code passes through the browser, which can't keep secrets (history, logs). So the code is:
- **single-use and short-lived** (seconds to minutes),
- **worthless without the client secret**, which only the server has.

The tokens themselves never pass through the browser.

### Implications

- **Register the callback URL** with each vendor's developer console. Redirects only go to pre-registered URLs, exact match.
- **Callback must be HTTPS and reachable from the user's browser.** It doesn't strictly need to be reachable from Oura's servers — but webhooks do. (Ties to the hosting open question.)
- **`omniauth-oauth2` handles steps 1, 3 and 4**, including the `state` check. Mainly write the callback action that saves tokens.
- **Use PKCE if the vendor supports it.** An intercepted code is then useless on its own.

---

## Q3. Rails includes CSRF tokens masked with a one-time pad. Does MCP use them, or a different credential?

It's bypassed. Rails' masked CSRF token protects cookie-based browser sessions. MCP requests don't use cookies; they carry a bearer token.

### Why CSRF doesn't apply

CSRF exists because browsers attach cookies automatically: a malicious page can submit a form to `mylife.example.com` and the browser sends the session cookie with it. The authenticity token (masked per render so it can't be extracted via BREACH-style compression attacks) proves the form came from a page My Life rendered.

An MCP client is a server-side program, not a browser tab. Every request carries:

```
POST /mcp
Authorization: Bearer eyJhbGciOi...
```

Browsers never add an `Authorization` header on their own, so a malicious site can't make the user's browser send one. That's why `ActionController::API` omits forgery protection. For `/mcp` and `/api/v1`, use that base class (or `skip_forgery_protection`) and authenticate every request from the token.

### Where CSRF still matters: the one-time approval

The MCP flow has one browser step, when the user connects the assistant:

1. The assistant opens `mylife.example.com/oauth/authorize?...` in the user's browser.
2. The user logs in to My Life (Devise, cookies, CSRF as usual).
3. My Life shows "Claude wants to read and log your metrics. **Allow / Deny**."
4. Allow submits a **normal Rails form with the authenticity token**, so a malicious site can't silently approve access.
5. My Life redirects back to the assistant with a code; the assistant exchanges it for tokens.

This is the Q2 flow with roles swapped: My Life is the authorization server, the assistant is the client.

### What the MCP auth spec requires instead

MCP builds on OAuth 2.1:

- **PKCE required.** Proves the code exchange comes from whoever started the flow.
- **Protected resource metadata** (RFC 9728). `/mcp` answers unauthenticated requests with `401` plus a header pointing to the auth server's metadata, so the assistant discovers where to log in.
- **Client registration.** Assistants aren't pre-registered, so they register themselves via dynamic client registration or a client metadata document URL, depending on spec version targeted.
- **Audience binding** (resource indicators, RFC 8707). Tokens are issued for `https://mylife.example.com/mcp` specifically; reject tokens issued for anything else.

### For Rails

- **Doorkeeper** gem as the OAuth authorization server: issues, refreshes and revokes tokens, serves the consent page (Devise + CSRF). Check its coverage of the newer MCP pieces (metadata endpoints, dynamic registration); some may need to be added by hand.
- The `/mcp` controller inherits from `ActionController::API`, reads the bearer token, looks up its hash, checks expiry and audience, sets `current_duser`. No session, no cookies, no CSRF.

**Caveat:** if `/mcp` ever accepted the Devise session cookie as a fallback, CSRF would matter again. Keep `/mcp` token-only.

---

**See also:** [mcp_server.md](mcp_server.md) — end-to-end walkthrough of the MCP server: permissions, credential use, tool descriptions, and failure handling.
