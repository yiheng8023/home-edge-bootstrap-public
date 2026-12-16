#!/bin/sh
# Prepare the offline runtime bundle on macOS/Linux/Git Bash.
set -eu

force="${FORCE:-0}"
keep_compressed_source="${KEEP_COMPRESSED_SOURCE:-0}"
skip_verify="${SKIP_VERIFY:-0}"

script_dir=$(CDPATH= cd "$(dirname "$0")" && pwd)
repo_root=$(CDPATH= cd "$script_dir/.." && pwd)
bundle_dir="${BUNDLE_DIR:-$repo_root/bundle}"

# Use the reviewed pins, never a version guess or an existing filename.
# Component locks describe release bytes only, not live API support.
python_cmd=python3
if ! python3 -c 'import sys;sys.exit(sys.version_info.major != 3)' >/dev/null 2>&1; then python_cmd=python; fi
pins=$("$python_cmd" - "$repo_root/config" <<'PY'
import json,pathlib,re,sys
root=pathlib.Path(sys.argv[1])
lock=root/'third-party-lock.json'
data=json.loads((lock if lock.is_file() else root/'sbom.json').read_text(encoding='utf-8-sig'))
for cid in ('mihomo-linux-arm64','shellcrash'):
    pin,=[c for c in data['components'] if c['id']==cid]
    version=pin['version']
    asset=pin['source_asset_sha256'] if lock.is_file() else pin['source_sha256']
    payload=pin['payload_sha256'] if lock.is_file() else pin['bundle_sha256']
    if not re.fullmatch(r'[A-Za-z0-9][A-Za-z0-9.+_-]{0,95}',version) or not all(re.fullmatch('[0-9a-f]{64}',x) for x in (asset,payload)):
        raise SystemExit('Invalid component pin')
    print(version,asset,payload)
PY
) || { echo 'prepare-bundle requires Python 3 and valid component pins' >&2; exit 1; }
# The validated fields contain no whitespace or glob characters.
set -- $pins
[ "$#" = 6 ] || exit 1
mihomo_version=$1; mihomo_source_pin=$2; mihomo_pin=$3
shellcrash_version=$4; shellcrash_pin=$5
if [ "${MIHOMO_VERSION:-$1}" != "$1" ] || [ "${SHELLCRASH_VERSION:-$4}" != "$4" ] || [ "$5" != "$6" ]; then
  echo 'prepare-bundle: requested version differs from the reviewed component pins' >&2
  exit 1
fi
mihomo_asset="mihomo-linux-arm64-$mihomo_version.gz"
shellcrash_asset="ShellCrash.tar.gz"
mihomo_url="https://github.com/MetaCubeX/mihomo/releases/download/$mihomo_version/$mihomo_asset"
shellcrash_url="https://github.com/juewuy/ShellCrash/releases/download/$shellcrash_version/$shellcrash_asset"

mihomo_gz="$bundle_dir/$mihomo_asset"
mihomo_out="$bundle_dir/mihomo-linux-arm64"
shellcrash_out="$bundle_dir/$shellcrash_asset"
manifest_out="$bundle_dir/MANIFEST.json"
sha_out="$bundle_dir/SHA256SUMS"

log() { echo "prepare-bundle: $*"; }
die() { echo "prepare-bundle: ERROR: $*" >&2; exit 1; }

mkdir -p "$bundle_dir"
stage=$(mktemp -d "$bundle_dir/.prepare.XXXXXX") || die 'cannot create staging area'
cleanup() {
  rm -f "$stage/$mihomo_asset" "$stage/mihomo-linux-arm64" "$stage/$shellcrash_asset"
  rmdir "$stage" 2>/dev/null || :
}
trap cleanup EXIT
trap 'exit 130' HUP INT TERM
download_file() {
  if [ -s "$2" ] && [ "$force" != 1 ]; then
    cp "$2" "$3"
  elif command -v curl >/dev/null 2>&1; then
    curl -fL --proto '=https' --retry 3 -o "$3" "$1"
  elif command -v wget >/dev/null 2>&1; then
    wget -O "$3" "$1"
  else
    die "curl or wget is required to download bundle assets"
  fi
}

hash_file() {
  file="$1"
  if command -v sha256sum >/dev/null 2>&1; then
    sha256sum "$file" | awk '{print $1}'
  elif command -v shasum >/dev/null 2>&1; then
    shasum -a 256 "$file" | awk '{print $1}'
  else
    die "sha256sum or shasum is required"
  fi
}

file_size() {
  wc -c < "$1" | tr -d '[:space:]'
}

download_file "$mihomo_url" "$mihomo_gz" "$stage/$mihomo_asset"
download_file "$shellcrash_url" "$shellcrash_out" "$stage/$shellcrash_asset"
mihomo_gz_hash=$(hash_file "$stage/$mihomo_asset")
shellcrash_hash=$(hash_file "$stage/$shellcrash_asset")
[ "$mihomo_gz_hash" = "$mihomo_source_pin" ] && [ "$shellcrash_hash" = "$shellcrash_pin" ] ||
  die 'release asset mismatch; review the pins or retry stale cached downloads with FORCE=1'
gzip -dc "$stage/$mihomo_asset" >"$stage/mihomo-linux-arm64"
mihomo_hash=$(hash_file "$stage/mihomo-linux-arm64")
[ "$mihomo_hash" = "$mihomo_pin" ] || die 'Mihomo payload mismatch'
chmod 755 "$stage/mihomo-linux-arm64"
mv -f "$stage/mihomo-linux-arm64" "$mihomo_out"
mv -f "$stage/$shellcrash_asset" "$shellcrash_out"
if [ "$keep_compressed_source" = 1 ]; then mv -f "$stage/$mihomo_asset" "$mihomo_gz"; fi

{
  printf '%s  %s\n' "$mihomo_hash" "mihomo-linux-arm64"
  printf '%s  %s\n' "$shellcrash_hash" "ShellCrash.tar.gz"
} > "$sha_out"

generated_at=$(date -u '+%Y-%m-%dT%H:%M:%SZ')
mihomo_size=$(file_size "$mihomo_out")
shellcrash_size=$(file_size "$shellcrash_out")

cat > "$manifest_out" <<EOF
{
  "schema": 1,
  "generatedAt": "$generated_at",
  "sourcePolicy": "Pinned GitHub release assets; verify SHA256SUMS before offline use.",
  "payloads": [
    {
      "id": "mihomo-linux-arm64",
      "path": "mihomo-linux-arm64",
      "version": "$mihomo_version",
      "sourceRepository": "MetaCubeX/mihomo",
      "sourceAsset": "$mihomo_asset",
      "sourceUrl": "$mihomo_url",
      "sourceSha256": "$mihomo_gz_hash",
      "sha256": "$mihomo_hash",
      "sizeBytes": $mihomo_size
    },
    {
      "id": "shellcrash",
      "path": "ShellCrash.tar.gz",
      "version": "$shellcrash_version",
      "sourceRepository": "juewuy/ShellCrash",
      "sourceAsset": "$shellcrash_asset",
      "sourceUrl": "$shellcrash_url",
      "sha256": "$shellcrash_hash",
      "sizeBytes": $shellcrash_size
    }
  ]
}
EOF

if [ "$skip_verify" != "1" ]; then
  sh "$script_dir/verify-bundle.sh" "$bundle_dir"
fi

log "Bundle ready: $bundle_dir"
