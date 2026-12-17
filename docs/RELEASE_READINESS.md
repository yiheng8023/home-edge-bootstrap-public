# Public release readiness

[简体中文](zh-CN/RELEASE_READINESS.md) · [Home](../README.md)

This document defines the evidence that can be checked from this source tree. It is not a release approval or a claim about a live router.

## Source-tree checks

- PowerShell 5 parsing and POSIX `sh -n` syntax checks pass.
- Synthetic offline fixture suites pass without contacting a router or network.
- The compatibility policy parses, uses `home-edge-public-compatibility/v1`, and keeps `field_evidence` empty.
- The compatibility policy keeps adapter maturity independent from target support and records the
  Merlin implementation as an implemented reference without an assigned verified maturity stage.
- Secret scanning, license presence, SPDX 2.3 structure, bilingual document links, and public closeout structure pass.
- The stable local verifier result is `local_verification_state=ready`.

## Offline artifact checks

An offline recovery artifact needs separate checksum verification, complete runtime package/source
data, third-party license materials, archive-content review, host-platform execution evidence, and a
release-specific SBOM and manifest. Those checks apply to the concrete artifact, not to source-tree
readiness alone.

## v0.1.19 limited distribution contract

Retain the v0.1.18 runtime components, source locks and distribution limits. Exercise main route decisions with repeatable service responses and bounded transfers, including low-latency slow routes, inconclusive evidence, isolated candidates, cooldown, pins, post-switch checks and rollback. Verify the scheduler entry, helper version, active egress and manual choices separately on each device. Anonymous samples cannot establish signed-in behavior or sustained streaming quality.

## v0.1.18 limited distribution contract

Check release files, runtime capabilities and device state separately. Verify the core against the source lock, download and expanded digests, licenses and complete source. Check the deployment archive against the adapter list plus license and provenance, allowing only explicitly requested runtime files. Exercise ready, deferred and error results. Verify binding before and after reload, invalidation after external reload and manual selection preservation. OpenWrt coverage remains limited to local board exports. Earlier contracts describe their respective versions.

## v0.1.17 limited distribution contract

Retain v0.1.15 acceptance checks. Exercise proxy refusals, invalid caches, scheduler exit codes, nested managed groups, persisted domain priority and region page changes. Keep manual client outcomes separate from anonymous checks. OpenWrt coverage is limited to local board exports. Device writes and restart tests require separate evidence.

## v0.1.15 limited distribution contract

Verify menu shortcuts and repository links in both languages with color, plain text, narrow screens and redirected output. Test unregistered selectors, mixed registrations, changed inputs, timeouts and unknown responses. Observation grants no write authority. Verify routing, signed-in replies and automatic repair independently.

## v0.1.14 limited distribution contract

Retain the earlier gates. Check per-domain reporting, drift warnings under keep, subscription reference and membership checks, and group structure after ShellCrash reindentation. Verify archives, boot replay, actual restarts and signed-in send/receive separately.

## v0.1.13 limited distribution contract

Retain prior gates. Verify deployment rejects malformed targets before connecting, preserves initializing writer locks and transaction markers, uses verified SSH pins, and distinguishes host CI, archive evidence and device adoption.

## v0.1.12 limited distribution contract

Retain v0.1.11 and earlier gates. Require the actual client-inspector branches and closeout consumers to cover unavailable proxy inspection, DNS failures and valid answers, platform-specific gateway dispatch, Linux on-link defaults, Windows localized On-link routes, unknown gateway acceptance rejection, and statusless wget reachability. Verify exact-source Windows, Linux and macOS CI, bilingual capability/priority limits and matching private/public archives. No new client-control, network takeover or IPv6 path guarantee is claimed.

## v0.1.11 limited distribution contract

The [v0.1.11 public acceptance contract](PUBLIC_RELEASE.md#v0111-limited-acceptance-contract) requires Linux, macOS, Windows and subscription CI on the final commit. Verify all nine assets, labels, hashes and bilingual release links against that commit. Assess deployment, source checks, archive verification and publication separately.

Also verify the per-service ownership, PLAN/APPLY installer, controlled-reload binding, tools-only preservation and cross-platform fixture boundaries in [Service routing](SERVICE_ROUTING.md). Keep `frontend_only`, the absence of an authenticated canary and the controller's lack of atomic CAS explicit. The single manual Gemini browser-generation success after backend alignment does not establish automatic account/generation detection or broad provider/device acceptance. Offline Mihomo v1.19.32 and ShellCrash 1.9.4 locks remain unchanged; control-binding support for v1.19.34 does not authorize an offline-core upgrade. Preserve the historical contracts below.

## v0.1.9 limited distribution contract

Require the exact new source commit across Linux, macOS, Windows and subscription-behavior CI, then verify the concrete public nine-asset set and bilingual release links. Retain all prior host, installation ownership, twice-confirmed refresh, entry metadata, source-only parser, licensing and locked-runtime gates.

Also verify exact HEAL_GROUP authority, manual-name exclusion from automatic main-group discovery, explicit manual-group authorization and separate nested/role opt-in boundaries, fresh pre-PUT observations and guarded rollback; disclose the controller's lack of atomic CAS. Verify active service-helper provenance, missing-command detector fallback, short-argv UTF-8/LF deployment transport including native PowerShell 5/7 and 16K cases, archive failure scope, and non-Git/missing-Git/first-Git provenance boundaries. Preserve the user's current selectors, profiles and core during separately authorized project-only adoption.

The v0.1.8 tags/drafts remain unpublished historical candidates. This new source/host/archive contract does not certify all devices, providers or GUI fields, does not upgrade broad blocked claims, and does not turn a version-only documentation commit into a new site/core deployment receipt. Preserve existing runtime/source locks and all older assets.

## Claim boundary

For v0.1.8, also verify exact OpenAI keyword/dependency-group conflict rejection, explicit service-rule binding, the bounded empty historical-backup exception, native Windows SSH stdin framing, and the ordered menu's always-discoverable bilingual language entry. Persistent service rules and current runtime activation require separate observations; a provider [AI] label or ordinary latency probe is not a service-availability verdict.

For v0.1.8, exact-commit host/fixture and concrete archive verification must additionally cover bilingual local help/session language switching, fresh target-bound project observation, default diagnosis/reuse, project-only refresh with `REPLACE` then `APPLY`, lock-time ownership rechecks, safe desktop reuse/update and event-driven directory/tool degradation. Project-only scope preserves runtime/core assets but may update managed integration/configuration. These gates do not establish exhaustive fault detection or complete runtime rollback.

For v0.1.8, limited source/host/archive distribution additionally requires three-host guide entries,
validated local location recovery and the concrete ZIP/tar entry metadata. The v0.1.5 exact-commit
subscription-behavior gate and source-only yamlbridge preparation/activation prerequisites remain.
Mihomo v1.19.32 and ShellCrash 1.9.4 are unchanged. Broad claims stay `blocked`; no new device,
runtime or native GUI field acceptance is assigned by this release.

Source-tree readiness does not certify router models, firmware, providers, live-network behavior, security outcomes, uninterrupted availability, or deployment success. No support service level is offered. A release decision requires review of the concrete source commit and any concrete offline artifact.

For v0.1.5, the exact-commit subscription-behavior job is an additional gate. yamlbridge is shipped as source only; host compiler/module preparation and explicit site activation remain separate. New Mihomo v1.19.32 bytes require matching complete source, inventory and binary build metadata; no new field acceptance is claimed.
