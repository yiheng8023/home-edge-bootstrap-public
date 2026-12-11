#!/bin/sh
# Embedded by the host. The template accepts data only, never shell fragments.
set -eu
umask 077
export LC_ALL=C
fail() { printf 'route_error=%s\n' "$1" >&2; exit 1; }
live=/tmp/ShellCrash/config.yaml
base=/jffs/ShellCrash
overlay=$base/yamls/rules.yaml
state=/jffs/home-edge-bootstrap-state
record=$state/lifecycle/service-routes.json
lock=/tmp/home-edge-bootstrap-write.lock
secret=$state/CONTROLLER_SECRET.local
helper=/jffs/scripts/home-edge-secure-temp.sh
for p in "$base" "$base/yamls" "$state" "$state/lifecycle" /tmp/ShellCrash /jffs/scripts; do
  [ -d "$p" ] && [ ! -L "$p" ] || fail installation_required
done
for p in "$live" "$secret" "$helper"; do [ -s "$p" ] && [ ! -L "$p" ] || fail installation_required; done
for p in "$overlay" "$record"; do
  [ ! -L "$p" ] && { [ ! -e "$p" ] || [ -f "$p" ]; } || fail unsafe_path
done
. "$helper"
api=http://127.0.0.1:9999
if [ -f /tmp/self-heal.api ] && [ ! -L /tmp/self-heal.api ]; then api=$(cat /tmp/self-heal.api); fi
printf '%s\n' "$api" | grep -Eq '^http://127\.0\.0\.1:[0-9]{1,5}$' || fail controller
pid=$(cat /tmp/ShellCrash/shellcrash.pid)
case "$pid" in ''|*[!0-9]*) fail core_identity ;; esac
core=/proc/$pid/exe
identity() {
  [ "$(pidof CrashCore)" = "$pid" ] && [ -x "$core" ] &&
    tr '\000' '\n' <"/proc/$pid/cmdline" | awk -v l="$live" -v b="$base" '
      prev=="-f" && $0==l {f++} prev=="-d" && $0==b {d++} {prev=$0} END{exit !(d==1 && f==1)}'
}
identity || fail core_identity
work=$(home_edge_secure_temp -d /tmp/home-edge-routes.XXXXXX) || fail temporary_directory
held=0
writing=0
reloaded=0
stage=
hash() {
  if [ -f "$1" ] && [ ! -L "$1" ]; then
    openssl dgst -sha256 "$1" | awk 'length($NF)==64{print $NF;ok=1} END{if(!ok)exit 1}'
  elif [ ! -e "$1" ] && [ ! -L "$1" ]; then echo absent
  else return 1; fi
}
replace() {
  [ "$(hash "$2")" = "$3" ] || return 1
  if [ ! -f "$1" ]; then rm -f "$2"; return; fi
  stage=$(home_edge_secure_temp "$(dirname "$2")/.edge-route.XXXXXX") || return 1
  cp "$1" "$stage" && chmod 600 "$stage" && cmp -s "$1" "$stage" &&
    [ "$(hash "$2")" = "$3" ] && mv -f "$stage" "$2" || return 1
  stage=
}
get_api() {
  curl -q --config "$work/auth" --noproxy '*' --silent --fail --max-time 10 "$api/$1" -o "$work/raw" &&
    [ "$(wc -c <"$work/raw")" -le 10485760 ]
}
read_rules() {
  get_api rules && jq -ce '.rules|select(length>0)|map({type,payload,proxy})' "$work/raw" >"$1"
}
read_graph() {
  get_api proxies && jq -ceS '.proxies|select(length>0)|map_values({type,now,all,id,alive})' "$work/raw" >"$1"
}
reload() {
  jq -n --rawfile payload "$live" '{payload:$payload}' >"$work/body" &&
  curl -q --config "$work/auth" --noproxy '*' --silent --fail --max-time 20 -X PUT \
    -H 'Content-Type: application/json' --data-binary "@$work/body" "$api/configs" -o "$work/response"
}
manual() { jq -cS 'with_entries(select(.value.type=="Selector")) | map_values({now,all})' "$1"; }
recover() {
  original=$(hash "$work/$1.old") || return 1
  actual=$(hash "$2") || return 1
  [ "$actual" = "$original" ] && return 0
  new=$(hash "$work/$1.new") || return 1
  [ "$actual" = "$new" ] && replace "$work/$1.old" "$2" "$new" && [ "$(hash "$2")" = "$original" ]
}
cleanup() {
  code=$?
  trap - EXIT HUP INT TERM
  set +e
  bad=0
  [ -z "$stage" ] || rm -f "$stage"
  if [ "$writing" = 1 ]; then
    recover meta "$record" || bad=1
    recover custom "$overlay" || bad=1
    recover runtime "$live" || bad=1
    if [ "$reloaded" = 1 ]; then
      [ "$bad" = 0 ] && identity && reload && read_rules "$work/restored" &&
        cmp -s "$work/restored" "$work/rules" && read_graph "$work/rg" &&
        manual "$work/rg" >"$work/rs" && cmp -s "$work/rs" "$work/selectors" || bad=1
    fi
    [ "$bad" != 0 ] || echo route_error=restored >&2
  fi
  if [ "$held" = 1 ] && [ "$(cat "$lock/pid" 2>/dev/null)" = "$$" ]; then
    rm -f "$lock/operation" "$lock/pid" "$lock/started_at"
    rmdir "$lock" || bad=1
  fi
  rm -f "$work/auth" "$work/body" "$work/raw"
  if [ "$bad" != 0 ]; then echo "route_error=recovery_required $work" >&2; exit 80; fi
  case "$work" in /tmp/home-edge-routes.*) rm -f "$work"/* && rmdir "$work" || exit 81 ;; *) exit 82 ;; esac
  exit "$code"
}
trap cleanup EXIT
trap 'exit 130' HUP INT TERM
printf '%s' '__REQUEST_B64__' | base64 -d >"$work/request"
action=$(jq -er '.action' "$work/request")
case "$action" in
  inspect|watch) ;;
  apply|restore)
    mkdir "$lock" 2>/dev/null || fail busy
    held=1
    printf '%s\n' "$$" >"$lock/pid"
    echo service-routes >"$lock/operation"
    date +%s >"$lock/started_at" ;;
  *) fail request ;;
esac
if [ "$action" = watch ]; then
  observer=/jffs/scripts/home-edge-service-health.sh
  [ -f "$observer" ] && [ ! -L "$observer" ] && [ -f "$state/service-watch.json" ] || fail watch_not_configured
  sh "$observer" --watch >"$work/observation" 2>/dev/null || fail watch_unavailable
  jq -e '.mode=="observe" and .account_verified==false and .egress_bound==false' "$work/observation" >/dev/null || fail watch_unverified
  echo observed
  exit 0
fi
jq -nr --rawfile key "$secret" '($key|rtrimstr("\n")) as $s |
  if ($s|length)>0 and ($s|test("[\r\n\u0000]")|not) then "header = "+(("Authorization: Bearer "+$s)|tojson)
  else error("invalid controller") end' >"$work/auth"
get_api configs && jq -e '.mode=="rule"' "$work/raw" >/dev/null || fail rule_mode_required
read_rules "$work/rules" || fail rules
read_graph "$work/graph" || fail graph
jq -c '.proxies|map_values({type,now,all,alive,delay:(.history[-1].delay // 0)})' "$work/raw" >"$work/nodes"
for pair in "runtime:$live" "custom:$overlay" "meta:$record"; do
  src=$(printf '%s' "$pair" | cut -d: -f2)
  key=$(printf '%s' "$pair" | cut -d: -f1)
  if [ -e "$src" ]; then cp "$src" "$work/$key.old"; fi
done
old_live=$(hash "$work/runtime.old")
old_overlay=$(hash "$work/custom.old")
old_record=$(hash "$work/meta.old")
snapshot_hash=$(printf '%s\n' "$pid" "$old_live" "$old_overlay" "$old_record" "$(hash "$work/graph")" "$(hash "$work/rules")" |
  openssl dgst -sha256 | awk '{print $NF}')
[ "$old_overlay" = absent ] && : >"$work/custom" || cp "$work/custom.old" "$work/custom"
if [ "$old_record" = absent ]; then echo '{"current":[],"previous":null}' >"$work/meta"
else cp "$work/meta.old" "$work/meta"; fi

# Reconstruct only this tool's exact leading block. Never strip another rule.
render() {
  jq -r 'if length>0 then "# BEGIN home-edge-routes/v1", (.[] | "  - "+.), "# END home-edge-routes/v1" else empty end' "$1" >"$2"
}
jq -ce '.current|select(type=="array")' "$work/meta" >"$work/old"
render "$work/old" "$work/prefix"
old_count=$(jq length "$work/old")
lines=$(wc -l <"$work/prefix")
head -n "$lines" "$work/custom" >"$work/seen"
cmp -s "$work/prefix" "$work/seen" || fail ownership_drift
tail -n +"$((lines+1))" "$work/custom" >"$work/rest"
if grep -Fq 'home-edge-routes/v1' "$work/rest"; then fail ownership_drift; fi
as_rules() {
  jq -c 'map(split(",")|{type:(if .[0]=="DOMAIN" then "Domain" else "DomainSuffix" end),payload:.[1],proxy:.[2]})' "$1"
}
as_rules "$work/old" >"$work/oldrules"
jq -e --slurpfile prior "$work/oldrules" '.[:($prior[0]|length)]==$prior[0]' "$work/rules" >/dev/null || fail runtime_drift
if [ "$action" = inspect ]; then
  # Display only a fresh summary for the current watch definition. No response
  # content, custom host names or registration data are sent to the menu.
  observed=/tmp/home-edge-service-health/watch.json
  echo '[]' >"$work/watch"
  if [ -f "$state/service-watch.json" ] && [ ! -L "$state/service-watch.json" ] &&
     [ -f "$observed" ] && [ ! -L "$observed" ] && [ "$(wc -c <"$observed")" -le 65536 ]; then
    jq -ce --arg digest "$(hash "$state/service-watch.json")" --argjson now "$(date +%s)" '
      select(.schema_version==1 and .mode=="observe" and .config_sha256==$digest and
        .account_verified==false and .egress_bound==false and (.observed_at|type)=="number" and
        .observed_at<=$now and $now-.observed_at<=1800) |
      .services[:8]|map({name,probe_state,probe_reason,dependencies:[.dependencies[:3][]|.reason]})' \
      "$observed" >"$work/watch" 2>/dev/null || echo '[]' >"$work/watch"
  fi
  # No subscription URLs, source YAML, connection history or credentials leave the router.
  jq -c --arg snapshot_hash "$snapshot_hash" --slurpfile watch "$work/watch" --slurpfile graph "$work/nodes" --slurpfile meta "$work/meta" --rawfile overlay "$work/custom" '
    {snapshot_hash:$snapshot_hash,watch:$watch[0],nodes:$graph[0],managed:$meta[0].current,previous:$meta[0].previous,
     overlay:($overlay|split("\n")|map(select(test("^ *- +DOMAIN(-SUFFIX)?,[^,]*(claude|anthropic|openai|chatgpt|oaistatic|oaistatsig|oaiusercontent|gemini|bard|aistudio|generativelanguage)"))|sub("^ *- +";""))),
     rules:map(select(.type|IN("Match","DomainKeyword","DomainSuffix","Domain","RuleSet","GeoSite","DomainRegex","DomainWildcard","AND","OR","NOT","SubRules"))|[.type,.payload,.proxy])}' "$work/rules"
  exit 0
fi
[ "$(jq -er .snapshot_hash "$work/request")" = "$snapshot_hash" ] || fail plan_changed
if [ "$action" = restore ]; then jq -ce '.previous|select(type=="array")' "$work/meta" >"$work/next" || fail no_backup
else jq -ce '.rules|select(type=="array")' "$work/request" >"$work/next"; fi
jq -e --slurpfile g "$work/graph" --slurpfile req "$work/request" '
  length<=32 and (map(split(",")[1])|unique|length)==length and
  all(.[]; . as $s | split(",") as $r | ($r|length)==3 and
  ($req[0].allow|index($r[0]+","+$r[1]))!=null and
  ($r[2]|length)>0 and ($r[2]|test("[[:cntrl:]#\"\\\\]")|not) and
  ($g[0][$r[2]]!=null) and ($s|length)<384)' "$work/next" >/dev/null || fail invalid_target
if cmp -s "$work/old" "$work/next"; then echo unchanged; exit 0; fi
render "$work/next" "$work/newprefix"
cat "$work/newprefix" "$work/rest" >"$work/custom.new"
# Only a plain block rules sequence is supported. A regenerated prefix must match exactly.
indent=$(awk '/^rules: *$/ {getline; if (match($0,/^ *- /)) {print substr($0,1,RLENGTH-2);exit 0} exit 1}' "$work/runtime.old") || fail unsupported_layout
jq -r --arg indent "$indent" '.[]|$indent+"- "+(.|tojson)' "$work/next" >"$work/insert"
jq -r '.[]' "$work/old" >"$work/expected"
awk -v ins="$work/insert" -v prior="$work/expected" -v count="$old_count" '
  /^rules: *$/ {if (++seen>1) exit 11; print; while ((getline item < ins)>0) print item; left=count; next}
  left>0 {if ((getline item < prior)!=1) exit 12; line=$0; sub(/^ *- +/,"",line); sub(/ +#自定义规则 *$/,"",line);
          if (line!=item && line!="\""item"\"") exit 13; left--; next}
  {print} END{if (seen!=1 || left) exit 14}' "$work/runtime.old" >"$work/runtime.new" || fail unsupported_layout
jq -cn --slurpfile new "$work/next" --slurpfile old "$work/old" '{current:$new[0],previous:$old[0]}' >"$work/meta.new"
as_rules "$work/next" >"$work/add"
jq -c --slurpfile add "$work/add" --argjson n "$old_count" '$add[0]+.[$n:]' "$work/rules" >"$work/want"
manual "$work/graph" >"$work/selectors"
"$core" -t -d "$base" -f "$work/runtime.new" >"$work/testlog" 2>&1 || fail config_validation
identity && read_graph "$work/fresh" && cmp -s "$work/fresh" "$work/graph" &&
  read_rules "$work/fresh" && cmp -s "$work/fresh" "$work/rules" || fail plan_changed
writing=1
replace "$work/custom.new" "$overlay" "$old_overlay" || fail overlay_changed
replace "$work/runtime.new" "$live" "$old_live" || fail runtime_changed
replace "$work/meta.new" "$record" "$old_record" || fail ownership_changed
reloaded=1
reload || fail reload
identity && read_rules "$work/after" && cmp -s "$work/want" "$work/after" &&
  read_graph "$work/final" && manual "$work/final" >"$work/final-selectors" &&
  cmp -s "$work/selectors" "$work/final-selectors" && cmp -s "$live" "$work/runtime.new" &&
  cmp -s "$overlay" "$work/custom.new" && cmp -s "$record" "$work/meta.new" || fail verification
writing=0
echo applied
