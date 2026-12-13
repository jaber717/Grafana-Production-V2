#!/bin/bash
# Undo install.sh exactly: removes only what install.sh created (units, drop-in, env files, plugin, renderer, report script,
# provisioning file, service account). Restarts grafana-server once so the removed drop-in takes effect.
#   rollback.sh --yes-restart [--purge]     --purge also deletes the config, saved reports and the grafana-report user
set -Eeuo pipefail
R=${GR_ROOT:-}; OPT=$R/opt/grafana-reporting; ETC=$R/etc/grafana-reporting; STATE=$R/var/lib/grafana-reporting; SYSD=$R/etc/systemd/system
PROV=${GR_PROV_DIR:-$R/etc/grafana/provisioning/plugins}; PLUGDIR=${GR_PLUGIN_DIR:-$R/var/lib/grafana/plugins}; ADMIN_FILE=${GR_ADMIN_FILE:-/root/.grafana-admin}
URL=${GR_GRAFANA_URL:-}; [ -n "$URL" ] || URL=$(sed -n 's/^GRAFANA_URL=//p' "$ETC/reporting.conf" 2>/dev/null || echo http://127.0.0.1:3000)
sys() { [ -n "${GR_NO_SYSTEMD:-}" ] && { echo "(test mode) systemctl $*"; return 0; }; systemctl "$@" || true; }
[ "${1:-}" = --yes-restart ] || { sed -n 2,4p "$0"; echo "Grafana is restarted once (~30-60 s). Re-run with --yes-restart."; exit 2; }
PURGE=0; [ "${2:-}" = --purge ] && PURGE=1
sys disable --now network-report-daily.timer network-report-weekly.timer network-report-monthly.timer grafana-image-renderer.service
if [ -f "$ADMIN_FILE" ]; then   # remove the service account (and with it the token)
  id=$(curl -fsS -m 20 -u "$(cat "$ADMIN_FILE")" "$URL/api/serviceaccounts/search?query=svc-network-report" 2>/dev/null | python3 -c 'import json,sys;d=[x for x in json.load(sys.stdin)["serviceAccounts"] if x["name"]=="svc-network-report"];print(d[0]["id"] if d else "")' 2>/dev/null || true)
  [ -n "$id" ] && curl -fsS -m 20 -u "$(cat "$ADMIN_FILE")" -X DELETE "$URL/api/serviceaccounts/$id" >/dev/null && echo "removed service account svc-network-report"
else echo "NOTE: $ADMIN_FILE not present: delete the service account 'svc-network-report' in Grafana (Administration > Service accounts) yourself."; fi
rm -f "$SYSD"/network-report@.service "$SYSD"/network-report-{daily,weekly,monthly}.timer "$SYSD/grafana-image-renderer.service"
grep -qs network-reporting-managed "$SYSD/grafana-server.service.d/90-network-reporting.conf" && rm -f "$SYSD/grafana-server.service.d/90-network-reporting.conf" && rmdir "$SYSD/grafana-server.service.d" 2>/dev/null || true
grep -qs network-reporting-managed "$PROV/network-reporting.yaml" && rm -f "$PROV/network-reporting.yaml"
rm -rf "${PLUGDIR:?}/mahendrapaipuri-dashboardreporter-app"
rm -f "$R/usr/local/bin/chromium" "$R/usr/local/bin/network-report" "$ETC/grafana.env" "$ETC/renderer.env"
rm -rf "${OPT:?}"
[ "$PURGE" = 1 ] && { rm -rf "${ETC:?}" "${STATE:?}"; userdel grafana-report 2>/dev/null || true; } || { rm -rf "$STATE/before"; mv "$STATE/manifest.txt" "$STATE/manifest.rolled-back.txt" 2>/dev/null || true; }
sys daemon-reload; echo ">>> restarting grafana-server (one restart)"; sys restart grafana-server; [ -n "${GR_RESTART_HOOK:-}" ] && "$GR_RESTART_HOOK"
for i in $(seq 1 60); do curl -fsS -m 3 "$URL/api/health" >/dev/null 2>&1 && { echo "Grafana is back. Rollback complete."; exit 0; }; sleep 2; done
echo "Grafana did not answer yet: journalctl -u grafana-server"; exit 1
