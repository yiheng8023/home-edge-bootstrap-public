# Public Release Contract

English is normative. See [`zh-CN/PUBLIC_RELEASE.md`](zh-CN/PUBLIC_RELEASE.md) for the Simplified
Chinese reading mapping.

## Purpose

The public release separates project source from a complete offline recovery package. Both archive
formats are generated from one clean public Git commit and verified by the same offline contract.
Runtime payloads, GPL license copies, and complete corresponding source never enter public Git
history; they appear only in the verified offline release and as separate corresponding-source
assets.

Release verification proves archive integrity and declared local contracts only. It does not
guarantee provider availability, sensitive-operation acceptance, account, payment, registration,
financial, or regional-verification outcomes. A reachable low-latency route, a country label, or an
automatically selected node is not evidence of stable egress identity.

## Exact Release Surface

A versioned release contains exactly nine contracted files. For `v0.1.19`, they are:

- `home-edge-bootstrap-v0.1.19-source.zip`
- `home-edge-bootstrap-v0.1.19-source.tar.gz`
- `home-edge-bootstrap-v0.1.19-offline.zip`
- `home-edge-bootstrap-v0.1.19-offline.tar.gz`
- `mihomo-v1.19.35-source-complete.tar.gz`
- `shellcrash-1.9.4-source-complete.tar.gz`
- `SBOM.spdx.json`
- `RELEASE-MANIFEST.json`
- `SHA256SUMS`

`SHA256SUMS` covers the other eight distributed files. It cannot contain a checksum for itself.
`RELEASE-MANIFEST.json` records the public commit, deterministic build time, support limitation,
component locks, artifact sizes, and artifact hashes. `SBOM.spdx.json` is release-specific and is
separate from the source-checkout SBOM in `config/sbom.json`.

Publishers preserve contractual filenames and apply the exact human-readable asset labels in
`docs/RELEASE_NOTES.md`. Every uploaded asset must have a non-empty label before publication.

Ordinary users do not download all nine files. The minimum download is one archive plus
`SHA256SUMS`; use the corresponding source archive only when the runtime is already present and only
scripts or documentation are needed. The manifest, SBOM, and separate complete-source archives are
audit and source-availability artifacts, not additional installation parts. GitHub's automatic
**Source code** archives are outside this exact release surface and are not substitutes for the
contracted archives. Version-specific known limitations in `docs/RELEASE_NOTES.md` override the
general intended role of an artifact.

## Source And Offline Separation

The source archives contain only committed paths selected by
`config/public-release-files.txt`, plus `VERSION`, `PUBLIC-COMMIT`, and
`CONTENT-SHA256SUMS`. They exclude runtime payloads, complete corresponding-source archives,
licenses copied from GPL components, Git history, release output, caches, logs, local policy, and
credentials.

The offline archives start from the same verified project source and additionally contain:

- `bundle/mihomo-linux-arm64`, `bundle/ShellCrash.tar.gz`, their manifest, and checksums;
- GPL-3.0-only license copies under `third-party/licenses/`;
- complete corresponding source under `third-party/sources/`.

ZIP and tar archives must have one safe package root, no traversal or link entries, identical file
lists, identical bytes, and a complete valid `CONTENT-SHA256SUMS`.

## Build And Verify

Prepare verified third-party material outside the Git checkout with
`scripts/prepare-public-sources.ps1` or `.sh`. Then build into an absent output directory:

```powershell
.\scripts\build-public-release.ps1 `
  -Repo (Get-Location) `
  -Version vX.Y.Z `
  -PreparedDir C:\path\to\verified-prepared-material `
  -Output C:\path\to\dist
```

```sh
sh scripts/build-public-release.sh \
  --repo . \
  --version vX.Y.Z \
  --prepared-dir /path/to/verified-prepared-material \
  --output /path/to/dist
```

Verify without contacting a router or network:

```powershell
.\scripts\verify-public-release.ps1 -Repo (Get-Location) -Version vX.Y.Z -Dist C:\path\to\dist
```

```sh
sh scripts/verify-public-release.sh --repo . --version vX.Y.Z --dist /path/to/dist
```

The stable success marker is `public_release_state=ready`. A failed build leaves no partial output.
Building or verifying does not create a Git tag, publish a GitHub Release, change repository
visibility, or contact a router.

Before creating or editing a GitHub Release, render `docs/RELEASE_NOTES.md` with
`scripts/render-release-body.py` for the target repository and version. The renderer retains the
document preamble, selects only the exact `## <version>` section, and converts repository links to
tag-pinned URLs. Using the documentation file directly as the Release body can mix historical
download matrices into the current Release and can produce links that resolve from the wrong
directory.

The renderer's `--source-ref` selects the reviewed commit/tag containing the Release body, while
`--version` selects the release tag against which repository links are validated. They are normally
the same new tag. A correction to an existing body must explicitly name a later reviewed
`--source-ref`; it must not imply that old assets contain later fixes.

## v0.1.19 limited distribution contract

Retain the v0.1.18 runtime components, source locks and distribution limits. Exercise main route decisions with repeatable service responses and bounded transfers, including low-latency slow routes, inconclusive evidence, isolated candidates, cooldown, pins, post-switch checks and rollback. Verify the scheduler entry, helper version, active egress and manual choices separately on each device. Anonymous samples cannot establish signed-in behavior or sustained streaming quality.

## v0.1.18 limited distribution contract

Check release files, runtime capabilities and device state separately. Verify the core against the source lock, download and expanded digests, licenses and complete source. Check the deployment archive against the adapter list plus license and provenance, allowing only explicitly requested runtime files. Exercise ready, deferred and error results. Verify binding before and after reload, invalidation after external reload and manual selection preservation. OpenWrt coverage remains limited to local board exports. Earlier contracts describe their respective versions.

## v0.1.12 Limited Acceptance Contract

Keep the v0.1.11 checks below. Verify client proxy and gateway detection on each supported host,
including cases where DNS or route evidence is missing. See the [release readiness guide](RELEASE_READINESS.md)
for the checks added in this and later versions.

## v0.1.11 Limited Acceptance Contract

Retain v0.1.10 and earlier gates. Bind Linux, macOS, Windows and subscription-behavior CI to the final public source commit, then verify its concrete nine-asset set, labels, checksums and bilingual release links. Native deployment, source CI, archive verification and publication receipts are separate evidence; this document does not establish any of them.

Verify the policy and driver/observer boundaries in [Service routing](SERVICE_ROUTING.md): per-service ownership, preservation of unrelated routes, unknown/manual/capability degradation and isolated-core cancellation/cleanup. For automatic Mihomo control, require the v1.19.34 inline-only controlled-reload binding, fresh configuration observations and continuous instance identity. Missing or drifted bindings, external reloads and proxy-provider targets do not authorize selection. The controller uses guarded reads, without atomic CAS.

Verify that the host installer defaults to PLAN with Gemini as the only selected profile and requires explicit APPLY; other profiles require explicit selection. Verify parser hashes, native capability checks and one tools recovery generation. Tools-only refresh must preserve routes and opaque node names. Require native Windows temp-alias/jq-launcher and macOS Bash 3.2 fixture coverage without weakening production ownership checks. Unknown or failed effects retain their receipts rather than authorize replay.

Keep the `frontend_only` probe scope and absence of an authenticated canary explicit. The single reference-site manual browser success after Gemini web-backend alignment is separate from automatic account/generation detection. No universal device, provider or security acceptance follows. The offline Mihomo v1.19.32 and ShellCrash 1.9.4 payload/source/license locks remain unchanged; v1.19.34 control-binding support does not authorize upgrading the offline core. Preserve all older release sections, tags and assets.

## v0.1.10 Limited Acceptance Contract

Require the exact new source commit across Linux, macOS, Windows and subscription-behavior CI, then verify the concrete public nine-asset set and bilingual release links. Retain all prior host, installation ownership, twice-confirmed refresh, entry metadata, source-only parser, licensing and locked-runtime gates.

Also verify exact HEAL_GROUP authority, manual-name exclusion from automatic main-group discovery, explicit manual-group authorization and separate nested/role opt-in boundaries, fresh pre-PUT observations and guarded rollback; disclose the controller's lack of atomic CAS. Verify active service-helper provenance, missing-command detector fallback, short-argv UTF-8/LF deployment transport including native PowerShell 5/7 and 16K cases, archive failure scope, and non-Git/missing-Git/first-Git provenance boundaries. Preserve the user's current selectors, profiles and core during separately authorized project-only adoption.

The v0.1.8 tags/drafts remain unpublished historical candidates. This new source/host/archive contract does not certify all devices, providers or GUI fields, does not upgrade broad blocked claims, and does not turn a version-only documentation commit into a new site/core deployment receipt. Preserve existing runtime/source locks and all older assets.

## v0.1.8 Limited Acceptance Contract

v0.1.8 carries the current source and unchanged reviewed runtime within the existing limited personal/trusted-distribution scope. Publication requires:

- Preserve every older tag, asset and historical release section; create nine newly verified and exactly labeled v0.1.8 assets.
- Pass exact-commit Linux, macOS, Windows and subscription-behavior gates, then verify the matching concrete archives and bilingual rendered links.
- Verify local help/session language switching, fresh router/path observation, existing-project diagnosis/reuse, positive-absence first-install gating, unknown/foreign/link refusal, `REPLACE` then `APPLY` refresh and writer-lock ownership rechecks.
- Verify same-target/current-cache/correct-pointer desktop reuse, two-confirmation owned updates, unowned-content protection and known structure/directory/tool degradation at event boundaries; help/language/exit remain available.
- Preserve runtime/core assets during project-only refresh while disclosing possible managed integration/configuration changes. Runtime-only replacement preserves the existing core unless independently explicit. Do not claim complete runtime rollback or exhaustive unknown-fault detection.
- Rehash unchanged Mihomo v1.19.32/ShellCrash 1.9.4 payloads and complete sources against reviewed locks; retain licenses, SPDX, checksums, manifest, binary metadata, security review and v32 three-control source-regression boundaries.
- Retain source-only yamlbridge preparation and explicit activation prerequisites, missing maintainer-signature/reproducible-build evidence, TUN adoption considerations and the broad-claim ceiling.
- Verify anonymous README, Release page, checksum, manifest and one source-package download after publication.

No live router access, deployment, restart, shipped-core execution or native GUI field acceptance is part of this release. Common, host and device observations remain distinct; Merlin is the only implemented real-device reference. Existing private field observations remain historical.

## v0.1.6 Limited Acceptance Contract

v0.1.6 publishes current project source and the reviewed v1.19.32 offline payload within a limited
personal/trusted-distribution scope. It adds no new router or broad support acceptance. Publication requires:

- Preserve every older tag and asset; create nine newly verified and labeled v0.1.6 assets.
- Pass exact-commit Linux, macOS and Windows checks plus the subscription-behavior job before packaging.
- Verify the new binary metadata/digest, complete v32 tagged source with vendor modules, GPL licenses,
  component locks, SPDX inventory, archive bytes, checksums and rendered bilingual release links.
- Bind fresh CVE-2025-56499 three-control source regression to v32; retain the v28 records unchanged.
- Disclose the Go TLS affected-version disposition, TUN default change, missing maintainer signature,
  untested new ARM64 runtime/field rollback and the continuing broad-claim ceiling.
- State that yamlbridge is source-only here: host compiler/module availability and explicit site activation
  remain prerequisites; the optional parser is not a third bundled runtime component.
- Verify anonymous README, Release page, checksum, manifest and one source-package download after publication.

No router access, deployment or restart is part of this release. Existing private field observations
remain historical and cannot substitute for v32 target acceptance.

## v0.1.4 Acceptance Contract

v0.1.4 delivers the existing subscription HTTPS fix and host verification/route-diagnostic fixes.
Publication requires:

- A new tag and nine correctly labeled assets; preserve all earlier tags and assets.
- Exact-commit Linux, macOS and Windows verification, including subscription protocol-lock
  regression coverage; verify the resulting archives against that same commit.
- Version-matched English/Chinese notes, rendered Release links, package metadata, checksums,
  manifest, SPDX SBOM, licenses and complete corresponding source.
- Unchanged runtime payload/source locks. Reused prepared material must be rehashed against the
  committed locks before building; do not reuse old project-script archives as new artifacts.
- Anonymous README, Release page, checksum, manifest and one source-package download verification.

Direct non-HTTPS provider subscriptions are intentionally rejected; the separate local/private
HTTP converter policy is preserved. No router access or deployment is part of this release.
Offline protocol/redirect fixtures are not new field acceptance. Existing compatibility and
upstream advisory limitations remain explicit; no upstream vulnerability clearance is claimed.

## v0.1.3 Acceptance Contract

v0.1.3 is a corrective release for documentation and release-contract integrity. Publication is
gated on all of the following:

- Create a new tag and nine new versioned assets; never replace v0.1.2 assets.
- Render only the reviewed v0.1.3 section into the Release body and reject every download URL whose
  tag is not v0.1.3.
- Verify the complete asset list, labels, `SHA256SUMS`, release manifest, SPDX SBOM, licenses, and
  complete corresponding source against the exact tagged checkout.
- Run the Linux, macOS, and Windows host verification paths for the exact tag, including the
  release-body and public-projection fixtures.
- Prove that runtime component locks and deployment behavior are unchanged; do not present the
  dated v0.1.2 field observations as fresh router verification.
- Verify anonymous README, Release page, checksum, manifest, and one bounded package download after
  publication.

No router access is required for this documentation/tooling-only correction because it does not
change the router payload or deployment path. Any broader runtime claim still requires fresh,
separately authorized field evidence.

## v0.1.2 Acceptance Contract

v0.1.2 publication is gated on all of the following:

- Create a new tag and new versioned assets; never replace v0.1.1 assets or imply that its assets
  contain the later host-verification fixes.
- Preserve the nine contractual asset roles, verify `SHA256SUMS`, the release manifest, SPDX SBOM,
  licenses, and complete corresponding source, and give every uploaded asset its exact non-empty
  label.
- Render the Release body from the reviewed v0.1.2 tag and verify every tag-pinned link.
- Verify the exact tagged checkout through the Linux, macOS, and Windows host paths; a green router
  runtime or one host path does not substitute for the other host jobs.
- Record supported live official Asuswrt-Merlin evidence for the running core, boot survival,
  controller/UI reachability, transparent and explicit-proxy paths, client checks, and installation
  closeout.
- Verify helper-command fallbacks, temporary runtime staging outside persistent JFFS,
  interrupted-install cleanup, and rollback against the exact tagged implementation. Destructive
  failure branches may use deterministic offline fault injection instead of deliberately disrupting
  an active live network, but the evidence type must be disclosed.
- Record the exact source commit, field evidence, and offline verification boundary. Host CI or
  fixtures alone do not substitute for the live runtime evidence above.

The release notes record the resulting evidence and its limits; this contract does not certify
additional hardware, providers, routes, accounts, or regional outcomes.

## Sensitive Egress Limitation

Routine self-heal optimizes availability and bounded recovery. It is not a sensitive-egress
assurance mechanism. Until a separately verified continuity capability exists, operators should not
interpret route health as proof of a stable effective leaf, ASN class, reputation, DNS path, account
risk posture, or platform acceptance. Public release readiness does not upgrade this limitation.
