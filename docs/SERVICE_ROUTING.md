# Service routing and login recovery

[简体中文](zh-CN/SERVICE_ROUTING.md) · [Home](../README.md)

A stored login credential does not prove that its authentication or refresh request can reach the service. If changing a proxy restores access, investigate routing and service responses before clearing credentials. A generic latency test or a provider `[AI]` node label is only a signal; neither guarantees login, streaming or future availability.

Inspect the current policy group and its selected route in the dashboard. Preserve a working manual choice. Check login, chat, static assets and file domains together: different service groups can select different exits. The existing `HEAL_ROLE_ROUTE_GROUP_MATCH_REGEX` and `HEAL_ROLE_ROUTE_TARGET_REGEX` controls choose existing group candidates; they do not rewrite membership or enable the separate semantic service-health path described below.

## Review a device, subscription or regional change

Open the full source launcher on your computer and press **A**. Use Python 3.9 or newer with its standard library. Independent client proxies retain their settings and priority. Distinguish requests handled by a client proxy from requests sent through the gateway when checking results.

1. **4 · Inspect** reads the current service rules, availability hints and members via a previously verified SSH target such as `user@router`. Frontend, API and asset routes can differ. Resolve conflicting stored and active rules, opaque rule order or existing `Edge-*` ownership before changing anything. Options 2 and 5 work without a router.
2. **2 · Preferences** accepts `keep` or an ordered list of region codes such as `SG,JP`. Services with an independent regional catalog also accept `recommend` and use it when no preferences exist. Other profiles and omitted entries in an existing file default to `keep`. Enter retains the current value. Type `SAVE` to write locally.
3. **5 · Review online** compares each official source below. Check additions and removals before typing `SAVE` for that service. Only covered regions are compared. Fetch or format failures preserve the review date. Future dates and records older than 90 days suspend recommendations. Missing, unlisted or unrecognized choices cannot authorize another region.
4. **1 · Review and apply** resolves current groups and nodes again. Matching routes take priority, followed by same-region groups and individual nodes. Mixed, cyclic, unrecognized and unavailable candidates are excluded. Latency only contributes to ranking. Check the target and exact domain list for one service, then type `APPLY` or cancel with any other input. **3** or **0** returns, **H** shows paths and **L** switches languages.
5. **6 · Restore** previews one previous generation of managed rules and requires confirmation. Missing targets or externally edited rules block restoration. After interruption inspect with 4 first. If you see `recovery_required`, review the retained router files before retrying.
6. **7 · Remove an override** releases one service back to the rules below it after `APPLY`. Choosing `keep` skips route changes. It does not save a snapshot. Before switching rule managers, release all portable overrides.

To move computers, copy only `~/.config/home-edge-bootstrap/routes.json` under the new user's home directory. It overrides optional site preferences. Example: `{"version":1,"services":{"openai":"recommend","anthropic":["SG","JP"],"gemini":"keep","antigravity":"keep"}}`. No subscription credentials, device state or node names are needed. On a replacement router, first install the supported runtime and verify SSH identity. After changing a subscription, use 4 and 1 again. Missing eligible targets leave routes unchanged. No background process reapplies these preferences. The separate automatic subscription merger refuses to remove a directly referenced node or empty an existing URL-test or fallback group.

From the project root, the following commands are read-only. Use `python` on Windows if needed. Add `--review` or `--restore` for interactive confirmation. Explicit files can be passed with `--preferences FILE` and `--catalog FILE`.

```sh
python3 -B scripts/service-routes.py --router user@router
python3 -B scripts/service-routes.py --check-regions
```

Sources are [OpenAI](https://help.openai.com/en/articles/7947663-chatgpt-and-openai-api-supported-countries-and-territories), [Anthropic](https://www.anthropic.com/legal/supported-regions) and [Gemini web](https://support.google.com/gemini/answer/13575153?hl=en). The catalog covers a subset of regions in `config/service-regions.json`. For each service the more recently reviewed row wins, with local `regions.json` taking precedence on ties. Names and flags are hints. Actual location, product, account eligibility and provider terms still apply. Verify sign-in and a complete reply yourself. The tool never reads browser sessions or sends messages.

The current write adapter needs an existing project installation on Merlin with ShellCrash, a rule-mode core, native validation, controller access, jq and OpenSSL. It supports plain block rule sequences. It maintains a leading domain block, preserving system proxy settings, existing selectors and unrelated domains. Gemini includes specific frontend and backend hosts without taking over shared Google sign-in. Claude includes `claudeusercontent.com`. These overrides take precedence over lower rules. Keep a recovery channel available as hot reload may briefly affect connections. Changed snapshots block writes. Failed verification triggers a rollback attempt. The separate service groups and probes below are opt-in. Use one manager per service.

### When the website works but the desktop client cannot sign in or load models

**A → 4** compares the first applicable active and stored routes. Antigravity has its own seven exact hosts. A healthy Gemini web page says little about the desktop app's account or model requests. The [vendor network guide](https://antigravity.google/docs/business/networking/) describes the broader service. This profile covers a tested subset. An EOF can occur before the server returns an HTTP response.

| Stage | Hosts in check order |
|---|---|
| Account and plan | `oauth2.googleapis.com`, `www.googleapis.com`, `businessaicode.googleapis.com` |
| Model list and communication | `daily-cloudcode-pa.googleapis.com`, `cloudcode-pa.googleapis.com`, `aicode.googleapis.com`, `jetski-webchannel.googleapis.com` |

1. Compare gateway and independent proxy paths without signing out. Use [the optional watch example](../config/service-watch.antigravity.example.json) with the proxy under test. Run `yamlbridge service-watch config/service-watch.antigravity.example.json client-check.json` with a fresh output path. These checks report anonymous HTTPS reachability only. To add both rows to an existing watch, merge reviewed rows and stay within the request and timeout limits below. The two example files together use 13 requests and fit at six seconds per request.
2. To request a proposal, select **A → 2** and enter your own ordered codes for Antigravity. The product has no independent region list in this catalog. Its support remains unknown. **A → 5** does not import Gemini's list for it. Inspect **A → 1** before confirming. The shared OAuth and `www.googleapis.com` endpoints can also affect other applications and devices. The profile leaves Google Search, Play and the general `googleapis.com` suffix alone.
3. Check account details, the model list and a full reply with **A → C**. A healthy active path through an aligned single-region group can be retained when an idle member is down. New candidates still require all members to be available. A matching external override stays under its existing owner. This profile adds no automatic switching or new scheduled work.

### Check the routes that will survive a restart

Use **A → 4** to record first matches and selections. The frontend, message backend and static resources can intentionally use different groups. Review a stored rule mismatch before restarting, even with `keep`. The menu compares the first recognizable stored domain or suffix match for each checked endpoint with its active rule. This includes separate API and sign-in hosts. An exact domain rule alone does not cover its subdomains. Boot behavior needs separate verification.

ShellCrash 1.9.4 recognizes groups starting with `- name:` or `- {name:`. Older independent groups could start with `include-all`. The startup merge then misindents the group and validation can discard all custom rules. Back up rules, groups, health configuration and saved selections. If present, check the failing line of `error.yaml` on the device. Keep the file private because it can contain credentials.

Refresh the router parser. To retain independent groups, explicitly reconfigure the affected service. Setup simulates the merge and rejects changed membership before writing. To preserve native routing, first rehearse removal of just the obsolete service block, paired groups and stale binding in an isolated copy. Preserve unrelated entries and each domain's original target. Check native validation, rule order, defaults and saved selections. Repeat the comparison after the next real restart and verify a signed-in exchange.

## Check active routes without taking over selectors

**View results.** In the guide, **A → 4** shows current routes and observations from the last 30 minutes. **A → 8** runs anonymous HTTPS GETs through the configured proxy and displays that run directly. It works without a controller connection or local preference files. Checks use no browser session, send no conversations and leave routes and independent client proxy priorities intact. A client’s path can differ from the router’s.

**Manual acceptance.** Choose **A → C** and identify your path as gateway, independent proxy or unknown. Send a harmless message yourself from each signed-in client. Enter Y for a full reply, N for failure or press Enter to skip. The path is self-reported. Results stay in the terminal. No account access, storage, uploads or routing changes occur. Any failure sets status 1. Cancelling or skipping all preserves the previous status. Compare failures with 4 and 8 and verify the frontend, login and messaging hosts separately.

**Upgrade.** Existing Merlin installations should refresh project scripts, scheduler wrapper and matching tools together. A tools-only update leaves the wrapper unchanged. The service and subscription installers require both `service-watch` and `route-quality` before replacing the shared helper. Preserve subscriptions, manual choices and one current rollback copy.

**Enable checks.** Use the matching `yamlbridge` and `service-health.sh` from a trusted build. Review `config/service-watch.example.json` from the repository root. Set `proxy_url` to your local or private HTTP/S proxy. The example port is illustrative. On any host with the matching binary, run once with a new output file.

```sh
yamlbridge service-watch config/service-watch.example.json watch-result.json
```

On a deployed Merlin adapter, save the reviewed file with owner-only access at `/jffs/home-edge-bootstrap-state/service-watch.json` on the router. Back up and inspect any existing file first. Run `sh /jffs/scripts/home-edge-service-health.sh --watch` once and use `--watch-status` to inspect it. The existing self-heal schedule checks whether at least 600 seconds have elapsed. No new daemon is required. Reports live only in `/tmp/home-edge-service-health/watch.json`. A changed definition invalidates the old result. Move the watch configuration aside to disable observation while leaving independent repair registrations intact. On a new device confirm the endpoint, targets and schedule again.

A failed scheduled check returns a nonzero status and records the configuration digest in `watch.failed` beside the report. **A → 4** hides the previous result for that definition. Retry with **A → 8**. A successful check clears the matching failure. An independent repair registration still runs on its own schedule. The cron wrapper preserves the primary self-heal error when both tasks fail.

**Extend coverage.** `gemini`, `openai` and `anthropic` have built-in frontend classifiers. For another service add `{"name":"other","host":"app.example.org","dependencies":["api.example.org"]}` and substitute confirmed public DNS names. Custom checks use the HTTPS root path without following redirects. The proxy resolves names, so use trusted definitions only. Limits are eight services, three dependencies each, 16 requests overall, 1–15 seconds per request and a 90-second total budget.

**Read the evidence.** `frontend_available` recognizes the entry page only. `region_denied` indicates explicit refusal. `transport_failed` indicates an incomplete connection to the destination. A proxy CONNECT failure with 502, 503 or 504 reports `proxy_gateway_error`. Proxy authentication, policy denial and rate limits remain `unknown` and cannot trigger switching. Login, challenge, rate limits and ambiguous pages remain `unknown`. Dependencies and custom services have transport scope only. A root-path 404 can be `http_response` without proving the messaging API works. Dependencies appear in configuration order. Explicit refusals, transport failures and server errors flag `needs_attention`. Verify signed-in conversations separately.

`--status-env` describes the configured checks in `service_health_scope`. Built-in entry checks use `frontend_only`, custom hosts alone use `transport_only`, and combinations including frontend checks and dependencies use `mixed`. None verifies a signed-in exchange.

**Repair authority.** A shared proxy cannot establish named egress. Watch results never trigger switching, advance repair counters or change other services. The independent control adapter below separately checks ownership, authorization, repeated failures, candidates and rollback. Adding automatic repair for another product requires service-specific evidence and egress verification. A new name cannot inherit another service’s authority.

## Observe through an existing standard proxy

The current host-native `yamlbridge` also has a product-neutral protocol observation adapter. It
uses an existing HTTP/S proxy on an explicit loopback/private IP, without a controller, named node,
core executable, runtime config or router installation. Save a request such as:

```json
{"adapter":"http-proxy-observe","profile":"gemini","proxy_url":"http://127.0.0.1:7890","timeout_sec":15}
```

Run `yamlbridge service-probe request.json report-new.json` (PowerShell:
`.\yamlbridge.exe service-probe request.json report-new.json`) with a current binary built for that
host OS. The report must be a new file. Profiles are `gemini`, `openai` and `anthropic`; the endpoint
must be a literal local/private IP with an explicit port, without URL credentials, query or a custom
path. HTTP/S proxy transport is supported; this adapter does not add SOCKS or client control.

The result is `route_binding=proxy_endpoint_only`, `egress_bound=false`,
`verification_scope=frontend_only` and `account_verified=false`. Even an explicit region rejection
observed there cannot authorize named-node failover: the proxy's effective outbound is unproven and
the adapter has no selection/recovery API. Missing control capabilities stay observation-only;
unknown evidence stays unknown. No runtime replacement or client product is required.

Both this observer and the runtime driver call the same pure `internal/healthpolicy` decision
package. The observer supplies fixed observe mode and observation-only capabilities; its
`policy_action`/`policy_reason` expose that decision, with `egress_unbound` retaining the named-route
evidence gap. Sharing the policy grants no control capability. See the [architecture boundary](ARCHITECTURE.md#product-neutral-service-health-decisions-and-concrete-adapters).

## Current Merlin/Mihomo routing adapter

For the implemented Merlin/ShellCrash reference adapter, the following is a **router SSH terminal** command, after the project helper has been deployed. Replace the group placeholder with the exact existing group confirmed in your dashboard:

```sh
HOME_EDGE_SERVICE_PROFILE=openai \
HOME_EDGE_SERVICE_GROUP='YOUR_EXISTING_SERVICE_GROUP' \
sh /jffs/scripts/home-edge-configure-service-rules.sh
```

This plans a bounded dependency profile. Exact OpenAI/ChatGPT keyword rules participate in group discovery; conflicting dependency and keyword groups require an explicit group. The profile includes service domains such as `openai.com`, `chatgpt.com`, `oaistatic.com`, `oaiusercontent.com`, and exact shared dependency hosts, including `frontend-apps-multi-region.workos.com`.

Setting `HOME_EDGE_SERVICE_RULES_ACTION=apply` writes the persistent ShellCrash overlay and recovery state. It reports `runtime_reload_state=pending`: the running core has not thereby adopted the overlay. An ordinary Mihomo `PUT /configs {}` rereads its bound config and does not run ShellCrash's overlay synthesis. Arrange a separately validated synthesis or rule-only hot application; check the generated configuration, saved/current selections and recovery before reloading. A ShellCrash restart may interrupt traffic and later restore saved choices.

Verify the current controller `/rules`, new connection chains, and the persistent profile independently. Existing connections may keep their original route. Preserve the working node, runtime/core and unrelated configuration; do not replay an old selection snapshot over a later user choice. `status` checks persistent markers and explicitly reports `not_checked` for runtime activation. A routing correction alone does not prove the original OAuth failure's complete cause.

## Semantic service health in the current source

The current source adds an optional service-specific setup and health path for the Merlin/ShellCrash adapter. This describes implemented source behavior, not an assertion that an existing release package or router already contains or runs these helpers. The earlier `configure-service-rules` command remains a bounded overlay-only tool; the new setup below separately validates and applies its managed runtime, overlays and registration with recovery receipts.

Available profiles are listed below. The default `SERVICE_HEALTH_PROFILES=gemini` selects Google/Gemini only; other vendors' existing rules and choices are preserved. Select additional profiles explicitly, with a separately verified current seed for each rather than assuming they use the same route.

| Profile | User-facing selector | Private automatic selector |
|---|---|---|
| Gemini / selected Google endpoints | `Edge-gemini` | `Edge-gemini-Auto` |
| OpenAI / ChatGPT | `Edge-openai` | `Edge-openai-Auto` |
| Anthropic / Claude | `Edge-anthropic` | `Edge-anthropic-Auto` |

These are separate policies, so a Gemini failure does not authorize changing an OpenAI, Anthropic or unrelated selector. The Gemini profile uses exact service endpoints rather than all Google traffic; its shared `accounts.google.com` rule also affects Google sign-in. Its frontend probe does not verify the Gemini API, AI Studio or Antigravity. Existing selector values are checked and preserved during setup. Ambiguous seed discovery stops instead of assigning one common route to every vendor; a deliberate common seed override is a separate operator choice.

The Gemini profile includes its web backend, `geminiweb-pa.clients6.google.com`, so the page and that backend use the same dedicated route. Setup can migrate the complete known six-rule legacy block to the seven-rule profile; edited or incomplete blocks are refused. Other `clients6.google.com` services are not included merely because they share that suffix.

On 2026-11-17, one reference-site browser successfully generated replies with the local proxy client stopped after this backend alignment. Router flow observations confirmed that the page and web backend used the dedicated route. This is one manual client acceptance result; anonymous probes still returned `authentication_required`, and automated account/generation checks remain unimplemented.

To install the extended parser without enabling subscription automation, use the host entry from any working directory. Current project helpers must already be deployed; missing helpers stop with instructions to deploy/refresh that layer first. The host needs SSH/SCP and Go for module verification, tests and a static Linux build for the detected arm64/amd64 router. It does not install Go or download a prebuilt helper automatically:

```sh
sh /path/to/project/scripts/enable-service-health.sh USER@ROUTER
APPLY=1 sh /path/to/project/scripts/enable-service-health.sh USER@ROUTER
```

```powershell
& 'C:\path\to\project\scripts\enable-service-health.ps1' -Router USER@ROUTER
& 'C:\path\to\project\scripts\enable-service-health.ps1' -Router USER@ROUTER -Apply
```

The first command is PLAN: private staging and native verification, without installing protected tools or configuration. Explicit APPLY installs the verified compressed parser and raw SHA256, keeps one owned previous tools generation, then configures only Google/Gemini auto mode. SSH uses strict existing-host trust by default and honors `SSH_OPTS` (PowerShell also accepts `-SshOptions`). An operator-supplied raw binary plus expected digest can replace the Go build: `SERVICE_HEALTH_PREBUILT` and `SERVICE_HEALTH_PREBUILT_SHA256`, or PowerShell `-PrebuiltBinary` and `-ExpectedSha256`. Native hash/capability checks still apply. Unknown remote outcomes retain the private stage for inspection; a failed configuration step retains its recovery receipt and tools backup rather than claiming completion.

Run the following in a **router SSH terminal only after these source helpers and the compiled bridge have been deployed**:

```sh
sh /jffs/scripts/home-edge-configure-service-health.sh --plan
```

Defaults are `SERVICE_HEALTH_GOOGLE_MODE=manual`, `SERVICE_HEALTH_OPENAI_MODE=manual`, `SERVICE_HEALTH_ANTHROPIC_MODE=manual`, and `SERVICE_HEALTH_MODE=observe`. Planning validates the candidate without applying it. To apply that reviewed manual/observe setup:

```sh
SERVICE_HEALTH_CONFIRM=APPLY \
sh /jffs/scripts/home-edge-configure-service-health.sh --apply
```

Enabling Google/Gemini automation requires **both** its outer selector's automatic mode and the health engine's write mode. Preview and apply the same explicit choices:

These mode choices alone are insufficient: the supported loaded-definition binding described below
must also remain valid, otherwise the driver observes only and makes no automatic selection.

```sh
SERVICE_HEALTH_GOOGLE_MODE=auto SERVICE_HEALTH_MODE=auto \
sh /jffs/scripts/home-edge-configure-service-health.sh --plan

SERVICE_HEALTH_GOOGLE_MODE=auto SERVICE_HEALTH_MODE=auto \
SERVICE_HEALTH_CONFIRM=APPLY \
sh /jffs/scripts/home-edge-configure-service-health.sh --apply
```

OpenAI and Anthropic are not selected in this example, so their existing routing is preserved. Their profile selection and mode variables are separate opt-ins. Selecting a concrete node in any outer `Edge-*` selector holds that service manually, even with the health engine in auto mode. Selecting its matching `Edge-*-Auto` branch allows the registered automation to act within that private group. A later user selection or membership/configuration change cancels the prepared action; an old snapshot is not replayed over it. Review the setup receipt and loaded rules independently; a plan, source update or successful file write is not deployment or service acceptance.

```sh
sh /jffs/scripts/home-edge-service-health.sh --check
sh /jffs/scripts/home-edge-service-health.sh --run
sh /jffs/scripts/home-edge-service-health.sh --status
```

`--check` observes and writes a report without switching production selectors. `--run` respects the registered observe/auto mode and each service's manual hold; it does not grant write permission itself. `--status` shows the last report, not a fresh probe. Scheduled checks reuse the existing self-heal cron lifecycle, with a default 600-second interval and no new daemon. Defaults require three consecutive eligible failures, a 1,800-second cooldown and a shared hourly write budget of two, including a reserved rollback write; at most three alternative concrete candidates are tested per service run. These limits do not guarantee two successful repairs per hour.

`SERVICE_HEALTH_PROFILES` selects one or more profiles. A selected service reuses its existing `Edge-*` route when available. Otherwise, use its own `SERVICE_HEALTH_GEMINI_SEED_GROUP`, `SERVICE_HEALTH_OPENAI_SEED_GROUP` or `SERVICE_HEALTH_ANTHROPIC_SEED_GROUP` if discovery is ambiguous. `SERVICE_HEALTH_SEED_GROUP` deliberately overrides the common seed; do not use it to accidentally move unrelated vendors to the same exit.

For later helper maintenance, `TOOLS_ONLY=1 APPLY=1 sh scripts/enable-service-health.sh USER@ROUTER` or PowerShell `-ToolsOnly -Apply` updates verified tools without provisioning/reloading service routes or changing manual selections. Remove APPLY to preview that same scope.

## Probe evidence and compatibility limits

The `mihomo-isolated` adapter is the default for legacy core/config/node probe requests. Each candidate gets an isolated, short-lived copy of the existing Linux core with a private directory and authenticated loopback listener bound to that concrete outbound. This is a Mihomo capability, not a universal proxy-control contract. Probing does not cycle production selectors, refresh subscriptions, share the production cache/controller, start TUN/DNS listeners or change firewall rules. Only supported inline nodes or existing provider-cache nodes and resolvable dialer dependencies are copied. Unknown dependencies fail closed. The preceding `http-proxy-observe` adapter does not launch a core and supplies no named-egress or automatic-control evidence.

The adapter must verify router-originated bypass before attributing a result to a candidate. The current reference check requires the existing nonzero runtime routing mark, no nftables executable, and empty accepting IPv4 `nat`/`mangle` OUTPUT chains. With source IPv6 enabled it also checks the corresponding IPv6 OUTPUT chains, then supplies the verified dual-stack prerequisite. The backend preserves source IPv6 choices; absent or inconsistent mark/IPv6 evidence returns unknown instead of disabling IPv6 or trying new firewall marks. Other interception topologies require a verified adapter.

Automatic control also requires a private receipt at `loaded_binding_file`. Release pins identify the files distributed with the project. Runtime eligibility depends on observed capabilities.

1. PLAN calls `service-bind-check` to read controller identity and version, rule mode, `GET /configs`, inline instance IDs, source and core. A passing check grants no write authority.
2. Only authorized APPLY can call `service-bind-reload`. The driver checks the preflight digest again before a write, then verifies fresh instances, settings and existing manual selections. Instance IDs establish continuity only.
3. Missing capabilities allow observation only. Invalid requests or untrusted inputs stop the operation. Missing or changed bindings yield `loaded_definition_unverified` or `loaded_definition_changed` and observe-only/unknown. A restart or external reload requires an explicitly controlled rebind even if names and files match.

`proxy-providers` remain ineligible. Static-target and ownership checks apply to `rule-providers`. Generic observers have no selection authority and need no binding. Updating tools does not upgrade the core, verify signed-in conversations or enable automatic repair.

The probe performs a bounded TLS-verified GET and examines the response body. A clear Gemini country rejection can therefore be `region_denied` even with HTTP 200. A request with no response or a proxy gateway failure can be `transport_failed`. Cancelled work, oversized/incomplete bodies, authentication, browser challenges, HTTP 429, generic policy errors and unrecognized pages stay unknown and do not initiate failover. Unknown breaks the consecutive failure sequence. An eligible repeated failure still requires an independently positive candidate before any switch; post-switch verification and ownership checks bound rollback/recovery, and unresolved writes retain pending state.

Reports declare `verification_scope=frontend_only`. `frontend_available` means a bounded recognized entry structure in the response; it does not prove JavaScript execution, CSS/browser rendering, account eligibility, a successful login, model generation or streaming. Matching entry/rejection markers alongside template, hidden, aria-hidden or inline visibility structures conservatively return unknown; the helper does not implement a browser or a complete CSS visibility model. `account_verified` remains false. Website changes can make the conservative classifier return unknown. Test actual signed-in use on the intended client separately. FlClash and other local clients are not modified: their proxy/TUN/DNS routes can take priority before traffic reaches the router, so router probe evidence does not establish the client's effective route.

FlClash is an example of that priority relationship, not a required product. Protocol fixtures,
pure-policy fixtures and scoped native observations establish different facts; none proves another
router kit is implemented or that every OS/client/runtime combination has passed real-client
acceptance. An observation-capable interface without a safe control adapter remains observation-only.

The default anonymous Gemini probe (`/app?hl=en`) does **not** establish detection of a signed-in account's region rejection. A failing signed-in route and a working route can both return HTTP 200 sign-in pages anonymously, leaving both unknown; switching to the root page is not a verified solution. The explicit visible Chinese rejection `Gemini 目前不支持你所在的地区。敬请期待！` is recognized if returned, but a fixture does not prove the anonymous endpoint will expose it. Hidden JavaScript capability flags or a location-only RPC do not count as frontend or account success. Covering an authentication-dependent failure requires a separately configured and authorized authenticated canary with its own credential, scope and maintenance controls; that canary is not implemented here, and these helpers do not capture browser cookies.

## Main route quality

A low round-trip time can hide dropped connections or a slow download. When quality checks are
active, `scripts/self-heal.sh` manages **one main selector**. It uses the existing schedule and
starts a temporary private listener only for a sample. Testing a candidate never changes the
household selection. Independent client proxies, app-specific selectors, provider URL tests and
the service-health registrations above retain their own controls.

### Choose the evidence

Set `HEAL_QUALITY_MODE` in the site's `policy.local`. The reference adapter supports these modes.

| Mode | Behavior |
| --- | --- |
| `auto` (default) | Use isolated measurements with a capable helper. An unconfigured installation with no helper or a recognized older one logs `scope=reachability_only` and retains legacy recovery. |
| `required` | Hold the current selection if the helper, route binding, local runtime, bypass check or measurement is unavailable. Use this when latency-only recovery is unacceptable. |
| `off` | Explicitly restore legacy reachability and delay ranking. A quality profile and its pins do not apply in this mode. |

A configured profile or a live quality history also prevents silent fallback in `auto`. A broken
installation, invalid profile, ambiguous route or unverified measurement never licenses a quality
switch. Deploy the matching scripts **and** update the native helper with the existing tools-only
procedure. A source checkout alone does not update a device. The current reference path needs a
local rule-mode controller, an identified Linux core and verified outbound isolation. Proxy
providers require readable absolute cache files or inline payloads without overrides. No provider
is refreshed for a measurement.

By default the adapter checks `https://cp.cloudflare.com/generate_204` and verifies 128 KiB at
`https://speed.cloudflare.com/__down?bytes=131072` against a known SHA-256. This measures that
path only. It cannot prove a signed-in conversation, a particular app update or sustained video
quality. Choose representative public endpoints you trust for the traffic the selector serves.
Each endpoint can see the exit address. The check sends no user cookies, login tokens or prompts.

On Merlin, save a private JSON file at `/jffs/home-edge-bootstrap-state/route-quality.json`
or set `HEAL_QUALITY_CONFIG` to an absolute path. Replace both example URLs before enabling it.
The file replaces the target list. Omitted numeric limits inherit the values shown here.

```json
{
  "schema_version": 1,
  "interval_sec": 3600,
  "cooldown_sec": 1800,
  "min_kib_s": 32,
  "max_candidates": 3,
  "timeout_sec": 12,
  "pinned_routes": ["My fixed route"],
  "checks": [
    {"url": "https://status.example.com/ready", "status": 200, "contains": "service ready"}
  ],
  "download": {"url": "https://cdn.example.com/sample.bin", "bytes": 131072, "range": true}
}
```

Use 1–3 anonymous HTTPS checks. Require 204 without a marker or 200 with an exact substring in
a response of at most 16 KiB. The download must be 64–512 KiB. Range mode requires a matching
206 and Content-Range, with `application/octet-stream` or a pinned lowercase `sha256`. A full
200 download requires `sha256`. Use DNS hostnames without credentials, explicit ports, fragments
or queries except an optional matching `?bytes=N` on the download. Redirects, login prompts,
rate limits, certificate errors and changed content are inconclusive. They cannot qualify a
candidate or trigger a switch on their own.

### What happens on each run

1. The normal quick check can bring the next isolated sample forward. A healthy, stable route
   normally uses one 128 KiB download per hour, about 90 MiB per 30 days before headers, checks
   and retries. The 32 KiB/s floor uses the whole download request, including setup and stalls.
   It measures the small transfer only.
2. A transport failure, incomplete transfer, low rate or region mismatch needs two observations of
   the same exit at least 60 seconds apart and within the sampling interval. Success or uncertain
   evidence breaks the streak. At most three distinct eligible alternatives are sampled per round.
   Failed exits cool down for 30 minutes across aliases. If none qualifies, the next round waits
   up to 15 minutes and rotates through the remaining options.
3. All required checks and the rate floor must pass. For a slow route with a measured positive
   rate, the replacement also needs a 25% gain. Among passing candidates, explicit preference
   comes first, then throughput, then response time. A healthy route is left alone.
4. The controller wrapper checks the current choice, both paths, inventory and process before
   writing. It repeats the isolated check after selection. A failed check requests a guarded
   restore only while the same plan still matches. A changed selection stops the transaction.
   A controller without atomic compare-and-set still has a short race window.

`pinned_routes` accepts exact names of groups or individual exits. The quality path holds a
current pin, excludes pinned alternatives and protects `Manual`, `手动` and `Edge-*` paths.
A click on an ordinary managed member does not create a permanent pin. Background URL tests
can still change a group's effective exit. Routine rotation keeps the group's sampling clock
and clears the failure streak. A return to a recently failed exit brings verification forward.
Quality mode leaves nested and optional route-role selectors untouched. The separate ad-block
guard still follows `HEAL_ROLE_GROUPS_ENABLED`. The legacy mode retains explicit nested and
role-route options.

Valid limits are 600–86400 seconds between healthy samples, 300–86400 seconds of cooldown,
1–1048576 KiB/s, 1–3 candidates and 3–20 seconds per isolated exit. The timeout covers all
checks and the download. Select a timeout long enough for the chosen payload and floor.
Live counters and hashed cooldown keys stay in `HEAL_STATE_DIR` under `/tmp` and reset on
restart or source change. A direct `HEAL_DRY_RUN=1` samples the current exit without updating
them. Scheduled previews skip downloads. `HEAL_VERIFY_ONLY=1` stays a quick reachability check.
Review `route_quality=` in the self-heal log before enabling writes.

## Automatic management and manual choices

Subscription refresh and route self-heal have separate authority. Refresh validates node changes, preserves the selected nodes, and cancels when those choices change during preparation; it does not decide which node is best for an application. A latency result or an `[AI]` label is not an application-availability guarantee.

Use `HEAL_GROUP` for the **exact writable selector name**. A missing or non-writable group stops the run. Auto-discovery excludes `手动` and the word `Manual`. Legacy reachability mode allows explicitly named manual groups. Quality mode still protects manual groups and pinned routes. The controller cannot detect same-value ABA.

For the current Merlin reference adapter, site overrides live in `/jffs/home-edge-bootstrap-state/policy.local`. Keep nested switching disabled and role mutation disabled if the other groups are to remain under manual control. Local source, the registered desktop entry, deployed kit files, active helpers and loaded runtime rules are separate states: update only the differing layer and verify it. A new README or Git commit alone does not require router reinstallation; project-only refresh preserves runtime/core assets but may change managed integration/configuration. Preview that refresh and keep recovery material before applying it.
