#!/usr/bin/python3
# Helper for install.sh. Secrets are never passed as arguments: the Grafana admin login is read from the file named in
# $GR_ADMIN_FILE (a 0600 file in /dev/shm that install.sh creates from a hidden prompt and deletes on exit); the service-account
# token is written straight into reporting.conf and is never printed.
#   gr-helper.py man-add MANIFEST PATH TYPE        record an artifact we created (type: file|dir|user|sa|unit|plugin)
#   gr-helper.py man-del MANIFEST PATH             forget an artifact (after it was removed)
#   gr-helper.py man-has MANIFEST PATH             exit 0 if recorded as ours
#   gr-helper.py man-list MANIFEST                 TYPE<TAB>PATH<TAB>SHA (reverse creation order)
#   gr-helper.py man-changed MANIFEST PATH         exit 0 if the file differs from the recorded sha
#   gr-helper.py snapshot GRAFANA_URL OUT.json     read-only inventory (dashboards+versions, folders, data sources, plugins, alert rules, service accounts, users)
#   gr-helper.py diff A.json B.json [--allow-new plugin:ID,sa:NAME]   exit 0 if identical apart from allowed additions
#   gr-helper.py ensure-sa GRAFANA_URL CONF NAME   reuse the token in CONF if it still works, else create SA (Viewer) + token. Exit 3 = SA exists and is not ours
#   gr-helper.py delete-sa GRAFANA_URL NAME
import sys, os, json, base64, hashlib, urllib.request, urllib.error, urllib.parse


def sha(path):
    h = hashlib.sha256()
    with open(path, "rb") as f:
        for b in iter(lambda: f.read(1 << 20), b""):
            h.update(b)
    return h.hexdigest()


def man_load(p):
    try:
        return json.load(open(p))
    except Exception:
        return []


def admin_header():
    af = os.environ.get("GR_ADMIN_FILE", "")
    if not af:
        sys.exit("GR_ADMIN_FILE not set")
    return {"Authorization": "Basic " + base64.b64encode(open(af).read().strip().encode()).decode()}


def api(base, path, method="GET", body=None, hdr=None, timeout=60):
    h = dict(hdr or {})
    data = None
    if body is not None:
        data = json.dumps(body).encode(); h["Content-Type"] = "application/json"
    r = urllib.request.Request(base.rstrip("/") + path, data=data, method=method, headers=h)
    with urllib.request.urlopen(r, timeout=timeout) as x:
        raw = x.read()
    return json.loads(raw) if raw else None


def snapshot(base, out):
    H = admin_header()
    g = lambda p: api(base, p, hdr=H)
    r = {"dash": {}, "folders": sorted(x["uid"] for x in g("/api/folders?limit=1000")), "ds": {}, "plugins": {}, "alerts": [], "sa": [], "users": []}
    for d in g("/api/search?type=dash-db&limit=5000"):
        m = g("/api/dashboards/uid/" + d["uid"])["dashboard"]
        r["dash"][d["uid"]] = [d.get("folderUid", ""), m.get("version")]
    for d in g("/api/datasources"):
        r["ds"][d["uid"]] = [d["name"], d["type"], d["url"], d.get("version")]
    for p in g("/api/plugins?embedded=0"):
        r["plugins"][p["id"]] = p.get("info", {}).get("version", "")
    try:
        r["alerts"] = sorted(x["uid"] for x in g("/api/v1/provisioning/alert-rules"))
    except Exception:
        r["alerts"] = None
    r["sa"] = sorted(x["name"] for x in g("/api/serviceaccounts/search?perpage=1000")["serviceAccounts"] if not x["name"].startswith("extsvc-"))
    r["users"] = sorted(x["login"] for x in g("/api/users?perpage=1000"))
    json.dump(r, open(out, "w"), sort_keys=True, indent=1)


def diff(a, b, allow):
    A, B = json.load(open(a)), json.load(open(b))
    allowed_p = {x[7:] for x in allow if x.startswith("plugin:")}
    allowed_s = {x[3:] for x in allow if x.startswith("sa:")}
    bad = []
    for k in ("dash", "ds", "plugins"):
        for u in sorted(set(A[k]) | set(B[k])):
            if A[k].get(u) != B[k].get(u):
                if k == "plugins" and u in allowed_p and u not in A[k]:
                    continue
                bad.append("%s %s: %s -> %s" % (k, u, A[k].get(u), B[k].get(u)))
    for k in ("folders", "alerts", "users"):
        if A[k] != B[k]:
            bad.append("%s differ: %s -> %s" % (k, A[k], B[k]))
    extra = set(B["sa"]) - set(A["sa"]) - allowed_s
    gone = set(A["sa"]) - set(B["sa"])
    if extra or gone:
        bad.append("service accounts differ: +%s -%s" % (sorted(extra), sorted(gone)))
    for x in bad:
        print("DIFF " + x)
    return 0 if not bad else 1


def ensure_sa(base, conf, name):
    lines = open(conf).read().splitlines()
    cur = ""
    for l in lines:
        if l.startswith("SA_TOKEN="):
            cur = l.split("=", 1)[1].strip()
    if cur:
        try:
            u = api(base, "/api/user", hdr={"Authorization": "Bearer " + cur})
            if u and str(u.get("login", "")).startswith("sa-"):
                print("token reused (still valid)")
                return 0
        except Exception:
            pass
    H = admin_header()
    found = [x for x in api(base, "/api/serviceaccounts/search?query=" + urllib.parse.quote(name), hdr=H)["serviceAccounts"] if x["name"] == name]
    if found and os.environ.get("GR_SA_OURS") != "1":
        print("service account '%s' exists and was not created by this installer" % name)
        return 3
    if found:
        sid = found[0]["id"]
        # our own SA: drop old tokens so repeated installs never pile up
        for t in api(base, "/api/serviceaccounts/%d/tokens" % sid, hdr=H):
            api(base, "/api/serviceaccounts/%d/tokens/%d" % (sid, t["id"]), method="DELETE", hdr=H)
        print("service account reused; old tokens removed")
    else:
        sid = api(base, "/api/serviceaccounts", "POST", {"name": name, "role": "Viewer"}, H)["id"]
        print("service account created (Viewer)")
    key = api(base, "/api/serviceaccounts/%d/tokens" % sid, "POST", {"name": "report", "secondsToLive": 31536000}, H)["key"]
    out, done = [], False
    for l in lines:
        if l.startswith("SA_TOKEN="):
            out.append("SA_TOKEN=" + key); done = True
        else:
            out.append(l)
    if not done:
        out.append("SA_TOKEN=" + key)
    tmp = conf + ".new"
    fd = os.open(tmp, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600)
    with os.fdopen(fd, "w") as f:
        f.write("\n".join(out) + "\n")
    os.replace(tmp, conf)
    print("token created (365 days) and stored in reporting.conf")
    return 0


def main():
    c = sys.argv[1]
    a = sys.argv[2:]
    if c == "man-add":
        m = man_load(a[0])
        m = [x for x in m if x["path"] != a[1]]
        e = {"path": a[1], "type": a[2], "sha": sha(a[1]) if a[2] in ("file", "unit") and os.path.isfile(a[1]) else ""}
        m.append(e)
        tmp = a[0] + ".tmp"
        json.dump(m, open(tmp, "w"), indent=1); os.replace(tmp, a[0])
    elif c == "man-del":
        m = [x for x in man_load(a[0]) if x["path"] != a[1]]
        tmp = a[0] + ".tmp"
        json.dump(m, open(tmp, "w"), indent=1); os.replace(tmp, a[0])
    elif c == "man-has":
        return 0 if any(x["path"] == a[1] for x in man_load(a[0])) else 1
    elif c == "man-list":
        for x in reversed(man_load(a[0])):
            print("%s\t%s\t%s" % (x["type"], x["path"], x["sha"]))
    elif c == "man-changed":
        for x in man_load(a[0]):
            if x["path"] == a[1] and x["sha"]:
                return 0 if (not os.path.isfile(a[1]) or sha(a[1]) != x["sha"]) else 1
        return 1
    elif c == "snapshot":
        snapshot(a[0], a[1])
    elif c == "diff":
        allow = a[3].split(",") if len(a) > 3 and a[2] == "--allow-new" else []
        return diff(a[0], a[1], allow)
    elif c == "ensure-sa":
        return ensure_sa(a[0], a[1], a[2])
    elif c == "delete-sa":
        H = admin_header()
        for x in api(a[0], "/api/serviceaccounts/search?query=" + urllib.parse.quote(a[1]), hdr=H)["serviceAccounts"]:
            if x["name"] == a[1]:
                api(a[0], "/api/serviceaccounts/%d" % x["id"], "DELETE", hdr=H)
                print("service account deleted")
    else:
        sys.exit("unknown command")
    return 0


if __name__ == "__main__":
    sys.exit(main())
