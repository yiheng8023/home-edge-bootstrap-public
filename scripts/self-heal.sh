#!/bin/sh
# self-heal.sh — selector self-heal for Mihomo/ShellCrash; DRY-RUN by default
#
# Goal: keep the main selector on a reachable route while minimizing unnecessary switching.
# Region, provider, protocol, node naming, and service-specific policy are optional site-local
# constraints, not project defaults. The controller is the only writer. Optional
# named-egress measurements run in a short-lived, separate process.
#
# Runs on the ROUTER (BusyBox ash). Deps: curl, jq, sort, openssl.
# A direct HEAL_DRY_RUN=1 (default) can sample the current exit without switching.
#
# Env knobs (all optional):
#   CLASH_API   clash/mihomo API endpoint; when blank, auto-discovered
#   CLASH_SECRET   API secret (blank by default)
#   CLASH_SECRET_FILE   one-line private file containing the API secret; ignored when CLASH_SECRET is set
#   CURL_BIN / JQ_BIN   explicit tool paths for restricted Merlin/cron PATH environments
#   HEAL_GROUP  exact writable selector name; blank auto-discovers, excluding manual groups
#   HEAL_GROUP_MATCH_REGEX  preferred main-selector group-name regex
#   HEAL_GROUP_EXCLUDE_REGEX  group-name regex to deprioritize during auto-discovery
#   HEAL_PROBE_URL  reachability probe      default: https://cp.cloudflare.com/generate_204
#   HEAL_ROUTE_REGION_REGEX  optional region/site route constraint; empty means any region
#   HEAL_CANDIDATE_ROUTE_REGEX / HEAL_CANDIDATE_EXCLUDE_REGEX  eligible route names
#   HEAL_PREFERRED_ROUTE_REGEX  preference among eligible routes only
#   HEAL_DELAY_PROBES  repeated quick probes, default 2
#   HEAL_DELAY_TIMEOUT_MS  timeout per latency probe, default 3000
#   HEAL_QUALITY_MODE  auto (capability gated), required, or off
#   HEAL_QUALITY_CONFIG  optional private, absolute HTTPS sampling profile
#   HEAL_MUTATE_NESTED_GROUPS  legacy mode only, 1=allow one nested switch
#   HEAL_DRY_RUN   1=log only (default), 0=actually switch
#   HEAL_LOG    default /tmp/self-heal.log
#   HEAL_VERIFY_ONLY   1=probe current route only and never switch
#   HEAL_OBSERVE_ONLY  1=report controller reachability/authentication only
#   HEAL_MAX_SWITCHES_PER_HOUR  circuit breaker, default 6
#   HEAL_ROLE_GROUPS_ENABLED  1=also keep role groups on safe defaults, default 1
#   HEAL_ROLE_AD_BLOCK_GROUP_REGEX / HEAL_ROLE_AD_BLOCK_TARGET  ad role guardrail
#   HEAL_ROLE_ROUTE_GROUP_MATCH_REGEX / HEAL_ROLE_ROUTE_TARGET_REGEX  opt-in role-route guardrail
set -u
umask 077

if [ -n "${HEAL_POLICY_FILE:-}" ] && [ -r "$HEAL_POLICY_FILE" ]; then
  . "$HEAL_POLICY_FILE"
else
  for f in /jffs/scripts/home-edge-policy.env /jffs/home-edge-bootstrap/config/policy.env ./config/policy.env; do
    [ -r "$f" ] && { . "$f"; break; }
  done
fi

API="${CLASH_API:-}"
SECRET="${CLASH_SECRET:-}"
SECRET_FILE="${CLASH_SECRET_FILE:-}"
CURL_BIN="${CURL_BIN:-}"
JQ_BIN="${JQ_BIN:-}"
GROUP="${HEAL_GROUP:-}"
GROUP_MATCH_RE="${HEAL_GROUP_MATCH_REGEX:-节点选择|代理选择|主选择|自动选择|选择代理|全局选择|默认代理|国外|境外|(^|[^A-Za-z0-9])(PROXY|SELECT|Selector|Fallback|Auto|URL[ _.-]*Test|Load[ _.-]*Balance|Node[ _.-]*(Select|Selector|Choice)|Proxy[ _.-]*(Select|Selector|Choice)|Global[ _.-]*(Proxy|Select|Selector)|Main[ _.-]*(Proxy|Select|Selector)|Default[ _.-]*(Proxy|Select|Selector)|Outbound|Route[ _.-]*(Select|Selector))([^A-Za-z0-9]|$)}"
# Manual intent cannot be overridden by a broad discovery hint. Exact HEAL_GROUP
# remains the operator's explicit authorization for automating such a selector.
GROUP_MANUAL_RE='手动|(^|[^A-Za-z0-9])Manual([^A-Za-z0-9]|$)'
GROUP_EXCLUDE_RE="${HEAL_GROUP_EXCLUDE_REGEX:-广告|拦截|REJECT|DIRECT|直连|微软|Microsoft|苹果|Apple|谷歌|Google|FCM|电报|Telegram|Netflix|NETFLIX|Disney|YouTube|TikTok|媒体|Media|人工智能|(^|[^A-Za-z0-9])AI([^A-Za-z0-9]|$)|漏网|Final|MATCH}"
PROBE_URL="${HEAL_PROBE_URL:-${HEAL_TEST_URL:-https://cp.cloudflare.com/generate_204}}"
REGION_RE="${HEAL_ROUTE_REGION_REGEX:-${HEAL_US_REGEX:-}}"
CANDIDATE_RE="${HEAL_CANDIDATE_ROUTE_REGEX:-.}"
CANDIDATE_EXCLUDE_RE="${HEAL_CANDIDATE_EXCLUDE_REGEX:-^(DIRECT|REJECT)$|广告|广告拦截|Ad[ _.-]*(Block|Reject)|Ads?[ _.-]*(Block|Reject)}"
PREFERRED_RE="${HEAL_PREFERRED_ROUTE_REGEX:-}"
ROLE_GROUPS_ENABLED="${HEAL_ROLE_GROUPS_ENABLED:-1}"
ROLE_AD_GROUP_RE="${HEAL_ROLE_AD_BLOCK_GROUP_REGEX:-广告|广告拦截|Ad[ _.-]*(Block|Reject)|Ads?[ _.-]*(Block|Reject)|Reject}"
ROLE_AD_TARGET="${HEAL_ROLE_AD_BLOCK_TARGET:-REJECT}"
ROLE_ROUTE_GROUP_RE="${HEAL_ROLE_ROUTE_GROUP_MATCH_REGEX:-${HEAL_ROLE_US_GROUP_MATCH_REGEX:-}}"
ROLE_ROUTE_TARGET_RE="${HEAL_ROLE_ROUTE_TARGET_REGEX:-${HEAL_ROLE_US_TARGET_REGEX:-}}"
DELAY_PROBES="${HEAL_DELAY_PROBES:-2}"
DELAY_TIMEOUT_MS="${HEAL_DELAY_TIMEOUT_MS:-3000}"
MUTATE_NESTED_GROUPS="${HEAL_MUTATE_NESTED_GROUPS:-0}"
DRY_RUN="${HEAL_DRY_RUN:-1}"
VERIFY_ONLY="${HEAL_VERIFY_ONLY:-0}"
OBSERVE_ONLY="${HEAL_OBSERVE_ONLY:-0}"
LOG="${HEAL_LOG_OVERRIDE:-${HEAL_LOG:-/tmp/self-heal.log}}"
API_CACHE="${HEAL_API_CACHE:-/tmp/self-heal.api}"
STATE_DIR="${HEAL_STATE_DIR:-/tmp/home-edge-bootstrap}"
SWITCH_JOURNAL="$STATE_DIR/self-heal-switches.log"
MAX_SWITCHES_PER_HOUR="${HEAL_MAX_SWITCHES_PER_HOUR:-6}"
LOCK_DIR="${HEAL_LOCK_DIR:-/tmp/home-edge-bootstrap-write.lock}"
WRITE_LOCK_ALREADY_HELD="${HOME_EDGE_WRITE_LOCK_HELD:-0}"
LOG_MAX_BYTES="${HEAL_LOG_MAX_BYTES:-262144}"
ALLOW_REMOTE_API="${HEAL_ALLOW_REMOTE_API:-0}"
lock_held=0
auth_config=""
quality_mode=${HEAL_QUALITY_MODE:-auto}
quality_config=${HEAL_QUALITY_CONFIG:-}
quality_active=0
quality_stage=
quality_pid=

case "$DELAY_PROBES" in
  ""|*[!0-9]*|0) DELAY_PROBES=2 ;;
esac
case "$DELAY_TIMEOUT_MS" in
  ""|*[!0-9]*|0) DELAY_TIMEOUT_MS=3000 ;;
esac

log() {
  if [ "$OBSERVE_ONLY" = "1" ] || [ "$VERIFY_ONLY" = "1" ]; then
    echo "self-heal: $*" >&2
  else
    echo "$(date '+%F %T') self-heal: $*" >> "$LOG"
  fi
}

find_cmd() {
  name="$1"
  shift
  found=$(which "$name" 2>/dev/null || true)
  if [ -n "$found" ] && [ -x "$found" ]; then
    printf '%s\n' "$found"
    return 0
  fi
  for candidate in "$@"; do
    [ -x "$candidate" ] && {
      printf '%s\n' "$candidate"
      return 0
    }
  done
  return 1
}

resolve_runtime_tools() {
  if [ -n "$CURL_BIN" ]; then
    [ -x "$CURL_BIN" ] || {
      log "ERROR CURL_BIN is not executable"
      return 1
    }
  else
    CURL_BIN=$(find_cmd curl \
      /usr/sbin/curl /usr/bin/curl /bin/curl /opt/bin/curl /opt/usr/bin/curl \
      /jffs/ShellCrash/bin/curl) || {
      log "ERROR curl is required"
      return 1
    }
  fi

  if [ -n "$JQ_BIN" ]; then
    [ -x "$JQ_BIN" ] || {
      log "ERROR JQ_BIN is not executable"
      return 1
    }
  else
    JQ_BIN=$(find_cmd jq \
      /usr/sbin/jq /usr/bin/jq /bin/jq /opt/bin/jq /opt/usr/bin/jq \
      /jffs/ShellCrash/bin/jq) || {
      log "ERROR jq is required"
      return 1
    }
  fi
}

enc() { printf %s "$1" | "$JQ_BIN" -sRr @uri; }

secure_temp_helper=${HOME_EDGE_SECURE_TEMP_HELPER:-}
if [ -z "$secure_temp_helper" ]; then
  source_dir=$(CDPATH= cd "$(dirname "$0")" 2>/dev/null && pwd) || {
    log "ERROR cannot resolve helper directory"
    exit 1
  }
  secure_temp_helper="$source_dir/home-edge-secure-temp.sh"
  [ -r "$secure_temp_helper" ] || secure_temp_helper=/jffs/scripts/home-edge-secure-temp.sh
fi
[ -r "$secure_temp_helper" ] || {
  log "ERROR project secure temporary-path helper is unavailable"
  exit 1
}
. "$secure_temp_helper"

validate_bool() {
  name="$1"
  value="$2"
  case "$value" in
    0|1) ;;
    *) log "ERROR invalid boolean $name=$value; expected 0 or 1"; exit 2 ;;
  esac
}
validate_bool HEAL_DRY_RUN "$DRY_RUN"
validate_bool HEAL_VERIFY_ONLY "$VERIFY_ONLY"
validate_bool HEAL_OBSERVE_ONLY "$OBSERVE_ONLY"
validate_bool HEAL_MUTATE_NESTED_GROUPS "$MUTATE_NESTED_GROUPS"
validate_bool HEAL_ROLE_GROUPS_ENABLED "$ROLE_GROUPS_ENABLED"
validate_bool HOME_EDGE_WRITE_LOCK_HELD "$WRITE_LOCK_ALREADY_HELD"
validate_bool HEAL_ALLOW_REMOTE_API "$ALLOW_REMOTE_API"
case "$quality_mode" in auto|required|off) ;; *) log "ERROR invalid HEAL_QUALITY_MODE"; exit 2 ;; esac

case "$MAX_SWITCHES_PER_HOUR" in ""|*[!0-9]*) MAX_SWITCHES_PER_HOUR=6 ;; esac

cleanup_runtime() {
  if [ -n "$quality_pid" ]; then
    kill -TERM "$quality_pid" 2>/dev/null || true
    wait "$quality_pid" 2>/dev/null || true
    quality_pid=
  fi
  case "$quality_stage" in
    /tmp/home-edge-quality.*) rm -rf "$quality_stage"; quality_stage= ;;
  esac
  case "$auth_config" in ""|-) ;; *) rm -f "$auth_config" 2>/dev/null || true ;; esac
  if [ "$lock_held" = "1" ]; then
    rm -f "$LOCK_DIR/started_at" "$LOCK_DIR/pid" "$LOCK_DIR/operation" 2>/dev/null || true
    rmdir "$LOCK_DIR" 2>/dev/null || true
  fi
}

rotate_log() {
  case "$LOG_MAX_BYTES" in ""|*[!0-9]*|0) LOG_MAX_BYTES=262144 ;; esac
  [ -f "$LOG" ] || return 0
  log_bytes=$(wc -c <"$LOG" 2>/dev/null | tr -d ' ')
  case "$log_bytes" in ""|*[!0-9]*) log_bytes=0 ;; esac
  [ "$log_bytes" -le "$LOG_MAX_BYTES" ] || mv -f "$LOG" "$LOG.1"
}

handle_signal() {
  cleanup_runtime
  trap - EXIT
  exit 130
}

acquire_lock() {
  [ "$WRITE_LOCK_ALREADY_HELD" != "1" ] || { log "INFO inherited global write lock"; return 0; }
  [ -n "$LOCK_DIR" ] && [ "$LOCK_DIR" != "/" ] || { log "ERROR invalid self-heal lock directory"; return 1; }
  case "$LOCK_DIR" in /tmp/?*) ;; *) log "ERROR self-heal lock must remain below /tmp"; return 1 ;; esac
  case "$LOCK_DIR" in *[!A-Za-z0-9_./-]*|*/../*|*/..|*/./*|*/.) log "ERROR unsafe self-heal lock directory"; return 1 ;; esac
  mkdir -p "$(dirname "$LOCK_DIR")" 2>/dev/null || { log "ERROR cannot prepare self-heal lock parent"; return 1; }

  # mkdir is the ownership boundary. A missing or dead PID does not prove that
  # no writer or transaction child is still using an existing lock.
  if ! mkdir "$LOCK_DIR" 2>/dev/null; then
    log "SKIP global write lock held or unavailable; inspect the existing owner before recovery"
    return 2
  fi

  lock_held=1
  date +%s >"$LOCK_DIR/started_at" || return 1
  printf '%s\n' "$$" >"$LOCK_DIR/pid" || return 1
  printf '%s\n' self-heal >"$LOCK_DIR/operation" || return 1
}

capi_url() {
  if [ -z "$auth_config" ]; then
    "$CURL_BIN" -fsS --connect-timeout 1 --max-time 4 "$@"
    return $?
  fi
  if [ "$auth_config" = "-" ]; then
    printf 'header = "Authorization: Bearer %s"\n' "$SECRET" |
      "$CURL_BIN" -fsS --connect-timeout 1 --max-time 4 --config - "$@"
    return $?
  fi
  "$CURL_BIN" -fsS --connect-timeout 1 --max-time 4 --config "$auth_config" "$@"
}

loopback_ipv4() {
  host=$1
  case "$host" in
    *[!0-9.]*|*.*.*.*.*|.*|*.) return 1 ;;
  esac
  old_ifs=$IFS
  IFS=.
  set -- $host
  IFS=$old_ifs
  [ "$#" -eq 4 ] || return 1
  for octet in "$@"; do
    case "$octet" in ""|*[!0-9]*) return 1 ;; esac
    [ "$octet" -le 255 ] || return 1
  done
  [ "$1" -eq 127 ]
}

api_endpoint_allowed() {
  candidate="${1%/}"
  case "$candidate" in http://*|https://*) ;; *) return 1 ;; esac
  authority=${candidate#*://}
  authority=${authority%%/*}
  case "$authority" in
    ""|*@*) return 1 ;;
    localhost|localhost:*|"[::1]"|"[::1]":*) return 0 ;;
    \[*\]*) [ "$ALLOW_REMOTE_API" = "1" ]; return $? ;;
  esac
  host=${authority%%:*}
  loopback_ipv4 "$host" && return 0
  [ "$ALLOW_REMOTE_API" = "1" ]
}

prepare_auth_config() {
  [ -n "$SECRET" ] || return 0
  secret_newlines=$(printf '%s' "$SECRET" | wc -l | tr -d ' ')
  if [ "$secret_newlines" != "0" ] || printf '%s' "$SECRET" | LC_ALL=C grep -q '[[:cntrl:]]'; then
    log "ERROR CLASH_SECRET contains unsupported control characters"
    return 1
  fi
  if printf '%s' "$SECRET" | LC_ALL=C grep -q '[\\"]'; then
    log "ERROR CLASH_SECRET contains unsupported quote or escape characters"
    return 1
  fi
  if [ "$OBSERVE_ONLY" = "1" ] || [ "$VERIFY_ONLY" = "1" ]; then
    auth_config=-
    return 0
  fi
  auth_config=$(home_edge_secure_temp /tmp/home-edge-curl-auth.XXXXXX) || { log "ERROR cannot allocate curl auth config"; return 1; }
  chmod 600 "$auth_config" 2>/dev/null || true
  printf 'header = "Authorization: Bearer %s"\n' "$SECRET" >"$auth_config" || return 1
}

load_secret_file() {
  [ -z "$SECRET" ] || return 0
  [ -n "$SECRET_FILE" ] || return 0

  case "$SECRET_FILE" in
    /*) ;;
    *) log "ERROR CLASH_SECRET_FILE must be absolute"; return 1 ;;
  esac
  case "$SECRET_FILE" in
    /|*[!A-Za-z0-9_./-]*|*/../*|*/..|*/./*|*/.|*//*)
      log "ERROR unsafe CLASH_SECRET_FILE"
      return 1
      ;;
  esac
  [ -f "$SECRET_FILE" ] && [ -r "$SECRET_FILE" ] && [ ! -L "$SECRET_FILE" ] || {
    log "ERROR CLASH_SECRET_FILE must be a readable regular file"
    return 1
  }

  case "$(uname -s 2>/dev/null || echo unknown)" in
    MINGW*|MSYS*|CYGWIN*) ;;
    *)
      secret_mode=$(ls -ld "$SECRET_FILE" 2>/dev/null | awk '{print $1}')
      case "$secret_mode" in
        ????------) ;;
        *) log "ERROR CLASH_SECRET_FILE permissions must deny group and other access"; return 1 ;;
      esac
      ;;
  esac

  awk 'NR > 1 { extra=1; exit } END { exit extra ? 1 : 0 }' "$SECRET_FILE" 2>/dev/null || {
    log "ERROR CLASH_SECRET_FILE must contain exactly one line"
    return 1
  }
  if LC_ALL=C grep -q '[[:cntrl:]]' "$SECRET_FILE" 2>/dev/null; then
    log "ERROR CLASH_SECRET_FILE contains unsupported control characters"
    return 1
  fi
  SECRET=$(sed -n '1p' "$SECRET_FILE" 2>/dev/null | tr -d '\r')
  [ -n "$SECRET" ] || {
    log "ERROR CLASH_SECRET_FILE is empty"
    return 1
  }
}

api_alive() {
  u="${1%/}"
  api_endpoint_allowed "$u" || return 1
  r=$(capi_url "$u/version" 2>/dev/null)
  echo "$r" | "$JQ_BIN" -e 'type == "object"' >/dev/null 2>&1 && { echo "$u"; return 0; }
  r=$(capi_url "$u/proxies" 2>/dev/null)
  echo "$r" | "$JQ_BIN" -e '.proxies? | type == "object"' >/dev/null 2>&1 && { echo "$u"; return 0; }
  return 1
}

config_endpoint() {
  f="$1"
  [ -r "$f" ] || return 0
  v=$(grep -m1 '^[[:space:]]*external-controller:' "$f" 2>/dev/null \
    | sed 's/^[^:]*:[[:space:]]*//' \
    | sed "s/[\"']//g" \
    | tr -d '\r')
  [ -n "$v" ] || return 0

  case "$v" in
    http://*|https://*) echo "$v" ;;
    :*) echo "http://127.0.0.1$v" ;;
    0.0.0.0:*|localhost:*|127.0.0.1:*) echo "http://$v" | sed 's#0.0.0.0#127.0.0.1#' ;;
    *:*) echo "http://$v" ;;
    [0-9]*) echo "http://127.0.0.1:$v" ;;
  esac
}

discover_api() {
  [ -n "$API" ] && api_alive "$API" && return 0
  [ -r "$API_CACHE" ] && api_alive "$(cat "$API_CACHE" 2>/dev/null)" && return 0

  for f in \
    /etc/ShellClash/config.yaml \
    /etc/ShellClash/config.yml \
    /jffs/ShellClash/config.yaml \
    /jffs/ShellCrash/config.yaml \
    /jffs/ShellCrash/config.yml \
    /jffs/ShellCrash/yamls/config.yaml \
    /jffs/ShellCrash/yamls/config.yml \
    /jffs/shellclash/config.yaml \
    /tmp/ShellClash/config.yaml \
    /tmp/shellclash/config.yaml \
    /etc/clash/config.yaml \
    /tmp/clash/config.yaml \
    /jffs/clash/config.yaml
  do
    u=$(config_endpoint "$f")
    [ -n "$u" ] && api_alive "$u" && return 0
  done

  for u in \
    http://127.0.0.1:9090 \
    http://127.0.0.1:9999 \
    http://127.0.0.1:9097 \
    http://127.0.0.1:9091 \
    http://127.0.0.1:9098 \
    http://127.0.0.1:10090 \
    http://127.0.0.1:19090
  do
    api_alive "$u" && return 0
  done

  return 1
}

observe_failed_controller() {
  seen_status=""
  for u in \
    "${CLASH_API:-}" \
    "$(cat "$API_CACHE" 2>/dev/null || true)" \
    http://127.0.0.1:9090 \
    http://127.0.0.1:9999 \
    http://127.0.0.1:9097 \
    http://127.0.0.1:9091 \
    http://127.0.0.1:9098 \
    http://127.0.0.1:10090 \
    http://127.0.0.1:19090
  do
    u=${u%/}
    [ -n "$u" ] || continue
    api_endpoint_allowed "$u" || continue
    case " $seen_status " in *" $u "*) continue ;; esac
    seen_status="$seen_status $u"
    code=$("$CURL_BIN" -sS --connect-timeout 1 --max-time 4 -o /dev/null -w '%{http_code}' "$u/version" 2>/dev/null || true)
    case "$code" in
      401|403)
        echo "controller_state=reachable"
        echo "controller_auth_state=required_or_failed"
        echo "controller_observation_state=blocked"
        return 0
        ;;
      2??)
        echo "controller_state=reachable"
        echo "controller_auth_state=unknown"
        echo "controller_observation_state=invalid_response"
        return 0
        ;;
    esac
  done
  echo "controller_state=unreachable"
  echo "controller_auth_state=unknown"
  echo "controller_observation_state=blocked"
}

trap cleanup_runtime EXIT
trap handle_signal HUP INT TERM
resolve_runtime_tools || exit 1
load_secret_file || exit 1
if [ "$OBSERVE_ONLY" != "1" ] && [ "$VERIFY_ONLY" != "1" ]; then
  if acquire_lock; then
    :
  else
    lock_status=$?
    [ "$lock_status" -eq 2 ] && exit 0
    exit 1
  fi
  rotate_log
fi
prepare_auth_config || exit 1

API="$(discover_api || true)"
if [ -z "$API" ]; then
  [ "$OBSERVE_ONLY" != "1" ] || observe_failed_controller
  log "ERROR: clash API auto-discovery failed; set CLASH_API=http://127.0.0.1:<port>"
  exit 1
fi
if [ "$OBSERVE_ONLY" != "1" ] && [ "$VERIFY_ONLY" != "1" ]; then
  if printf '%s\n' "$API" >"$API_CACHE" 2>/dev/null; then
    chmod 600 "$API_CACHE" 2>/dev/null || true
  else
    log "WARN cannot update API cache: $API_CACHE"
  fi
fi

if [ "$OBSERVE_ONLY" = "1" ]; then
  echo "controller_state=reachable"
  if [ -n "$SECRET" ]; then
    anonymous_code=$("$CURL_BIN" -sS --connect-timeout 1 --max-time 4 -o /dev/null -w '%{http_code}' "$API/version" 2>/dev/null || true)
    case "$anonymous_code" in
      401|403) echo "controller_auth_state=authenticated" ;;
      2??) echo "controller_auth_state=unexpectedly_open" ;;
      *) echo "controller_auth_state=unknown" ;;
    esac
  else
    echo "controller_auth_state=not_required"
  fi
  echo "subscription_automation_enabled=${SUBSCRIPTION_AUTO_ENABLED:-0}"
  auto_status="${HOME_EDGE_STATE_ROOT:-/jffs/home-edge-bootstrap-state}/subscription-auto/status.json"
  if [ -s "$auto_status" ] && [ "${SUBSCRIPTION_AUTO_ENABLED:-0}" = 1 ]; then
    "$JQ_BIN" -r '"subscription_automation_last_result="+(.last_result // "unknown"), "subscription_automation_last_success="+((.last_success // 0)|tostring), "subscription_automation_health_failures="+((.health_failures // 0)|tostring)' "$auto_status" 2>/dev/null || true
    echo subscription_update_mode=node_only_guarded
  fi
  dashboard_json=$(capi_url "$API/configs" 2>/dev/null || true)
  if printf '%s\n' "$dashboard_json" | "$JQ_BIN" -e 'type == "object"' >/dev/null 2>&1; then
    if printf '%s\n' "$dashboard_json" | grep -Eq '"external-ui"[[:space:]]*:[[:space:]]*"[^"[:space:]][^"]*"'; then
      echo "dashboard_config_state=configured"
    else
      echo "dashboard_config_state=not_configured"
    fi
  else
    echo "dashboard_config_state=unknown"
  fi
  echo "controller_observation_state=ready"
  exit 0
fi

capi() { capi_url "$@"; }

matches() {
  pattern="$1"
  value="$2"
  [ -n "$pattern" ] && printf '%s\n' "$value" | grep -Eiq "$pattern"
}

matches_preferred() { matches "$PREFERRED_RE" "$1"; }

make_tmp_file() {
  prefix="${1:-home-edge}"
  t=$(home_edge_secure_temp "/tmp/${prefix}.XXXXXX" 2>/dev/null || true)
  [ -n "$t" ] || return 1
  printf '%s\n' "$t"
}

resolve_group() {
  proxies_json=$(capi "$API/proxies")
  [ -n "$proxies_json" ] || return 1

  if [ -n "$GROUP" ]; then
    printf '%s\n' "$proxies_json" \
      | "$JQ_BIN" -e --arg group "$GROUP" '.proxies[$group] | (.all? | type == "array") and ((.type // "") | test("(?i)^selector$|^select$"))' >/dev/null 2>&1 && {
        printf '%s\n' "$GROUP"
        return 0
      }

    return 1
  fi

  found=$(printf '%s\n' "$proxies_json" \
    | "$JQ_BIN" -r --arg match "$GROUP_MATCH_RE" --arg exclude "$GROUP_EXCLUDE_RE" --arg manual "$GROUP_MANUAL_RE" '
        .proxies as $p
        | [
            $p
            | to_entries[]
            | select((.value.all? | type) == "array" and ((.value.type // "") | test("(?i)^selector$|^select$")))
            | select((.key | test($manual; "i")) | not)
            | . as $e
            | ($p | to_entries | map(select((.value.now // "") == $e.key)) | length) as $refs
            | ($match != "" and ($e.key | test($match; "i"))) as $namehit
            | ($exclude != "" and ($e.key | test($exclude; "i"))) as $excluded
            | {
                key: $e.key,
                score:
                  ((if $namehit then 0 else 200 end)
                  + (if (($e.value.type // "") == "Selector") then 0 else 80 end)
                  + (if $refs > 0 then 10 else 40 end)
                  + (if $excluded then 200 else 0 end)
                  + (if $e.key == "GLOBAL" then 250 else 0 end))
              }
          ]
        | sort_by(.score, .key)
        | .[0].key // empty
      ' 2>/dev/null \
    | head -1)
  [ -n "$found" ] && { printf '%s\n' "$found"; return 0; }

  return 1
}

# delay() <node-name> -> prints the worst successful latency ms across repeated probes.
# Empty means no probe reached PROBE_URL. Taking the worst successful value favors stable routes
# over a node that wins one lucky probe and then jitters.
delay() {
  probe_i=0
  worst=""
  while [ "$probe_i" -lt "$DELAY_PROBES" ]; do
    d=$(capi "$API/proxies/$(enc "$1")/delay?timeout=$DELAY_TIMEOUT_MS&url=$(enc "$PROBE_URL")" \
      | "$JQ_BIN" -r '.delay // empty' 2>/dev/null)
    case "$d" in
      ""|*[!0-9]*) ;;
      *)
        if [ -z "$worst" ] || [ "$d" -gt "$worst" ]; then
          worst="$d"
        fi
        ;;
    esac
    probe_i=$((probe_i + 1))
  done
  printf '%s\n' "$worst"
}

route_matches_region() {
  n="$1"
  [ -z "$REGION_RE" ] && return 0
  matches "$REGION_RE" "$n" && return 0
  ng=$(capi "$API/proxies/$(enc "$n")")
  nnow=$(echo "$ng" | "$JQ_BIN" -r '.now // empty' 2>/dev/null)
  [ -n "$nnow" ] && matches "$REGION_RE" "$nnow"
}

candidate_allowed() {
  candidate="$1"
  matches "$CANDIDATE_RE" "$candidate" || return 1
  if [ -n "$CANDIDATE_EXCLUDE_RE" ] && matches "$CANDIDATE_EXCLUDE_RE" "$candidate"; then
    return 1
  fi
  route_matches_region "$candidate"
}

add_candidate() {
  candidate_allowed "$1" || return 0
  d=$(delay "$1")
  prio=1
  matches_preferred "$1" && prio=0
  if [ -n "$d" ]; then
    score=$((prio * 1000000 + d))
    printf '%s\t%s\t%s\t%s\t%s\t%s\n' "$score" "$prio" "$d" "$1" "" "" >> "$tmp"
  fi
}

add_nested_candidates() {
  [ "$MUTATE_NESTED_GROUPS" = "1" ] || return 0
  parent="$1"
  pg=$(capi "$API/proxies/$(enc "$parent")")
  echo "$pg" | "$JQ_BIN" -e '(.all? | type == "array") and ((.type // "") | test("(?i)^selector$|^select$"))' >/dev/null 2>&1 || return 0
  parent_previous=$(printf '%s\n' "$pg" | "$JQ_BIN" -r '.now // empty')
  [ -n "$parent_previous" ] || return 0
  prio=2
  [ -n "$REGION_RE" ] && route_matches_region "$parent" && prio=1
  matches_preferred "$parent" && prio=0
  echo "$pg" | "$JQ_BIN" -r '.all[]' | while IFS= read -r child; do
    candidate_allowed "$child" || continue
    d=$(delay "$child")
    if [ -n "$d" ]; then
      score=$((prio * 1000000 + d))
      printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\n' "$score" "$prio" "$d" "$parent" "$parent" "$child" "$parent_previous" >> "$tmp"
    fi
  done
}

# The API has no compare-and-set contract. A fresh read narrows the race window;
# it cannot prevent a user change between this read and the following PUT.
selection_matches() {
  check_group=$1
  check_target=$2
  check_expected=$3
  check_payload=$(capi "$API/proxies/$(enc "$check_group")") || return 1
  printf '%s\n' "$check_payload" | "$JQ_BIN" -e --arg target "$check_target" \
    '(.all? | type == "array") and ((.type // "") | test("(?i)^selector$|^select$")) and ((.all | index($target)) != null)' >/dev/null 2>&1 || return 1
  check_current=$(printf '%s\n' "$check_payload" | "$JQ_BIN" -r '.now // empty' 2>/dev/null) || return 1
  [ -n "$check_expected" ] && [ "$check_current" = "$check_expected" ]
}

switch_group() {
  target_group="$1"
  target_node="$2"
  expected_node="$3"
  payload=$(printf '%s' "$target_node" | "$JQ_BIN" -Rs '{name:.}')
  selection_matches "$target_group" "$target_node" "$expected_node" || {
    log "SKIP selector changed or is no longer writable; cancelled stale switch plan"
    return 3
  }
  capi -X PUT "$API/proxies/$(enc "$target_group")" -d "$payload" >/dev/null || return 1
  applied=$(capi "$API/proxies/$(enc "$target_group")" | "$JQ_BIN" -r '.now // empty' 2>/dev/null)
  [ "$applied" = "$target_node" ]
}

switch_allowed() {
  mkdir -p "$STATE_DIR" 2>/dev/null || true
  chmod 700 "$STATE_DIR" 2>/dev/null || true
  now=$(date +%s)
  cutoff=$((now - 3600))
  recent=0

  if [ -r "$SWITCH_JOURNAL" ]; then
    tmpj=$(make_tmp_file home-edge-switches) || return 1
    while IFS= read -r line; do
      ts=${line%% *}
      case "$ts" in
        *[!0-9]*|"") continue ;;
      esac
      if [ "$ts" -ge "$cutoff" ]; then
        echo "$line" >> "$tmpj"
        recent=$((recent + 1))
      fi
    done < "$SWITCH_JOURNAL"
    mv "$tmpj" "$SWITCH_JOURNAL" 2>/dev/null || rm -f "$tmpj"
  fi

  [ "$recent" -lt "$MAX_SWITCHES_PER_HOUR" ]
}

record_switch() {
  mkdir -p "$STATE_DIR" 2>/dev/null || true
  chmod 700 "$STATE_DIR" 2>/dev/null || true
  printf '%s switch\n' "$(date +%s)" >> "$SWITCH_JOURNAL" 2>/dev/null || true
}

choose_exact_role_target() {
  role_group="$1"
  wanted="$2"
  capi "$API/proxies/$(enc "$role_group")" \
    | "$JQ_BIN" -r '.all[]' 2>/dev/null \
    | while IFS= read -r candidate; do
        [ "$candidate" = "$wanted" ] && { printf '%s\n' "$candidate"; break; }
      done \
    | head -1
}

choose_route_role_target() {
  role_group="$1"
  [ -n "$ROLE_ROUTE_TARGET_RE" ] || return 0
  role_tmp=$(make_tmp_file home-edge-role-candidates) || return 1
  capi "$API/proxies/$(enc "$role_group")" \
    | "$JQ_BIN" -r '.all[]' 2>/dev/null \
    | while IFS= read -r candidate; do
        matches "$ROLE_ROUTE_TARGET_RE" "$candidate" || continue
        candidate_delay=$(delay "$candidate")
        [ -n "$candidate_delay" ] || continue
        score=$candidate_delay
        printf '%s\t%s\n' "$score" "$candidate" >>"$role_tmp"
      done
  target=$(sort -n "$role_tmp" | head -1 | cut -f2-)
  rm -f "$role_tmp"
  printf '%s\n' "$target"
}

enforce_role_group() {
  role_kind="$1"
  role_group="$2"
  role_payload=$(capi "$API/proxies/$(enc "$role_group")") || return 1
  current=$(printf '%s\n' "$role_payload" | "$JQ_BIN" -r '.now // empty' 2>/dev/null)
  target=""
  case "$role_kind" in
    ad) target=$(choose_exact_role_target "$role_group" "$ROLE_AD_TARGET") ;;
    route) target=$(choose_route_role_target "$role_group") ;;
  esac

  if [ -z "$target" ]; then
    log "WARN recognized $role_kind role group has no safe target; left unchanged"
    return 0
  fi

  [ "$current" = "$target" ] && return 0

  if [ "$DRY_RUN" = "1" ]; then
    log "DRY-RUN would switch a recognized $role_kind role group"
    return 0
  fi

  if ! switch_allowed; then
    log "CIRCUIT-BREAKER switch limit reached (${MAX_SWITCHES_PER_HOUR}/hour); left role group unchanged"
    return 0
  fi

  if switch_group "$role_group" "$target" "$current"; then
    record_switch "$current" "$target"
    log "SWITCHED a recognized $role_kind role group"
    return 0
  else
    role_switch_status=$?
    [ "$role_switch_status" -ne 3 ] || return 0
  fi
  log "ERROR recognized $role_kind role switch failed or was not applied"
  return 1
}

enforce_role_groups() {
  [ "$ROLE_GROUPS_ENABLED" = "1" ] || return 0
  role_groups_tmp=$(make_tmp_file home-edge-role-groups) || return 1
  role_json=$(capi "$API/proxies") || { rm -f "$role_groups_tmp"; return 1; }
  printf '%s\n' "$role_json" \
    | "$JQ_BIN" -r '.proxies | to_entries[] | select((.value.all? | type) == "array" and ((.value.type // "") | test("(?i)^selector$|^select$"))) | .key' 2>/dev/null \
    >"$role_groups_tmp" || { rm -f "$role_groups_tmp"; return 1; }
  while IFS= read -r role_group; do
    [ "$role_group" = "$GROUP" ] && continue
    if matches "$ROLE_AD_GROUP_RE" "$role_group"; then
      enforce_role_group ad "$role_group" || { rm -f "$role_groups_tmp"; return 1; }
    elif [ "$quality_active" = 0 ] && [ -n "$ROLE_ROUTE_GROUP_RE" ] && [ -n "$ROLE_ROUTE_TARGET_RE" ] && matches "$ROLE_ROUTE_GROUP_RE" "$role_group"; then
      enforce_role_group route "$role_group" || { rm -f "$role_groups_tmp"; return 1; }
    fi
  done <"$role_groups_tmp"
  rm -f "$role_groups_tmp"
}

# Keep the controller credential in this wrapper. The bridge can only return
# an index into the captured main selector; it never has a production write API.
quality_prepare() {
  [ "$quality_mode" != off ] || return 0
  q_here=$(CDPATH= cd "$(dirname "$0")" && pwd) || return 1
  q_root=${HOME_EDGE_STATE_ROOT:-/jffs/home-edge-bootstrap-state}
  q_bridge=${HOME_EDGE_YAMLBRIDGE_BIN:-}
  q_preflight=${HOME_EDGE_SERVICE_HEALTH_PREFLIGHT:-$q_here/home-edge-service-health-preflight.sh}
  q_runtime=${SERVICE_HEALTH_RUNTIME_CONFIG:-/tmp/ShellCrash/config.yaml}
  q_pid_file=${SERVICE_HEALTH_PID_FILE:-/tmp/ShellCrash/shellcrash.pid}
  if [ -z "$quality_config" ] && { [ -e "$q_root/route-quality.json" ] || [ -L "$q_root/route-quality.json" ]; }; then
    quality_config=$q_root/route-quality.json
  fi
  q_compat=0
  if [ "$quality_mode" = auto ] && [ -z "$quality_config" ] &&
     [ ! -e "$STATE_DIR/route-quality.json" ] && [ ! -L "$STATE_DIR/route-quality.json" ]; then
    q_compat=1
  fi
  if [ "$q_compat" = 1 ] && [ -z "$q_bridge" ] &&
     [ ! -e "$q_root/runtime/yamlbridge.sha256" ] && [ ! -L "$q_root/runtime/yamlbridge.sha256" ] &&
     [ ! -e "$q_root/runtime/yamlbridge.gz" ] && [ ! -L "$q_root/runtime/yamlbridge.gz" ]; then
    log "INFO route_quality=not_installed scope=reachability_only"
    return 0
  fi
  if [ -z "$q_bridge" ]; then
    q_tools=$q_here/home-edge-subscription-tools.sh
    [ -f "$q_tools" ] && [ ! -L "$q_tools" ] || return 1
    HOME_EDGE_STATE_ROOT="$q_root"
    export HOME_EDGE_STATE_ROOT
    q_bridge=$(sh "$q_tools") || return 1
  fi
  [ -x "$q_bridge" ] && [ ! -L "$q_bridge" ] || return 1
  q_help=$("$q_bridge" --help) || return 1
  if ! printf '%s\n' "$q_help" | grep -Fxq 'yamlbridge route-quality plan|before|verify|after DIRECTORY'; then
    [ "$q_compat" = 1 ] && printf '%s\n' "$q_help" | grep -Fxq 'yamlbridge decode|encode INPUT NEW_OUTPUT' || return 1
    log "INFO route_quality=older_helper scope=reachability_only"
    return 0
  fi
  quality_active=1
  [ -f "$q_preflight" ] && [ ! -L "$q_preflight" ] &&
    [ -f "$q_runtime" ] && [ ! -L "$q_runtime" ] && [ -f "$q_pid_file" ] && [ ! -L "$q_pid_file" ] || return 1
  q_core_pid=$(cat "$q_pid_file") || return 1
  case "$q_core_pid" in ''|0|*[!0-9]*) return 1 ;; esac
  q_core=/proc/$q_core_pid/exe
  [ -x "$q_core" ] || return 1
  quality_stage=$(home_edge_secure_temp -d /tmp/home-edge-quality.XXXXXX) || return 1
  . "$q_preflight"
  "$JQ_BIN" -n --arg profile "$quality_config" --arg runtime "$q_runtime" --arg core "$q_core" \
    --arg api "$API" --arg state "$STATE_DIR" --arg group "$GROUP" --arg current "$cur" \
    --arg include "$CANDIDATE_RE" --arg exclude "$CANDIDATE_EXCLUDE_RE" --arg region "$REGION_RE" \
    --arg prefer "$PREFERRED_RE" --arg dry "$DRY_RUN" --arg quick "$current_delay" \
    '{schema_version:1,profile:$profile,runtime_config:$runtime,core_path:$core,api:$api,state_dir:$state,
      group:$group,current:$current,include:$include,exclude:$exclude,region:$region,prefer:$prefer,
      dry_run:($dry=="1"),quick_ok:($quick!="")}' >"$quality_stage/request.json"
}

quality_step() {
  [ "$(cat "$q_pid_file" 2>/dev/null)" = "$q_core_pid" ] && [ -x "$q_core" ] || return 1
  capi "$API/configs" | "$JQ_BIN" -e '.mode == "rule"' >/dev/null || return 1
  capi "$API/proxies" >"$quality_stage/graph.json" || return 1
  case "$1" in
    plan|verify)
      unset HOME_EDGE_SERVICE_PROBE_BYPASS_MARK HOME_EDGE_SERVICE_PROBE_IPV6_BYPASS
      home_edge_service_probe_preflight "$q_runtime" "$q_bridge" "$quality_stage" || return 1
      rm -f "$quality_stage/preflight.json" || return 1 ;;
  esac
  "$q_bridge" route-quality "$1" "$quality_stage" &
  quality_pid=$!
  q_rc=0
  wait "$quality_pid" || q_rc=$?
  quality_pid=
  return "$q_rc"
}

quality_plan() {
  quality_step plan || return 1
  q_plan=$quality_stage/plan.json
  q_summary=$("$JQ_BIN" -er 'select((.reason|test("^[a-z_]+$")) and
    ([.current_kib_s,.target_kib_s,.tested]|all(type=="number"))) |
    "route_quality=\(.reason) tested=\(.tested)" +
    (if .current_kib_s>0 then " current_KiB_s=\(.current_kib_s)" else "" end) +
    (if .target_kib_s>0 then " candidate_KiB_s=\(.target_kib_s)" else "" end)' "$q_plan") || return 1
  log "INFO $q_summary"
  q_action=$("$JQ_BIN" -er '.action' "$q_plan") || return 1
  [ "$q_action" = select_candidate ] || return 0
  best=$("$JQ_BIN" -er --arg group "$GROUP" --slurpfile plan "$q_plan" '
    $plan[0].index as $i | select(($i|type)=="number" and $i>=0) | .proxies[$group].all[$i] |
    select(type=="string" and length>0)' "$quality_stage/graph.json") || return 1
  [ "$best" != "$cur" ] && candidate_allowed "$best" || return 1
}

resolved=$(resolve_group || true)
[ -n "$resolved" ] || {
  log "ERROR no selectable main proxy group found at $API; set HEAL_GROUP explicitly"
  exit 1
}
if [ -z "$GROUP" ]; then
  log "INFO auto-discovered one selectable main proxy group"
fi
GROUP="$resolved"

g=$(capi "$API/proxies/$(enc "$GROUP")")
[ -n "$g" ] || { log "ERROR: clash API unreachable at $API"; exit 1; }
if ! echo "$g" | "$JQ_BIN" -e '(.all? | type == "array") and ((.type // "") | test("(?i)^selector$|^select$"))' >/dev/null 2>&1; then
  log "ERROR configured group was not found or is not selectable at $API; set HEAL_GROUP"
  exit 1
fi
cur=$(echo "$g" | "$JQ_BIN" -r '.now // empty')

if [ "$VERIFY_ONLY" = "1" ]; then
  route_probe_id="$(date +%s)-$$"
  echo "route_probe_id=$route_probe_id"
  echo "route_identity=redacted"
  if [ -n "$cur" ] && [ -n "$(delay "$cur")" ] && route_matches_region "$cur"; then
    if [ -n "$REGION_RE" ]; then
      echo "route_classification=region_match"
      echo "route_region_constraint=matched"
    else
      echo "route_classification=reachable"
      echo "route_region_constraint=none"
    fi
    log "VERIFY current route reaches probe target; no mutation"
    echo "verification_state=pass"
    exit 0
  fi
  if [ -n "$REGION_RE" ]; then echo "route_region_constraint=not_matched"; else echo "route_region_constraint=none"; fi
  if [ -n "$cur" ]; then echo "route_classification=unreachable_or_region_mismatch"; else echo "route_classification=unknown"; fi
  log "ERROR verify-only current route cannot reach probe target or satisfy the configured region constraint"
  echo "verification_state=fail"
  exit 1
fi

current_delay=
[ -z "$cur" ] || current_delay=$(delay "$cur")
if [ "$DRY_RUN" = 1 ] && [ "${HEAL_SCHEDULED:-0}" = 1 ] && [ "$quality_mode" != off ]; then
  # A preview must not update the live sampling clock. Scheduled previews
  # would otherwise download the sample every few minutes.
  if [ -n "$current_delay" ]; then
    log "DRY-RUN current transport reachable; scheduled download skipped"
  else
    log "DRY-RUN current transport unverified; scheduled download skipped"
  fi
  exit 0
fi
best=
child=
if ! quality_prepare; then
  log "WARN route_quality=unavailable; held selector without latency fallback"
  exit 1
fi
if [ "$quality_active" = 1 ]; then
  quality_plan || { log "WARN route_quality=unverified; held selector without latency fallback"; exit 1; }
  [ -n "$best" ] || { enforce_role_groups || exit 1; exit 0; }
  selection_basis="verified service and transfer"
else
  if [ -n "$current_delay" ] && route_matches_region "$cur"; then
    log "OK current route reaches probe target; no change"
    enforce_role_groups || exit 1
    exit 0
  fi
  # Compatibility path for sites without named-egress measurements.
  tmp=$(make_tmp_file home-edge-candidates) || { log "ERROR cannot create temp file"; exit 1; }
  echo "$g" | "$JQ_BIN" -r '.all[]' | while IFS= read -r n; do
    [ "$n" = "$cur" ] || add_candidate "$n"
    add_nested_candidates "$n"
  done
  bestline=$(sort -n "$tmp" | head -1)
  rm -f "$tmp"

  bestprio=$(printf '%s\n' "$bestline" | cut -f2)
  bestd=$(printf '%s\n' "$bestline" | cut -f3)
  best=$(printf '%s\n' "$bestline" | cut -f4)
  child_group=$(printf '%s\n' "$bestline" | cut -f5)
  child=$(printf '%s\n' "$bestline" | cut -f6)
  child_previous=$(printf '%s\n' "$bestline" | cut -f7)

  if [ -z "$best" ]; then
    log "WARN no eligible route reached probe target; current route left unchanged"
    enforce_role_groups || exit 1
    exit 0
  fi
  selection_basis="${bestd}ms priority=$bestprio"
fi

if [ "$DRY_RUN" = "1" ]; then
  if [ -n "$child" ]; then
    log "DRY-RUN would switch one nested selector and then the main selector ($selection_basis)"
  else
    log "DRY-RUN would switch the main selector ($selection_basis)"
  fi
else
  if ! switch_allowed; then
    log "CIRCUIT-BREAKER switch limit reached (${MAX_SWITCHES_PER_HOUR}/hour); left main selector unchanged"
    enforce_role_groups
    exit 0
  fi
  if [ -n "$child" ]; then
    # Check the main plan before touching a dependent nested selector as well.
    selection_matches "$GROUP" "$best" "$cur" || { log "SKIP selector changed or is no longer writable; cancelled stale switch plan"; exit 0; }
    if switch_group "$child_group" "$child" "$child_previous"; then
      :
    else
      child_switch_status=$?
      [ "$child_switch_status" -ne 3 ] || exit 0
      log "ERROR nested switch failed or was not applied"
      exit 1
    fi
  fi
  if [ "$quality_active" = 1 ] && ! quality_step before; then
    log "SKIP route_quality=stale_plan; preserved selection"
    exit 0
  fi
  main_switch_status=0
  switch_group "$GROUP" "$best" "$cur" || main_switch_status=$?
  if [ "$main_switch_status" = 1 ] && [ "$quality_active" = 1 ] && quality_step after; then
    # A lost response does not imply a lost write. Never issue a second PUT.
    log "WARN route_quality=ack_missing; confirmed target by fresh read"
    main_switch_status=0
  fi
  if [ "$main_switch_status" = 0 ]; then
    record_switch "$cur" "$best"
    if [ "$quality_active" = 1 ]; then
      if ! quality_step verify || ! "$JQ_BIN" -e '.passed==true' "$quality_stage/check.json" >/dev/null; then
        if quality_step after && switch_group "$GROUP" "$cur" "$best"; then
          log "ROLLBACK route_quality=post_check_failed; restored previous main selection"
        else
          log "WARN route_quality=rollback_unverified; refused to override later selection"
        fi
        exit 1
      fi
      quality_step after || { log "WARN route_quality=selection_changed; preserved later selection"; exit 1; }
    fi
    log "SWITCHED main selector to a reachable eligible route ($selection_basis)"
  else
    if [ -n "$child" ] && [ -n "$child_previous" ]; then
      if switch_group "$child_group" "$child_previous" "$child"; then
        log "ROLLBACK restored the prior nested selector route"
      else
        rollback_status=$?
        if [ "$rollback_status" -eq 3 ]; then
          log "SKIP nested rollback because its selector changed; preserved the later choice"
        else
          log "ERROR nested rollback failed"
          exit 1
        fi
      fi
    fi
    [ "$main_switch_status" -ne 3 ] || exit 0
    log "ERROR main selector switch failed or was not applied"
    exit 1
  fi
fi
enforce_role_groups || exit 1
