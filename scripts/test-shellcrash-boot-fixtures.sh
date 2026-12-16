#!/bin/sh
set -eu

repo=$(CDPATH= cd "$(dirname "$0")/.." && pwd)
sut="$repo/scripts/start-shellcrash-at-boot.sh"
tmp=$(mktemp -d "/tmp/home-edge-shellcrash-boot-test.XXXXXX") || exit 1
cleanup() { case "$tmp" in /tmp/home-edge-shellcrash-boot-test.*) rm -rf "$tmp" ;; esac; }
trap cleanup EXIT HUP INT TERM

fail() {
  echo "shellcrash_boot_fixture_tests=failed" >&2
  echo "$*" >&2
  exit 1
}

[ -s "$sut" ] || fail "missing ShellCrash boot starter"
grep -Fq 'HOME_EDGE_SHELLCRASH_BOOT_DELAY:-90' "$sut" ||
  fail "default boot recovery delay must remain behind the native 60-second start"

fakebin="$tmp/fakebin"
mkdir -p "$fakebin"
cat >"$fakebin/pidof" <<'EOF'
#!/bin/sh
[ "${PIDOF_RUNNING:-0}" = "1" ] || [ -f "$HOME_EDGE_SHELLCRASH_DIR/running" ] || exit 1
printf '%s\n' 4242
EOF
chmod 755 "$fakebin/pidof"

make_root() {
  name="$1"
  root="$tmp/$name"
  mkdir -p "$root/jffs/ShellCrash/task" "$root/jffs/home-edge-bootstrap-state/runtime"
  cat >"$root/jffs/ShellCrash/start.sh" <<EOF
#!/bin/sh
printf '%s\n' start >>"$root/start.count"
[ "\${MOCK_NO_START:-0}" = 1 ] || : >"$root/jffs/ShellCrash/running"
exit 0
EOF
  chmod 755 "$root/jffs/ShellCrash/start.sh"
  : >"$root/jffs/ShellCrash/task/bfstart"
  : >"$root/jffs/ShellCrash/task/afstart"
  printf '%s\n' protected-core >"$root/jffs/home-edge-bootstrap-state/runtime/mihomo-linux-arm64.gz"
  printf '%s\n' "$root"
}

run_starter() {
  root="$1"
  shift
  PATH="$fakebin:$PATH" \
    PIDOF_RUNNING="${PIDOF_RUNNING:-0}" \
    HOME_EDGE_SHELLCRASH_DIR="$root/jffs/ShellCrash" \
    HOME_EDGE_STATE_ROOT="$root/jffs/home-edge-bootstrap-state" \
    HOME_EDGE_SHELLCRASH_BOOT_DELAY=0 \
    HOME_EDGE_SHELLCRASH_BOOT_LOCK="$root/boot.lock" \
    HOME_EDGE_SHELLCRASH_BOOT_LOG="$root/boot.log" \
    "$@" sh "$sut"
}

already=$(make_root already)
PIDOF_RUNNING=1 run_starter "$already"
[ ! -e "$already/start.count" ] || fail "already-running core was restarted"
grep -q 'state=ready reason=already_running' "$already/boot.log" ||
  fail "already-running state was not reported"

unsafe=$(make_root unsafe)
printf '%s\n' '/jffs/ShellCrash/task/task.sh 101 服务启动前启动ShellCrash服务' >"$unsafe/jffs/ShellCrash/task/bfstart"
if PIDOF_RUNNING=0 run_starter "$unsafe"; then
  fail "recursive startup task should block boot recovery"
fi
[ ! -e "$unsafe/start.count" ] || fail "unsafe automatic tasks still dispatched startup"
grep -q 'state=blocked reason=unsafe_automatic_tasks' "$unsafe/boot.log" ||
  fail "unsafe automatic task reason was not reported"

disabled=$(make_root disabled)
: >"$disabled/jffs/ShellCrash/.dis_startup"
PIDOF_RUNNING=0 run_starter "$disabled"
[ ! -e "$disabled/start.count" ] || fail "manual disable marker was ignored"
grep -q 'state=skipped reason=manually_disabled' "$disabled/boot.log" ||
  fail "manual disable state was not reported"

prior_error=$(make_root prior-error)
: >"$prior_error/jffs/ShellCrash/.start_error"
PIDOF_RUNNING=0 run_starter "$prior_error"
[ ! -e "$prior_error/start.count" ] || fail "prior start error marker was ignored"
grep -q 'state=skipped reason=prior_start_error' "$prior_error/boot.log" ||
  fail "prior start error state was not reported"

recovery=$(make_root recovery)
PIDOF_RUNNING=0 run_starter "$recovery"
[ "$(wc -l <"$recovery/start.count")" -eq 1 ] || fail "boot recovery did not dispatch exactly once"
[ -s "$recovery/jffs/ShellCrash/CrashCore.gz" ] || fail "protected core was not restored"
cmp -s \
  "$recovery/jffs/home-edge-bootstrap-state/runtime/mihomo-linux-arm64.gz" \
  "$recovery/jffs/ShellCrash/CrashCore.gz" ||
  fail "restored ShellCrash core differs from protected source"
[ ! -e "$recovery/boot.lock" ] || fail "boot lock remained after dispatch"
grep -q 'state=dispatched' "$recovery/boot.log" || fail "dispatch state was not reported"

locked=$(make_root locked)
mkdir "$locked/boot.lock"
PIDOF_RUNNING=0 run_starter "$locked"
[ ! -e "$locked/start.count" ] || fail "existing boot lock was ignored"
grep -q 'state=skipped reason=start_already_in_progress' "$locked/boot.log" ||
  fail "existing boot lock state was not reported"

grep -q 'state=ready reason=core_observed' "$recovery/boot.log" || fail "start dispatch was never verified"
printf '%s\n' '#!/bin/sh' 'exit 0' >"$fakebin/sleep"
chmod +x "$fakebin/sleep"
silent=$(make_root silent)
if run_starter "$silent" env MOCK_NO_START=1; then fail "successful dispatch without a process was called ready"; fi
grep -q 'state=unconfirmed' "$silent/boot.log" || fail "missing unconfirmed process state"
[ "$(wc -l <"$silent/start.count")" -eq 1 ] || fail "uncertain start was replayed"

# Run against an installed copy. Stubs never contact a network or change time.
ready=$(make_root readiness)
# macOS aliases /tmp to /private/tmp. Only the fixture root gets resolved.
# The subscription worker must still reject symlinks in supplied paths.
ready=$(CDPATH= cd -P "$ready" && pwd -P)
mkdir "$ready/bin"
cp "$repo/adapters/merlin/scheduled-ready.sh" "$ready/bin/home-edge-scheduled-ready.sh"
cp "$repo/scripts/home-edge-secure-temp.sh" "$ready/bin/"
cp "$repo/scripts/subscription-auto.sh" "$ready/bin/home-edge-subscription-auto.sh"
cat >"$fakebin/nvram" <<'EOF'
#!/bin/sh
case "$2" in
  ntp_ready) echo "$MOCK_NTP" ;;
  ntp_server0) echo time.example.test ;;
  ntp_server1) echo '-invalid' ;;
esac
EOF
cat >"$fakebin/ntp" <<'EOF'
#!/bin/sh
if [ "$1" = --help ]; then echo '  -w Do not set time (only query peers)'; exit 0; fi
[ "$*" = '-wd -p time.example.test' ] || exit 3
printf 'reply from example: offset:%s strat:2 status:0x24\n' "$MOCK_OFFSET"
EOF
cat >"$fakebin/date" <<'EOF'
#!/bin/sh
echo "$MOCK_NOW"
EOF
chmod +x "$fakebin/date" "$fakebin/nvram" "$fakebin/ntp"
check_ready() {
  result=0
  PATH="$fakebin:$PATH" PIDOF_RUNNING="$1" MOCK_NTP="$2" MOCK_NOW="$3" MOCK_OFFSET="$4" \
    HOME_EDGE_CLOCK_CACHE_DIR="$ready/cache-${7:-$5}" HOME_EDGE_STATE_ROOT="$ready/jffs/home-edge-bootstrap-state" \
    sh "$ready/bin/home-edge-scheduled-ready.sh" --scheduled-ready >"$ready/result" || result=$?
  [ "$result" = "$6" ] && grep -q "$5" "$ready/result" || fail "unexpected readiness for $5 ($result)"
}
check_ready 0 1 1800000000 0 core_not_ready 75
check_ready 1 1 0 0 clock_invalid 75
check_ready 1 1 1800000000 0 firmware 0
check_ready 1 '' 1800000000 0 plausible_only 0
# The read-only probe is asynchronous. Use real sleep only for these two tests.
rm -f "$fakebin/sleep"
check_ready 1 0 1800000000 0.025 peer_checked 0
if [ -s "$ready/cache-peer_checked/ok" ]; then
  check_ready 1 0 1800000001 99.000 peer_recent 0 peer_checked
  check_ready 1 0 1800010000 99.000 clock_unconfirmed 75 peer_checked
fi
check_ready 1 0 1800000000 99.000 clock_unconfirmed 75
mkdir "$ready/jffs/home-edge-bootstrap-state/service-health-setup.pending"
check_ready 1 1 1800000000 0 service_recovery_pending 75
rmdir "$ready/jffs/home-edge-bootstrap-state/service-health-setup.pending"
mkdir -p "$ready/jffs/home-edge-bootstrap-state/subscription-auto/transactions/tx-stale"
check_ready 1 1 1800000000 0 subscription_recovery_pending 75
: >"$ready/jffs/home-edge-bootstrap-state/subscription-auto/transactions/tx-stale/rolled-back"
check_ready 1 1 1800000000 0 firmware 0
run_tick() {
  PATH="$fakebin:$PATH" MOCK_NOW=0 MOCK_NTP=0 PIDOF_RUNNING=1 \
    SUBSCRIPTION_AUTO_ENABLED=1 SUBSCRIPTION_POLICY_FILE="$ready/no-policy" \
    HOME_EDGE_SHELLCRASH_DIR="$ready/jffs/ShellCrash" \
    SUBSCRIPTION_SOURCE_PROFILE="$ready/jffs/ShellCrash/yamls/config.yaml" \
    SUBSCRIPTION_LIVE_PROFILE="$1/config.yaml" \
    HOME_EDGE_STATE_ROOT="$ready/jffs/home-edge-bootstrap-state" HOME_EDGE_WRITE_LOCK_DIR="$ready/lock" \
    sh "$ready/bin/home-edge-subscription-auto.sh" --tick
}
mkdir "$ready/run"
if ln -s "$ready/run" "$ready/linked-run" 2>/dev/null && [ -L "$ready/linked-run" ]; then
  if run_tick "$ready/linked-run" >"$ready/rejected" 2>&1; then fail "linked runtime accepted"; fi
  grep -q 'subscription_auto=symbolic_link_boundary' "$ready/rejected" || fail "unexpected linked runtime result"
fi
run_tick "$ready/run" >"$ready/tick" || fail "deferred subscription tick failed"
grep -q 'subscription_auto=deferred' "$ready/tick" && [ ! -e "$ready/lock" ] &&
  [ ! -e "$ready/jffs/home-edge-bootstrap-state/subscription-auto/status.json" ] || fail "deferred tick updated subscription state"
echo "shellcrash_boot_fixture_tests=ok"
