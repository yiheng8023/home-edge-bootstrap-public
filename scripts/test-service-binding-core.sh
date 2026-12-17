#!/bin/sh
# Networked Linux CI only. Host fixtures and router startup stay offline.
set -eu
umask 077
repo=$(CDPATH= cd "$(dirname "$0")/.." && pwd)
lock=${1:-$repo/config/third-party-lock.json}
[ "$(uname -s):$(uname -m)" = Linux:x86_64 ] || { echo 'Linux amd64 runner required' >&2; exit 1; }
version=$(jq -er '[.components[] | select(.id=="mihomo-linux-arm64")] | select(length==1) | .[0].version | select(test("^[A-Za-z0-9][A-Za-z0-9.+_-]{0,95}$"))' "$lock")
digest=$(jq -er '.components[] | select(.id=="mihomo-linux-arm64") | .binding_test_linux_amd64_v1_gz_sha256 | select(test("^[a-f0-9]{64}$"))' "$lock")
work=$(mktemp -d "${TMPDIR:-/tmp}/home-edge-binding.XXXXXX")
cleanup() { rm -f "$work/core.gz" "$work/core"; rmdir "$work"; }
trap cleanup EXIT
trap 'exit 130' HUP INT TERM
curl --fail --show-error --silent --location --proto '=https' --retry 3 --max-time 180 \
  "https://github.com/MetaCubeX/mihomo/releases/download/$version/mihomo-linux-amd64-v1-$version.gz" -o "$work/core.gz"
(cd "$work" && printf '%s  core.gz\n' "$digest" | sha256sum -c -)
gzip -dc "$work/core.gz" >"$work/core"
chmod 700 "$work/core"
cd "$repo/tools/yamlbridge"
HOME_EDGE_TEST_MIHOMO="$work/core" GOTOOLCHAIN=local go test -v -count=1 -timeout 60s -run '^Test(ServiceBinding|RouteQuality)RealCore$' .
