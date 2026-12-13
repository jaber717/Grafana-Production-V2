#!/usr/bin/env python3
"""Generates dashboards/noc/noc-traffic-wall.json: "NOC — Traffic Wall", one long page with inbound and outbound traffic only.

  python3 tools/build-noc-traffic-wall.py      (re-run after editing this file; the JSON file is committed)

Layout (top to bottom):
  grand totals      inbound / outbound now, inbound / outbound peak, one big graph of both
  one block per device (row repeated over the Devices variable):  device total in/out, then every interface in/out
Inbound is drawn UP, outbound DOWN (graph transform "negative-Y": only the drawing is mirrored, legend and tooltip stay positive).
Same variables, item-name convention and Zabbix data source as "NOC — Network Traffic"; nothing names a device or interface.
"""
import json
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
DS = {"type": "alexanderzobnin-zabbix-datasource", "uid": "zabbix-lab"}     # retargeted to the adopted data source at deploy time
GROUP = "${devtype:raw}"
DEVICES = "$device"
IFACE = "$interface"
BITS_IN, BITS_OUT = "/Bits received$/", "/Bits sent$/"
STEP = "1m"                   # common time grid the totals are summed on

FN_DEF = {
    "removeBelowValue": {"name": "removeBelowValue", "category": "Filter", "params": [{"name": "number", "type": "float"}], "defaultParams": [0]},
    "groupBy": {"name": "groupBy", "category": "Transform", "params": [{"name": "interval", "type": "string"}, {"name": "function", "type": "string", "options": ["avg", "min", "max", "sum", "count", "median", "first", "last"]}], "defaultParams": ["1m", "avg"]},
    "sumSeries": {"name": "sumSeries", "category": "Aggregate", "params": [], "defaultParams": []},
    "setAlias": {"name": "setAlias", "category": "Alias", "params": [{"name": "alias", "type": "string"}], "defaultParams": []},
    "replaceAlias": {"name": "replaceAlias", "category": "Alias", "params": [{"name": "regexp", "type": "string"}, {"name": "newAlias", "type": "string"}], "defaultParams": ["/(.*)/", "$1"]},
}


def fn(name, *params):
    return {"def": FN_DEF[name], "params": [str(p) for p in params], "text": f"{name}({', '.join(str(p) for p in params)})", "added": False}


def target(ref, item, functions):
    return {
        "refId": ref, "datasource": DS, "queryType": "0",
        "group": {"filter": GROUP}, "host": {"filter": DEVICES}, "application": {"filter": ""},
        "itemTag": {"filter": IFACE}, "item": {"filter": item},
        "functions": list(functions), "proxy": {"filter": ""}, "trigger": {"filter": ""}, "tags": {"filter": ""}, "macro": {"filter": ""},
        "options": {"showDisabledItems": False, "skipEmptyValues": False, "disableDataAlignment": False, "useZabbixValueMapping": False},
        "table": {"skipEmptyValues": False},
    }


def total(ref, item, label):
    return target(ref, item, [fn("removeBelowValue", 0), fn("groupBy", STEP, "avg"), fn("sumSeries"), fn("setAlias", label)])


def per_interface(ref, item, metric, prefix):
    return target(ref, item, [fn("removeBelowValue", 0), fn("replaceAlias", f"/^(?:Interface )?(.*): {metric}$/", f"{prefix} $1")])


def fixed(color):
    return [{"id": "color", "value": {"mode": "fixed", "fixedColor": color}}]


MIRROR = {"matcher": {"id": "byRegexp", "options": "/^(OUT |Outbound)/"}, "properties": [{"id": "custom.transform", "value": "negative-Y"}]}


def graph(pid, title, targets, y, h, desc, colors=False):
    overrides = [MIRROR]
    if colors:
        overrides += [{"matcher": {"id": "byName", "options": "Inbound"}, "properties": fixed("green")},
                      {"matcher": {"id": "byName", "options": "Outbound"}, "properties": fixed("blue")}]
    return {
        "id": pid, "type": "timeseries", "title": title, "description": desc, "datasource": DS, "gridPos": {"h": h, "w": 24, "x": 0, "y": y},
        "targets": targets,
        "fieldConfig": {"defaults": {"unit": "bps", "decimals": 2, "noValue": "N/A", "color": {"mode": "palette-classic"},
                                     "custom": {"drawStyle": "line", "lineWidth": 1, "fillOpacity": 30 if colors else 10, "showPoints": "never",
                                                "spanNulls": 900000, "axisCenteredZero": True, "axisLabel": "out  ◄  ►  in",
                                                "stacking": {"mode": "none", "group": "A"}}},
                        "overrides": overrides},
        "options": {"legend": {"displayMode": "table", "placement": "bottom" if colors else "right", "showLegend": True,
                               "calcs": ["lastNotNull", "mean", "max"], **({} if colors else {"sortBy": "Max", "sortDesc": True, "width": 480})},
                    "tooltip": {"mode": "multi", "sort": "desc"}},
    }


def stat(pid, title, item, label, calc, color, x, desc):
    return {
        "id": pid, "type": "stat", "title": title, "description": desc, "datasource": DS, "gridPos": {"h": 4, "w": 6, "x": x, "y": 0},
        "targets": [total("A", item, label)],
        "fieldConfig": {"defaults": {"unit": "bps", "decimals": 2, "noValue": "N/A", "color": {"mode": "fixed", "fixedColor": color}}, "overrides": []},
        "options": {"reduceOptions": {"calcs": [calc], "fields": "", "values": False}, "colorMode": "value", "graphMode": "area",
                    "justifyMode": "center", "textMode": "value", "orientation": "auto", "wideLayout": True, "showPercentChange": False},
    }


def traffic_wall():
    note = "Sum of the SELECTED interfaces. With Interfaces = All the same packet is counted on every interface it crosses; pick the WAN / ISP interfaces for real site traffic."
    P = [
        stat(1, "Inbound — now", BITS_IN, "Inbound", "lastNotNull", "green", 0, note),
        stat(2, "Outbound — now", BITS_OUT, "Outbound", "lastNotNull", "blue", 6, note),
        stat(3, "Inbound — peak", BITS_IN, "Inbound", "max", "green", 12, note),
        stat(4, "Outbound — peak", BITS_OUT, "Outbound", "max", "blue", 18, note),
        graph(5, "All selected — inbound (up) and outbound (down)", [total("A", BITS_IN, "Inbound"), total("B", BITS_OUT, "Outbound")], 4, 12, note, colors=True),
        {"id": 6, "type": "row", "title": "$device", "collapsed": False, "repeat": "device", "gridPos": {"h": 1, "w": 24, "x": 0, "y": 16}, "panels": []},
        graph(7, "$device — total", [total("A", BITS_IN, "Inbound"), total("B", BITS_OUT, "Outbound")], 17, 8,
              "Sum of the selected interfaces of this device, inbound up, outbound down.", colors=True),
        graph(8, "$device — every interface", [per_interface("A", BITS_IN, "Bits received", "IN "), per_interface("B", BITS_OUT, "Bits sent", "OUT")], 25, 13,
              "Every selected interface of this device: IN drawn up, OUT drawn down. Click a legend line to isolate it; legend sorted by peak."),
    ]
    return {
        "uid": "noc-traffic-wall", "title": "NOC — Traffic Wall",
        "description": "Inbound and outbound traffic only, on one long page: grand totals, then every device with all its interfaces. Read from Zabbix; nothing is hardcoded.",
        "tags": ["noc", "netops", "traffic"], "editable": True, "graphTooltip": 1, "id": None,
        "fiscalYearStartMonth": 0, "liveNow": False, "refresh": "1m", "schemaVersion": 39, "style": "dark", "timezone": "browser", "weekStart": "",
        "time": {"from": "now-6h", "to": "now"}, "timepicker": {"refresh_intervals": ["30s", "1m", "5m", "15m"]},
        "annotations": {"list": []},
        "templating": {"list": [
            {"name": "devtype", "label": "Device Type", "type": "custom", "hide": 0,
             "query": "All : @@NOCQ_ALL@@,Router : @@NOCQ_ROUTER@@,Switch : @@NOCQ_SWITCH@@,Firewall : @@NOCQ_FIREWALL@@",
             "current": {"selected": True, "text": "All", "value": "@@NOC_ALL@@"}, "options": [], "multi": False, "includeAll": False, "skipUrlSync": False},
            {"name": "device", "label": "Devices", "type": "query", "datasource": DS, "hide": 0,
             "query": {"queryType": "host", "group": GROUP, "host": "/.*/", "application": "", "itemTag": "", "item": ""},
             "definition": "Zabbix hosts of the selected Device Type", "refresh": 1, "sort": 1, "multi": True, "includeAll": True,
             "current": {"selected": True, "text": ["All"], "value": ["$__all"]}, "options": [], "regex": "", "skipUrlSync": False},
            {"name": "interface", "label": "Interfaces", "type": "query", "datasource": DS, "hide": 0,
             "query": {"queryType": "itemTag", "group": GROUP, "host": DEVICES, "application": "", "itemTag": "/^[Ii]nterface: /", "item": ""},
             "definition": "Zabbix item tags 'interface: <name>' of the selected devices", "refresh": 1, "sort": 7, "multi": True, "includeAll": True,
             "current": {"selected": True, "text": ["All"], "value": ["$__all"]}, "options": [],
             "regex": "/^(?<value>[Ii]nterface: (?<text>.+))$/", "skipUrlSync": False},
        ]},
        "links": [{"title": "NOC dashboards", "type": "dashboards", "tags": ["noc"], "asDropdown": False, "includeVars": False, "keepTime": True, "icon": "external link"}],
        "panels": P,
    }


d = traffic_wall()
out = ROOT / "dashboards" / "noc" / f"{d['uid']}.json"
out.write_text(json.dumps(d, indent=2, ensure_ascii=False) + "\n")
print("wrote", out.relative_to(ROOT), len(d["panels"]), "panels")
