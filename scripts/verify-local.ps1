param(
  [string]$Repo = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path,
  [string]$SbomPath = "",
  [switch]$SbomOnly,
  [switch]$RequireServiceInstallerShell
)

$ErrorActionPreference = "Stop"
. (Join-Path $PSScriptRoot "lib\resolve-python.ps1")

function Run-RequiredPowerShellFixture([string]$Name) {
  $Path = Join-Path $Repo "scripts\$Name"
  if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) { throw "missing required PowerShell fixture: $Name" }
  & $Path -Repo $Repo
  if (-not $?) { exit 1 }
}

function Run-RequiredShellFixture([string]$Name) {
  $Path = Join-Path $Repo "scripts\$Name"
  if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) { throw "missing required POSIX fixture: $Name" }
  & sh $Path
  if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
}

function Assert-PublicSbom([string]$Path) {
  if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) { throw "SBOM path does not exist: $Path" }
  $Sbom = Get-Content -Raw -LiteralPath $Path | ConvertFrom-Json
  if ($Sbom.spdxVersion -cne "SPDX-2.3" -or $Sbom.dataLicense -cne "CC0-1.0" -or $Sbom.SPDXID -cne "SPDXRef-DOCUMENT") { throw "invalid SPDX document identity" }
  if (@($Sbom.packages).Count -ne 3) { throw "invalid SPDX package structure" }
  $ActualRelationships = @($Sbom.relationships | ForEach-Object { "$($_.spdxElementId)|$($_.relationshipType)|$($_.relatedSpdxElement)" })
  [System.Array]::Sort($ActualRelationships, [System.StringComparer]::Ordinal)
  $ExpectedRelationships = @(
    "SPDXRef-DOCUMENT|DESCRIBES|SPDXRef-Package-Source",
    "SPDXRef-Package-Mihomo|OPTIONAL_COMPONENT_OF|SPDXRef-Package-Source",
    "SPDXRef-Package-ShellCrash|OPTIONAL_COMPONENT_OF|SPDXRef-Package-Source"
  )
  [System.Array]::Sort($ExpectedRelationships, [System.StringComparer]::Ordinal)
  if (($ActualRelationships -join "`n") -cne ($ExpectedRelationships -join "`n")) { throw "invalid SPDX relationship triples" }
}

if (-not $SbomPath) { $SbomPath = Join-Path $Repo "config\sbom.json" }
if ($SbomOnly) {
  Assert-PublicSbom $SbomPath
  Write-Host "sbom_structure_state=ready"
  return
}

Write-Host "# Public Local Verification"
Write-Host "verification_network_boundary=local_only"

Get-ChildItem -LiteralPath (Join-Path $Repo "scripts") -Filter "*.ps1" | ForEach-Object {
  $Tokens = $null
  $Errors = $null
  [System.Management.Automation.Language.Parser]::ParseFile($_.FullName, [ref]$Tokens, [ref]$Errors) | Out-Null
  if ($Errors.Count) { throw "PowerShell parse failed: $($_.Name): $($Errors[0].Message)" }
}
Write-Host "ps1_parse=ok"

$HasSh = $null -ne (Get-Command sh -ErrorAction SilentlyContinue)
if ($HasSh) {
  Get-ChildItem -LiteralPath (Join-Path $Repo "scripts") -Filter "*.sh" | ForEach-Object {
    & sh -n $_.FullName
    if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
  }
  & sh -n (Join-Path $Repo "bootstrap.sh")
  if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
  Write-Host "sh_syntax=ok"
}
else { Write-Host "sh_syntax=skipped_no_sh" }

$Python3Command = Resolve-Python3 -FailureMessage "Python 3 is required for public local verification; Python 2 is unsupported"
Write-Host "python3_runtime_state=ready"
& $Python3Command -B (Join-Path $Repo 'scripts/test-service-routes.py')
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

$RequiredPowerShellFixtures = @(
  "test-host-ssh-fixtures.ps1",
  "test-project-installation-fixtures.ps1",
  "test-client-topology-fixtures.ps1",
  "test-installation-closeout-client-fixtures.ps1",
  "test-edge-health-fixtures.ps1",
  "test-doctor-fixtures.ps1",
  "test-router-status-fixtures.ps1",
  "test-run-bootstrap-fixtures.ps1",
  "test-tui-fixtures.ps1",
  "test-launcher-fixtures.ps1",
  "test-guide-router-fixtures.ps1",
  "test-deployment-provenance-fixtures.ps1",
  "test-deploy-fixtures.ps1",
  "test-support-bundle-fixtures.ps1",
  "test-third-party-compliance-fixtures.ps1",
  "test-public-release-fixtures.ps1"
)
foreach ($Fixture in $RequiredPowerShellFixtures) { Run-RequiredPowerShellFixture $Fixture }

if ($HasSh) {
  $RequiredShellFixtures = @(
    "test-host-ssh-fixtures.sh",
    "test-project-installation-fixtures.sh",
    "test-self-heal-fixtures.sh",
    "test-shellcrash-dns-fixtures.sh",
    "test-shellcrash-data-fixtures.sh",
    "test-shellcrash-boot-fixtures.sh",
    "test-shellcrash-service-rules-fixtures.sh",
    "test-enable-live-self-heal-fixtures.sh",
    "test-merlin-adapter-fixtures.sh",
    "test-bundle-fixtures.sh",
    "test-rollback-fixtures.sh",
    "test-subscription-fixtures.sh",
    "test-client-topology-fixtures.sh",
    "test-installation-closeout-client-fixtures.sh",
    "test-edge-health-fixtures.sh",
    "test-doctor-fixtures.sh",
    "test-router-status-fixtures.sh",
    "test-run-bootstrap-fixtures.sh",
    "test-tui-fixtures.sh",
    "test-launcher-fixtures.sh",
    "test-adapter-dispatch-fixtures.sh",
    "test-guide-router-fixtures.sh",
    "test-deployment-provenance-fixtures.sh",
    "test-core-baseline-fixtures.sh",
    "test-deploy-fixtures.sh",
    "test-secret-scan-fixtures.sh",
    "test-support-bundle-fixtures.sh",
    "test-third-party-compliance-fixtures.sh",
    "test-public-release-fixtures.sh"
  )
  foreach ($Fixture in $RequiredShellFixtures) { Run-RequiredShellFixture $Fixture }
  & sh (Join-Path $Repo "scripts/test-self-heal-fixtures.sh") "--verify-readonly-only"
  if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
}

Write-Host ""
Write-Host "## Service Health Fixture Tests"
$ServiceHasSh = $null -ne (Get-Command sh -ErrorAction SilentlyContinue)
$ServiceHasJq = $null -ne (Get-Command jq -ErrorAction SilentlyContinue)
if ($ServiceHasSh -and $ServiceHasJq) {
  foreach ($ServiceFixture in @("test-service-health-fixtures.sh", "test-service-health-setup-fixtures.sh")) {
    $ServiceFixturePath = Join-Path $Repo "scripts\$ServiceFixture"
    if (-not (Test-Path -LiteralPath $ServiceFixturePath -PathType Leaf)) { throw "missing required service fixture: $ServiceFixture" }
    & sh $ServiceFixturePath
    if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
  }
}
else { Write-Host "service_health_fixture_tests=skipped_missing_dependency" }

Write-Host ""
Write-Host "## Service Health Host Installer Fixture Tests"
$ServiceInstallerFixture = Join-Path $Repo "scripts\test-enable-service-health-fixtures.ps1"
if (-not (Test-Path -LiteralPath $ServiceInstallerFixture -PathType Leaf)) { throw "missing required service installer PowerShell fixture" }
& powershell -NoProfile -ExecutionPolicy Bypass -File $ServiceInstallerFixture -Repo $Repo
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
$ServiceInstallerShellReady = $false
if ($ServiceHasSh) {
  # Windows PowerShell 5.1 strips embedded double quotes from native arguments.
  & sh -c 'command -v openssl >/dev/null 2>&1 && command -v gzip >/dev/null 2>&1 && (python3 --version 2>&1 | grep -q ''^Python 3[.]'' || python --version 2>&1 | grep -q ''^Python 3[.]'')'
  $ServiceInstallerShellReady = $LASTEXITCODE -eq 0
}
if ($ServiceInstallerShellReady) {
  $ServiceInstallerShellFixture = Join-Path $Repo "scripts\test-enable-service-health-fixtures.sh"
  if (-not (Test-Path -LiteralPath $ServiceInstallerShellFixture -PathType Leaf)) { throw "missing required service installer POSIX fixture" }
  & sh $ServiceInstallerShellFixture
  if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
}
elseif ($RequireServiceInstallerShell) {
  throw 'Required Shell service installer fixtures need Git sh, OpenSSL, gzip, and Python 3.'
} else { Write-Host "enable_service_health_shell_fixture_tests=skipped_missing_dependency" }

Write-Host ""
Write-Host "## Service Health Go Module Tests"
if (Get-Command go -ErrorAction SilentlyContinue) {
  $ServiceGoEnvironment = @{}
  foreach ($ServiceGoName in @("GOPROXY", "GOSUMDB", "GOTOOLCHAIN")) { $ServiceGoEnvironment[$ServiceGoName] = [Environment]::GetEnvironmentVariable($ServiceGoName) }
  $ServiceGoLocationEntered = $false
  try {
    $env:GOPROXY = "off"
    $env:GOSUMDB = "off"
    $env:GOTOOLCHAIN = "local"
    Push-Location -LiteralPath (Join-Path $Repo "tools\yamlbridge")
    $ServiceGoLocationEntered = $true
    & go test ./...
    if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
  }
  finally {
    if ($ServiceGoLocationEntered) { Pop-Location }
    foreach ($ServiceGoName in @("GOPROXY", "GOSUMDB", "GOTOOLCHAIN")) { [Environment]::SetEnvironmentVariable($ServiceGoName, $ServiceGoEnvironment[$ServiceGoName]) }
  }
}
else { Write-Host "service_health_go_tests=skipped_missing_dependency" }

& $Python3Command (Join-Path $Repo "scripts\test-release-body-fixtures.py") "--repo-root" $Repo "--surface" "public"
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

& (Join-Path $Repo "scripts\verify-compatibility-matrix.ps1") -Repo $Repo
if (-not $?) { exit 1 }
& (Join-Path $Repo "scripts\scan-secrets.ps1") -Repo $Repo -ScanPath $Repo
if (-not $?) { exit 1 }
& (Join-Path $Repo "scripts\verify-media-kit.ps1") -Root $Repo
if (-not $?) { exit 1 }

foreach ($Required in @("LICENSE", "NOTICE", "THIRD_PARTY_NOTICES.md")) {
  if (-not (Test-Path -LiteralPath (Join-Path $Repo $Required) -PathType Leaf)) { throw "missing license material: $Required" }
}
$License = [System.IO.File]::ReadAllText((Join-Path $Repo "LICENSE"))
if ($License -notmatch "Apache License" -or $License -notmatch "Version 2\.0") { throw "Apache-2.0 license text missing" }
$ThirdParty = [System.IO.File]::ReadAllText((Join-Path $Repo "THIRD_PARTY_NOTICES.md"))
foreach ($Fact in @("Mihomo", "ShellCrash", "GPL-3.0-only")) {
  if ($ThirdParty.IndexOf($Fact, [System.StringComparison]::Ordinal) -lt 0) { throw "third-party license fact missing: $Fact" }
}
Write-Host "license_material_state=ready"

Assert-PublicSbom $SbomPath
Write-Host "sbom_structure_state=ready"

Write-Host "release_fixture_state=ready"
Write-Host "public_media_kit_state=ready"

$RequiredPaths = @(
  ".github/workflows/verify.yml", ".github/workflows/release-candidate.yml",
  "README.md", "README.zh-CN.md", "QUICKSTART.md", "QUICKSTART.zh-CN.md",
  "docs/COMPATIBILITY.md", "docs/zh-CN/COMPATIBILITY.md", "docs/RELEASE_NOTES.md", "docs/zh-CN/RELEASE_NOTES.md",
  "docs/RELEASE_READINESS.md", "docs/zh-CN/RELEASE_READINESS.md", "docs/PUBLIC_RELEASE.md", "docs/zh-CN/PUBLIC_RELEASE.md",
  "config/compatibility-matrix.json", "config/sbom.json", "config/third-party-lock.json", "config/public-release-files.txt"
)
foreach ($Path in $RequiredPaths) {
  if (-not (Test-Path -LiteralPath (Join-Path $Repo $Path) -PathType Leaf)) { throw "missing public closeout path: $Path" }
}
$LanguageNavigation = [ordered]@{
  "README.md" = [System.Text.Encoding]::UTF8.GetString([System.Convert]::FromBase64String("RW5nbGlzaCB8IFvnroDkvZPkuK3mloddKFJFQURNRS56aC1DTi5tZCk="))
  "README.zh-CN.md" = [System.Text.Encoding]::UTF8.GetString([System.Convert]::FromBase64String("W0VuZ2xpc2hdKFJFQURNRS5tZCkgfCDnroDkvZPkuK3mloc="))
}
foreach ($Entry in $LanguageNavigation.GetEnumerator()) {
  $Lines = [System.IO.File]::ReadAllLines((Join-Path $Repo $Entry.Key))
  if ($Lines.Count -lt 3 -or $Lines[2] -cne $Entry.Value) { throw "invalid README language navigation: $($Entry.Key)" }
}
Write-Host "readme_language_navigation_state=ready"
$OfficialRouterReferences = @(
  "https://www.asuswrt-merlin.net/about",
  "https://www.asuswrt-merlin.net/download",
  "https://www.asus.com/global/support/download-center/",
  "https://github.com/RMerl/asuswrt-merlin.ng/wiki/Installation",
  "https://sourceforge.net/projects/asuswrt-merlin/files/"
)
$RouterReferences = [ordered]@{
  "README.md" = "docs/ROUTER_BASELINE.md"
  "README.zh-CN.md" = "docs/zh-CN/ROUTER_BASELINE.md"
  "QUICKSTART.md" = "docs/ROUTER_BASELINE.md"
  "QUICKSTART.zh-CN.md" = "docs/zh-CN/ROUTER_BASELINE.md"
}
foreach ($Entry in $RouterReferences.GetEnumerator()) {
  $Text = [System.IO.File]::ReadAllText((Join-Path $Repo $Entry.Key))
  foreach ($Expected in $OfficialRouterReferences + @($Entry.Value)) {
    if (-not $Text.Contains($Expected)) { throw "missing router reference in $($Entry.Key): $Expected" }
  }
}
foreach ($Path in @("docs/ROUTER_BASELINE.md", "docs/zh-CN/ROUTER_BASELINE.md")) {
  $Text = [System.IO.File]::ReadAllText((Join-Path $Repo $Path))
  foreach ($Expected in $OfficialRouterReferences) {
    if (-not $Text.Contains($Expected)) { throw "missing official router reference in ${Path}: $Expected" }
  }
}
$PreBootstrapReferences = @(
  "https://www.asuswrt-merlin.net/about",
  "https://www.asuswrt-merlin.net/download",
  "https://github.com/RMerl/asuswrt-merlin.ng/wiki/Installation",
  "https://sourceforge.net/projects/asuswrt-merlin/files/"
)
foreach ($Path in @("docs/NO_WALL_BOOTSTRAP.md", "docs/zh-CN/NO_WALL_BOOTSTRAP.md")) {
  $Text = [System.IO.File]::ReadAllText((Join-Path $Repo $Path))
  foreach ($Expected in $PreBootstrapReferences) {
    if (-not $Text.Contains($Expected)) { throw "missing pre-bootstrap firmware reference in ${Path}: $Expected" }
  }
}
Write-Host "router_reference_discoverability_state=ready"
Get-ChildItem -LiteralPath $Repo -Filter "*.md" -File -Recurse | ForEach-Object {
  $Text = [System.IO.File]::ReadAllText($_.FullName)
  foreach ($Match in [regex]::Matches($Text, '\[[^\]]+\]\(([^)#]+)(?:#[^)]+)?\)')) {
    $Target = $Match.Groups[1].Value
    if ($Target -match '^(?:https?://|mailto:|#)') { continue }
    $Resolved = Join-Path $_.DirectoryName ($Target -replace '/', '\')
    if (-not (Test-Path -LiteralPath $Resolved)) { throw "broken documentation link: $($_.FullName) -> $Target" }
  }
}
$FundingPath = Join-Path $Repo ".github\FUNDING.yml"
if (Test-Path -LiteralPath $FundingPath) { throw "unexpected funding configuration" }
$SponsorshipReferences = @(
  "https://www.paypal.com/ncp/payment/LNTF8KXGJXMZY",
  "docs/assets/sponsoring/wechat-pay.png",
  "docs/assets/sponsoring/alipay.png"
)
foreach ($Path in @("README.md", "README.zh-CN.md")) {
  $Text = [System.IO.File]::ReadAllText((Join-Path $Repo $Path))
  foreach ($Expected in $SponsorshipReferences) {
    if (-not $Text.Contains($Expected)) { throw "missing sponsorship reference in ${Path}: $Expected" }
  }
}
$ExpectedSponsorshipAssets = [ordered]@{
  "docs/assets/sponsoring/wechat-pay.png" = "d8c213f1539cad6c9fd23099736aecd06c722129af24f77fe9f26563bbb9a05e"
  "docs/assets/sponsoring/alipay.png" = "491ee27d52797818f1cca756560bc239cf6150fe3327b0fd31728f7ce53327cd"
}
foreach ($Entry in $ExpectedSponsorshipAssets.GetEnumerator()) {
  $Path = Join-Path $Repo $Entry.Key
  if (-not (Test-Path -LiteralPath $Path -PathType Leaf) -or (Get-FileHash -Algorithm SHA256 -LiteralPath $Path).Hash.ToLowerInvariant() -cne $Entry.Value) { throw "invalid sponsorship asset: $($Entry.Key)" }
}
Write-Host "sponsorship_surface_state=ready"
Write-Host "public_closeout_structure_state=ready"
Write-Host "local_verification_state=ready"
