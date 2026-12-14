#!/bin/bash
# Network reporting installer v2.  Nothing here touches existing dashboards, data sources, alerts, users or any file it did not create.
#   ./install.sh preflight                      read-only checks, changes nothing
#   ./install.sh stage                          download + SHA-256 verify + extract to /opt/grafana-reporting, test Chromium (Grafana untouched)
#   ./install.sh install --commit SHA12 --yes-restart     install; restarts grafana-server ONCE (~30-60 s without dashboards)
#   ./install.sh test-email ADDR [--quick]      real daily report to ADDR only (--quick: summary email without PDFs)
#   ./install.sh enable                         enable daily/weekly/monthly timers (after test-email worked)
#   ./install.sh status
#   ./install.sh rollback [--purge] [--yes-restart]       remove only what the manifest says we created; verify Grafana is healthy and unchanged
set -Eeuo pipefail
HERE=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
R=${GR_ROOT:-}
OPT=$R/opt/grafana-reporting; ETC=$R/etc/grafana-reporting; STATE=$R/var/lib/grafana-reporting; BIN=$R/usr/local/bin
SYSD=$R/etc/systemd/system; PROV=${GR_PROV_DIR:-$R/etc/grafana/provisioning/plugins}
PLUGDIR=${GR_PLUGIN_DIR:-$R/var/lib/grafana/plugins}; INI=${GR_GRAFANA_INI:-$R/etc/grafana/grafana.ini}
MAN=$STATE/manifest.json; HP="python3 -I $HERE/lib/gr-helper.py"
SA_NAME=svc-network-report; PLUGIN_ID=mahendrapaipuri-dashboardreporter-app
GRAFANA_WANT=13.2.3
PLUG_URL=https://github.com/mahendrapaipuri/grafana-dashboard-reporter-app/releases/download/v1.13.2/mahendrapaipuri-dashboardreporter-app-1.13.2.zip
PLUG_SHA=496d950bf4a67ebdceb74b2c406986f7562a6ad0ab30db5c5bdbfc56861b9ebf
REND_URL=https://github.com/grafana/grafana-image-renderer/releases/download/v5.12.10/grafana-image-renderer-linux-amd64
REND_SHA=c5ff66e98487c0b9bcba43cbde3d1f60a837923a5a9c5b2fcb258bb656b47ab1
CHR_VER=156.0.8078.79-1
CHR_URL=https://github.com/ungoogled-software/ungoogled-chromium-portablelinux/releases/download/$CHR_VER/ungoogled-chromium-$CHR_VER-x86_64_linux.tar.xz
CHR_SHA=d35a9064068274af1a2efa8bcb9b42306e590f9b5c929789f2e0e51a35880499

c() { [ -t 1 ] && printf '\033[%sm' "$1" || true; }
ok() { echo "$(c 32)[ OK ]$(c 0) $*"; }; warn() { echo "$(c 33)[WARN]$(c 0) $*"; WARNS=$((WARNS+1)); }
bad() { echo "$(c 31)[FAIL]$(c 0) $*"; FAILS=$((FAILS+1)); }; die() { echo "$(c 31)[STOP]$(c 0) $*" >&2; exit 1; }
WARNS=0; FAILS=0
sys() { [ -n "${GR_NO_SYSTEMD:-}" ] && { echo "(test mode) systemctl $*"; return 0; }; systemctl "$@"; }
need_root() { [ -n "$R" ] || [ "$(id -u)" = 0 ] || die "run as root"; }
own() { $HP man-add "$MAN" "$1" "$2"; }          # record an artifact as ours
is_own() { [ -f "$MAN" ] && $HP man-has "$MAN" "$1"; }
AF=""; trap '[ -n "$AF" ] && [ -z "${GR_ADMIN_FILE_GIVEN:-}" ] && rm -f "$AF"' EXIT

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

need_admin() {   # admin login is typed (hidden), kept in a 0600 file in /dev/shm, never in arguments or the environment, deleted on exit
  if [ -n "${GR_ADMIN_FILE:-}" ]; then AF=$GR_ADMIN_FILE; GR_ADMIN_FILE_GIVEN=1; return; fi
  local u p; read -rp "Grafana admin user: " u; read -rsp "Grafana admin password (hidden): " p; echo
  AF=$(mktemp -p /dev/shm gr-admin.XXXXXX); chmod 600 "$AF"; printf '%s:%s' "$u" "$p" > "$AF"; unset p; export GR_ADMIN_FILE=$AF
}

dl() {   # dl URL SHA OUT : verified, resumable (FortiProxy cuts long transfers), retried
  local url=$1 sha=$2 out=$3 i
  mkdir -p "$(dirname "$out")"
  [ -n "${GR_DL_CACHE:-}" ] && [ -f "$GR_DL_CACHE/$sha" ] && [ ! -f "$out" ] && cp "$GR_DL_CACHE/$sha" "$out"
  if [ -f "$out" ] && [ "$(sha256sum "$out" | cut -d' ' -f1)" = "$sha" ]; then ok "verified: $(basename "$out")"; return 0; fi
  for i in 1 2 3 4 5 6 7 8; do
    curl -fL --retry 2 --connect-timeout 30 -C - -o "$out.part" "$url" 2>&1 | tail -c 200 >&2 || true
    if [ -f "$out.part" ] && [ "$(sha256sum "$out.part" | cut -d' ' -f1)" = "$sha" ]; then mv "$out.part" "$out"; ok "downloaded + SHA-256 verified: $(basename "$out")"; return 0; fi
    [ -f "$out.part" ] && echo "  attempt $i: $(stat -c %s "$out.part") bytes, resuming..." >&2; sleep 3
  done
  mv "$out.part" "$out.rejected" 2>/dev/null || true
  die "no file matching the pinned SHA-256 for $(basename "$out"). Nothing was installed."
}

nearest() { local p=$1; while [ ! -e "$p" ] && [ "$p" != / ]; do p=$(dirname "$p"); done; echo "$p"; }
targets() {   # every path this installer may create
  echo "$OPT"; echo "$ETC"; echo "$STATE"; echo "$BIN/network-report"; echo "$PROV/network-reporting.yaml"; echo "$PLUGDIR/$PLUGIN_ID"
  for u in grafana-image-renderer.service network-report@.service netreporting.slice network-report-daily.timer network-report-weekly.timer network-report-monthly.timer grafana-server.service.d/90-network-reporting.conf; do echo "$SYSD/$u"; done
}

pin_check() {   # the package must be an immutable commit, not a branch
  local d; d=$(basename "$(dirname "$HERE")"); [ -n "${GR_ALLOW_DEV:-}" ] && return 0
  [ -n "${COMMIT:-}" ] || die "give the commit: --commit <first 12 characters of the commit id> (it is in the folder name)"
  echo "$d" | grep -Eq -- "-[0-9a-f]{12,40}$" || die "folder '$d' is not a commit id: refusing to install from a branch or tag (they can change). Download by commit."
  case "${d##*-}" in "$COMMIT"*) ok "package is pinned to commit ${d##*-}";; *) die "--commit $COMMIT does not match the folder name $d";; esac
}

do_preflight() {
  echo "== preflight (read-only) =="
  [ "$(id -u)" = 0 ] && ok "running as root" || bad "not root"
  if [ -z "${GR_NO_SYSTEMD:-}" ]; then
    . /etc/os-release 2>/dev/null && ok "OS: $PRETTY_NAME" || warn "cannot read /etc/os-release"
    case "${VERSION_ID:-}" in 9*) ;; *) warn "tested on RHEL 9 only";; esac
    local gv; gv=$(rpm -q --qf '%{VERSION}' grafana 2>/dev/null || true)
    [ "$gv" = "$GRAFANA_WANT" ] && ok "grafana RPM $gv" || bad "grafana RPM is '${gv:-not installed}', need $GRAFANA_WANT"
    sys is-active --quiet grafana-server && ok "grafana-server active" || bad "grafana-server not active"
    echo "      SELinux: $(getenforce 2>/dev/null || echo n/a)"
  fi
  command -v python3 >/dev/null && python3 -c 'import sys;sys.exit(sys.version_info<(3,9))' && ok "python3 $(python3 -V 2>&1 | cut -d' ' -f2)" || bad "python3 >= 3.9 needed"
  local u; u=$(grafana_url); echo "      Grafana URL: $u"
  curl -fsS -m 10 "$u/api/health" | grep -q '"database": *"ok"' && ok "Grafana healthy" || bad "Grafana not healthy at $u (GR_GRAFANA_URL=...)"
  local d free; for d in /opt /var/lib /tmp /var; do free=$(df -Pm "$(nearest "$R$d")" 2>/dev/null | awk 'NR==2{print $4}'); [ "${free:-0}" -ge 3000 ] && ok "$d free ${free} MB" || bad "$d has only ${free:-?} MB free (need 3000 so the install can never fill it)"; done
  df -Pi "$(nearest "$R/var")" 2>/dev/null | awk 'NR==2{exit !($5+0<90)}' && ok "/var inodes below 90% used" || bad "/var inodes nearly exhausted"
  [ "$(awk '/MemAvailable/{print int($2/1024)}' /proc/meminfo)" -ge 2500 ] && ok "memory available >= 2.5 GB" || warn "less than 2.5 GB RAM available"
  if sys is-active --quiet grafana-image-renderer 2>/dev/null && is_own "$SYSD/grafana-image-renderer.service"; then ok "port 8081 held by our own renderer"; elif ss -ltn 2>/dev/null | grep -q '127.0.0.1:8081 '; then bad "port 8081 in use by something else"; else ok "port 127.0.0.1:8081 free"; fi
  [ -r "$INI" ] && grep -Eq '^\s*server_url\s*=\s*\S' "$INI" && bad "grafana.ini already configures a renderer server_url: not overriding" || ok "no existing renderer configuration"
  local t n=0; while read -r t; do if [ -e "$t" ] && ! is_own "$t"; then bad "CONFLICT: $t already exists and was not created by this installer (it will not be touched)"; n=$((n+1)); fi; done < <(targets)
  [ "$n" = 0 ] && ok "no pre-existing file/service/plugin collides with the installer's paths"
  id grafana-report >/dev/null 2>&1 && ! is_own user:grafana-report && bad "CONFLICT: user grafana-report already exists and is not ours"
  case "$(curl -sSI -m 25 -o /dev/null -w '%{http_code}' "$REND_URL" 2>/dev/null)" in 200|301|302) c=ok;; *) c=bad;; esac
  [ "$c" = ok ] && ok "GitHub reachable (proxy: ${https_proxy:-none})" || bad "GitHub unreachable (export https_proxy=http://PROXY:PORT)"
  [ -e "$MAN" ] && warn "already installed (manifest present): install is safe to repeat" || ok "no previous install"
  echo "== $FAILS failure(s), $WARNS warning(s) =="; [ "$FAILS" = 0 ]
}

ensure_state() { if [ ! -e "$STATE" ]; then mkd_raw "$STATE"; fi; [ -f "$MAN" ] || echo '[]' > "$MAN"; own "$STATE" dir; }
mkd_raw() { local d=$1 up=() x; while [ ! -e "$d" ] && [ "$d" != / ]; do up=("$d" "${up[@]}"); d=$(dirname "$d"); done; for x in "${up[@]}"; do mkdir "$x"; chmod 0755 "$x"; done; }
mkd() {   # mkdir -p that records every directory we actually create
  local d=$1 up=() x; while [ ! -e "$d" ] && [ "$d" != / ]; do up=("$d" "${up[@]}"); d=$(dirname "$d"); done
  for x in "${up[@]}"; do mkdir "$x"; chmod 0755 "$x"; own "$x" dir; done
}

put() {   # put PATH MODE [TYPE] < content : write a file only if absent or ours
  local p=$1 m=$2 t=${3:-file}
  if [ -e "$p" ] && ! is_own "$p"; then die "$p exists and is not ours: not overwriting. Nothing further was changed."; fi
  mkd "$(dirname "$p")"; cat > "$p.tmp"; chmod "$m" "$p.tmp"; mv "$p.tmp" "$p"; own "$p" "$t"
}

do_stage() {
  need_root; [ -e "$STATE" ] && ! [ -f "$MAN" ] && die "$STATE exists and is not ours"; ensure_state
  [ -e "$OPT" ] && ! is_own "$OPT" && die "$OPT exists and is not ours"
  [ -e "$OPT" ] || { mkd_raw "$OPT"; own "$OPT" tree; }
  mkdir -p "$OPT/dl"
  dl "$PLUG_URL" "$PLUG_SHA" "$OPT/dl/plugin.zip"; dl "$REND_URL" "$REND_SHA" "$OPT/dl/grafana-image-renderer"; dl "$CHR_URL" "$CHR_SHA" "$OPT/dl/chromium.tar.xz"
  [ -x "$OPT/chromium/chrome" ] || { mkdir -p "$OPT/chromium"; tar xJf "$OPT/dl/chromium.tar.xz" -C "$OPT/chromium" --strip-components=1; }
  install -m 0755 "$OPT/dl/grafana-image-renderer" "$OPT/grafana-image-renderer"
  mkdir -p "$OPT/pkg"; cp -a "$HERE/." "$OPT/pkg/"; rm -rf "$OPT/pkg/tests/__pycache__" "$OPT/pkg/lib/__pycache__"   # rollback keeps working even if the download folder is deleted
  chmod -R a+rX "$OPT"; chmod 0755 "$OPT" "$OPT/chromium"
  local miss; miss=$(ldd "$OPT/chromium/chrome" 2>&1 | grep 'not found' || true)
  [ -z "$miss" ] || { bad "Chromium needs libraries this host lacks:"; echo "$miss"; die "install them from your RHEL repos (dnf provides '*/<lib>'), rerun stage. Grafana was not touched."; }
  ok "Chromium: all shared libraries present"
  timeout 60 "$OPT/chromium/chrome" --headless --no-sandbox --disable-gpu --dump-dom about:blank >/dev/null 2>&1 && ok "$("$OPT/chromium/chrome" --version 2>&1 | head -1) renders a page" || die "headless Chromium failed"
  echo "stage complete: Grafana was not changed."
}

merge_unsigned() {
  local cur="" e
  [ -r "$INI" ] && cur=$(sed -n 's/^[[:space:]]*allow_loading_unsigned_plugins[[:space:]]*=[[:space:]]*\([^;#]*\).*/\1/p' "$INI" | tail -1 | tr -d ' ')
  e=$( { sys show grafana-server -p Environment 2>/dev/null; cat "$R/etc/sysconfig/grafana-server" 2>/dev/null; } | grep -o 'GF_PLUGINS_ALLOW_LOADING_UNSIGNED_PLUGINS=[^ "]*' | tail -1 | cut -d= -f2 || true)
  printf '%s\n' "$cur" "$e" "$PLUGIN_ID" | tr ',' '\n' | sed '/^$/d' | awk '!s[$0]++' | paste -sd,
}

waith() { local i; for i in $(seq 1 60); do curl -fsS -m 3 "$1/api/health" >/dev/null 2>&1 && return 0; sleep 2; done; return 1; }

do_install() {
  need_root; [ "${YES_RESTART:-}" = 1 ] || die "this restarts grafana-server once (dashboards unavailable ~30-60 s). Add --yes-restart to confirm."
  pin_check
  if [ -z "${GR_SKIP_PREFLIGHT:-}" ]; then do_preflight || die "preflight failed: fix the FAIL lines first"; FAILS=0; fi
  local url; url=$(grafana_url)
  need_admin
  do_stage
  mkdir -p "$STATE/before"
  if [ -f "$STATE/before/grafana.json" ]; then ok "original pre-install snapshot already exists: keeping it (a repeat install must not replace it)"; $HP snapshot "$url" "$STATE/before/probe.json" || die "the admin login was not accepted by Grafana"
  else $HP snapshot "$url" "$STATE/before/grafana.json" || die "the admin login was not accepted by Grafana"; ok "before-snapshot saved (dashboards, versions, data sources, plugins, alert rules, service accounts, users)"; fi
  if ! id grafana-report >/dev/null 2>&1; then useradd --system --no-create-home --shell /sbin/nologin grafana-report; own user:grafana-report user; fi
  for d in "$ETC" "$STATE/reports" "$STATE/render"; do mkd "$d"; done; chown grafana-report: "$STATE/reports" "$STATE/render" "$STATE" 2>/dev/null || true
  # plugin (refuse to reuse a pre-existing plugin directory)
  local pd="$PLUGDIR/$PLUGIN_ID"
  if [ -e "$pd" ] && ! is_own "$pd"; then die "$pd already exists and is not ours"; fi
  if [ ! -d "$pd" ]; then mkd "$PLUGDIR"; python3 -c "import zipfile,sys;zipfile.ZipFile(sys.argv[1]).extractall(sys.argv[2])" "$OPT/dl/plugin.zip" "$PLUGDIR"; own "$pd" tree; fi
  find "$pd" -type f -name 'gpx_*' -exec chmod 0755 {} +; chmod -R a+rX "$pd"
  local ref; ref=$(ls -d "$PLUGDIR"/*/ 2>/dev/null | grep -v "$PLUGIN_ID" | head -1 || true); [ -n "$ref" ] && chown -R --reference="$ref" "$pd" 2>/dev/null || true
  # config
  local tok; tok=$( [ -f "$ETC/renderer.env" ] && sed -n 's/^AUTH_TOKEN=//p' "$ETC/renderer.env" || head -c 24 /dev/urandom | base64 | tr -d '/+=\n')
  umask 077
  printf 'AUTH_TOKEN=%s\nSERVER_ADDR=127.0.0.1:8081\nBROWSER_PATH=%s\nHOME=%s\nLOG_LEVEL=warn\n' "$tok" "$OPT/chromium/chrome" "$STATE/render" | put "$ETC/renderer.env" 0640
  printf '# network-reporting-managed\nGF_RENDERING_SERVER_URL=http://127.0.0.1:8081/render\nGF_RENDERING_CALLBACK_URL=%s/\nGF_RENDERING_RENDERER_TOKEN=%s\nGF_FEATURE_TOGGLES_externalServiceAccounts=true\nGF_AUTH_MANAGED_SERVICE_ACCOUNTS_ENABLED=true\nGF_PLUGINS_ALLOW_LOADING_UNSIGNED_PLUGINS=%s\nGF_REPORTER_PLUGIN_MAX_RENDER_WORKERS=1\n' "$url" "$tok" "$(merge_unsigned)" | put "$ETC/grafana.env" 0640
  umask 022
  chgrp grafana-report "$ETC/renderer.env" 2>/dev/null || true
  if [ ! -f "$ETC/reporting.conf" ]; then
    printf '# edit MAIL_ and SMTP_ lines, then: network-report check\nGRAFANA_URL=%s\nSA_TOKEN=\nSTATE_DIR=%s\nNOC_FOLDER_UID=noc\nEXCLUDE_DASHBOARDS=noc-traffic-wall\nMAIL_FROM=\nMAIL_TO=\nSMTP_HOST=\nSMTP_PORT=25\nSMTP_STARTTLS=no\nMIN_FREE_MB=2048\nMIN_FREE_PCT=10\nMAX_STORAGE_MB=300\nRETENTION_DAYS=60\nMIN_COVERAGE=0.90\n# CIRCUIT_CAPACITY=Mobily DIA=500;STC DIA=1000   (Mb/s; leave empty until verified)\n' "$url" "$STATE" | put "$ETC/reporting.conf" 0640 config
  fi
  chown root:grafana-report "$ETC/reporting.conf" 2>/dev/null || true
  install -m 0755 "$HERE/bin/network-report" "$BIN/network-report.tmp" 2>/dev/null || { mkd "$BIN"; install -m 0755 "$HERE/bin/network-report" "$BIN/network-report.tmp"; }
  [ -e "$BIN/network-report" ] && ! is_own "$BIN/network-report" && { rm -f "$BIN/network-report.tmp"; die "$BIN/network-report exists and is not ours"; }
  mv "$BIN/network-report.tmp" "$BIN/network-report"; own "$BIN/network-report" file
  sed "s#@OPT@#$OPT#g;s#@ETC@#$ETC#g;s#@STATE@#$STATE#g;s#@BIN@#$BIN#g" "$HERE/systemd/grafana-image-renderer.service" | put "$SYSD/grafana-image-renderer.service" 0644 unit
  for f in network-report@.service netreporting.slice network-report-daily.timer network-report-weekly.timer network-report-monthly.timer; do
    sed "s#@STATE@#$STATE#g;s#@ETC@#$ETC#g;s#@BIN@#$BIN#g" "$HERE/systemd/$f" | put "$SYSD/$f" 0644 unit; done
  printf '# network-reporting-managed\n[Service]\nEnvironmentFile=-%s/grafana.env\n' "$ETC" | put "$SYSD/grafana-server.service.d/90-network-reporting.conf" 0644 unit
  printf '# network-reporting-managed\napiVersion: 1\napps:\n  - type: %s\n    org_id: 1\n    disabled: false\n    jsonData:\n      appUrl: %s\n      orientation: landscape\n      layout: grid\n      dashboardMode: default\n      timeZone: Asia/Riyadh\n      maxRenderWorkers: 1\n' "$PLUGIN_ID" "$url" | put "$PROV/network-reporting.yaml" 0640
  chgrp grafana "$PROV/network-reporting.yaml" 2>/dev/null || true
  restorecon -R "$OPT" "$ETC" "$STATE" "$BIN" 2>/dev/null || true
  sys daemon-reload; sys enable --now grafana-image-renderer
  [ -n "${GR_NO_SYSTEMD:-}" ] && ( set -a; . "$ETC/renderer.env"; set +a; nohup "$OPT/grafana-image-renderer" server >/dev/null 2>&1 & )
  local i; for i in $(seq 1 20); do curl -fsS -m 3 http://127.0.0.1:8081/healthz >/dev/null 2>&1 && break; sleep 1; done
  curl -fsS -m 3 http://127.0.0.1:8081/healthz >/dev/null 2>&1 && ok "renderer healthy on 127.0.0.1:8081" || die "renderer did not start (journalctl -u grafana-image-renderer). Run: ./install.sh rollback"
  echo ">>> restarting grafana-server NOW (one restart)"; sys restart grafana-server; [ -n "${GR_RESTART_HOOK:-}" ] && "$GR_RESTART_HOOK"
  waith "$url" || die "Grafana did not come back (journalctl -u grafana-server). Run: ./install.sh rollback"
  ok "Grafana is back"
  local ours=0; is_own "sa:$SA_NAME" && ours=1
  set +e; GR_SA_OURS=$ours $HP ensure-sa "$url" "$ETC/reporting.conf" "$SA_NAME"; local rc=$?; set -e
  [ "$rc" = 3 ] && die "a service account named $SA_NAME already exists and is not ours: not touching it. Rename/remove it yourself, or ask for a different name."
  [ "$rc" = 0 ] || die "service account step failed"
  own "sa:$SA_NAME" sa
  chown root:grafana-report "$ETC/reporting.conf"; chmod 0640 "$ETC/reporting.conf"
  $HP snapshot "$url" "$STATE/before/after.json"
  if $HP diff "$STATE/before/grafana.json" "$STATE/before/after.json" --allow-new "plugin:$PLUGIN_ID,sa:$SA_NAME"; then ok "after-snapshot: nothing changed except our plugin and our Viewer service account"; else bad "SNAPSHOT DIFFERS (see above): run ./install.sh rollback"; fi
  echo "warm-up render (the first render after a restart may fail; expected)..."
  local T; T=$(sed -n 's/^SA_TOKEN=//p' "$ETC/reporting.conf"); local first code; first=$(curl -s -m 20 -H @<(printf 'Authorization: Bearer %s' "$T") "$url/api/search?folderUIDs=noc&type=dash-db&limit=1" | python3 -c 'import json,sys;print(json.load(sys.stdin)[0]["uid"])' 2>/dev/null || true)
  if [ -n "$first" ]; then for i in 1 2 3; do code=$(curl -s -m 300 -o /dev/null -w '%{http_code}' -H @<(printf 'Authorization: Bearer %s' "$T") "$url/api/plugins/$PLUGIN_ID/resources/report?dashUid=$first&from=now-1h&to=now&layout=grid"); echo "  warm-up HTTP $code"; [ "$code" = 200 ] && break; done; fi
  echo; echo "Installed. Next: 1) edit $ETC/reporting.conf (MAIL_FROM, MAIL_TO, SMTP_HOST)  2) $BIN/network-report check  3) ./install.sh test-email you@example.com  4) ./install.sh enable"
  if command -v getenforce >/dev/null 2>&1 && [ "$(getenforce 2>/dev/null)" = Enforcing ]; then echo "SELinux is Enforcing: after the first test-email run  ausearch -m avc -ts recent  must show nothing for grafana-report / chrome / grafana-image-renderer (this was NOT tested by the author)."; fi
  [ "$FAILS" = 0 ]
}

do_test_email() {
  [ -n "${1:-}" ] || die "usage: test-email ADDR [--quick]"
  local extra=""; [ "${2:-}" = "--quick" ] && extra="--no-pdf"
  runuser -u grafana-report -- env NETWORK_REPORT_CONF="$ETC/reporting.conf" "$BIN/network-report" daily --to "$1" $extra
}

do_status() {
  echo "== manifest ($MAN) =="; [ -f "$MAN" ] && $HP man-list "$MAN" | cut -f1,2 || echo "(not installed)"
  sys list-units --no-pager 'grafana-image-renderer*' 'network-report*' 2>/dev/null || true; sys list-timers --no-pager 'network-report-*' 2>/dev/null || true
}

do_rollback() {
  need_root; [ -f "$MAN" ] || die "no manifest at $MAN: this installer created nothing here, so there is nothing to roll back."
  local url; url=$(grafana_url); local needs_restart=0 f t s
  [ -f "$ETC/grafana.env" ] || [ -f "$SYSD/grafana-server.service.d/90-network-reporting.conf" ] || [ -d "$PLUGDIR/$PLUGIN_ID" ] && needs_restart=1
  [ "$needs_restart" = 1 ] && [ "${YES_RESTART:-}" != 1 ] && die "rollback restarts grafana-server once (~30-60 s). Add --yes-restart."
  need_admin
  echo "== stopping our services =="
  sys disable --now network-report-daily.timer network-report-weekly.timer network-report-monthly.timer 2>/dev/null || true
  sys disable --now grafana-image-renderer 2>/dev/null || true
  [ -n "${GR_NO_SYSTEMD:-}" ] && pkill -f "$OPT/grafana-image-renderer" 2>/dev/null || true
  $HP delete-sa "$url" "$SA_NAME" || warn "could not delete service account $SA_NAME (admin login rejected?)"
  echo "== removing artifacts created by the installer (reverse order) =="
  while IFS=$'\t' read -r t f s; do
    case "$t" in
      sa) continue;;
      user) [ "${PURGE:-}" = 1 ] && { userdel grafana-report 2>/dev/null && echo "  removed user grafana-report"; } || echo "  kept user grafana-report (its files remain; --purge removes it)"; continue;;
    esac
    [ -e "$f" ] || continue
    case "$t" in
      dir) [ "$f" = "$STATE" ] && continue; if rmdir "$f" 2>/dev/null; then echo "  removed dir $f"; $HP man-del "$MAN" "$f"; fi;;
      *)
        case "$f" in "$STATE"/*|"$ETC/reporting.conf") [ "${PURGE:-}" = 1 ] || { echo "  kept $f (use --purge to remove reports, snapshots and mail settings)"; continue; };; *)
          if [ -n "$s" ] && $HP man-changed "$MAN" "$f"; then warn "$f was modified after install: left in place"; continue; fi;; esac
        if [ -d "$f" ]; then rm -r -- "$f"; else rm -f -- "$f"; fi; echo "  removed $f"; [ "$f" = "$STATE/${MAN##*/}" ] || $HP man-del "$MAN" "$f";;
    esac
  done < <($HP man-list "$MAN")
  rmdir "$SYSD/grafana-server.service.d" 2>/dev/null || true
  sys daemon-reload
  if [ "$needs_restart" = 1 ]; then echo ">>> restarting grafana-server NOW (one restart)"; sys restart grafana-server; [ -n "${GR_RESTART_HOOK:-}" ] && "$GR_RESTART_HOOK"; fi
  waith "$url" && ok "Grafana health ok after rollback" || bad "Grafana did not come back healthy: journalctl -u grafana-server"
  sys is-active --quiet grafana-server && ok "grafana-server is active" || { [ -n "${GR_NO_SYSTEMD:-}" ] || bad "grafana-server is NOT active"; }
  if [ -f "$STATE/before/grafana.json" ]; then
    $HP snapshot "$url" "$STATE/before/rolled-back.json"
    if $HP diff "$STATE/before/grafana.json" "$STATE/before/rolled-back.json"; then ok "verified: dashboards, data sources, plugins, alert rules, users and service accounts equal the pre-install snapshot"; else bad "state differs from the pre-install snapshot (see DIFF lines)"; fi
  else warn "no pre-install snapshot found: could not verify"; fi
  [ "${PURGE:-}" = 1 ] && { rm -rf "$STATE/before" "$MAN" "$STATE/reports" "$STATE/render" "$STATE/report.lock" 2>/dev/null; rmdir "$STATE" "$ETC" 2>/dev/null || true; }
  echo "== rollback done: $FAILS failure(s), $WARNS warning(s) =="; [ "$FAILS" = 0 ]
}

cmd=${1:-}; shift || true
COMMIT=""; YES_RESTART=0; PURGE=0; ARGS=()
while [ $# -gt 0 ]; do case "$1" in --commit) COMMIT=${2:-}; shift 2;; --yes-restart) YES_RESTART=1; shift;; --purge) PURGE=1; shift;; *) ARGS+=("$1"); shift;; esac; done
case "$cmd" in
  preflight) do_preflight;;
  stage) do_stage;;
  install) do_install;;
  test-email) do_test_email "${ARGS[@]:-}";;
  enable) need_root; sys daemon-reload; sys enable --now network-report-daily.timer network-report-weekly.timer network-report-monthly.timer; sys list-timers 'network-report-*' --no-pager;;
  status) do_status;;
  rollback) do_rollback;;
  *) sed -n 2,11p "$0"; exit 2;;
esac
