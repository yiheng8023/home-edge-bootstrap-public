#!/bin/sh
# Read-only BusyBox-compatible verification of deployed managed bytes.
set -u

install_dir=${HOME_EDGE_INSTALL_DIR:-/jffs/home-edge-bootstrap}
script_dir=${HOME_EDGE_ROUTER_SCRIPT_DIR:-/jffs/scripts}
expected_kind=${HOME_EDGE_EXPECTED_SOURCE_KIND:-unknown}
expected_commit=${HOME_EDGE_EXPECTED_SOURCE_COMMIT:-unknown}
expected_version=${HOME_EDGE_EXPECTED_SOURCE_VERSION:-unknown}
metadata="$install_dir/DEPLOYMENT-PROVENANCE.env"
sums="$install_dir/DEPLOYMENT-CONTENT-SHA256SUMS"

emit() {
  echo "deployment_provenance_state=$1"
  echo "deployment_source_commit=${source_commit:-unavailable}"
  echo "deployment_source_version=${source_version:-unavailable}"
  echo "deployment_source_tree_state=${source_tree_state:-unavailable}"
  echo "deployment_content_id=${content_id:-unavailable}"
}
value() { awk -F= -v key="$1" '$1 == key { print substr($0, index($0, "=") + 1); exit }' "$metadata" 2>/dev/null; }
hash_file() {
  if which sha256sum >/dev/null 2>&1; then sha256sum "$1" 2>/dev/null | awk '{print $1}'
  elif which shasum >/dev/null 2>&1; then shasum -a 256 "$1" 2>/dev/null | awk '{print $1}'
  elif which openssl >/dev/null 2>&1; then openssl dgst -sha256 "$1" 2>/dev/null | awk '{print $NF}'
  else return 127
  fi
}
hash_stream() {
  if which sha256sum >/dev/null 2>&1; then sha256sum 2>/dev/null | awk '{print $1}'
  elif which shasum >/dev/null 2>&1; then shasum -a 256 2>/dev/null | awk '{print $1}'
  elif which openssl >/dev/null 2>&1; then openssl dgst -sha256 2>/dev/null | awk '{print $NF}'
  else return 127
  fi
}

source_commit=unavailable
source_version=unavailable
content_id=unavailable
[ -s "$metadata" ] && [ -s "$sums" ] || { emit missing; exit 0; }
schema_version=$(value schema_version)
stable_state_schema=$(value stable_state_schema)
stable_state_root=$(value stable_state_root)
active_mapping_migrator=$(value active_mapping_migrator)
active_mapping_compatibility=$(value active_mapping_compatibility)
source_kind=$(value source_kind)
source_commit=$(value source_commit)
source_tree_state=$(value source_tree_state)
source_version=$(value source_version)
content_id=$(value content_id)
case "$schema_version:$source_kind:$source_tree_state" in
  1:git:clean|1:git:dirty|1:release:not_applicable|1:non_git:not_applicable) ;;
  *) emit drift; exit 0 ;;
esac
[ "$stable_state_schema" = 1 ] &&
  [ "$stable_state_root" = /jffs/home-edge-bootstrap-state ] &&
  [ "$active_mapping_migrator" = 'scripts/migrate-router-state.sh|scripts/migrate-router-state.sh' ] &&
  [ "$active_mapping_compatibility" = 'stable-state-compatibility/v1|/jffs/scripts/home-edge-policy.local' ] || { emit drift; exit 0; }
case "$source_commit" in non-git) ;; *[!0-9a-f]*|'') emit drift; exit 0 ;; esac
[ "$source_commit" = non-git ] || [ ${#source_commit} -eq 40 ] || { emit drift; exit 0; }
case "$content_id" in *[!0-9a-f]*|'') emit drift; exit 0 ;; esac
[ ${#content_id} -eq 64 ] || { emit drift; exit 0; }
actual_content_id=$(hash_file "$sums")
hash_status=$?
[ "$hash_status" -ne 127 ] || { emit unavailable; exit 0; }
[ "$actual_content_id" = "$content_id" ] || { emit drift; exit 0; }

while IFS= read -r line || [ -n "$line" ]; do
  expected_hash=${line%% *}
  remainder=${line#* }
  case "$remainder" in
    ' '*) path=${remainder# } ;;
    \**) path=${remainder#\*} ;;
    *) emit drift; exit 0 ;;
  esac
  case "$expected_hash" in *[!0-9a-f]*|'') emit drift; exit 0 ;; esac
  case "$path" in ''|/*|..|../*|*/../*|*/..) emit drift; exit 0 ;; esac
  [ ${#expected_hash} -eq 64 ] || { emit drift; exit 0; }
  [ -f "$install_dir/$path" ] || { emit drift; exit 0; }
  [ "$(hash_file "$install_dir/$path")" = "$expected_hash" ] || { emit drift; exit 0; }
done <"$sums"

for mapping in \
  'config/policy.env|home-edge-policy.env' \
  'scripts/self-heal.sh|home-edge-self-heal.sh' \
  'scripts/update-sub.sh|home-edge-update-sub.sh' \
  'scripts/subscription-runtime-evidence.sh|home-edge-subscription-runtime-evidence.sh' \
  'scripts/verify-bundle.sh|home-edge-verify-bundle.sh' \
  'scripts/reconcile-self-heal-registration.sh|home-edge-reconcile-self-heal.sh' \
  'scripts/home-edge-secure-temp.sh|home-edge-secure-temp.sh' \
  'scripts/configure-shellcrash-dns.sh|home-edge-configure-dns.sh' \
  'scripts/prefetch-shellcrash-data.sh|home-edge-prefetch-shellcrash-data.sh' \
  'scripts/start-shellcrash-at-boot.sh|home-edge-start-shellcrash.sh'
do
  source_path=${mapping%%|*}
  active_name=${mapping#*|}
  [ -f "$install_dir/$source_path" ] && [ -f "$script_dir/$active_name" ] || { emit drift; exit 0; }
  [ "$(hash_file "$install_dir/$source_path")" = "$(hash_file "$script_dir/$active_name")" ] || { emit drift; exit 0; }
done

# Service rules were added after the original kit. When shipped, their active
# copy is part of deployment integrity just like the DNS and boot helpers.
if [ -f "$install_dir/scripts/configure-shellcrash-service-rules.sh" ]; then
  service_rules_active="$script_dir/home-edge-configure-service-rules.sh"
  [ -f "$service_rules_active" ] || { emit drift; exit 0; }
  [ "$(hash_file "$install_dir/scripts/configure-shellcrash-service-rules.sh")" = "$(hash_file "$service_rules_active")" ] || { emit drift; exit 0; }
fi

# The scheduling contract is optional on older kits.
if [ -f "$install_dir/adapters/merlin/scheduled-ready.sh" ]; then
  active="$script_dir/home-edge-scheduled-ready.sh"
  [ -f "$active" ] && [ ! -L "$active" ] || { emit drift; exit 0; }
  [ "$(hash_file "$install_dir/adapters/merlin/scheduled-ready.sh")" = "$(hash_file "$active")" ] || { emit drift; exit 0; }
fi

# Old kits remain valid; a kit that includes the updater must verify all its active helpers.
if [ -f "$install_dir/scripts/service-health.sh" ]; then
  for mapping in \
    'scripts/service-health.sh|home-edge-service-health.sh' \
    'scripts/configure-service-health.sh|home-edge-configure-service-health.sh' \
    'adapters/merlin/service-health-preflight.sh|home-edge-service-health-preflight.sh'; do
    source_path=${mapping%%|*}; active_name=${mapping#*|}
    [ -f "$script_dir/$active_name" ] || { emit drift; exit 0; }
    [ "$(hash_file "$install_dir/$source_path")" = "$(hash_file "$script_dir/$active_name")" ] || { emit drift; exit 0; }
  done
fi

if [ -f "$install_dir/scripts/subscription-auto.sh" ]; then
  for mapping in 'subscription-auto.sh|home-edge-subscription-auto.sh' 'subscription-tools.sh|home-edge-subscription-tools.sh' 'subscription-merge.jq|home-edge-subscription-merge.jq' 'configure-dashboard-defaults.sh|home-edge-configure-dashboard-defaults.sh' 'dashboard-defaults.js|home-edge-dashboard-defaults.js'; do
    source_path="scripts/${mapping%%|*}"; active_name=${mapping#*|}
    [ -f "$install_dir/$source_path" ] && [ -f "$script_dir/$active_name" ] || { emit drift; exit 0; }
    [ "$(hash_file "$install_dir/$source_path")" = "$(hash_file "$script_dir/$active_name")" ] || { emit drift; exit 0; }
  done
fi

[ -f "$install_dir/scripts/migrate-router-state.sh" ] || { emit drift; exit 0; }
compatibility_bridge="$script_dir/home-edge-policy.local"
[ -f "$compatibility_bridge" ] || { emit drift; exit 0; }
expected_bridge_hash=$(printf '%s\n' \
  '# home-edge-bootstrap-owned: stable-state-compatibility/v1' \
  'SUBSCRIPTION_FILE=/jffs/home-edge-bootstrap-state/SUBSCRIPTION.local' \
  'SUBSCRIPTION_CACHE=/jffs/home-edge-bootstrap-state/cache/subscription.yaml' \
  'SUBSCRIPTION_BACKUP_DIR=/jffs/home-edge-bootstrap-state/backups/subscription' \
  '[ ! -r /jffs/home-edge-bootstrap-state/policy.local ] || . /jffs/home-edge-bootstrap-state/policy.local' | hash_stream)
[ -n "$expected_bridge_hash" ] || { emit unavailable; exit 0; }
[ "$(hash_file "$compatibility_bridge")" = "$expected_bridge_hash" ] || { emit drift; exit 0; }

case "$expected_kind" in
  git)
    [ "$source_kind" = git ] && [ "$source_tree_state" = clean ] && [ "$source_commit" = "$expected_commit" ] || { emit drift; exit 0; }
    ;;
  release)
    [ "$source_kind" = release ] && [ "$source_version" = "$expected_version" ] || { emit drift; exit 0; }
    ;;
  unknown) emit unavailable; exit 0 ;;
  *) emit unavailable; exit 0 ;;
esac
emit match
