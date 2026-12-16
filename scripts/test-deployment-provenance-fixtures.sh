#!/bin/sh
# Offline deployment provenance tests. Does not contact a router.
set -eu

repo=$(CDPATH= cd "$(dirname "$0")/.." && pwd)
tmp_parent=${TMPDIR:-/tmp}
tmp=$(mktemp -d "${tmp_parent%/}/home-edge-provenance-test.XXXXXX") || exit 1
trap 'rm -rf "$tmp"' EXIT HUP INT TERM

fail() {
  echo "deployment_provenance_fixture_tests=failed" >&2
  echo "$*" >&2
  exit 1
}

source_root="$tmp/source"
stage="$tmp/stage"
active="$tmp/active"
mkdir -p "$source_root" "$stage/scripts" "$stage/config" "$stage/adapters/merlin" "$active"
printf '%s\n' '#!/bin/sh' 'echo managed' >"$stage/scripts/self-heal.sh"
printf '%s\n' '#!/bin/sh' 'echo update' >"$stage/scripts/update-sub.sh"
printf '%s\n' '#!/bin/sh' 'echo runtime-evidence' >"$stage/scripts/subscription-runtime-evidence.sh"
printf '%s\n' '#!/bin/sh' 'echo verify' >"$stage/scripts/verify-bundle.sh"
printf '%s\n' '#!/bin/sh' 'echo reconcile' >"$stage/scripts/reconcile-self-heal-registration.sh"
printf '%s\n' '#!/bin/sh' 'echo migrate-state' >"$stage/scripts/migrate-router-state.sh"
printf '%s\n' '#!/bin/sh' 'echo secure-temp' >"$stage/scripts/home-edge-secure-temp.sh"
printf '%s\n' '#!/bin/sh' 'echo configure-dns' >"$stage/scripts/configure-shellcrash-dns.sh"
printf '%s\n' '#!/bin/sh' 'echo configure-service-rules' >"$stage/scripts/configure-shellcrash-service-rules.sh"
printf '%s\n' '#!/bin/sh' 'echo service-health' >"$stage/scripts/service-health.sh"
printf '%s\n' '#!/bin/sh' 'echo configure-service-health' >"$stage/scripts/configure-service-health.sh"
printf '%s\n' '#!/bin/sh' 'echo service-health-preflight' >"$stage/adapters/merlin/service-health-preflight.sh"
printf '%s\n' '#!/bin/sh' 'echo scheduled-ready' >"$stage/adapters/merlin/scheduled-ready.sh"
printf '%s\n' '#!/bin/sh' 'echo prefetch-data' >"$stage/scripts/prefetch-shellcrash-data.sh"
printf '%s\n' '#!/bin/sh' 'echo start-shellcrash' >"$stage/scripts/start-shellcrash-at-boot.sh"
printf '%s\n' 'HEAL_DRY_RUN=1' >"$stage/config/policy.env"
printf '%s\n' 'private-marker-must-not-print' >"$stage/README.md"
cp "$stage/scripts/self-heal.sh" "$active/home-edge-self-heal.sh"
cp "$stage/scripts/update-sub.sh" "$active/home-edge-update-sub.sh"
cp "$stage/scripts/subscription-runtime-evidence.sh" "$active/home-edge-subscription-runtime-evidence.sh"
cp "$stage/scripts/verify-bundle.sh" "$active/home-edge-verify-bundle.sh"
cp "$stage/scripts/reconcile-self-heal-registration.sh" "$active/home-edge-reconcile-self-heal.sh"
cp "$stage/scripts/home-edge-secure-temp.sh" "$active/home-edge-secure-temp.sh"
cp "$stage/scripts/configure-shellcrash-dns.sh" "$active/home-edge-configure-dns.sh"
cp "$stage/scripts/configure-shellcrash-service-rules.sh" "$active/home-edge-configure-service-rules.sh"
cp "$stage/scripts/service-health.sh" "$active/home-edge-service-health.sh"
cp "$stage/scripts/configure-service-health.sh" "$active/home-edge-configure-service-health.sh"
cp "$stage/adapters/merlin/service-health-preflight.sh" "$active/home-edge-service-health-preflight.sh"
cp "$stage/adapters/merlin/scheduled-ready.sh" "$active/home-edge-scheduled-ready.sh"
cp "$stage/scripts/prefetch-shellcrash-data.sh" "$active/home-edge-prefetch-shellcrash-data.sh"
cp "$stage/scripts/start-shellcrash-at-boot.sh" "$active/home-edge-start-shellcrash.sh"
cp "$stage/config/policy.env" "$active/home-edge-policy.env"
cat >"$active/home-edge-policy.local" <<'EOF'
# home-edge-bootstrap-owned: stable-state-compatibility/v1
SUBSCRIPTION_FILE=/jffs/home-edge-bootstrap-state/SUBSCRIPTION.local
SUBSCRIPTION_CACHE=/jffs/home-edge-bootstrap-state/cache/subscription.yaml
SUBSCRIPTION_BACKUP_DIR=/jffs/home-edge-bootstrap-state/backups/subscription
[ ! -r /jffs/home-edge-bootstrap-state/policy.local ] || . /jffs/home-edge-bootstrap-state/policy.local
EOF
state_root="$tmp/state"
mkdir -p "$state_root/cache"
printf '%s\n' 'credential.invalid/private-marker' >"$state_root/SUBSCRIPTION.local"
printf '%s\n' 'HEAL_CRON_DRY_RUN=0' >"$state_root/policy.local"

git -C "$source_root" init -q
git -C "$source_root" config user.email fixture@example.invalid
git -C "$source_root" config user.name fixture
git -C "$source_root" config core.autocrlf false
printf '%s\n' source >"$source_root/source.txt"
git -C "$source_root" add source.txt
git -C "$source_root" commit -qm baseline
source_commit=$(git -C "$source_root" rev-parse HEAD)

if real_sha256sum=$(command -v sha256sum 2>/dev/null); then
  star_stage="$tmp/star-stage"
  fakebin="$tmp/fakebin"
  mkdir -p "$star_stage" "$fakebin"
  cp -R "$stage/." "$star_stage/"
  cat >"$fakebin/sha256sum" <<'EOF'
#!/bin/sh
"${REAL_SHA256SUM:?}" "$@" | awk '{ path=$2; sub(/^\*/, "", path); print $1 " *" path }'
EOF
  chmod 755 "$fakebin/sha256sum"
  REAL_SHA256SUM="$real_sha256sum" PATH="$fakebin:$PATH" \
    sh "$repo/scripts/new-deployment-provenance.sh" "$star_stage" "$source_root"
  if grep -Ev '^[0-9a-f]{64}  [A-Za-z0-9._/-]+$' "$star_stage/DEPLOYMENT-CONTENT-SHA256SUMS" >/dev/null; then
    fail "generator did not canonicalize star-delimited SHA-256 output"
  fi
  star_match_output=$(HOME_EDGE_INSTALL_DIR="$star_stage" HOME_EDGE_ROUTER_SCRIPT_DIR="$active" HOME_EDGE_EXPECTED_SOURCE_KIND=git HOME_EDGE_EXPECTED_SOURCE_COMMIT="$source_commit" sh "$repo/scripts/verify-deployment-provenance.sh")
  printf '%s\n' "$star_match_output" | grep -q '^deployment_provenance_state=match$' ||
    fail "canonicalized star-delimited generator output did not verify"
  sed 's/^\([0-9a-f]\{64\}\)  /\1 */' "$star_stage/DEPLOYMENT-CONTENT-SHA256SUMS" >"$star_stage/DEPLOYMENT-CONTENT-SHA256SUMS.next"
  mv "$star_stage/DEPLOYMENT-CONTENT-SHA256SUMS.next" "$star_stage/DEPLOYMENT-CONTENT-SHA256SUMS"
  star_content_id=$("$real_sha256sum" "$star_stage/DEPLOYMENT-CONTENT-SHA256SUMS" | awk '{print $1}')
  sed "s/^content_id=.*/content_id=$star_content_id/" "$star_stage/DEPLOYMENT-PROVENANCE.env" >"$star_stage/DEPLOYMENT-PROVENANCE.env.next"
  mv "$star_stage/DEPLOYMENT-PROVENANCE.env.next" "$star_stage/DEPLOYMENT-PROVENANCE.env"
  legacy_star_output=$(HOME_EDGE_INSTALL_DIR="$star_stage" HOME_EDGE_ROUTER_SCRIPT_DIR="$active" HOME_EDGE_EXPECTED_SOURCE_KIND=git HOME_EDGE_EXPECTED_SOURCE_COMMIT="$source_commit" sh "$repo/scripts/verify-deployment-provenance.sh")
  printf '%s\n' "$legacy_star_output" | grep -q '^deployment_provenance_state=match$' ||
    fail "legacy star-delimited provenance did not verify"
fi

sh "$repo/scripts/new-deployment-provenance.sh" "$stage" "$source_root"
[ -s "$stage/DEPLOYMENT-PROVENANCE.env" ] || fail "missing provenance metadata"
[ -s "$stage/DEPLOYMENT-CONTENT-SHA256SUMS" ] || fail "missing provenance checksums"
grep -q '^schema_version=1$' "$stage/DEPLOYMENT-PROVENANCE.env" || fail "schema missing"
grep -Fxq 'stable_state_schema=1' "$stage/DEPLOYMENT-PROVENANCE.env" || fail "stable state schema metadata missing"
grep -Fxq 'stable_state_root=/jffs/home-edge-bootstrap-state' "$stage/DEPLOYMENT-PROVENANCE.env" || fail "stable state root metadata missing"
grep -Fxq 'active_mapping_migrator=scripts/migrate-router-state.sh|scripts/migrate-router-state.sh' "$stage/DEPLOYMENT-PROVENANCE.env" || fail "migrator mapping metadata missing"
grep -Fxq 'active_mapping_compatibility=stable-state-compatibility/v1|/jffs/scripts/home-edge-policy.local' "$stage/DEPLOYMENT-PROVENANCE.env" || fail "compatibility mapping metadata missing"
grep -q '^source_kind=git$' "$stage/DEPLOYMENT-PROVENANCE.env" || fail "git source kind missing"
grep -q "^source_commit=$source_commit$" "$stage/DEPLOYMENT-PROVENANCE.env" || fail "source commit mismatch"
content_id=$(sed -n 's/^content_id=//p' "$stage/DEPLOYMENT-PROVENANCE.env")
[ "$content_id" = "$(sha256sum "$stage/DEPLOYMENT-CONTENT-SHA256SUMS" | awk '{print $1}')" ] || fail "content id does not hash actual checksum bytes"
(cd "$stage" && sha256sum -c DEPLOYMENT-CONTENT-SHA256SUMS >/dev/null) || fail "staged bytes do not match provenance"
grep -Fq 'scripts/migrate-router-state.sh' "$stage/DEPLOYMENT-CONTENT-SHA256SUMS" || fail "migrator is absent from managed content hashes"
if grep -Fq 'credential.invalid' "$stage/DEPLOYMENT-CONTENT-SHA256SUMS" "$stage/DEPLOYMENT-PROVENANCE.env"; then
  fail "operator state content leaked into provenance"
fi
if grep -Eq '  (SUBSCRIPTION\.local|policy\.local|cache/subscription\.yaml)$' "$stage/DEPLOYMENT-CONTENT-SHA256SUMS"; then
  fail "operator state files leaked into provenance hashes"
fi

match_output=$(HOME_EDGE_INSTALL_DIR="$stage" HOME_EDGE_ROUTER_SCRIPT_DIR="$active" HOME_EDGE_EXPECTED_SOURCE_KIND=git HOME_EDGE_EXPECTED_SOURCE_COMMIT="$source_commit" sh "$repo/scripts/verify-deployment-provenance.sh")
printf '%s\n' "$match_output" | grep -q '^deployment_provenance_state=match$' || fail "matching deployment not reported"
printf '%s\n' "$match_output" | grep -q "^deployment_source_commit=$source_commit$" || fail "safe source commit missing"
printf '%s\n' "$match_output" | grep -q "^deployment_content_id=$content_id$" || fail "safe content id missing"
if printf '%s\n' "$match_output" | grep -q 'private-marker\|README.md\|home-edge-self-heal'; then fail "verification leaked content or managed paths"; fi

unknown_output=$(HOME_EDGE_INSTALL_DIR="$stage" HOME_EDGE_ROUTER_SCRIPT_DIR="$active" HOME_EDGE_EXPECTED_SOURCE_KIND=unknown sh "$repo/scripts/verify-deployment-provenance.sh")
printf '%s\n' "$unknown_output" | grep -q '^deployment_provenance_state=unavailable$' || fail "unbound expected source was reported as a match"

rm -f "$active/home-edge-subscription-runtime-evidence.sh"
missing_helper_output=$(HOME_EDGE_INSTALL_DIR="$stage" HOME_EDGE_ROUTER_SCRIPT_DIR="$active" HOME_EDGE_EXPECTED_SOURCE_KIND=git HOME_EDGE_EXPECTED_SOURCE_COMMIT="$source_commit" sh "$repo/scripts/verify-deployment-provenance.sh")
printf '%s\n' "$missing_helper_output" | grep -q '^deployment_provenance_state=drift$' || fail "missing deployed runtime evidence helper was not reported as drift"
cp "$stage/scripts/subscription-runtime-evidence.sh" "$active/home-edge-subscription-runtime-evidence.sh"

rm -f "$active/home-edge-configure-dns.sh"
missing_dns_helper_output=$(HOME_EDGE_INSTALL_DIR="$stage" HOME_EDGE_ROUTER_SCRIPT_DIR="$active" HOME_EDGE_EXPECTED_SOURCE_KIND=git HOME_EDGE_EXPECTED_SOURCE_COMMIT="$source_commit" sh "$repo/scripts/verify-deployment-provenance.sh")
printf '%s\n' "$missing_dns_helper_output" | grep -q '^deployment_provenance_state=drift$' || fail "missing deployed DNS helper was not reported as drift"
cp "$stage/scripts/configure-shellcrash-dns.sh" "$active/home-edge-configure-dns.sh"

rm -f "$active/home-edge-configure-service-rules.sh"
missing_service_helper_output=$(HOME_EDGE_INSTALL_DIR="$stage" HOME_EDGE_ROUTER_SCRIPT_DIR="$active" HOME_EDGE_EXPECTED_SOURCE_KIND=git HOME_EDGE_EXPECTED_SOURCE_COMMIT="$source_commit" sh "$repo/scripts/verify-deployment-provenance.sh")
printf '%s\n' "$missing_service_helper_output" | grep -q '^deployment_provenance_state=drift$' || fail "missing deployed service-rules helper was not reported as drift"
cp "$stage/scripts/configure-shellcrash-service-rules.sh" "$active/home-edge-configure-service-rules.sh"
printf '%s\n' '# changed active service helper' >>"$active/home-edge-configure-service-rules.sh"
changed_service_helper_output=$(HOME_EDGE_INSTALL_DIR="$stage" HOME_EDGE_ROUTER_SCRIPT_DIR="$active" HOME_EDGE_EXPECTED_SOURCE_KIND=git HOME_EDGE_EXPECTED_SOURCE_COMMIT="$source_commit" sh "$repo/scripts/verify-deployment-provenance.sh")
printf '%s\n' "$changed_service_helper_output" | grep -q '^deployment_provenance_state=drift$' || fail "changed deployed service-rules helper was not reported as drift"
cp "$stage/scripts/configure-shellcrash-service-rules.sh" "$active/home-edge-configure-service-rules.sh"

rm -f "$active/home-edge-prefetch-shellcrash-data.sh"
missing_data_helper_output=$(HOME_EDGE_INSTALL_DIR="$stage" HOME_EDGE_ROUTER_SCRIPT_DIR="$active" HOME_EDGE_EXPECTED_SOURCE_KIND=git HOME_EDGE_EXPECTED_SOURCE_COMMIT="$source_commit" sh "$repo/scripts/verify-deployment-provenance.sh")
printf '%s\n' "$missing_data_helper_output" | grep -q '^deployment_provenance_state=drift$' || fail "missing deployed data prefetch helper was not reported as drift"
cp "$stage/scripts/prefetch-shellcrash-data.sh" "$active/home-edge-prefetch-shellcrash-data.sh"

rm -f "$active/home-edge-start-shellcrash.sh"
missing_boot_helper_output=$(HOME_EDGE_INSTALL_DIR="$stage" HOME_EDGE_ROUTER_SCRIPT_DIR="$active" HOME_EDGE_EXPECTED_SOURCE_KIND=git HOME_EDGE_EXPECTED_SOURCE_COMMIT="$source_commit" sh "$repo/scripts/verify-deployment-provenance.sh")
printf '%s\n' "$missing_boot_helper_output" | grep -q '^deployment_provenance_state=drift$' || fail "missing deployed ShellCrash boot helper was not reported as drift"
cp "$stage/scripts/start-shellcrash-at-boot.sh" "$active/home-edge-start-shellcrash.sh"

for service_helper in service-health configure-service-health service-health-preflight scheduled-ready; do
  case "$service_helper" in
    scheduled-ready|service-health-preflight) service_source="$stage/adapters/merlin/$service_helper.sh" ;;
    *) service_source="$stage/scripts/$service_helper.sh" ;;
  esac
  service_active="$active/home-edge-$service_helper.sh"
  rm -f "$service_active"
  service_drift=$(HOME_EDGE_INSTALL_DIR="$stage" HOME_EDGE_ROUTER_SCRIPT_DIR="$active" HOME_EDGE_EXPECTED_SOURCE_KIND=git HOME_EDGE_EXPECTED_SOURCE_COMMIT="$source_commit" sh "$repo/scripts/verify-deployment-provenance.sh")
  printf '%s\n' "$service_drift" | grep -q '^deployment_provenance_state=drift$' || fail "missing deployed service health helper was not reported as drift"
  cp "$service_source" "$service_active"
  printf '%s\n' '# changed service health helper' >>"$service_active"
  service_drift=$(HOME_EDGE_INSTALL_DIR="$stage" HOME_EDGE_ROUTER_SCRIPT_DIR="$active" HOME_EDGE_EXPECTED_SOURCE_KIND=git HOME_EDGE_EXPECTED_SOURCE_COMMIT="$source_commit" sh "$repo/scripts/verify-deployment-provenance.sh")
  printf '%s\n' "$service_drift" | grep -q '^deployment_provenance_state=drift$' || fail "changed deployed service health helper was not reported as drift"
  cp "$service_source" "$service_active"
done

printf '%s\n' '# drift' >>"$active/home-edge-policy.local"
bridge_drift_output=$(HOME_EDGE_INSTALL_DIR="$stage" HOME_EDGE_ROUTER_SCRIPT_DIR="$active" HOME_EDGE_EXPECTED_SOURCE_KIND=git HOME_EDGE_EXPECTED_SOURCE_COMMIT="$source_commit" sh "$repo/scripts/verify-deployment-provenance.sh")
printf '%s\n' "$bridge_drift_output" | grep -q '^deployment_provenance_state=drift$' || fail "drifted compatibility bridge was not reported as drift"
sed '$d' "$active/home-edge-policy.local" >"$active/home-edge-policy.local.tmp"
mv "$active/home-edge-policy.local.tmp" "$active/home-edge-policy.local"

printf '%s\n' '# drift' >>"$active/home-edge-subscription-runtime-evidence.sh"
helper_drift_output=$(HOME_EDGE_INSTALL_DIR="$stage" HOME_EDGE_ROUTER_SCRIPT_DIR="$active" HOME_EDGE_EXPECTED_SOURCE_KIND=git HOME_EDGE_EXPECTED_SOURCE_COMMIT="$source_commit" sh "$repo/scripts/verify-deployment-provenance.sh")
printf '%s\n' "$helper_drift_output" | grep -q '^deployment_provenance_state=drift$' || fail "drifted deployed runtime evidence helper was not reported as drift"
cp "$stage/scripts/subscription-runtime-evidence.sh" "$active/home-edge-subscription-runtime-evidence.sh"

printf '%s\n' '# drift' >>"$active/home-edge-self-heal.sh"
drift_output=$(HOME_EDGE_INSTALL_DIR="$stage" HOME_EDGE_ROUTER_SCRIPT_DIR="$active" HOME_EDGE_EXPECTED_SOURCE_KIND=git HOME_EDGE_EXPECTED_SOURCE_COMMIT="$source_commit" sh "$repo/scripts/verify-deployment-provenance.sh")
printf '%s\n' "$drift_output" | grep -q '^deployment_provenance_state=drift$' || fail "active drift not detected"

rm -f "$stage/DEPLOYMENT-PROVENANCE.env"
missing_output=$(HOME_EDGE_INSTALL_DIR="$stage" HOME_EDGE_ROUTER_SCRIPT_DIR="$active" sh "$repo/scripts/verify-deployment-provenance.sh")
printf '%s\n' "$missing_output" | grep -q '^deployment_provenance_state=missing$' || fail "missing provenance not reported"

echo "deployment_provenance_fixture_tests=ok"
