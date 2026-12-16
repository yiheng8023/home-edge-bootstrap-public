#!/bin/sh
# home-edge-scheduled-readiness/v1
# Merlin/ShellCrash adapter. 0 = ready, 75 = defer, other = adapter error.
set -u
umask 077
[ "$#" = 1 ] && [ "$1" = --scheduled-ready ] || exit 2
state_dir="${HOME_EDGE_STATE_ROOT:-/jffs/home-edge-bootstrap-state}"
case "$state_dir" in /*) ;; *) exit 2 ;; esac

# Scheduled work needs a credible wall clock for TLS, cooldowns and receipts.
# The proxy itself may be required to reach the time peers, so keep this check
# out of the start/recovery path. Never change the clock or the firmware flag.
defer() {
  printf 'scheduled_readiness=deferred reason=%s\n' "$1"
  exit 75
}

# Reuse a successful query for at most an hour within one boot. A clock step,
# reboot, unreadable cache or missing monotonic time forces a fresh observation.
clock_query() (
  here=$(CDPATH= cd "$(dirname "$0")" && pwd) || exit 1
  [ -r "$here/home-edge-secure-temp.sh" ] || exit 1
  . "$here/home-edge-secure-temp.sh"
  cache_root=${HOME_EDGE_CLOCK_CACHE_DIR:-/tmp/home-edge-clock}
  case "$cache_root" in /*) ;; *) exit 1 ;; esac
  if ! mkdir "$cache_root" 2>/dev/null; then
    [ -d "$cache_root" ] && [ ! -L "$cache_root" ] || exit 1
    # Some Merlin builds omit BusyBox id. Use the process effective UID.
    owner=$(awk '/^Uid:/ {print $3;exit}' /proc/self/status 2>/dev/null || id -u 2>/dev/null) || exit 1
    case "$owner" in ''|*[!0-9]*) exit 1 ;; esac
    ls -nd "$cache_root" | awk -v uid="$owner" '$1=="drwx------" && $3==uid {ok=1} END {exit !ok}' || exit 1
  fi
  boot=$(cat /proc/sys/kernel/random/boot_id 2>/dev/null || :)
  up=$(awk '{print int($1)}' /proc/uptime 2>/dev/null || :)
  if [ -n "$boot" ] && [ -n "$up" ] && [ -f "$cache_root/ok" ] && [ ! -L "$cache_root/ok" ] &&
    awk -v boot="$boot" -v up="$up" -v now="$now" '
      NF==3 && $1==boot && $2~/^[0-9]+$/ && $3~/^[0-9]+$/ {
        elapsed=up-$2; skew=(now-$3)-elapsed
        ok=(elapsed>=0 && elapsed<3600 && skew>=-3 && skew<=3)
      }
      END {exit !(NR==1 && ok)}' "$cache_root/ok"; then
    echo peer_recent
    exit 0
  fi
  set --
  for key in ntp_server0 ntp_server1; do
    peer=$(nvram get "$key" 2>/dev/null || :)
    case "$peer" in ''|-*|*[!A-Za-z0-9.:_-]*) continue ;; esac
    set -- "$@" -p "$peer"
  done
  [ "$#" -gt 0 ] || exit 1
  # Different firmwares ship unrelated programs named ntp. Require the
  # read-only option explicitly and never use a set-time fallback.
  ntp --help 2>&1 | grep -Eq '^[[:space:]]*-w[[:space:]]+Do not set time' || exit 1
  work=$(home_edge_secure_temp -d "$cache_root/query.XXXXXX") || exit 1
  query_pid=
  finish_query() {
    if [ -n "$query_pid" ]; then
      kill -KILL "$query_pid" 2>/dev/null || :
      wait "$query_pid" 2>/dev/null || :
    fi
    rm -f "$work/reply" "$work/ok"
    rmdir "$work" 2>/dev/null || :
  }
  trap finish_query EXIT
  trap 'exit 1' HUP INT TERM
  ntp -wd "$@" >"$work/reply" 2>&1 &
  query_pid=$!
  count=0
  while [ "$count" -lt 7 ]; do
    sleep 1
    if awk '/reply from / {
      delta=99; level=0; synced=0
      for(i=1;i<=NF;i++) {
        if($i~/^offset:[+-]?[0-9]+[.][0-9]+$/) delta=substr($i,8)+0
        if($i~/^strat:[0-9]+$/) level=substr($i,7)+0
        if($i~/^status:0x(1[cC]|24)$/) synced=1
      }
      if(synced && level>0 && level<16 && delta>=-2 && delta<=2) ok=1
    } END{exit !ok}' "$work/reply"; then
      if [ -n "$boot" ] && [ -n "$up" ] && [ ! -d "$cache_root/ok" ] && [ ! -L "$cache_root/ok" ]; then
        printf '%s %s %s\n' "$boot" "$up" "$now" >"$work/ok" && mv -f "$work/ok" "$cache_root/ok" || :
      fi
      echo peer_checked
      exit 0
    fi
    kill -0 "$query_pid" 2>/dev/null || exit 1
    count=$((count+1))
  done
  exit 1
)

[ ! -e "$state_dir/service-health-setup.pending" ] || defer service_recovery_pending
for transaction in "$state_dir"/subscription-auto/transactions/tx-*; do
  [ ! -d "$transaction" ] || [ -f "$transaction/accepted" ] || [ -f "$transaction/rolled-back" ] || defer subscription_recovery_pending
done
core_pid=$(pidof CrashCore 2>/dev/null || :)
case "$core_pid" in ''|0|*[!0-9]*) defer core_not_ready ;; esac
now=$(date +%s 2>/dev/null || :)
case "$now" in ''|*[!0-9]*) defer clock_invalid ;; esac
[ "$now" -ge 1704067200 ] 2>/dev/null || defer clock_invalid
case "$(nvram get ntp_ready 2>/dev/null || :)" in
  1) clock=firmware ;;
  0) clock=$(clock_query) || defer clock_unconfirmed ;;
  '') clock=plausible_only ;; # Firmware without the readiness attribute.
  *) defer clock_unconfirmed ;;
esac
[ "$(pidof CrashCore 2>/dev/null)" = "$core_pid" ] || defer core_changed
printf 'scheduled_readiness=ready clock=%s\n' "$clock"
