#!/bin/sh
# Host-side fragment embedded into the existing Merlin read-only SSH request.
# A configured path is not evidence that the dashboard is reachable.
home_edge_dashboard_summary() {
  case "${controller_dashboard_config_state:-unknown}" in
    configured) dashboard_config_state=configured ;;
    not_configured) dashboard_config_state=not_configured ;;
    *) dashboard_config_state=unknown ;;
  esac
  if [ "$dashboard_config_state" != configured ]; then
    # Only inspect known adapter paths. A positively identified active profile
    # takes precedence over files left behind by another installation.
    for dashboard_file do
      if [ "${runtime_active_config_path:-}" = "$dashboard_file" ]; then
        set -- "$dashboard_file"
        break
      fi
    done
    for dashboard_file do
      [ -f "$dashboard_file" ] && [ -r "$dashboard_file" ] || continue
      if awk '
        /^[[:space:]]*external-ui[[:space:]]*:/ {
          sub(/^[[:space:]]*external-ui[[:space:]]*:[[:space:]]*/, "")
          sub(/[[:space:]]+#.*/, "")
          sub(/[[:space:]]+$/, "")
          if ($0 !~ /^(#|$)/ && $0 !~ /^("[[:space:]]*"|\047[[:space:]]*\047|~)$/ && tolower($0) != "null") found=1
          exit
        }
        END { exit !found }' "$dashboard_file" 2>/dev/null; then
        dashboard_config_state=configured
        break
      fi
    done
  fi
  printf 'dashboard_config_state=%s\ndashboard_reachability_state=unverified\n' "$dashboard_config_state"
}

home_edge_dashboard_summary \
  /tmp/ShellCrash/config.yaml /tmp/ShellCrash/config.yml \
  /jffs/ShellCrash/config.yaml /jffs/ShellCrash/config.yml \
  /jffs/ShellCrash/yamls/config.yaml /jffs/ShellCrash/yamls/config.yml \
  /etc/ShellClash/config.yaml /etc/ShellClash/config.yml /jffs/ShellClash/config.yaml \
  /jffs/shellclash/config.yaml /tmp/ShellClash/config.yaml /tmp/shellclash/config.yaml \
  /etc/clash/config.yaml /tmp/clash/config.yaml /jffs/clash/config.yaml
