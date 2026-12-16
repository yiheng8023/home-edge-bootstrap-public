# Third-Party Notices

Project-original work is licensed under Apache-2.0. The distribution also includes the following separately licensed components:

The `Complete corresponding source` filenames below identify verified source-preparation inputs.
The `Distributed source archive` filenames identify the separate release assets and the archives
embedded under `third-party/sources/` in offline packages. The filename mapping preserves identical
archive bytes and SHA-256 values.

## Mihomo v1.19.35

- Source: https://github.com/MetaCubeX/mihomo
- Source commit: `af0c8cd6fe314e01cad8bb6bfbe3df717262a1a0`
- License: GPL-3.0-only
- Upstream license SHA-256: `3972dc9744f6499f0f9b2dbf76696f2ae7ad8af9b23dde66d6af86c9dfb36986`
- Runtime payload SHA-256: `482a2c247334e892356598d956d492067d100cc7cc874145b0e0c96e4529db13`
- Complete corresponding source: `mihomo-v1.19.35-complete-source.tar.gz`
- Distributed source archive: `mihomo-v1.19.35-source-complete.tar.gz` (same archive bytes and SHA-256)
- Complete corresponding source SHA-256: `a6f6b7eff7654acc2939b0a90cc4516242f77147fda4c4e88f6ce8013d97ccec`
- Dependency source workflow: `go mod download -json all`, `go mod verify`, then `go mod vendor`
- Pinned Go source-preparation archive (darwin/amd64): `go1.26.8.darwin-amd64.tar.gz`, SHA-256 `186be014105aa6542b767d2c6ed5cca10a0214bdff809ef1724022a8c7894150`
- Pinned Go source-preparation archive (darwin/arm64): `go1.26.8.darwin-arm64.tar.gz`, SHA-256 `a012b25b571bd0138a03dcd25375ceba866fe5ca822f426d2c66a4de56fd3f4b`
- Pinned Go source-preparation archive (linux/amd64): `go1.26.8.linux-amd64.tar.gz`, SHA-256 `d0f743b33e8d8945e6b1f432edd15785c70507121d6e2a723b21285eddf8b57b`
- Pinned Go source-preparation archive (linux/arm64): `go1.26.8.linux-arm64.tar.gz`, SHA-256 `211ffced9dcb9633a55eac6364816ec0ddd951389a740e88fa8b3337971bdda0`
- Pinned Go source-preparation archive (windows/amd64): `go1.26.8.windows-amd64.zip`, SHA-256 `b92c3b2adae85a11ba71fe7216daf0d84e82af4c8ab6c5625807f28622043a59`
- Pinned Go source-preparation archive (windows/arm64): `go1.26.8.windows-arm64.zip`, SHA-256 `4bc560ed3ccb64eec0be6180b8c29185c07f5215276820adb4303d7bf3365435`
- Source-preparation selection: automatic host OS/architecture detection in production; explicit platform selection is fixture-only
- Module services: `https://proxy.golang.org` and `sum.golang.org`, without automatic direct fallback

## ShellCrash 1.9.4

- Source: https://github.com/juewuy/ShellCrash
- Source commit: `0b7f7161b0e71d9930c43190f46325bfa4aa426e`
- License: GPL-3.0-only
- Upstream license SHA-256: `3972dc9744f6499f0f9b2dbf76696f2ae7ad8af9b23dde66d6af86c9dfb36986`
- Runtime payload SHA-256: `4f946031a0483ed528e266143d459075489cce6c3f8f2f4681f39ca6d7448681`
- Complete corresponding source: `shellcrash-1.9.4-complete-source.tar.gz`
- Distributed source archive: `shellcrash-1.9.4-source-complete.tar.gz` (same archive bytes and SHA-256)
- Complete corresponding source SHA-256: `888cbb368fbc8e80805e9ff128499be48b9a6025b9f3f96ca72fb9acee7e005a`
- Runtime/source evidence: the tagged source tree's `ShellCrash.tar.gz` is byte-identical to the runtime payload above
- Source scope: the full tagged source tree, including upstream build and install scripts

Mihomo and ShellCrash remain subject to their respective GPL-3.0-only licenses. The Apache-2.0 license for project-original work does not relicense either component. The release includes the matching upstream license, verified runtime payload, and identical complete corresponding source bytes under the distributed archive names above. See the release SBOM for machine-readable package details.
