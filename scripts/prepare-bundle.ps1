param(
  [string]$MihomoVersion = "",
  [string]$ShellCrashVersion = "",
  [string]$BundleDir = "",
  [switch]$Force,
  [switch]$KeepCompressedSource,
  [switch]$SkipVerify
)

$ErrorActionPreference = "Stop"

$Repo = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
if (-not $BundleDir) {
  $BundleDir = Join-Path $Repo "bundle"
}
$BundleDir = (New-Item -ItemType Directory -Force $BundleDir).FullName

$LockPath = Join-Path $Repo 'config\third-party-lock.json'
$HaveLock = Test-Path -LiteralPath $LockPath -PathType Leaf
if (-not $HaveLock) { $LockPath = Join-Path $Repo 'config\sbom.json' }
$Pins = (Get-Content -Raw -Encoding UTF8 -LiteralPath $LockPath | ConvertFrom-Json).components
function Get-ReviewedPin([string]$Id, [string]$Requested) {
  $Entries = @($Pins | Where-Object { $_.id -ceq $Id })
  if ($Entries.Count -ne 1) { throw "Missing or duplicate component pin for $Id" }
  $Entry = $Entries[0]
  $Asset = if ($HaveLock) { $Entry.source_asset_sha256 } else { $Entry.source_sha256 }
  $Payload = if ($HaveLock) { $Entry.payload_sha256 } else { $Entry.bundle_sha256 }
  if ($Entry.version -cnotmatch '\A[A-Za-z0-9][A-Za-z0-9.+_-]{0,95}\z' -or
      $Asset -cnotmatch '\A[0-9a-f]{64}\z' -or $Payload -cnotmatch '\A[0-9a-f]{64}\z' -or
      ($Requested -and $Requested -cne $Entry.version)) { throw "Invalid or mismatched component pin for $Id" }
  [pscustomobject]@{Version=$Entry.version; Asset=$Asset; Payload=$Payload}
}
$MihomoPin = Get-ReviewedPin 'mihomo-linux-arm64' $MihomoVersion
$ShellPin = Get-ReviewedPin 'shellcrash' $ShellCrashVersion
$MihomoVersion = $MihomoPin.Version
$ShellCrashVersion = $ShellPin.Version
$MihomoAsset = "mihomo-linux-arm64-$MihomoVersion.gz"
$ShellCrashAsset = "ShellCrash.tar.gz"
$MihomoUrl = "https://github.com/MetaCubeX/mihomo/releases/download/$MihomoVersion/$MihomoAsset"
$ShellCrashUrl = "https://github.com/juewuy/ShellCrash/releases/download/$ShellCrashVersion/$ShellCrashAsset"

$MihomoGz = Join-Path $BundleDir $MihomoAsset
$MihomoOut = Join-Path $BundleDir "mihomo-linux-arm64"
$ShellCrashOut = Join-Path $BundleDir $ShellCrashAsset
$ManifestOut = Join-Path $BundleDir "MANIFEST.json"
$ShaOut = Join-Path $BundleDir "SHA256SUMS"

function Download-File {
  param(
    [string]$Url,
    [string]$Path,
    [string]$Staged
  )
  if ((Test-Path -LiteralPath $Path) -and -not $Force) {
    Copy-Item -LiteralPath $Path -Destination $Staged
    return
  }
  Write-Host "Downloading $Url"
  Invoke-WebRequest -Uri $Url -OutFile $Staged
}

function Expand-Gzip {
  param(
    [string]$Source,
    [string]$Destination
  )
  Write-Host "Expanding $Source -> $Destination"
  $inStream = [IO.File]::OpenRead($Source)
  try {
    $gzip = [IO.Compression.GzipStream]::new($inStream, [IO.Compression.CompressionMode]::Decompress)
    try {
      $outStream = [IO.File]::Create($Destination)
      try {
        $gzip.CopyTo($outStream)
      }
      finally {
        $outStream.Dispose()
      }
    }
    finally {
      $gzip.Dispose()
    }
  }
  finally {
    $inStream.Dispose()
  }
}

function Hash-File {
  param([string]$Path)
  (Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash.ToLowerInvariant()
}

$Stage = Join-Path $BundleDir ('.prepare.' + [Guid]::NewGuid().ToString('N'))
[void](New-Item -ItemType Directory -Path $Stage)
$GzStage = Join-Path $Stage $MihomoAsset
$CoreStage = Join-Path $Stage 'mihomo-linux-arm64'
$ShellStage = Join-Path $Stage $ShellCrashAsset
try {
  Download-File -Url $MihomoUrl -Path $MihomoGz -Staged $GzStage
  Download-File -Url $ShellCrashUrl -Path $ShellCrashOut -Staged $ShellStage
  $mihomoGzHash = Hash-File $GzStage
  $shellCrashHash = Hash-File $ShellStage
  if ($mihomoGzHash -cne $MihomoPin.Asset -or $shellCrashHash -cne $ShellPin.Asset -or $shellCrashHash -cne $ShellPin.Payload) {
    throw 'Release asset mismatch. Review the pins or refresh stale downloads with -Force.'
  }
  Expand-Gzip -Source $GzStage -Destination $CoreStage
  $mihomoHash = Hash-File $CoreStage
  if ($mihomoHash -cne $MihomoPin.Payload) { throw 'Mihomo payload mismatch' }
  Move-Item -LiteralPath $CoreStage -Destination $MihomoOut -Force
  Move-Item -LiteralPath $ShellStage -Destination $ShellCrashOut -Force
  if ($KeepCompressedSource) { Move-Item -LiteralPath $GzStage -Destination $MihomoGz -Force }
} finally {
  foreach ($File in @($GzStage,$CoreStage,$ShellStage)) {
    if (Test-Path -LiteralPath $File -PathType Leaf) { Remove-Item -LiteralPath $File }
  }
  [IO.Directory]::Delete($Stage, $false)
}

$shaLines = @(
  "$mihomoHash  mihomo-linux-arm64",
  "$shellCrashHash  ShellCrash.tar.gz"
)
[IO.File]::WriteAllText($ShaOut, ($shaLines -join "`n") + "`n", [Text.ASCIIEncoding]::new())

$manifest = [ordered]@{
  schema = 1
  generatedAt = (Get-Date).ToUniversalTime().ToString("o")
  sourcePolicy = "Pinned GitHub release assets; verify SHA256SUMS before offline use."
  payloads = @(
    [ordered]@{
      id = "mihomo-linux-arm64"
      path = "mihomo-linux-arm64"
      version = $MihomoVersion
      sourceRepository = "MetaCubeX/mihomo"
      sourceAsset = $MihomoAsset
      sourceUrl = $MihomoUrl
      sourceSha256 = $mihomoGzHash
      sha256 = $mihomoHash
      sizeBytes = (Get-Item -LiteralPath $MihomoOut).Length
    },
    [ordered]@{
      id = "shellcrash"
      path = "ShellCrash.tar.gz"
      version = $ShellCrashVersion
      sourceRepository = "juewuy/ShellCrash"
      sourceAsset = $ShellCrashAsset
      sourceUrl = $ShellCrashUrl
      sha256 = $shellCrashHash
      sizeBytes = (Get-Item -LiteralPath $ShellCrashOut).Length
    }
  )
}

$manifestJson = (($manifest | ConvertTo-Json -Depth 6) -replace "`r`n", "`n")
$utf8NoBom = [Text.UTF8Encoding]::new($false)
[IO.File]::WriteAllText($ManifestOut, $manifestJson + "`n", $utf8NoBom)

if (-not $SkipVerify) {
  if ((Hash-File $MihomoOut) -cne $MihomoPin.Payload -or (Hash-File $ShellCrashOut) -cne $ShellPin.Payload) {
    throw 'Installed bundle digest mismatch'
  }
  if (Get-Command sh -ErrorAction SilentlyContinue) {
    & sh (Join-Path $PSScriptRoot 'verify-bundle.sh').Replace('\', '/') $BundleDir.Replace('\', '/')
    if ($LASTEXITCODE -ne 0) { throw 'Bundle verification failed' }
  } else {
    Write-Warning 'Payload hashes verified. Install a POSIX shell to run the archive structure checks.'
  }
}

Write-Host "Bundle ready: $BundleDir"
