# Architecture

English source of truth. See `docs/zh-CN/ARCHITECTURE.md` for the Chinese reading mapping.

The goal is not a single-router note. This repository is a capability-driven edge-proxy lifecycle
coordinator, not an initialization-only script. It can re-enter from observed state after reboot or
drift. Keep reusable decision policy independent of product configuration, REST APIs and device paths;
adapters translate observations, capabilities and authorized effects. Mihomo/Clash artifacts are
the current runtime adapter's format, not the framework's universal policy representation. The first implemented device reference
adapter targets official Asuswrt-Merlin on supported ASUS routers; it does not pin the project to one
router model, firmware family, provider, runtime, UI template, controller port, or proxy-group naming
convention.

## Portable routing preferences

The launcher calls an on-demand host tool. `route_policy.py` takes a normalized graph, service observations, a reviewed catalog, a trusted source map, preferences and a date. `route_profiles.py` defines endpoint sets, shared hosts and products requiring explicit preferences. The policy layer has no product or adapter names. Observation includes matching parent suffixes. Only the reviewed profile rules can be written. An existing homogeneous group with a healthy selected path can be kept when an idle member fails. Choosing a new group still requires all its members to be available. Only an adapter can declare a target eligible. A group needs eligible members throughout the selection chain. It has no controller or network dependency. `route_regions.py` owns the official source list and checks individual sources on request. `route_merlin.py` and its shell adapter own rule translation, device identity checks, validation, locking, readback and rollback. Another platform must implement and verify its own adapter. [Service routing](SERVICE_ROUTING.md) explains how this interacts with existing manual and health controls.

## OpenWrt board export check
Run `ubus call system board` on an OpenWrt device you administer. Keep its JSON in a private local file. From this project root run `python3 adapters/openwrt/board.py < board.json`. On Windows PowerShell use `Get-Content -Raw .\board.json | python -B adapters/openwrt/board.py`. Output is limited to recognition status, target and version. Discard unneeded exports. A recognized board returns 0 and unverified input returns 2. This offline adapter cannot install, connect to a device or certify storage, proxy or firmware compatibility.

Shell and PowerShell status and baseline checks embed the same `scripts/lib/service-health-summary.sh` over the existing read-only session. No additional router installation is needed.

For Merlin the host also embeds `adapters/merlin/dashboard-summary.sh`. If the controller does not confirm an external UI, the adapter prioritizes the recognized active configuration over stale files. It emits one configuration result. Reachability still requires a separate client check.

## Layers

### Operator entry and host/device isolation

The launcher adds three distinct responsibilities: common project-location/structural validation,
host-specific console/filesystem/desktop integration, and device-specific operations. Common startup
does not require `adapters/merlin`, `/jffs`, NVRAM or a running proxy. It can open help and local
launcher setup when a device operation is absent. Selecting an unavailable operation reports the
missing capability rather than pretending that another implementation is compatible.

`bootstrap.sh` now delegates candidate detection to trusted installed adapter `detect.sh` entries.
It accepts bounded identifiers and dispatches only regular adapter entries; no candidate or multiple
candidates requires selection. The Merlin detector offers a read-only candidate signal, not official
firmware, model or runtime acceptance. Existing device workflows still use the current reference
implementation; this is progressive isolation, not a claim that all adapters already exist.
See [Launcher and recovery contract](LAUNCHER.md) for conditions, instance binding and host evidence.


The TUI exposes local bilingual help and a session-only language switch independently of device operations. Installation observation binds a fresh router/path inventory, not historical logs or runtime presence. Existing project content defaults to diagnosis/reuse; only maintenance `7 → 1` or the `R` shortcut followed by `REPLACE` and `APPLY` authorizes a project refresh, rechecked under the writer lock. Project-only scope excludes runtime/core assets while allowing managed integration/config changes. Structure, physical identity and required tools are checked at startup, before operations and around important work; local menu navigation, help and language switching do not run these probes; they preserve help/language/exit under known degradation and are not a background fault detector.

| Layer | Artifact | Actual portability boundary | Notes |
|---|---|---|---|
| Pure service-health policy | `tools/yamlbridge/internal/healthpolicy` | Product-independent Go decisions; no I/O | Explicit facts, scope, manual hold, capabilities, failures, cooldown and write budget |
| Protocol observation | `tools/yamlbridge/service_proxy_observer.go` | Standard local/private HTTP/S proxy on a host OS that runs the native helper | Observation only; cannot bind a named outbound or switch it |
| Runtime control and configuration | `service_health.go`, `service_probe.go`, `config/policy.env`, `config/mihomo-overlay.yaml` | Current Mihomo/reference integration | REST graph, `Edge-*` groups, built-in `GLOBAL`, configuration formats and guarded writes remain adapter details |
| Device lifecycle scripts | `scripts/self-heal.sh`, `scripts/update-sub.sh`, `adapters/merlin/` | Current Merlin/ShellCrash integration | POSIX/BusyBox syntax does not make their REST, paths, cron, firewall or lifecycle behavior runtime-neutral |
| Offline payload | `bundle/` | Declared binary architecture and platform only | A compatible format or executable is not another adapter's admission evidence |
| Physical setup | none | Manual | Flashing firmware, enabling SSH, and initial credentials remain human steps |

### Product-neutral service-health decisions and concrete adapters

`service-watch` separates protocol observation from control registration. An explicit HTTP/S proxy follows its own rules. Custom hosts yield transport evidence and built-in profiles can additionally classify entry pages. The observer has no controller, selection or repair journal authority. Recent observations are displayed in the menu and cannot authorize either a route proposal or a repair.

The existing service-health driver and the HTTP proxy observer both call the same pure
`healthpolicy.Decide` package. That package
accepts service/route/version identifiers, observations, time, prior memory, required evidence scope
and declared capabilities. It returns a decision and next memory; it has no network, filesystem,
Mihomo, `Edge-*`, `GLOBAL` or router-path knowledge. It does not execute a selection or turn a caller's
capability declaration into proof. The adapter remains responsible for fresh source observations,
ownership/concurrency guards, persistence, execution, rollback and receipts. A missing named-egress,
selection, manual-hold or recovery capability yields observe/hold behavior rather than invented
control support or a demand to replace the user's product.

[Main route quality](SERVICE_ROUTING.md#main-route-quality) uses `RouteCheck.Evaluate` in the same package.
It asks for observations by opaque exit ID and applies confirmation windows, cooldown, deduplication
and ranking. `internal/routeprobe` verifies HTTPS responses and transfers over the supplied
transport. `route_quality.go` resolves this adapter's selector paths, checks source identity
and manages temporary state. `scripts/self-heal.sh` retains controller writes, locking, the circuit
breaker and conditional restore. Another gateway can supply its own observation and control
adapters. Independent client proxies stay outside main route selection.

```mermaid
flowchart LR
  HTTP["HTTP/S proxy observation adapter"] --> Facts["Observations + declared capabilities"]
  Runtime["Mihomo / Merlin adapters"] --> Facts
  Facts --> Policy["Pure healthpolicy.Decide"]
  Policy --> Decision["Observe / hold / selection plan"]
  Decision --> Guard["Adapter guards + permitted effects + receipts"]
  Guard --> Facts
```

| Implemented probe adapter | Inputs and scope | Control boundary |
|---|---|---|
| `http-proxy-observe` | Profile plus an explicit loopback/private IP HTTP/S proxy URL; no core, runtime config, node graph or router needed | `route_binding=proxy_endpoint_only`, `egress_bound=false`, `frontend_only`; no automatic selection or recovery API |
| `mihomo-isolated` (default for the legacy probe request) | Concrete node, source configuration, Linux core and verified bypass conditions | May provide bounded named-egress evidence; production control still belongs to the separately authorized Mihomo driver |

Automatic selection requires a valid receipt at `loaded_binding_file`. The Mihomo adapter reads controller identity, rule mode, general settings and unique inline node IDs. An explicit controlled reload must replace the instances, preserve manual choices and match the expected source and core. Restart, external reload, missing evidence or drift leave observation available pending a new binding. The binding excludes `proxy-providers`. Static target and ownership checks still apply to `rule-providers`.

### Device resources and startup

The host builds the router kit and its checksums from `adapters/merlin/router-files.txt`. Tests, docs, compilation and archive production stay on the host. The device receives runtime and recovery files, provenance and the applicable license. Runtime payloads require a separate explicit request. Another device adapter supplies its own inventory, read-only readiness check, changes and recovery behavior.

Schedulers call the adapter’s `--scheduled-ready` interface. Exit 0 permits work, 75 defers until another tick and any other error stops that run. The Merlin adapter reuses firmware startup, timers and time services. It waits for native startup first and only attempts a read-only time comparison when the firmware reports a zero sync flag. Recovery and manual paths stay available. See [subscription automation](SUBSCRIPTION_AUTOMATION.md).

The protocol observer is an actual standalone CLI observation path. It submits its result to the
same policy with fixed observe mode and observation-only capabilities; `policy_action` and
`policy_reason` expose that decision. Because it cannot bind a named egress, valid observations retain
the `egress_unbound` policy reason. It does not invoke the Mihomo control loop or gain selection
permission by sharing the policy implementation.
The protocol observer can use an existing client, server or gateway that exposes the standard
interface; a named client product is not required. Client-local proxy/TUN/DNS priority must still be
observed. FlClash is one current client example, not a framework dependency or a special compatibility
guarantee. Another device's observation endpoint does not imply a second router installation,
firewall or control adapter has been implemented. See [Service routing](SERVICE_ROUTING.md) for the
concrete observation request and reference-adapter setup.

### Independent client proxies and gateway coexistence

An independent client proxy is an observable role, not a required product. The common layer uses
proxy configuration, DNS answers, sampled effective routes, reachability and declared capabilities.
It does not identify ownership by a client executable, interface name or familiar listening port.
FlClash is one reference example; replacing it does not require changing the pure policy.

| Responsibility | Existing implementation | Limit |
|---|---|---|
| Host topology observation | PowerShell Windows inspection; shell platform-specific inspectors | Read-only, sampled IPv4 evidence; unavailable inspection remains unknown |
| Service observation through a standard endpoint | `http-proxy-observe` | HTTP/S proxy transport; no client configuration, node selection or named-egress proof |
| Guarded runtime changes | Mihomo/Merlin reference adapter | Its explicit version, ownership, loaded-binding and recovery requirements still apply |

A device may intentionally prefer its independent client while retaining the managed gateway.
Topology detection reports that choice; it does not override a healthy manual selection or enforce
router-first routing. Process existence, a configured proxy and a successful HTTP request are
separate facts. A stopped or failed client may leave proxy settings behind, so automatic gateway
fallback is not established by coexistence alone. Client control needs its own verified adapter;
missing control capabilities remain observe-only.

The route inspector uses a DNS-host IPv4 sample, while reachability can use a different HTTP host.
Neither proves all application traffic or the HTTP request's egress. Failed DNS queries, missing
inspectors and unreadable gateways stay unknown. An unknown gateway cannot certify a low-risk
client-fallback topology. Compatibility evidence belongs to each host/protocol/control adapter,
not to a product name or an assertion that every client combination works.

Implementation, fixture verification and target acceptance are distinct. Source contains the pure
policy and both probe adapters; deterministic policy and protocol-observer fixtures exercise their
declared boundaries. A fixture or local test result is not a deployment receipt, cross-host/device
acceptance, or account/model-generation proof. A signed-in Gemini region failure remains outside the
anonymous probe's established coverage; an authenticated canary is not implemented. Each actual
runtime/client combination needs its own scoped evidence before broader claims.

### Merlin lifecycle ownership

| Class | Surface | Upgrade / rollback | Project decommission |
|---|---|---|---|
| Replaceable kit | `/jffs/home-edge-bootstrap` and validated project transaction variants | Replace atomically; a prior kit may be restored | Remove |
| Project helpers | Fixed `home-edge-*` helper allowlist under `/jffs/scripts` | Replace or reapply from the restored kit | Remove only the allowlist |
| Shared registration | Exact managed `services-start` block and cron name `home_edge_selfheal` | Reconcile exact project entries | Remove exact entries only |
| Operator state | Subscription and local policy under `/jffs/home-edge-bootstrap-state` | Preserve | Preserve |
| Recovery state | Subscription/runtime backups and lifecycle evidence under the stable root | Preserve; consume only through explicit recovery | Preserve and report |
| Regenerable state | Default subscription cache under the stable root | Regenerate | Remove |
| External runtime | `/jffs/ShellCrash`, Mihomo core, and runtime-owned configuration | Touch only through a separate authorized runtime operation | Do not touch |
| Firmware/unrelated state | Asuswrt-Merlin, unrelated scripts, jobs, services, and user files | Not owned | Do not touch |

The fixed delete boundary is reviewed adapter code. Provenance may corroborate ownership, but target
metadata cannot provide arbitrary paths to remove.

Runtime presence, controller authentication, dashboard configuration, dashboard reachability,
subscription credential/cache, live subscription consumption, route verification, scheduler
registration, boot-hook registration, and endpoint topology are separate evidence dimensions. No
single healthy dimension upgrades another one.

## Sensitive Egress Assurance

Sensitive Egress Assurance is a separate capability class from ordinary availability and recovery.
Its core invariant is **Sensitive Egress Identity Continuity**: a bounded sensitive-operation window
must retain the same observable path owner and effective leaf, or invalidate the window before the
operation proceeds. Reachability, low latency, a regional label, and a healthy top-level selector do
not prove that invariant.

An eventual assurance implementation must treat the identity as an evidence tuple rather than a
provider or node name. At minimum, that tuple needs the owning runtime plane, effective leaf, egress
address family and observed exit, network/ASN classification, DNS path, policy generation, and
observation time. It must use a bounded lease, suppress automatic switching inside that lease, detect
drift, and fail closed for the sensitive workflow without taking down unrelated connectivity. The
lease cannot authorize or perform an account, payment, registration, financial, or regional-
verification action.

The current self-heal path optimizes availability and bounded recovery. It is not a sensitive-egress
assurance implementation, and current route-health evidence must not be presented as one. This
release defines the problem and negative contract only; a future implementation requires separate
fixtures, privacy review, operator controls, expiry behavior, and end-to-end topology evidence.

## Adapter Contract

The following contract governs future adapter admission and the progressive isolation of the current
reference implementation. The framework should own the common control flow; an adapter owns
target-specific integration. An adapter does not inherit support merely because its target can run a
similar proxy core. Each adapter must:

- detect capabilities and report uncertainty instead of relying only on product names;
- expose read-only diagnosis and plan behavior before any apply path;
- require explicit confirmation for writes and preserve the nearest safe state on failure;
- back up managed state and provide an executable rollback path;
- expose health, provenance, and recovery evidence without leaking credentials;
- keep target-specific paths, service management, firewall, DNS, and runtime conventions inside the
  adapter boundary;
- provide a versioned, idempotent migration path that preserves divergent operator state and fails
  closed on conflicts;
- provide a plan-first decommission path with a fixed ownership boundary and retained-state report;
- provide offline fixtures, a declared compatibility surface, and a named maintenance owner.

Future device, firmware, and runtime work enters only through these capability, safety, recovery,
evidence, maintenance, migration, and decommission contracts. An unimplemented adapter is not a
supported target and must not appear as one in operator guidance.

The framework reuses mature proxy runtimes and device management interfaces. It does not require an
adapter to reimplement a proxy core, firmware dashboard, or client UI.

Automatic repair is limited to project-owned files, managed hook blocks, cron registration, caches,
and bounded selector policy. Runtime restart, dashboard installation, subscription trust/import,
firewall/DNS, soft-router configuration, and endpoint mutation remain adapter-gated or human-gated
unless a future adapter proves a safe, rollback-capable transaction.

The current Merlin implementation predates complete adapter isolation. Common files including
`config/policy.env`, `scripts/self-heal.sh`, and `scripts/update-sub.sh` still contain
Merlin/JFFS/ShellCrash defaults. Those defaults are part of the current reference surface, not
portable framework contracts, and another adapter must not inherit them implicitly. Moving them
behind adapter-supplied configuration is required before a second adapter shares the common apply
path.

The current Merlin adapter installs a marker-bounded block in `services-start`. That block invokes
the project-owned reconciler, which restores exactly one `home_edge_selfheal` cron registration and
preserves `HEAL_CRON_DRY_RUN`. Registration itself does not restart the runtime, import a subscription, install a
dashboard, or mutate firewall/DNS. Future soft-router work is a separate adapter admission effort,
not an extension of this Merlin transaction.

The Merlin lifecycle contract is canonical to `/jffs/scripts`. When an alternate JFFS root is used
for an offline fixture, `BOOTSTRAP_SCRIPT_DIR` must still equal `BOOTSTRAP_JFFS_DIR/scripts`.
Deployments that predate the reconciler are upgrade candidates and must rerun the adapter; the
registration repair helper is only for an already-deployed reconciler whose hook or cron has drifted.

## Adapter Lifecycle

Adapter maturity stage is distinct from a target support classification. Maturity describes the
repository governance and evidence of an adapter implementation; target support classifications such
as `supported`, `unknown`, and `unsupported` describe one target evaluated by that adapter. The
current Merlin implementation is the project reference implementation, but no `verified` maturity
stage is claimed under this lifecycle while its formal admission records and broader release/evidence
gates remain incomplete.

| Stage | Meaning | Repository posture |
|---|---|---|
| External integration | A related project applies or is inspired by the framework contracts | Link or document interoperability; no in-repository support claim |
| Experimental adapter | A bounded implementation exists, but evidence or ownership is incomplete | Isolated namespace, explicit experimental label, no default apply path |
| Community adapter | A maintainer, fixtures, documentation, and a declared compatibility range exist | Community-maintained support claim limited to its evidence |
| Verified adapter | The full safety, rollback, privacy, portability, and release gates pass for its declared range | Eligible for first-class guided workflow and release support |

Different licensing, maintenance, or release cadence may make an external integration safer than a
merge. Admission is based on evidence and sustainable ownership, not on popularity or architectural
similarity alone.

## Operating Rule

Before the router can proxy traffic, it cannot rely on proxy-only downloads. Anything required to
recover a working edge proxy must either be in `bundle/`, already present on the router, or reachable
directly from the local network.

GitHub may be reachable directly on some mainland China networks, but availability can be slow,
network-dependent, or temporarily interrupted. Therefore GitHub-hosted release assets are acceptable
as optional preparation sources, but they are not allowed to be required inputs for the pre-proxy
path. The local `check-no-wall-readiness` scripts verify what is already available without contacting
the network.

## Target Flow

1. Prepare the router manually only as far as required: firmware, LAN access, SSH.
2. Copy this kit to the router.
3. Run the adapter in plan mode.
4. Run the adapter in apply mode only after the plan looks right.
5. Verify the configured probe target and at least one operator-relevant external target.
6. Enable and verify the self-heal scheduler plus its reboot recovery hook after DRY-RUN evidence is
   accepted. Subscription refresh remains an explicit operator action; the current implementation
   does not schedule it.

## Runtime Discovery Model

A provider profile may expose a group chain such as:

```text
main selector -> optional regional or policy group -> reachable concrete route
```

The concrete labels are not part of the project contract. The scripts auto-discover the Mihomo
controller, infer the main selectable proxy group by role/name heuristics, and allow explicit
overrides through `HEAL_GROUP`, `HEAL_GROUP_MATCH_REGEX`, and `CLASH_API` when a profile is unusual.


### Implemented node-update transaction

The reference implementation now has one `subscription-auto.sh` entrypoint for
periodic, demand and manual triggers, sharing the global writer lock. Node data is
merged while local policy/rules remain owned by the site. Isolation, synchronous
reload acknowledgement, selection restoration and real route verification precede
acceptance. The managed boot block first restores unaccepted persistent profiles,
then reconciles the subscription cron and existing starter. This explicitly enabled
transaction extends the earlier cache/manual-import flow; it grants no automatic
provider replacement, public credential conversion, firmware or firewall changes.
Legacy raw-cache consumption evidence keeps its original predicate and limits.
