#!/usr/bin/env python3
"""Generates the two circuit dashboards: dashboards/noc/noc-internet.json and dashboards/noc/noc-wan.json.

  python3 tools/build-noc-circuits.py      (re-run after editing this file; the JSON files are committed)

One dashboard per circuit class, same layout:
  PEAK inbound / outbound of ALL circuits of the class (concurrent: peak of the SUM), and the value now
  one graph of the class total, inbound and outbound, both drawn upwards
  per circuit, side by side: its PEAK and its graph
Circuits are found by the interface DESCRIPTION, which Zabbix puts in the item name: "Interface GE0/0/0(** Mobily DIA **): Bits received".
The text to look for is the "Match" box (Internet: DIA, WAN: MPLS|WAN); "Circuits" lists what matched. No port number is hardcoded.
"""
import json
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
DS = {"type": "alexanderzobnin-zabbix-datasource", "uid": "zabbix-lab"}     # retargeted to the adopted data source at deploy time
GROUP = "@@NOC_ALL@@"            # every network host group, rendered at deploy time
ROUTERS = "$router"
POINTS = 10000                   # never let Grafana thin out samples: a thinned series loses its peak
STEP = "1m"                      # common grid the class total is summed on
IN, OUT = "Bits received", "Bits sent"
C_IN, C_OUT = "green", "blue"

FN_DEF = {
    "removeBelowValue": {"name": "removeBelowValue", "category": "Filter", "params": [{"name": "number", "type": "float"}], "defaultParams": [0]},
    "groupBy": {"name": "groupBy", "category": "Transform", "params": [{"name": "interval", "type": "string"}, {"name": "function", "type": "string", "options": ["avg", "min", "max", "sum", "count", "median", "first", "last"]}], "defaultParams": ["1m", "avg"]},
    "sumSeries": {"name": "sumSeries", "category": "Aggregate", "params": [], "defaultParams": []},
    "setAlias": {"name": "setAlias", "category": "Alias", "params": [{"name": "alias", "type": "string"}], "defaultParams": []},
    "trendValue": {"name": "trendValue", "category": "Trends", "params": [{"name": "type", "type": "string", "options": ["avg", "min", "max"]}], "defaultParams": ["avg"]},
}


def fn(name, *params):
    return {"def": FN_DEF[name], "params": [str(p) for p in params], "text": f"{name}({', '.join(str(p) for p in params)})", "added": False}


def target(ref, circuit, metric, label, total=False, peak=False):
    """circuit: variable reference; total: sum of every matched series; peak: hourly MAX (not average) when Grafana reads trends."""
    functions = [fn("trendValue", "max")] if peak else []
    functions.append(fn("removeBelowValue", 0))
    if total:
        functions += [fn("groupBy", STEP, "max"), fn("sumSeries")]
    functions.append(fn("setAlias", label))
    return {
        "refId": ref, "datasource": DS, "queryType": "0",
        "group": {"filter": GROUP}, "host": {"filter": ROUTERS}, "application": {"filter": ""},
        "itemTag": {"filter": ""}, "item": {"filter": f"/^Interface {circuit}: {metric}$/"},
        "functions": functions, "proxy": {"filter": ""}, "trigger": {"filter": ""}, "tags": {"filter": ""}, "macro": {"filter": ""},
        "options": {"showDisabledItems": False, "skipEmptyValues": False, "disableDataAlignment": not total, "useZabbixValueMapping": False},
        "table": {"skipEmptyValues": False},
    }


def color(name, value):
    return {"matcher": {"id": "byName", "options": name}, "properties": [{"id": "color", "value": {"mode": "fixed", "fixedColor": value}}]}


def stat(pid, title, targets, grid, calc, filled, desc, repeat=False):
    p = {
        "id": pid, "type": "stat", "title": title, "description": desc, "datasource": DS, "gridPos": grid, "targets": targets,
        "maxDataPoints": POINTS,
        "fieldConfig": {"defaults": {"unit": "bps", "decimals": 2, "noValue": "N/A"}, "overrides": [color("Inbound", C_IN), color("Outbound", C_OUT)]},
        "options": {"reduceOptions": {"calcs": [calc], "fields": "", "values": False}, "colorMode": "background_solid" if filled else "value",
                    "graphMode": "none", "justifyMode": "center", "textMode": "value_and_name", "orientation": "vertical",
                    "wideLayout": False, "showPercentChange": False, "text": {"titleSize": 16}},
    }
    if repeat:
        p.update(repeat="circuit", repeatDirection="h", maxPerRow=2)
    return p


def graph(pid, title, targets, grid, desc, repeat=False):
    p = {
        "id": pid, "type": "timeseries", "title": title, "description": desc, "datasource": DS, "gridPos": grid, "targets": targets,
        "maxDataPoints": POINTS,
        "fieldConfig": {"defaults": {"unit": "bps", "min": 0, "decimals": 2, "noValue": "N/A",
                                     "custom": {"drawStyle": "line", "lineInterpolation": "smooth", "lineWidth": 2, "fillOpacity": 18,
                                                "gradientMode": "opacity", "showPoints": "never", "spanNulls": 900000,
                                                "stacking": {"mode": "none", "group": "A"}}},
                        "overrides": [color("Inbound", C_IN), color("Outbound", C_OUT)]},
        "options": {"legend": {"displayMode": "table", "placement": "bottom", "showLegend": True, "calcs": ["lastNotNull", "mean", "max"]},
                    "tooltip": {"mode": "multi", "sort": "desc"}},
    }
    if repeat:
        p.update(repeat="circuit", repeatDirection="h", maxPerRow=2)
    return p


def dashboard(uid, title, name, match, other_uid):
    every, one = "${circuit}", "${circuit}"
    peak_note = "Highest value in the selected time range. For the total it is the peak of the SUM of the circuits (same moment), not the two peaks added."
    P = [
        stat(1, f"{name} PEAK", [target("A", every, IN, "Inbound", total=True, peak=True), target("B", every, OUT, "Outbound", total=True, peak=True)],
             {"h": 5, "w": 16, "x": 0, "y": 0}, "max", True, peak_note),
        stat(2, f"{name} now", [target("A", every, IN, "Inbound", total=True), target("B", every, OUT, "Outbound", total=True)],
             {"h": 5, "w": 8, "x": 16, "y": 0}, "lastNotNull", False, "Latest sum of the circuits."),
        graph(3, f"{name} total", [target("A", every, IN, "Inbound", total=True), target("B", every, OUT, "Outbound", total=True)],
              {"h": 8, "w": 24, "x": 0, "y": 5}, "Sum of all circuits listed under Circuits."),
        stat(4, "$circuit — PEAK", [target("A", one, IN, "Inbound", peak=True), target("B", one, OUT, "Outbound", peak=True)],
             {"h": 4, "w": 24, "x": 0, "y": 13}, "max", False, "Highest value of this circuit in the selected time range.", repeat=True),
        graph(5, "$circuit", [target("A", one, IN, "Inbound"), target("B", one, OUT, "Outbound")],
              {"h": 9, "w": 24, "x": 0, "y": 17}, "This circuit, inbound and outbound.", repeat=True),
    ]
    items = f"/^Interface .*\\(.*(${{match:raw}}).*\\): {IN}$/i"
    return {
        "uid": uid, "title": title,
        "description": f"{name} circuits: peak, total and each circuit. Circuits are the router interfaces whose description matches the Match box.",
        "tags": ["noc", "netops", "traffic"], "editable": True, "graphTooltip": 1, "id": None,
        "fiscalYearStartMonth": 0, "liveNow": False, "refresh": "1m", "schemaVersion": 39, "style": "dark", "timezone": "browser", "weekStart": "",
        "time": {"from": "now-24h", "to": "now"}, "timepicker": {"refresh_intervals": ["30s", "1m", "5m", "15m"]},
        "annotations": {"list": []},
        "templating": {"list": [
            {"name": "router", "label": "Routers", "type": "query", "datasource": DS, "hide": 0,
             "query": {"queryType": "host", "group": GROUP, "host": "/.*/", "application": "", "itemTag": "", "item": ""},
             "definition": "Zabbix hosts whose name contains RTR", "refresh": 1, "sort": 1, "multi": True, "includeAll": True,
             "current": {"selected": True, "text": ["All"], "value": ["$__all"]}, "options": [], "regex": "/RTR|ROUTER/i", "skipUrlSync": False},
            {"name": "match", "label": "Match description", "type": "textbox", "hide": 0, "query": match,
             "current": {"selected": True, "text": match, "value": match}, "options": [{"selected": True, "text": match, "value": match}], "skipUrlSync": False},
            {"name": "circuit", "label": "Circuits", "type": "query", "datasource": DS, "hide": 0,
             "query": {"queryType": "item", "group": GROUP, "host": ROUTERS, "application": "", "itemTag": "", "item": items},
             "definition": "Interfaces whose description matches", "refresh": 2, "sort": 1, "multi": True, "includeAll": True,
             "current": {"selected": True, "text": ["All"], "value": ["$__all"]}, "options": [],
             "regex": f"/^Interface (?<value>.*?\\((?:\\*+ ?)?(?<text>.*?)(?: ?\\*+)?\\)): {IN}$/", "skipUrlSync": False},
        ]},
        "links": [{"title": "Other circuits", "type": "link", "url": f"/d/{other_uid}", "keepTime": True, "includeVars": False, "icon": "external link"},
                  {"title": "NOC dashboards", "type": "dashboards", "tags": ["noc"], "asDropdown": True, "includeVars": False, "keepTime": True, "icon": "external link"}],
        "panels": P,
    }


for d in (dashboard("noc-internet", "NOC — Internet Circuits", "INTERNET", "DIA", "noc-wan"),
          dashboard("noc-wan", "NOC — WAN Circuits", "WAN", "MPLS|WAN", "noc-internet")):
    out = ROOT / "dashboards" / "noc" / f"{d['uid']}.json"
    out.write_text(json.dumps(d, indent=2, ensure_ascii=False) + "\n")
    print("wrote", out.relative_to(ROOT), len(d["panels"]), "panels")
