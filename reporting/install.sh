#!/bin/bash
# Network reporting installer (Grafana OSS 13.2.3 + Dashboard Reporter + external image renderer + Chromium).
#   install.sh --check            read-only preflight (changes nothing)
#   install.sh --stage            download + SHA-256 verify + extract into /opt/grafana-reporting, test Chromium (no Grafana change)
#   install.sh --install --yes-restart   install everything; RESTARTS grafana-server ONCE (~30-60 s without dashboards)
#   install.sh --test-send ADDR   render + mail the daily report to ADDR only
#   install.sh --enable-timers    enable the daily/weekly/monthly timers (do this only after --test-send worked)
# Never touches existing dashboards, data sources, alert rules or users (before/after snapshot proves it). Undo: rollback.sh.
set -Eeuo pipefail
HERE=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
R=${GR_ROOT:-}                                  # test prefix only; empty on a real host
OPT=$R/opt/grafana-reporting; ETC=$R/etc/grafana-reporting; STATE=$R/var/lib/grafana-reporting
SYSD=$R/etc/systemd/system; PROV=${GR_PROV_DIR:-$R/etc/grafana/provisioning/plugins}
PLUGDIR=${GR_PLUGIN_DIR:-$R/var/lib/grafana/plugins}
INI=${GR_GRAFANA_INI:-$R/etc/grafana/grafana.ini}
MAN=$STATE/manifest.txt
ADMIN_FILE=${GR_ADMIN_FILE:-/root/.grafana-admin}   # one line  user:password   (you type it; never sent anywhere)
# ---- pinned artifacts (SHA-256 verified; same hashes verified from GitHub on 2026-12-14) ----
GRAFANA_WANT=13.2.3
PLUG_URL=https://github.com/mahendrapaipuri/grafana-dashboard-reporter-app/releases/download/v1.13.2/mahendrapaipuri-dashboardreporter-app-1.13.2.zip
PLUG_SHA=496d950bf4a67ebdceb74b2c406986f7562a6ad0ab30db5c5bdbfc56861b9ebf
REND_URL=https://github.com/grafana/grafana-image-renderer/releases/download/v5.12.10/grafana-image-renderer-linux-amd64
REND_SHA=c5ff66e98487c0b9bcba43cbde3d1f60a837923a5a9c5b2fcb258bb656b47ab1
CHR_VER=156.0.8078.79-1
CHR_URL=https://github.com/ungoogled-software/ungoogled-chromium-portablelinux/releases/download/$CHR_VER/ungoogled-chromium-$CHR_VER-x86_64_linux.tar.xz
CHR_SHA=d35a9064068274af1a2efa8bcb9b42306e590f9b5c929789f2e0e51a35880499
DASH_UIDS=${GR_DASH_UIDS:-noc-command-center,noc-device-health,noc-network-traffic,noc-internet,noc-wan}

c() { [ -t 1 ] && printf '\033[%sm' "$1" || true; }
ok() { echo "$(c 32)[ OK ]$(c 0) $*"; }; warn() { echo "$(c 33)[WARN]$(c 0) $*"; WARNS=$((WARNS+1)); }
bad() { echo "$(c 31)[FAIL]$(c 0) $*"; FAILS=$((FAILS+1)); }; die() { echo "$(c 31)[STOP]$(c 0) $*" >&2; exit 1; }
WARNS=0; FAILS=0
sys() { [ -n "${GR_NO_SYSTEMD:-}" ] && { echo "(test mode) systemctl $*"; return 0; }; systemctl "$@"; }
need_root() { [ -n "$R" ] || [ "$(id -u)" = 0 ] || die "run as root"; }
note() { mkdir -p "$STATE"; echo "$*" >> "$MAN"; }

grafana_url() {
  [ -n "${GR_GRAFANA_URL:-}" ] && { echo "$GR_GRAFANA_URL"; return; }
  local proto=http port=3000 host=127.0.0.1 v
  if [ -r "$INI" ]; then
    v=$(sed -n 's/^[[:space:]]*protocol[[:space:]]*=[[:space:]]*\([a-z]*\).*/\1/p' "$INI" | tail -1); [ -n "$v" ] && proto=$v
    v=$(sed -n 's/^[[:space:]]*http_port[[:space:]]*=[[:space:]]*\([0-9]*\).*/\1/p' "$INI" | tail -1); [ -n "$v" ] && port=$v
    if [ "$proto" = https ]; then v=$(sed -n 's/^[[:space:]]*domain[[:space:]]*=[[:space:]]*\([^ ;#]*\).*/\1/p' "$INI" | tail -1); [ -n "$v" ] && host=$v; fi
  fi
  echo "$proto://$host:$port"
}

dl() {   # dl URL SHA OUTFILE : resumable, verified, retried (FortiProxy cuts long transfers)
  local url=$1 sha=$2 out=$3 i
  mkdir -p "$(dirname "$out")"
  if [ -f "$out" ] && [ "$(sha256sum "$out" | cut -d' ' -f1)" = "$sha" ]; then ok "already downloaded and verified: $(basename "$out")"; return 0; fi
  for i in 1 2 3 4 5 6 7 8; do
    curl -fL --retry 2 --connect-timeout 30 -C - -o "$out.part" "$url" 2>&1 | tail -c 300 >&2 || true
    if [ -f "$out.part" ] && [ "$(sha256sum "$out.part" | cut -d' ' -f1)" = "$sha" ]; then mv "$out.part" "$out"; ok "downloaded and SHA-256 verified: $(basename "$out")"; return 0; fi
    [ -f "$out.part" ] && [ "$(stat -c %s "$out.part")" -gt 0 ] && echo "  attempt $i: have $(stat -c %s "$out.part") bytes, resuming..." >&2
    sleep 3
  done
  mv "$out.part" "$out.rejected" 2>/dev/null || true
  die "could not obtain a file matching its pinned SHA-256: $(basename "$out") (kept as .rejected). Nothing was installed."
}

do_check() {
  echo "== read-only preflight (nothing is changed) =="
  [ "$(id -u)" = 0 ] && ok "running as root" || bad "not root"
  . /etc/os-release 2>/dev/null && ok "OS: $PRETTY_NAME" || warn "cannot read /etc/os-release"
  case "${VERSION_ID:-}" in 9*) ;; *) warn "tested on RHEL 9 only";; esac
  command -v python3 >/dev/null && ok "python3 $(python3 -V 2>&1 | cut -d' ' -f2)" || bad "python3 missing"
  local gv; gv=$(rpm -q --qf '%{VERSION}' grafana 2>/dev/null || true)
  [ "$gv" = "$GRAFANA_WANT" ] && ok "grafana RPM $gv" || bad "grafana RPM is '${gv:-not installed}', need $GRAFANA_WANT"
  sys is-active --quiet grafana-server && ok "grafana-server active" || bad "grafana-server not active"
  local u; u=$(grafana_url); echo "      Grafana URL used by the reporter: $u"
  curl -fsS -m 10 "$u/api/health" | grep -q '"database": *"ok"' && ok "Grafana health ok at $u" || bad "Grafana not reachable at $u (set GR_GRAFANA_URL=...)"
  local free; for d in /opt /var/lib /tmp; do free=$(df -Pm "$R$d" 2>/dev/null | awk 'NR==2{print $4}'); [ "${free:-0}" -ge 1200 ] && ok "$d free ${free} MB" || bad "$d has only ${free:-?} MB free (need ~1200)"; done
  [ "$(awk '/MemAvailable/{print int($2/1024)}' /proc/meminfo)" -ge 2500 ] && ok "memory available >= 2.5 GB" || warn "less than 2.5 GB RAM available (renderer is capped at 2 GB)"
  echo "      CPUs: $(nproc)   SELinux: $(getenforce 2>/dev/null || echo n/a)"
  if sys is-active --quiet grafana-image-renderer 2>/dev/null; then ok "port 8081 is held by our own renderer service"; elif ss -ltn 2>/dev/null | grep -q '127.0.0.1:8081 '; then bad "port 8081 already in use by something else"; else ok "port 127.0.0.1:8081 free"; fi
  [ -r "$INI" ] && grep -Eq '^\s*server_url\s*=\s*\S' "$INI" && bad "grafana.ini already configures [rendering] server_url - refusing to override" || ok "no existing renderer configuration"
  curl -fsSI -m 20 https://github.com 2>/dev/null | head -1 | grep -q ' 200' && ok "GitHub reachable (proxy: ${https_proxy:-none})" || bad "GitHub not reachable (export https_proxy=http://...)"
  [ -e "$MAN" ] && warn "already installed (manifest exists); --install is idempotent" || ok "no previous reporting install"
  [ -f "$ADMIN_FILE" ] && ok "admin credentials file present ($ADMIN_FILE)" || warn "$ADMIN_FILE missing (needed only for --install)"
  echo "== $FAILS failure(s), $WARNS warning(s) =="; [ "$FAILS" = 0 ]
}

do_stage() {
  need_root; mkdir -p "$OPT/dl"
  dl "$PLUG_URL" "$PLUG_SHA" "$OPT/dl/plugin.zip"; dl "$REND_URL" "$REND_SHA" "$OPT/dl/grafana-image-renderer"; dl "$CHR_URL" "$CHR_SHA" "$OPT/dl/chromium.tar.xz"
  if [ ! -x "$OPT/chromium/chrome" ]; then mkdir -p "$OPT/chromium"; tar xJf "$OPT/dl/chromium.tar.xz" -C "$OPT/chromium" --strip-components=1; fi
  install -m 0755 "$OPT/dl/grafana-image-renderer" "$OPT/grafana-image-renderer"
  chmod -R a+rX "$OPT"; chmod 0755 "$OPT" "$OPT/chromium"; note "created $OPT"
  local miss; miss=$(ldd "$OPT/chromium/chrome" 2>&1 | grep 'not found' || true)
  if [ -n "$miss" ]; then bad "Chromium needs libraries this host does not have:"; echo "$miss"; die "install them from the RHEL repos you already use (dnf provides '*/<lib>'), then rerun --stage. Nothing else was changed."; fi
  ok "Chromium: all shared libraries present"
  "$OPT/chromium/chrome" --version >/dev/null 2>&1 && ok "$("$OPT/chromium/chrome" --version 2>&1 | head -1)" || die "Chromium does not start"
  timeout 60 "$OPT/chromium/chrome" --headless --no-sandbox --disable-gpu --dump-dom about:blank >/dev/null 2>&1 && ok "headless Chromium renders a page" || die "headless Chromium failed"
  echo "stage complete: nothing in Grafana was changed."
}

snapshot() {   # snapshot OUTFILE : uid/version of dashboards, folders, datasources (admin API) - used to prove nothing else changed
  python3 - "$1" "$(grafana_url)" "$ADMIN_FILE" <<'PY'
import sys, json, base64, urllib.request
out, base, af = sys.argv[1:4]
H = {"Authorization": "Basic " + base64.b64encode(open(af).read().strip().encode()).decode()}
g = lambda p: json.load(urllib.request.urlopen(urllib.request.Request(base + p, headers=H), timeout=60))
r = {"dash": sorted((x["uid"], x.get("folderUid", "")) for x in g("/api/search?type=dash-db&limit=5000")),
     "dash_ver": {}, "folders": sorted(x["uid"] for x in g("/api/folders?limit=1000")),
     "ds": {d["uid"]: [d["name"], d["type"], d["url"], d.get("version")] for d in g("/api/datasources")}}
for u, _ in r["dash"]:
    r["dash_ver"][u] = g("/api/dashboards/uid/" + u)["dashboard"].get("version")
json.dump(r, open(out, "w"), sort_keys=True, indent=1)
PY
}

merge_unsigned() {   # keep whatever unsigned-plugin ids already configured (ini + service env) and add ours
  local ours=mahendrapaipuri-dashboardreporter-app cur=""
  [ -r "$INI" ] && cur=$(sed -n 's/^[[:space:]]*allow_loading_unsigned_plugins[[:space:]]*=[[:space:]]*\([^;#]*\).*/\1/p' "$INI" | tail -1 | tr -d ' ')
  local e; e=$( { sys show grafana-server -p Environment 2>/dev/null; cat "$R/etc/sysconfig/grafana-server" 2>/dev/null; } | grep -o 'GF_PLUGINS_ALLOW_LOADING_UNSIGNED_PLUGINS=[^ "]*' | tail -1 | cut -d= -f2 || true)
  printf '%s\n' "$cur" "$e" "$ours" | tr ',' '\n' | sed '/^$/d' | awk '!s[$0]++' | paste -sd,
}

do_install() {
  need_root; [ "${YES_RESTART:-}" = 1 ] || die "this restarts grafana-server once (dashboards unavailable ~30-60 s). Re-run with --yes-restart to confirm."
  if [ -z "${GR_SKIP_PREFLIGHT:-}" ]; then do_check || die "preflight failed - fix the FAIL lines above first"; FAILS=0; fi
  [ -f "$ADMIN_FILE" ] || die "create $ADMIN_FILE containing one line  user:password  of a Grafana admin (chmod 600). It is used once, then you can delete it."
  [ "$(stat -c %a "$ADMIN_FILE")" = 600 ] || die "chmod 600 $ADMIN_FILE first"
  local url; url=$(grafana_url)
  curl -fsS -m 20 -u "$(cat "$ADMIN_FILE")" "$url/api/user" >/dev/null || die "the admin login in $ADMIN_FILE is not accepted by Grafana"
  [ -e "$SYSD/grafana-server.service.d/90-network-reporting.conf" ] && ! grep -q 'network-reporting-managed' "$SYSD/grafana-server.service.d/90-network-reporting.conf" && die "a foreign 90-network-reporting.conf exists - not overwriting"
  do_stage
  mkdir -p "$STATE"; : > "$MAN.new"; mkdir -p "$STATE/before"
  snapshot "$STATE/before/grafana.json"; ok "before-snapshot of dashboards/data sources saved"
  # --- user, dirs ---
  id grafana-report >/dev/null 2>&1 || { useradd --system --no-create-home --shell /sbin/nologin grafana-report 2>/dev/null || true; note "created user grafana-report"; }
  mkdir -p "$ETC" "$STATE/reports" "$STATE/render"; chown grafana-report: "$STATE/reports" "$STATE/render" 2>/dev/null || true
  # --- plugin ---
  local pd="$PLUGDIR/mahendrapaipuri-dashboardreporter-app"
  if [ ! -d "$pd" ]; then mkdir -p "$PLUGDIR"; python3 -c "import zipfile,sys;zipfile.ZipFile(sys.argv[1]).extractall(sys.argv[2])" "$OPT/dl/plugin.zip" "$PLUGDIR"; note "created $pd"; fi
  find "$pd" -type f -name 'gpx_*' -exec chmod 0755 {} +; chmod -R a+rX "$pd"
  local ref; ref=$(ls -d "$PLUGDIR"/*/ 2>/dev/null | grep -v dashboardreporter | head -1 || true); [ -n "$ref" ] && chown -R --reference="$ref" "$pd" 2>/dev/null || true
  # --- chromium on the plugin's PATH ---
  mkdir -p "$R/usr/local/bin"; ln -sfn "$OPT/chromium/chrome" "$R/usr/local/bin/chromium"; note "created $R/usr/local/bin/chromium"
  install -m 0755 "$HERE/bin/network-report" "$R/usr/local/bin/network-report"; note "created $R/usr/local/bin/network-report"
  # --- renderer service ---
  local tok; tok=$( [ -f "$ETC/renderer.env" ] && sed -n 's/^AUTH_TOKEN=//p' "$ETC/renderer.env" || head -c 24 /dev/urandom | base64 | tr -d '/+=\n')
  umask 077
  printf 'AUTH_TOKEN=%s\nSERVER_ADDR=127.0.0.1:8081\nBROWSER_PATH=%s\nHOME=%s\nLOG_LEVEL=warn\n' "$tok" "$OPT/chromium/chrome" "$STATE/render" > "$ETC/renderer.env"
  printf '# network-reporting-managed\nGF_RENDERING_SERVER_URL=http://127.0.0.1:8081/render\nGF_RENDERING_CALLBACK_URL=%s/\nGF_RENDERING_RENDERER_TOKEN=%s\nGF_FEATURE_TOGGLES_externalServiceAccounts=true\nGF_AUTH_MANAGED_SERVICE_ACCOUNTS_ENABLED=true\nGF_PLUGINS_ALLOW_LOADING_UNSIGNED_PLUGINS=%s\n' "$url" "$tok" "$(merge_unsigned)" > "$ETC/grafana.env"
  umask 022; note "created $ETC/renderer.env $ETC/grafana.env"
  sed "s#@OPT@#$OPT#g;s#@ETC@#$ETC#g;s#@STATE@#$STATE#g" "$HERE/systemd/grafana-image-renderer.service" > "$SYSD/grafana-image-renderer.service"; note "created $SYSD/grafana-image-renderer.service"
  mkdir -p "$SYSD/grafana-server.service.d"
  printf '# network-reporting-managed\n[Service]\nEnvironmentFile=-%s/grafana.env\n' "$ETC" > "$SYSD/grafana-server.service.d/90-network-reporting.conf"; note "created $SYSD/grafana-server.service.d/90-network-reporting.conf"
  # --- plugin provisioning ---
  mkdir -p "$PROV"; printf '# network-reporting-managed\napiVersion: 1\napps:\n  - type: mahendrapaipuri-dashboardreporter-app\n    org_id: 1\n    disabled: false\n    jsonData:\n      appUrl: %s\n      orientation: landscape\n      layout: grid\n      dashboardMode: default\n      timeZone: Asia/Riyadh\n' "$url" > "$PROV/network-reporting.yaml"
  chgrp grafana "$PROV/network-reporting.yaml" 2>/dev/null || true; chmod 0640 "$PROV/network-reporting.yaml"; note "created $PROV/network-reporting.yaml"
  # --- report units + config ---
  for f in network-report@.service network-report-daily.timer network-report-weekly.timer network-report-monthly.timer; do
    sed "s#@STATE@#$STATE#g;s#@ETC@#$ETC#g" "$HERE/systemd/$f" > "$SYSD/$f"; note "created $SYSD/$f"; done
  restorecon -R "$OPT" "$ETC" "$STATE" "$R/usr/local/bin" 2>/dev/null || true
  sys daemon-reload; sys enable --now grafana-image-renderer
  [ -n "${GR_NO_SYSTEMD:-}" ] && ( set -a; . "$ETC/renderer.env"; set +a; nohup "$OPT/grafana-image-renderer" server >/dev/null 2>&1 & )   # test mode only
  local i; for i in $(seq 1 20); do curl -fsS -m 3 "http://127.0.0.1:8081/healthz" >/dev/null 2>&1 && break; sleep 1; done
  curl -fsS -m 3 http://127.0.0.1:8081/healthz >/dev/null 2>&1 && ok "renderer service healthy on 127.0.0.1:8081" || die "renderer did not start: journalctl -u grafana-image-renderer"
  echo ">>> restarting grafana-server NOW (one restart)"; sys restart grafana-server; [ -n "${GR_RESTART_HOOK:-}" ] && "$GR_RESTART_HOOK"
  for i in $(seq 1 60); do curl -fsS -m 3 "$url/api/health" >/dev/null 2>&1 && break; sleep 2; done
  curl -fsS -m 3 "$url/api/health" >/dev/null 2>&1 || die "Grafana did not come back: journalctl -u grafana-server. Run rollback.sh"
  ok "Grafana is back"
  # --- viewer service account + token ---
  local A; A=$(cat "$ADMIN_FILE"); local sa id
  sa=$(curl -fsS -u "$A" "$url/api/serviceaccounts/search?query=svc-network-report" | python3 -c 'import json,sys;d=[x for x in json.load(sys.stdin)["serviceAccounts"] if x["name"]=="svc-network-report"];print(d[0]["id"] if d else "")')
  if [ -z "$sa" ]; then sa=$(curl -fsS -u "$A" -X POST -H 'Content-Type: application/json' "$url/api/serviceaccounts" -d '{"name":"svc-network-report","role":"Viewer"}' | python3 -c 'import json,sys;print(json.load(sys.stdin)["id"])'); note "created service account id=$sa"; fi
  local key; key=$(curl -fsS -u "$A" -X POST -H 'Content-Type: application/json' "$url/api/serviceaccounts/$sa/tokens" -d "{\"name\":\"report-$(date +%Y%m%d%H%M)\",\"secondsToLive\":31536000}" | python3 -c 'import json,sys;print(json.load(sys.stdin)["key"])')
  note "created token on service account id=$sa (expires in 365 days)"
  [ -f "$ETC/reporting.conf" ] || printf '# edit the MAIL_ lines, then: network-report check\nGRAFANA_URL=%s\nSA_TOKEN=\nDASHBOARDS_DAILY=%s\nCANARY_ITEM=/ICMP ping/\nCANARY_STRICT=yes\nMAIL_FROM=\nMAIL_TO=\nSMTP_HOST=\nSMTP_PORT=25\nSMTP_STARTTLS=no\nRETENTION_DAYS=120\nREPORT_DIR=%s/reports\n' "$url" "$DASH_UIDS" "$STATE" > "$ETC/reporting.conf"
  sed -i "s#^SA_TOKEN=.*#SA_TOKEN=$key#" "$ETC/reporting.conf"; chown root:grafana-report "$ETC/reporting.conf" 2>/dev/null || true; chmod 0640 "$ETC/reporting.conf"
  # --- prove nothing else changed ---
  snapshot "$STATE/before/after.json"
  if python3 - "$STATE/before/grafana.json" "$STATE/before/after.json" <<'PY'
import json, sys
a, b = (json.load(open(p)) for p in sys.argv[1:3]); sys.exit(0 if a == b else 1)
PY
  then ok "before/after snapshot identical: no dashboard, folder or data source changed"; else bad "SNAPSHOT DIFFERS - see $STATE/before/"; fi
  # --- warm-up (the first render after a Grafana restart can fail) ---
  echo "warm-up render (first one after a restart may fail; that is expected)..."
  for i in 1 2 3; do curl -s -m 300 -o /dev/null -w '  warm-up %{http_code}\n' -H "Authorization: Bearer $key" "$url/api/plugins/mahendrapaipuri-dashboardreporter-app/resources/report?dashUid=${DASH_UIDS%%,*}&from=now-1h&to=now&layout=grid" | tee /dev/stderr | grep -q ' 200' && break; done 2>&1
  echo; echo "Installed. Next: 1) edit $ETC/reporting.conf (MAIL_FROM, MAIL_TO, SMTP_HOST)  2) network-report check  3) install.sh --test-send you@example.com  4) install.sh --enable-timers"
  echo "You can now delete $ADMIN_FILE."
  [ "$FAILS" = 0 ]
}

case "${1:-}" in
  --check) do_check;;
  --stage) do_stage;;
  --install) YES_RESTART=0; [ "${2:-}" = "--yes-restart" ] && YES_RESTART=1; do_install;;
  --test-send) [ -n "${2:-}" ] || die "usage: --test-send ADDR"; runuser -u grafana-report -- env NETWORK_REPORT_CONF="$ETC/reporting.conf" "$R"/usr/local/bin/network-report daily --to "$2";;
  --enable-timers) need_root; sys daemon-reload; sys enable --now network-report-daily.timer network-report-weekly.timer network-report-monthly.timer; note "enabled timers"; sys list-timers 'network-report-*' --no-pager;;
  *) sed -n 2,9p "$0"; exit 2;;
esac
