param(
  [string]$Router = $env:ROUTER,
  [string]$RemoteDir = "/jffs/home-edge-bootstrap",
  [string]$KnownHostsFile = $(if ($env:KNOWN_HOSTS_FILE) { $env:KNOWN_HOSTS_FILE } else { Join-Path $HOME ".ssh/known_hosts" }),
  [int]$SshConnectTimeoutSec = 8,
  [switch]$IncludeBundle,
  [switch]$InstallRuntime,
  [switch]$ReplaceRuntime,
  [switch]$ReplaceCore,
  [switch]$ReplaceProject,
  [string]$ProjectConfirmation = "",
  [switch]$ProjectOnly,
  [switch]$Apply
)

$ErrorActionPreference = "Stop"
$SshCommand = if ($env:HOME_EDGE_SSH_COMMAND) { $env:HOME_EDGE_SSH_COMMAND } else { "ssh" }
function ConvertTo-PosixRemoteCommand {
  param([string]$Command)
  # Windows here-strings retain CRLF; ssh's remote POSIX shell needs LF.
  return $Command.Replace("`r`n", "`n").Replace("`r", "")
}
function Invoke-RemoteScript {
  param([string]$Script, [string]$ArchivePath = '')
  $Script = ConvertTo-PosixRemoteCommand $Script
  if ($ArchivePath) {
    $Payload = [Convert]::ToBase64String([IO.File]::ReadAllBytes($ArchivePath))
    $Wrapped = [regex]::Replace($Payload, '.{1,76}', ('$0' + "`n"))
    # The delimiter contains underscores, which cannot occur in base64 data.
    $Script = $Script.Replace('__PAYLOAD__', $Wrapped.TrimEnd("`n"))
  }
  # PS5 native stdin uses the session's OutputEncoding rather than this
  # function's local value. Restore it even if a selected SSH hook throws.
  $PreviousOutputEncoding = $global:OutputEncoding
  try {
    $global:OutputEncoding = New-Object System.Text.UTF8Encoding($false)
    # Exit before PowerShell's appended CRLF reaches POSIX sh.
    ($Script + "`nexit `$?`n") | & $SshCommand @SshArgs 'sh -s'
  } finally { $global:OutputEncoding = $PreviousOutputEncoding }
}
if (-not $Router) {
  throw "Router is required. Pass -Router <ssh-user>@<router-ip> or set ROUTER."
}
if ($Router -cnotmatch '\A[A-Za-z0-9_.][A-Za-z0-9_.-]*@[A-Za-z0-9][A-Za-z0-9.-]*\z' -or
    ($Router.Split('@')[1] -match '\.\.|\.$')) {
  throw 'Expected a safe SSH target USER@HOST.'
}
if ($RemoteDir -cnotmatch '\A/jffs/[A-Za-z0-9_.-]+\z' -or $RemoteDir -in @('/jffs/.', '/jffs/..')) {
  throw "RemoteDir must be one concrete directory below /jffs without traversal or unsupported characters: $RemoteDir"
}

foreach ($Name in @("BOOTSTRAP_INSTALL_RUNTIME", "BOOTSTRAP_REPLACE_RUNTIME", "BOOTSTRAP_REPLACE_CORE", "BOOTSTRAP_REPLACE_PROJECT")) {
  if ($ProjectOnly -and $Name -ne 'BOOTSTRAP_REPLACE_PROJECT') { continue }
  $Value = [Environment]::GetEnvironmentVariable($Name)
  if ($Value -and $Value -notin @("0", "1")) {
    throw "$Name must be 0 or 1."
  }
}
$Repo = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
$BundleDir = if ($env:DEPLOY_BUNDLE_DIR) {
  [System.IO.Path]::GetFullPath($env:DEPLOY_BUNDLE_DIR)
} else {
  Join-Path $Repo "bundle"
}
if ($ProjectOnly -and ($InstallRuntime -or $ReplaceRuntime -or $ReplaceCore -or $IncludeBundle)) { throw "-ProjectOnly conflicts with runtime or bundle switches." }
$RuntimeRequested = (-not $ProjectOnly -and ($InstallRuntime -or $env:BOOTSTRAP_INSTALL_RUNTIME -eq "1"))
$ReplaceRequested = (-not $ProjectOnly -and ($ReplaceRuntime -or $env:BOOTSTRAP_REPLACE_RUNTIME -eq "1"))
$ReplaceCoreRequested = (-not $ProjectOnly -and ($ReplaceCore -or $env:BOOTSTRAP_REPLACE_CORE -eq "1"))
$ReplaceProjectRequested = ($ReplaceProject -or $env:BOOTSTRAP_REPLACE_PROJECT -eq "1")
if (-not $ProjectConfirmation) { $ProjectConfirmation = $env:BOOTSTRAP_PROJECT_CONFIRMATION }
if ($ReplaceProjectRequested -and $ProjectConfirmation -cne "REPLACE") { throw "Project replacement requires exact -ProjectConfirmation REPLACE." }
if ($ProjectConfirmation -and -not $ReplaceProjectRequested) { throw "Project confirmation requires -ReplaceProject." }

$BundleItems = @("mihomo-linux-arm64", "ShellCrash.tar.gz", "SHA256SUMS", "MANIFEST.json")
$RouterList = Join-Path $Repo 'adapters/merlin/router-files.txt'
if ((Get-Item -LiteralPath $RouterList).Attributes -band [IO.FileAttributes]::ReparsePoint) { throw "Linked router manifest" }
$ArchiveItems = @(Get-Content -LiteralPath $RouterList -Encoding UTF8)
if (-not $ArchiveItems.Count) { throw "Empty router manifest" }
foreach ($Item in $ArchiveItems) {
  if ($Item -cnotmatch '\A(bootstrap\.sh|adapters/merlin/[A-Za-z0-9_./-]+\.sh|config/policy\.env|scripts/[A-Za-z0-9_./-]+\.(sh|js|jq))\z' -or
      $Item -match '\.\.|/\.|//') { throw "Invalid router file" }
  $Part = $Repo
  foreach ($Segment in $Item.Split('/')) {
    $Part = Join-Path $Part $Segment
    if ((Get-Item -LiteralPath $Part).Attributes -band [IO.FileAttributes]::ReparsePoint) { throw "Linked router file" }
  }
  if (-not (Test-Path -LiteralPath $Part -PathType Leaf) -or (Get-Item -LiteralPath $Part).Length -le 0) { throw "Missing router file $Item" }
}
$License = Join-Path $Repo 'LICENSE'
if ((Test-Path -LiteralPath $License -PathType Leaf) -and -not ((Get-Item -LiteralPath $License).Attributes -band [IO.FileAttributes]::ReparsePoint)) { $ArchiveItems += 'LICENSE' }
function Assert-LocalBundle {
  foreach ($Name in $BundleItems) {
    $Path = Join-Path $BundleDir $Name
    if (-not (Test-Path -LiteralPath $Path -PathType Leaf) -or (Get-Item -LiteralPath $Path).Length -le 0 -or
        ((Get-Item -LiteralPath $Path).Attributes -band [IO.FileAttributes]::ReparsePoint)) {
      throw "Missing or empty bundle/$Name"
    }
  }

  foreach ($Line in Get-Content -LiteralPath (Join-Path $BundleDir "SHA256SUMS")) {
    if (-not $Line.Trim()) { continue }
    $Parts = $Line -split "\s+", 2
    if ($Parts.Count -ne 2) { throw "Malformed SHA256SUMS line" }
    $Expected = $Parts[0].ToLowerInvariant()
    $Name = $Parts[1].Trim()
    if ($Name -notmatch '^[A-Za-z0-9_.-]+$') { throw "Unsupported bundle path in SHA256SUMS: $Name" }
    $Path = Join-Path $BundleDir $Name
    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) { throw "Missing bundle/$Name" }
    $Actual = (Get-FileHash -Algorithm SHA256 -LiteralPath $Path).Hash.ToLowerInvariant()
    if ($Actual -ne $Expected) { throw "SHA256 mismatch for bundle/$Name" }
  }
}

$RuntimePayloadBytes = [int64]0
$RuntimeSpaceRequiredKiB = [int64]0
if ($RuntimeRequested -or $IncludeBundle) {
  Assert-LocalBundle
  foreach ($Name in $BundleItems) {
    $RuntimePayloadBytes += [int64](Get-Item -LiteralPath (Join-Path $BundleDir $Name)).Length
  }
  if ($RuntimePayloadBytes -le 0) {
    throw "Runtime bundle size is zero"
  }
  $RuntimeSpaceRequiredKiB = [int64][Math]::Ceiling(($RuntimePayloadBytes * 2) / 1KB) + 16384
}

$InstallationLibrary = Get-Content -LiteralPath (Join-Path $Repo "adapters/merlin/lib/installation-state.sh") -Raw -Encoding UTF8
$InstallationOutput = & powershell -NoProfile -ExecutionPolicy Bypass -File (Join-Path $PSScriptRoot "check-project-installation.ps1") -Router $Router -RemoteDir $RemoteDir -KnownHostsFile $KnownHostsFile | Out-String
$InstallationStatus = $LASTEXITCODE
Write-Host $InstallationOutput.TrimEnd()
$InstallationState = [regex]::Match($InstallationOutput, '(?m)^project_install_state=([^\r\n]+)').Groups[1].Value
$InstallationAllowed = [regex]::Match($InstallationOutput, '(?m)^project_install_replace_allowed=([^\r\n]+)').Groups[1].Value
$ReplacementRequired = if ($InstallationState -in @('installed', 'partial')) { '1' } elseif ($InstallationState -eq 'not_installed') { '0' } else { 'unknown' }
$IncludeBundleResolved = (-not $ProjectOnly -and [bool]$IncludeBundle)
if (-not $Apply) {
  Write-Host "deploy_state=plan"
  Write-Host "apply_required=1"
  Write-Host "router=$Router"
  Write-Host "remote_dir=$RemoteDir"
  Write-Host "include_bundle=$([int]$IncludeBundleResolved)"
  Write-Host "install_runtime=$([int]$RuntimeRequested)"
  Write-Host "runtime_bundle_transport=$(if ($RuntimeRequested) { 'temporary' } else { 'none' })"
  Write-Host "replace_runtime=$([int]$ReplaceRequested)"
  Write-Host "replace_core=$([int]$ReplaceCoreRequested)"
  Write-Host "replace_project=$([int]$ReplaceProjectRequested)"
  Write-Host "project_replacement_required=$ReplacementRequired"
  Write-Host "installation_probe=read_only"
  Write-Host "project_only=$([int][bool]$ProjectOnly)"
  if ($ProjectOnly) { Write-Host "runtime_assets_effect=preserve"; Write-Host "integration_effect=project_managed_configuration_may_change" }
  if ($InstallationState -eq 'unknown') { Write-Host "next_action=resolve the reported installation observation before deployment" }
  elseif ($InstallationState -ne 'not_installed' -and $InstallationAllowed -ne '1') { Write-Host "next_action=preserve incomplete artifacts and establish ownership before deployment" }
  elseif ($ReplacementRequired -eq '1') { Write-Host "next_action=review existing project replacement; require -ReplaceProject -ProjectConfirmation REPLACE with -Apply" }
  else { Write-Host "next_action=rerun with -Apply after reviewing this plan" }
  exit $InstallationStatus
}
if ($InstallationStatus -ne 0) { Write-Host "deploy_guard_state=unknown_installation"; exit 1 }
if ($InstallationState -ne "not_installed" -and ($InstallationAllowed -ne "1" -or -not $ReplaceProjectRequested -or $ProjectConfirmation -cne "REPLACE")) {
  Write-Host "deploy_guard_state=replacement_required"; exit 1
}

$Mode = "BOOTSTRAP_APPLY=1 BOOTSTRAP_INSTALL_RUNTIME=0"
if ($RuntimeRequested) {
  $Mode += " BOOTSTRAP_RUNTIME_FOLLOWS=1"
}

$RemoteTemplate = @'
set -eu
remote_dir="__REMOTE_DIR__"
runtime_follows="__RUNTIME_FOLLOWS__"
staging="${remote_dir}.tmp.$$"
previous="${remote_dir}.prev"
lock_dir="/tmp/home-edge-bootstrap-write.lock"
failed_dir="${remote_dir}.failed.$(date +%Y%m%d%H%M%S).$$"
lock_held=0
staging_owned=0

for protected_path in "$remote_dir" "$staging" "$previous"; do
  [ ! -L "$protected_path" ] || {
    echo "deploy-merlin: refusing symbolic-link deployment path: $protected_path" >&2
    exit 1
  }
done

cleanup_deploy() {
  if [ "$staging_owned" = 1 ]; then rm -rf "$staging" 2>/dev/null || true; fi
  if [ "$lock_held" = "1" ]; then
    rm -f "$lock_dir/started_at" "$lock_dir/pid" "$lock_dir/operation" 2>/dev/null || true
    rmdir "$lock_dir" 2>/dev/null || true
  fi
}
handle_deploy_signal() {
  cleanup_deploy
  trap - EXIT
  exit 130
}
trap cleanup_deploy EXIT
trap handle_deploy_signal HUP INT TERM

acquire_deploy_lock() {
  # mkdir is the ownership boundary. A missing or dead PID does not prove that
  # no writer or transaction child is still using an existing lock.
  if ! mkdir "$lock_dir" 2>/dev/null; then
    echo "deploy-merlin: global write lock held or unavailable; inspect the existing owner before recovery" >&2
    exit 1
  fi
  lock_held=1
  date +%s >"$lock_dir/started_at" || { echo "deploy-merlin: cannot record write lock start" >&2; exit 1; }
  printf "%s\n" "$$" >"$lock_dir/pid" || { echo "deploy-merlin: cannot record write lock owner" >&2; exit 1; }
  printf "%s\n" deploy >"$lock_dir/operation" || { echo "deploy-merlin: cannot record write operation" >&2; exit 1; }
}

preserve_local_state() {
  prev="$1"
  current="$2"
  [ -d "$prev" ] || return 0
  for item in SUBSCRIPTION.local policy.local; do
    [ -e "$prev/$item" ] || continue
    cp -p "$prev/$item" "$current/$item"
  done
  for dir in cache backups; do
    [ -d "$prev/$dir" ] || continue
    rm -rf "$current/$dir"
    cp -a "$prev/$dir" "$current/$dir"
  done
}

cleanup_first_install_active_state() {
  cru d home_edge_selfheal >/dev/null 2>&1 || true
  services_start=/jffs/scripts/services-start
  if [ -f "$services_start" ] && [ ! -L "$services_start" ]; then
    services_tmp="${services_start}.deploy-rollback.$$"
    if awk '
      $0 == "# BEGIN home-edge-bootstrap self-heal lifecycle" { managed=1; next }
      $0 == "# END home-edge-bootstrap self-heal lifecycle" && managed { managed=0; next }
      !managed { print }
    ' "$services_start" >"$services_tmp"; then
      chmod 700 "$services_tmp" 2>/dev/null || true
      mv "$services_tmp" "$services_start" || rm -f "$services_tmp"
    else
      rm -f "$services_tmp"
    fi
  fi
  for active_file in \
    home-edge-policy.env \
    home-edge-policy.local \
    home-edge-self-heal.sh \
    home-edge-update-sub.sh \
    home-edge-subscription-runtime-evidence.sh \
    home-edge-verify-bundle.sh \
    home-edge-reconcile-self-heal.sh \
    home-edge-self-heal-cron.sh \
    home-edge-subscription-auto.sh \
    home-edge-subscription-tools.sh \
    home-edge-subscription-merge.jq \
    home-edge-configure-dashboard-defaults.sh \
    home-edge-dashboard-defaults.js \
    home-edge-secure-temp.sh \
    home-edge-configure-dns.sh \
    home-edge-prefetch-shellcrash-data.sh \
    home-edge-start-shellcrash.sh \
    home-edge-configure-service-rules.sh \
    home-edge-service-health.sh \
    home-edge-configure-service-health.sh \
    home-edge-scheduled-ready.sh \
    home-edge-service-health-preflight.sh
  do
    rm -f "/jffs/scripts/$active_file" 2>/dev/null || true
  done
}

rollback_deploy() {
  restored=0
  [ -d "$remote_dir" ] && mv "$remote_dir" "$failed_dir"
  if [ -d "$previous" ]; then
    mv "$previous" "$remote_dir"
    restored=1
  else
    cleanup_first_install_active_state
  fi
  if [ -f "$remote_dir/bootstrap.sh" ]; then
    if ! HOME_EDGE_WRITE_LOCK_HELD=1 BOOTSTRAP_APPLY=1 BOOTSTRAP_INSTALL_RUNTIME=0 BOOTSTRAP_INSTALL_DIR="$remote_dir" sh "$remote_dir/bootstrap.sh" >/dev/null 2>&1; then
      echo "deploy-merlin: WARN previous kit was restored but its bootstrap replay failed" >&2
    fi
  fi
  [ "$restored" = "1" ] && rm -rf "$failed_dir"
  if [ ! -f "$remote_dir/scripts/subscription-auto.sh" ] && which cru >/dev/null 2>&1; then
    if cru l 2>/dev/null | grep -Fq '#home_edge_subscription#'; then cru d home_edge_subscription; fi
  fi
}

acquire_deploy_lock
__INSTALLATION_LIBRARY__
HOME_EDGE_INSTALLATION_DIR="$remote_dir"
HOME_EDGE_INSTALLATION_FIXTURE_ROOT=''
home_edge_inspect_installation
home_edge_require_project_replacement "__REPLACE_PROJECT__" "__PROJECT_CONFIRMATION__" || exit 1
[ ! -e "$staging" ] || { echo "deploy_guard_state=occupied_staging_path" >&2; exit 1; }
if [ -e "$previous" ]; then
  [ -f "$previous/adapters/merlin/bootstrap.sh" ] && [ ! -L "$previous/adapters" ] && [ ! -L "$previous/adapters/merlin" ] && [ ! -L "$previous/adapters/merlin/bootstrap.sh" ] &&
    grep -Fq 'Merlin adapter' "$previous/adapters/merlin/bootstrap.sh" || { echo "deploy_guard_state=foreign_previous_backup" >&2; exit 1; }
fi
mkdir "$staging"
staging_owned=1
decode_payload() {
  if which base64 >/dev/null 2>&1; then
    tr -cd 'A-Za-z0-9+/=' | base64 -d
  elif which openssl >/dev/null 2>&1; then
    tr -cd 'A-Za-z0-9+/=' | openssl base64 -d -A
  else
    echo "deploy-merlin: base64 or openssl is required to decode deployment payload" >&2
    return 1
  fi
}
decode_payload <<'HOME_EDGE_ARCHIVE_BASE64' | tar -xzf - -C "$staging"
__PAYLOAD__
HOME_EDGE_ARCHIVE_BASE64
[ -s "$staging/bootstrap.sh" ] || { echo "deploy-merlin: staged kit is incomplete" >&2; exit 1; }
rm -rf "$previous"
[ ! -d "$remote_dir" ] || mv "$remote_dir" "$previous"
if ! mv "$staging" "$remote_dir"; then
  [ ! -d "$previous" ] || mv "$previous" "$remote_dir"
  exit 1
fi
if ! preserve_local_state "$previous" "$remote_dir"; then
  rollback_deploy
  echo "deploy-merlin: local state preservation failed; previous kit restored" >&2
  exit 1
fi
if [ "$runtime_follows" = "1" ]; then
  echo "deploy_state=staged"
  echo "runtime_stage_required=1"
  echo "rollback_available=$([ -d "$previous" ] && echo 1 || echo 0)"
  exit 0
fi
if ! (cd "$remote_dir" && HOME_EDGE_WRITE_LOCK_HELD=1 BOOTSTRAP_INSTALL_DIR="$remote_dir" __MODE__ sh bootstrap.sh); then
  rollback_deploy
  echo "deploy-merlin: bootstrap failed; previous kit restored" >&2
  exit 1
fi
state_schema=/jffs/home-edge-bootstrap-state/lifecycle/state.env
if [ ! -f "$state_schema" ] ||
  ! grep -Fxq "state_schema_version=1" "$state_schema" ||
  ! grep -Fxq "stable_state_root=/jffs/home-edge-bootstrap-state" "$state_schema"; then
  rollback_deploy
  echo "deploy-merlin: stable state schema verification failed; previous kit restored" >&2
  exit 1
fi
echo "deploy_state=applied"
echo "rollback_available=$([ -d "$previous" ] && echo 1 || echo 0)"
'@

$RouterAssignment = "HOME_EDGE_INSTALLATION_ROUTER='$Router'`n"
$Remote = ConvertTo-PosixRemoteCommand ($RouterAssignment + $RemoteTemplate.Replace("__REMOTE_DIR__", $RemoteDir).
  Replace("__MODE__", $Mode).
  Replace("__RUNTIME_FOLLOWS__", [int]$RuntimeRequested).
  Replace("__REPLACE_PROJECT__", [int]$ReplaceProjectRequested).
  Replace("__PROJECT_CONFIRMATION__", $ProjectConfirmation).
  Replace("__INSTALLATION_LIBRARY__", $InstallationLibrary))

$Archive = Join-Path $env:TEMP ("home-edge-bootstrap-" + [System.Guid]::NewGuid().ToString("N") + ".tgz")
$BundleArchive = Join-Path $env:TEMP ("home-edge-runtime-bundle-" + [System.Guid]::NewGuid().ToString("N") + ".tgz")
$SourceArchive = Join-Path $env:TEMP ("home-edge-bootstrap-source-" + [System.Guid]::NewGuid().ToString("N") + ".tar")
$Stage = Join-Path $env:TEMP ("home-edge-bootstrap-stage-" + [System.Guid]::NewGuid().ToString("N"))
$KnownHostsDir = Split-Path -Parent $KnownHostsFile
$SshArgs = @(
  "-o", "BatchMode=yes",
  "-o", "ConnectTimeout=$SshConnectTimeoutSec",
  "-o", "ConnectionAttempts=1",
  "-o", "StrictHostKeyChecking=yes",
  "-o", "UserKnownHostsFile=$KnownHostsFile",
  "--",
  $Router
)

try {
  New-Item -ItemType Directory -Force $KnownHostsDir | Out-Null
  if ($RuntimeRequested) {
    $RuntimeSpaceTemplate = @'
set -eu
required_kib=__REQUIRED_KIB__
payload_bytes=__PAYLOAD_BYTES__
available_kib=$(
  LC_ALL=C df -k /tmp 2>/dev/null |
    awk 'NR > 1 && NF >= 4 && $4 ~ /^[0-9]+$/ { available = $4 } END { if (available == "") exit 1; print available }'
) || {
  echo "runtime_space_preflight_state=unavailable"
  echo "runtime_bundle_payload_bytes=$payload_bytes"
  echo "runtime_space_required_kib=$required_kib"
  echo "deploy-merlin: cannot determine available /tmp space" >&2
  exit 1
}
case "$available_kib" in
  ""|*[!0-9]*)
    echo "runtime_space_preflight_state=unavailable"
    echo "runtime_bundle_payload_bytes=$payload_bytes"
    echo "runtime_space_required_kib=$required_kib"
    echo "deploy-merlin: invalid available /tmp space" >&2
    exit 1
    ;;
esac
echo "runtime_bundle_payload_bytes=$payload_bytes"
echo "runtime_space_required_kib=$required_kib"
echo "runtime_space_available_kib=$available_kib"
if [ "$available_kib" -lt "$required_kib" ]; then
  echo "runtime_space_preflight_state=insufficient"
  echo "deploy-merlin: insufficient /tmp space for temporary runtime bundle" >&2
  exit 1
fi
echo "runtime_space_preflight_state=ready"
'@
    $RuntimeSpaceRemote = ConvertTo-PosixRemoteCommand ($RuntimeSpaceTemplate.
      Replace("__REQUIRED_KIB__", $RuntimeSpaceRequiredKiB.ToString([Globalization.CultureInfo]::InvariantCulture)).
      Replace("__PAYLOAD_BYTES__", $RuntimePayloadBytes.ToString([Globalization.CultureInfo]::InvariantCulture)))
    Invoke-RemoteScript $RuntimeSpaceRemote
    if ($LASTEXITCODE -ne 0) {
      exit $LASTEXITCODE
    }
  }

  New-Item -ItemType Directory -Force $Stage | Out-Null
  & tar -C $Repo -cf $SourceArchive @ArchiveItems
  if ($LASTEXITCODE -ne 0) { throw "Failed to stage deployment source" }
  & tar -C $Stage -xf $SourceArchive
  if ($LASTEXITCODE -ne 0) { throw "Failed to extract deployment source" }
  if ($IncludeBundleResolved) {
    $Dest = New-Item -ItemType Directory -Path (Join-Path $Stage 'bundle')
    foreach ($Name in $BundleItems) { Copy-Item -LiteralPath (Join-Path $BundleDir $Name) -Destination $Dest.FullName }
  }
  & powershell -NoProfile -ExecutionPolicy Bypass -File (Join-Path $PSScriptRoot "new-deployment-provenance.ps1") -StageRoot $Stage -SourceRoot $Repo
  if ($LASTEXITCODE -ne 0 -or -not (Test-Path -LiteralPath (Join-Path $Stage "DEPLOYMENT-CONTENT-SHA256SUMS") -PathType Leaf)) {
    throw "Failed to generate deployment provenance"
  }
  & tar -C $Stage -czf $Archive .
  if ($LASTEXITCODE -ne 0 -or -not (Test-Path -LiteralPath $Archive -PathType Leaf)) {
    throw "Failed to create deployment archive"
  }

  # Finish all local archive preparation before staging the remote control
  # plane, so a local bundle failure needs no remote recovery transaction.
  if ($RuntimeRequested) {
    & tar -C $BundleDir -czf $BundleArchive @BundleItems
    if ($LASTEXITCODE -ne 0 -or -not (Test-Path -LiteralPath $BundleArchive -PathType Leaf)) {
      throw "Failed to create temporary runtime bundle archive"
    }
  }

  Invoke-RemoteScript $Remote $Archive
  if ($LASTEXITCODE -ne 0) {
    exit $LASTEXITCODE
  }

  if ($RuntimeRequested) {
    $RuntimeTemplate = @'
set -eu
remote_dir="__REMOTE_DIR__"
runtime_stage="/tmp/home-edge-runtime-bundle.$$"

cleanup_runtime_stage() {
  case "$runtime_stage" in /tmp/home-edge-runtime-bundle.*) rm -rf "$runtime_stage" 2>/dev/null || true ;; esac
}
handle_runtime_signal() {
  cleanup_runtime_stage
  trap - EXIT
  exit 130
}
trap cleanup_runtime_stage EXIT
trap handle_runtime_signal HUP INT TERM

decode_payload() {
  if which base64 >/dev/null 2>&1; then
    tr -cd 'A-Za-z0-9+/=' | base64 -d
  elif which openssl >/dev/null 2>&1; then
    tr -cd 'A-Za-z0-9+/=' | openssl base64 -d -A
  else
    echo "deploy-merlin: base64 or openssl is required to decode runtime payload" >&2
    return 1
  fi
}

[ ! -L "$runtime_stage" ] || { echo "deploy-merlin: refusing symbolic-link runtime stage" >&2; exit 1; }
mkdir -m 700 "$runtime_stage"
decode_payload <<'HOME_EDGE_ARCHIVE_BASE64' | tar -xzf - -C "$runtime_stage"
__PAYLOAD__
HOME_EDGE_ARCHIVE_BASE64
[ -s "$runtime_stage/mihomo-linux-arm64" ] || { echo "deploy-merlin: temporary runtime bundle is missing Mihomo" >&2; exit 1; }
[ -s "$runtime_stage/ShellCrash.tar.gz" ] || { echo "deploy-merlin: temporary runtime bundle is missing ShellCrash" >&2; exit 1; }
[ -s "$runtime_stage/SHA256SUMS" ] || { echo "deploy-merlin: temporary runtime bundle is missing SHA256SUMS" >&2; exit 1; }
(cd "$remote_dir" && \
  BOOTSTRAP_APPLY=1 \
  BOOTSTRAP_INSTALL_RUNTIME=1 \
  BOOTSTRAP_INSTALL_DIR="$remote_dir" \
  BOOTSTRAP_BUNDLE_HOST_VERIFIED=1 \
  BOOTSTRAP_REPLACE_RUNTIME=__REPLACE_RUNTIME__ \
  BOOTSTRAP_REPLACE_CORE=__REPLACE_CORE__ \
  BOOTSTRAP_BUNDLE_DIR="$runtime_stage" \
  sh bootstrap.sh)
echo "runtime_deploy_state=applied"
'@
    $RuntimeRemote = ConvertTo-PosixRemoteCommand ($RuntimeTemplate.Replace("__REMOTE_DIR__", $RemoteDir).
      Replace("__REPLACE_RUNTIME__", [int]$ReplaceRequested).
      Replace("__REPLACE_CORE__", [int]$ReplaceCoreRequested))
    $RuntimeRollbackTemplate = @'
set -eu
remote_dir="__REMOTE_DIR__"
previous="${remote_dir}.prev"
failed="${remote_dir}.runtime-failed.$$"
lock_dir="/tmp/home-edge-bootstrap-write.lock"
lock_held=0

cleanup_rollback() {
  if [ "$lock_held" = "1" ]; then
    rm -f "$lock_dir/started_at" "$lock_dir/pid" "$lock_dir/operation" 2>/dev/null || true
    rmdir "$lock_dir" 2>/dev/null || true
  fi
}
handle_rollback_signal() {
  cleanup_rollback
  trap - EXIT
  exit 130
}
trap cleanup_rollback EXIT
trap handle_rollback_signal HUP INT TERM

cleanup_first_install_active_state() {
  cru d home_edge_selfheal >/dev/null 2>&1 || true
  services_start=/jffs/scripts/services-start
  if [ -f "$services_start" ] && [ ! -L "$services_start" ]; then
    services_tmp="${services_start}.runtime-rollback.$$"
    if awk '
      $0 == "# BEGIN home-edge-bootstrap self-heal lifecycle" { managed=1; next }
      $0 == "# END home-edge-bootstrap self-heal lifecycle" && managed { managed=0; next }
      !managed { print }
    ' "$services_start" >"$services_tmp"; then
      chmod 700 "$services_tmp" 2>/dev/null || true
      mv "$services_tmp" "$services_start" || rm -f "$services_tmp"
    else
      rm -f "$services_tmp"
    fi
  fi
  for active_file in \
    home-edge-policy.env \
    home-edge-policy.local \
    home-edge-self-heal.sh \
    home-edge-update-sub.sh \
    home-edge-subscription-runtime-evidence.sh \
    home-edge-verify-bundle.sh \
    home-edge-reconcile-self-heal.sh \
    home-edge-self-heal-cron.sh \
    home-edge-subscription-auto.sh \
    home-edge-subscription-tools.sh \
    home-edge-subscription-merge.jq \
    home-edge-configure-dashboard-defaults.sh \
    home-edge-dashboard-defaults.js \
    home-edge-secure-temp.sh \
    home-edge-configure-dns.sh \
    home-edge-prefetch-shellcrash-data.sh \
    home-edge-start-shellcrash.sh \
    home-edge-configure-service-rules.sh \
    home-edge-service-health.sh \
    home-edge-configure-service-health.sh \
    home-edge-scheduled-ready.sh \
    home-edge-service-health-preflight.sh
  do
    rm -f "/jffs/scripts/$active_file" 2>/dev/null || true
  done
}

for protected_path in "$remote_dir" "$previous" "$failed"; do
  [ ! -L "$protected_path" ] || {
    echo "deploy-merlin: refusing symbolic-link rollback path: $protected_path" >&2
    exit 1
  }
done
mkdir "$lock_dir" 2>/dev/null || {
  echo "deploy-merlin: cannot acquire runtime rollback lock" >&2
  exit 1
}
lock_held=1
date +%s >"$lock_dir/started_at"
printf "%s\n" "$$" >"$lock_dir/pid"
printf "%s\n" runtime-rollback >"$lock_dir/operation"

[ ! -d "$failed" ] || rm -rf "$failed"
[ ! -d "$remote_dir" ] || mv "$remote_dir" "$failed"
if [ -d "$previous" ]; then
  mv "$previous" "$remote_dir"
  if [ -f "$remote_dir/bootstrap.sh" ]; then
    HOME_EDGE_WRITE_LOCK_HELD=1 BOOTSTRAP_APPLY=1 BOOTSTRAP_INSTALL_RUNTIME=0 BOOTSTRAP_INSTALL_DIR="$remote_dir" sh "$remote_dir/bootstrap.sh" >/dev/null 2>&1 || {
      echo "deploy-merlin: restored control-plane bootstrap replay failed" >&2
      exit 1
    }
  fi
  rm -rf "$failed"
  echo "control_plane_rollback_state=restored"
else
  cleanup_first_install_active_state
  rm -rf "$failed"
  echo "control_plane_rollback_state=removed"
fi
'@
    $RuntimeRollbackRemote = ConvertTo-PosixRemoteCommand ($RuntimeRollbackTemplate.Replace("__REMOTE_DIR__", $RemoteDir))
    Invoke-RemoteScript $RuntimeRemote $BundleArchive
    if ($LASTEXITCODE -ne 0) {
      $RuntimeExitCode = $LASTEXITCODE
      Write-Warning "Runtime stage failed; restoring the prior staged control plane."
      Invoke-RemoteScript $RuntimeRollbackRemote
      if ($LASTEXITCODE -ne 0) {
        throw "Runtime stage failed and control-plane rollback could not be verified."
      }
      exit $RuntimeExitCode
    }
  }
}
finally {
  Remove-Item -LiteralPath $Archive -Force -ErrorAction SilentlyContinue
  Remove-Item -LiteralPath $BundleArchive -Force -ErrorAction SilentlyContinue
  Remove-Item -LiteralPath $SourceArchive -Force -ErrorAction SilentlyContinue
  Remove-Item -LiteralPath $Stage -Recurse -Force -ErrorAction SilentlyContinue
}
