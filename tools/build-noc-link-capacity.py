#!/usr/bin/env python3
"""Generate the independent Link Capacity wallboard. No external dependencies."""
import argparse
import copy
import json
import re
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
OUTPUT = ROOT / "dashboards/noc/noc-link-capacity.json"
# Safe public template: no production identities or capacities, no wildcard queries.
TEMPLATE = json.loads(r'''{
  "uid": "noc-link-capacity",
  "title": "NOC — Link Capacity",
  "description": "Traffic-only wallboard. Configure independent links locally using tools/build-noc-link-capacity.py; the repository template intentionally queries no hosts.",
  "tags": [
    "noc",
    "netops",
    "traffic"
  ],
  "editable": true,
  "graphTooltip": 1,
  "id": null,
  "fiscalYearStartMonth": 0,
  "liveNow": false,
  "refresh": "30s",
  "schemaVersion": 39,
  "style": "dark",
  "timezone": "browser",
  "weekStart": "",
  "time": {
    "from": "now-3h",
    "to": "now"
  },
  "timepicker": {
    "refresh_intervals": [
      "30s",
      "1m",
      "5m",
      "15m"
    ]
  },
  "annotations": {
    "list": []
  },
  "templating": {
    "list": []
  },
  "links": [],
  "panels": [
    {
      "id": 1,
      "title": "Link 01 — Capacity N/A",
      "type": "stat",
      "gridPos": {
        "x": 0,
        "y": 0,
        "w": 8,
        "h": 6
      },
      "datasource": {
        "type": "alexanderzobnin-zabbix-datasource",
        "uid": "zabbix-lab"
      },
      "targets": [
        {
          "refId": "A",
          "datasource": {
            "type": "alexanderzobnin-zabbix-datasource",
            "uid": "zabbix-lab"
          },
          "queryType": "0",
          "group": {
            "filter": "/^(?!)$/"
          },
          "host": {
            "filter": "/^(?!)$/"
          },
          "application": {
            "filter": ""
          },
          "itemTag": {
            "filter": ""
          },
          "item": {
            "filter": "/^(?!)$/"
          },
          "functions": [
            {
              "def": {
                "name": "removeBelowValue",
                "category": "Filter",
                "params": [
                  {
                    "name": "number",
                    "type": "float"
                  }
                ],
                "defaultParams": [
                  0
                ]
              },
              "params": [
                "0"
              ],
              "text": "removeBelowValue(0)",
              "added": false
            },
            {
              "def": {
                "name": "setAlias",
                "category": "Alias",
                "params": [
                  {
                    "name": "alias",
                    "type": "string"
                  }
                ],
                "defaultParams": []
              },
              "params": [
                "Inbound"
              ],
              "text": "setAlias(Inbound)",
              "added": false
            }
          ],
          "proxy": {
            "filter": ""
          },
          "trigger": {
            "filter": ""
          },
          "tags": {
            "filter": ""
          },
          "macro": {
            "filter": ""
          },
          "options": {
            "showDisabledItems": false,
            "skipEmptyValues": false,
            "disableDataAlignment": true,
            "useZabbixValueMapping": false
          },
          "table": {
            "skipEmptyValues": false
          }
        },
        {
          "refId": "B",
          "datasource": {
            "type": "alexanderzobnin-zabbix-datasource",
            "uid": "zabbix-lab"
          },
          "queryType": "0",
          "group": {
            "filter": "/^(?!)$/"
          },
          "host": {
            "filter": "/^(?!)$/"
          },
          "application": {
            "filter": ""
          },
          "itemTag": {
            "filter": ""
          },
          "item": {
            "filter": "/^(?!)$/"
          },
          "functions": [
            {
              "def": {
                "name": "removeBelowValue",
                "category": "Filter",
                "params": [
                  {
                    "name": "number",
                    "type": "float"
                  }
                ],
                "defaultParams": [
                  0
                ]
              },
              "params": [
                "0"
              ],
              "text": "removeBelowValue(0)",
              "added": false
            },
            {
              "def": {
                "name": "setAlias",
                "category": "Alias",
                "params": [
                  {
                    "name": "alias",
                    "type": "string"
                  }
                ],
                "defaultParams": []
              },
              "params": [
                "Outbound"
              ],
              "text": "setAlias(Outbound)",
              "added": false
            }
          ],
          "proxy": {
            "filter": ""
          },
          "trigger": {
            "filter": ""
          },
          "tags": {
            "filter": ""
          },
          "macro": {
            "filter": ""
          },
          "options": {
            "showDisabledItems": false,
            "skipEmptyValues": false,
            "disableDataAlignment": true,
            "useZabbixValueMapping": false
          },
          "table": {
            "skipEmptyValues": false
          }
        }
      ],
      "fieldConfig": {
        "defaults": {
          "unit": "bps",
          "min": 0,
          "decimals": 2,
          "noValue": "N/A"
        },
        "overrides": [
          {
            "matcher": {
              "id": "byName",
              "options": "Inbound"
            },
            "properties": [
              {
                "id": "color",
                "value": {
                  "mode": "fixed",
                  "fixedColor": "#60a5fa"
                }
              }
            ]
          },
          {
            "matcher": {
              "id": "byName",
              "options": "Outbound"
            },
            "properties": [
              {
                "id": "color",
                "value": {
                  "mode": "fixed",
                  "fixedColor": "#2dd4bf"
                }
              }
            ]
          }
        ]
      },
      "maxDataPoints": 10000,
      "timeFrom": "15m",
      "hideTimeOverride": true,
      "description": "Latest non-negative sample in the last 15 minutes; N/A if no sample.",
      "options": {
        "reduceOptions": {
          "calcs": [
            "lastNotNull"
          ],
          "fields": "",
          "values": false
        },
        "colorMode": "value",
        "graphMode": "none",
        "textMode": "value_and_name",
        "justifyMode": "center",
        "orientation": "vertical",
        "wideLayout": false
      }
    },
    {
      "id": 2,
      "title": "Utilization",
      "type": "text",
      "gridPos": {
        "x": 8,
        "y": 0,
        "w": 4,
        "h": 6
      },
      "options": {
        "mode": "markdown",
        "content": "**N/A**\n\nCapacity not configured."
      }
    },
    {
      "id": 3,
      "title": "Link 01 — Traffic history",
      "type": "timeseries",
      "gridPos": {
        "x": 0,
        "y": 6,
        "w": 12,
        "h": 14
      },
      "datasource": {
        "type": "alexanderzobnin-zabbix-datasource",
        "uid": "zabbix-lab"
      },
      "targets": [
        {
          "refId": "A",
          "datasource": {
            "type": "alexanderzobnin-zabbix-datasource",
            "uid": "zabbix-lab"
          },
          "queryType": "0",
          "group": {
            "filter": "/^(?!)$/"
          },
          "host": {
            "filter": "/^(?!)$/"
          },
          "application": {
            "filter": ""
          },
          "itemTag": {
            "filter": ""
          },
          "item": {
            "filter": "/^(?!)$/"
          },
          "functions": [
            {
              "def": {
                "name": "removeBelowValue",
                "category": "Filter",
                "params": [
                  {
                    "name": "number",
                    "type": "float"
                  }
                ],
                "defaultParams": [
                  0
                ]
              },
              "params": [
                "0"
              ],
              "text": "removeBelowValue(0)",
              "added": false
            },
            {
              "def": {
                "name": "setAlias",
                "category": "Alias",
                "params": [
                  {
                    "name": "alias",
                    "type": "string"
                  }
                ],
                "defaultParams": []
              },
              "params": [
                "Inbound"
              ],
              "text": "setAlias(Inbound)",
              "added": false
            }
          ],
          "proxy": {
            "filter": ""
          },
          "trigger": {
            "filter": ""
          },
          "tags": {
            "filter": ""
          },
          "macro": {
            "filter": ""
          },
          "options": {
            "showDisabledItems": false,
            "skipEmptyValues": false,
            "disableDataAlignment": true,
            "useZabbixValueMapping": false
          },
          "table": {
            "skipEmptyValues": false
          }
        },
        {
          "refId": "B",
          "datasource": {
            "type": "alexanderzobnin-zabbix-datasource",
            "uid": "zabbix-lab"
          },
          "queryType": "0",
          "group": {
            "filter": "/^(?!)$/"
          },
          "host": {
            "filter": "/^(?!)$/"
          },
          "application": {
            "filter": ""
          },
          "itemTag": {
            "filter": ""
          },
          "item": {
            "filter": "/^(?!)$/"
          },
          "functions": [
            {
              "def": {
                "name": "removeBelowValue",
                "category": "Filter",
                "params": [
                  {
                    "name": "number",
                    "type": "float"
                  }
                ],
                "defaultParams": [
                  0
                ]
              },
              "params": [
                "0"
              ],
              "text": "removeBelowValue(0)",
              "added": false
            },
            {
              "def": {
                "name": "setAlias",
                "category": "Alias",
                "params": [
                  {
                    "name": "alias",
                    "type": "string"
                  }
                ],
                "defaultParams": []
              },
              "params": [
                "Outbound"
              ],
              "text": "setAlias(Outbound)",
              "added": false
            }
          ],
          "proxy": {
            "filter": ""
          },
          "trigger": {
            "filter": ""
          },
          "tags": {
            "filter": ""
          },
          "macro": {
            "filter": ""
          },
          "options": {
            "showDisabledItems": false,
            "skipEmptyValues": false,
            "disableDataAlignment": true,
            "useZabbixValueMapping": false
          },
          "table": {
            "skipEmptyValues": false
          }
        }
      ],
      "fieldConfig": {
        "defaults": {
          "unit": "bps",
          "min": 0,
          "decimals": 2,
          "noValue": "N/A",
          "custom": {
            "drawStyle": "line",
            "lineWidth": 2,
            "fillOpacity": 12,
            "showPoints": "never",
            "spanNulls": false,
            "stacking": {
              "mode": "none",
              "group": "A"
            }
          }
        },
        "overrides": [
          {
            "matcher": {
              "id": "byName",
              "options": "Inbound"
            },
            "properties": [
              {
                "id": "color",
                "value": {
                  "mode": "fixed",
                  "fixedColor": "#60a5fa"
                }
              }
            ]
          },
          {
            "matcher": {
              "id": "byName",
              "options": "Outbound"
            },
            "properties": [
              {
                "id": "color",
                "value": {
                  "mode": "fixed",
                  "fixedColor": "#2dd4bf"
                }
              }
            ]
          }
        ]
      },
      "maxDataPoints": 10000,
      "description": "Inbound and outbound are positive. Max is the highest returned sample in the selected time range.",
      "options": {
        "legend": {
          "displayMode": "table",
          "placement": "bottom",
          "showLegend": true,
          "calcs": [
            "max"
          ]
        },
        "tooltip": {
          "mode": "multi",
          "sort": "desc"
        }
      }
    },
    {
      "id": 4,
      "title": "Link 02 — Capacity N/A",
      "type": "stat",
      "gridPos": {
        "x": 12,
        "y": 0,
        "w": 8,
        "h": 6
      },
      "datasource": {
        "type": "alexanderzobnin-zabbix-datasource",
        "uid": "zabbix-lab"
      },
      "targets": [
        {
          "refId": "A",
          "datasource": {
            "type": "alexanderzobnin-zabbix-datasource",
            "uid": "zabbix-lab"
          },
          "queryType": "0",
          "group": {
            "filter": "/^(?!)$/"
          },
          "host": {
            "filter": "/^(?!)$/"
          },
          "application": {
            "filter": ""
          },
          "itemTag": {
            "filter": ""
          },
          "item": {
            "filter": "/^(?!)$/"
          },
          "functions": [
            {
              "def": {
                "name": "removeBelowValue",
                "category": "Filter",
                "params": [
                  {
                    "name": "number",
                    "type": "float"
                  }
                ],
                "defaultParams": [
                  0
                ]
              },
              "params": [
                "0"
              ],
              "text": "removeBelowValue(0)",
              "added": false
            },
            {
              "def": {
                "name": "setAlias",
                "category": "Alias",
                "params": [
                  {
                    "name": "alias",
                    "type": "string"
                  }
                ],
                "defaultParams": []
              },
              "params": [
                "Inbound"
              ],
              "text": "setAlias(Inbound)",
              "added": false
            }
          ],
          "proxy": {
            "filter": ""
          },
          "trigger": {
            "filter": ""
          },
          "tags": {
            "filter": ""
          },
          "macro": {
            "filter": ""
          },
          "options": {
            "showDisabledItems": false,
            "skipEmptyValues": false,
            "disableDataAlignment": true,
            "useZabbixValueMapping": false
          },
          "table": {
            "skipEmptyValues": false
          }
        },
        {
          "refId": "B",
          "datasource": {
            "type": "alexanderzobnin-zabbix-datasource",
            "uid": "zabbix-lab"
          },
          "queryType": "0",
          "group": {
            "filter": "/^(?!)$/"
          },
          "host": {
            "filter": "/^(?!)$/"
          },
          "application": {
            "filter": ""
          },
          "itemTag": {
            "filter": ""
          },
          "item": {
            "filter": "/^(?!)$/"
          },
          "functions": [
            {
              "def": {
                "name": "removeBelowValue",
                "category": "Filter",
                "params": [
                  {
                    "name": "number",
                    "type": "float"
                  }
                ],
                "defaultParams": [
                  0
                ]
              },
              "params": [
                "0"
              ],
              "text": "removeBelowValue(0)",
              "added": false
            },
            {
              "def": {
                "name": "setAlias",
                "category": "Alias",
                "params": [
                  {
                    "name": "alias",
                    "type": "string"
                  }
                ],
                "defaultParams": []
              },
              "params": [
                "Outbound"
              ],
              "text": "setAlias(Outbound)",
              "added": false
            }
          ],
          "proxy": {
            "filter": ""
          },
          "trigger": {
            "filter": ""
          },
          "tags": {
            "filter": ""
          },
          "macro": {
            "filter": ""
          },
          "options": {
            "showDisabledItems": false,
            "skipEmptyValues": false,
            "disableDataAlignment": true,
            "useZabbixValueMapping": false
          },
          "table": {
            "skipEmptyValues": false
          }
        }
      ],
      "fieldConfig": {
        "defaults": {
          "unit": "bps",
          "min": 0,
          "decimals": 2,
          "noValue": "N/A"
        },
        "overrides": [
          {
            "matcher": {
              "id": "byName",
              "options": "Inbound"
            },
            "properties": [
              {
                "id": "color",
                "value": {
                  "mode": "fixed",
                  "fixedColor": "#60a5fa"
                }
              }
            ]
          },
          {
            "matcher": {
              "id": "byName",
              "options": "Outbound"
            },
            "properties": [
              {
                "id": "color",
                "value": {
                  "mode": "fixed",
                  "fixedColor": "#2dd4bf"
                }
              }
            ]
          }
        ]
      },
      "maxDataPoints": 10000,
      "timeFrom": "15m",
      "hideTimeOverride": true,
      "description": "Latest non-negative sample in the last 15 minutes; N/A if no sample.",
      "options": {
        "reduceOptions": {
          "calcs": [
            "lastNotNull"
          ],
          "fields": "",
          "values": false
        },
        "colorMode": "value",
        "graphMode": "none",
        "textMode": "value_and_name",
        "justifyMode": "center",
        "orientation": "vertical",
        "wideLayout": false
      }
    },
    {
      "id": 5,
      "title": "Utilization",
      "type": "text",
      "gridPos": {
        "x": 20,
        "y": 0,
        "w": 4,
        "h": 6
      },
      "options": {
        "mode": "markdown",
        "content": "**N/A**\n\nCapacity not configured."
      }
    },
    {
      "id": 6,
      "title": "Link 02 — Traffic history",
      "type": "timeseries",
      "gridPos": {
        "x": 12,
        "y": 6,
        "w": 12,
        "h": 14
      },
      "datasource": {
        "type": "alexanderzobnin-zabbix-datasource",
        "uid": "zabbix-lab"
      },
      "targets": [
        {
          "refId": "A",
          "datasource": {
            "type": "alexanderzobnin-zabbix-datasource",
            "uid": "zabbix-lab"
          },
          "queryType": "0",
          "group": {
            "filter": "/^(?!)$/"
          },
          "host": {
            "filter": "/^(?!)$/"
          },
          "application": {
            "filter": ""
          },
          "itemTag": {
            "filter": ""
          },
          "item": {
            "filter": "/^(?!)$/"
          },
          "functions": [
            {
              "def": {
                "name": "removeBelowValue",
                "category": "Filter",
                "params": [
                  {
                    "name": "number",
                    "type": "float"
                  }
                ],
                "defaultParams": [
                  0
                ]
              },
              "params": [
                "0"
              ],
              "text": "removeBelowValue(0)",
              "added": false
            },
            {
              "def": {
                "name": "setAlias",
                "category": "Alias",
                "params": [
                  {
                    "name": "alias",
                    "type": "string"
                  }
                ],
                "defaultParams": []
              },
              "params": [
                "Inbound"
              ],
              "text": "setAlias(Inbound)",
              "added": false
            }
          ],
          "proxy": {
            "filter": ""
          },
          "trigger": {
            "filter": ""
          },
          "tags": {
            "filter": ""
          },
          "macro": {
            "filter": ""
          },
          "options": {
            "showDisabledItems": false,
            "skipEmptyValues": false,
            "disableDataAlignment": true,
            "useZabbixValueMapping": false
          },
          "table": {
            "skipEmptyValues": false
          }
        },
        {
          "refId": "B",
          "datasource": {
            "type": "alexanderzobnin-zabbix-datasource",
            "uid": "zabbix-lab"
          },
          "queryType": "0",
          "group": {
            "filter": "/^(?!)$/"
          },
          "host": {
            "filter": "/^(?!)$/"
          },
          "application": {
            "filter": ""
          },
          "itemTag": {
            "filter": ""
          },
          "item": {
            "filter": "/^(?!)$/"
          },
          "functions": [
            {
              "def": {
                "name": "removeBelowValue",
                "category": "Filter",
                "params": [
                  {
                    "name": "number",
                    "type": "float"
                  }
                ],
                "defaultParams": [
                  0
                ]
              },
              "params": [
                "0"
              ],
              "text": "removeBelowValue(0)",
              "added": false
            },
            {
              "def": {
                "name": "setAlias",
                "category": "Alias",
                "params": [
                  {
                    "name": "alias",
                    "type": "string"
                  }
                ],
                "defaultParams": []
              },
              "params": [
                "Outbound"
              ],
              "text": "setAlias(Outbound)",
              "added": false
            }
          ],
          "proxy": {
            "filter": ""
          },
          "trigger": {
            "filter": ""
          },
          "tags": {
            "filter": ""
          },
          "macro": {
            "filter": ""
          },
          "options": {
            "showDisabledItems": false,
            "skipEmptyValues": false,
            "disableDataAlignment": true,
            "useZabbixValueMapping": false
          },
          "table": {
            "skipEmptyValues": false
          }
        }
      ],
      "fieldConfig": {
        "defaults": {
          "unit": "bps",
          "min": 0,
          "decimals": 2,
          "noValue": "N/A",
          "custom": {
            "drawStyle": "line",
            "lineWidth": 2,
            "fillOpacity": 12,
            "showPoints": "never",
            "spanNulls": false,
            "stacking": {
              "mode": "none",
              "group": "A"
            }
          }
        },
        "overrides": [
          {
            "matcher": {
              "id": "byName",
              "options": "Inbound"
            },
            "properties": [
              {
                "id": "color",
                "value": {
                  "mode": "fixed",
                  "fixedColor": "#60a5fa"
                }
              }
            ]
          },
          {
            "matcher": {
              "id": "byName",
              "options": "Outbound"
            },
            "properties": [
              {
                "id": "color",
                "value": {
                  "mode": "fixed",
                  "fixedColor": "#2dd4bf"
                }
              }
            ]
          }
        ]
      },
      "maxDataPoints": 10000,
      "description": "Inbound and outbound are positive. Max is the highest returned sample in the selected time range.",
      "options": {
        "legend": {
          "displayMode": "table",
          "placement": "bottom",
          "showLegend": true,
          "calcs": [
            "max"
          ]
        },
        "tooltip": {
          "mode": "multi",
          "sort": "desc"
        }
      }
    }
  ]
}''')
SCALE_DEF = {"name":"scale","category":"Transform","params":[{"name":"factor","type":"float","options":[100,0.01,10,-1]}],"defaultParams":[100]}

def exact(value):
    # Zabbix plugin recognizes /.../ as a regular expression.
    return "/^" + re.escape(value).replace("/", r"\/") + "$/"

def format_bps(value):
    if value is None:
        return "N/A"
    for divisor, unit in ((10**9, "Gbps"), (10**6, "Mbps"), (10**3, "Kbps")):
        if value >= divisor:
            return f"{value / divisor:g} {unit}"
    return f"{value} bps"

def build(links):
    if not isinstance(links, list) or not 1 <= len(links) <= 4:
        raise ValueError("Configure 1–4 links per wallboard")
    result = copy.deepcopy(TEMPLATE)
    result["panels"] = []
    used = set()
    for i, link in enumerate(links):
        if not isinstance(link, dict):
            raise ValueError("Each link must be an object")
        for key in ("label", "group", "host", "rx_item", "tx_item"):
            if not isinstance(link.get(key), str) or not link[key].strip():
                raise ValueError(f"Link {i+1}: {key} must be a nonempty string")
        for key in ("rx_item", "tx_item"):
            ident = (link["host"], link[key])
            if ident in used:
                raise ValueError("Duplicate host/item selection")
            used.add(ident)
        cap = link.get("capacity_bps")
        if cap is not None and (type(cap) is not int or cap <= 0):
            raise ValueError("capacity_bps must be a positive integer or null")
        label = link["label"]
        w = 24 if len(links) == 1 else 12
        h1, h2 = (6, 14) if len(links) <= 2 else (4, 7)
        x, y = (i % 2) * 12, (i // 2) * (h1 + h2)
        if len(links) == 1:
            x = 0
        p, u, g = copy.deepcopy(TEMPLATE["panels"][:3])
        for j, panel in enumerate((p, u, g)):
            panel["id"] = i * 3 + j + 1
        for panel in (p, g):
            for t, metric in zip(panel["targets"], ("rx_item", "tx_item")):
                t["group"]["filter"] = exact(link["group"])
                t["host"]["filter"] = exact(link["host"])
                t["item"]["filter"] = exact(link[metric])
        p["title"] = f"{label} — Capacity {format_bps(cap)}"
        p["gridPos"] = dict(x=x, y=y, w=w*2//3, h=h1)
        u["gridPos"] = dict(x=x+w*2//3, y=y, w=w//3, h=h1)
        g["gridPos"] = dict(x=x, y=y+h1, w=w, h=h2)
        g["title"] = f"{label} — Traffic history"
        if cap is not None:
            p["type"] = "bargauge"
            p["fieldConfig"]["defaults"]["max"] = cap
            p["options"] = {
                "reduceOptions": {"calcs": ["lastNotNull"], "fields": "", "values": False},
                "orientation": "horizontal", "displayMode": "basic",
                "showUnfilled": True, "valueMode": "text", "namePlacement": "left",
                "sizing": "auto", "legend": {"showLegend": False},
            }
            u = copy.deepcopy(p)
            u["id"] = i * 3 + 2
            u["title"] = "Utilization"
            u["type"] = "stat"
            u["gridPos"] = dict(x=x+w*2//3, y=y, w=w//3, h=h1)
            u["fieldConfig"]["defaults"].update(unit="percentunit", decimals=1)
            u["fieldConfig"]["defaults"].pop("max", None)
            u["options"] = copy.deepcopy(TEMPLATE["panels"][0]["options"])
            u["description"] = "Latest inbound and outbound rates divided independently by configured capacity. Values above 100% are not clipped."
            factor = str(1 / cap)
            for t in u["targets"]:
                t["functions"].insert(1, {"def": SCALE_DEF, "params": [factor], "text": f"scale({factor})", "added": False})
            custom = g["fieldConfig"]["defaults"]["custom"]
            custom["axisSoftMax"] = cap
            custom["thresholdsStyle"] = {"mode": "line"}
            g["fieldConfig"]["defaults"]["thresholds"] = {"mode": "absolute", "steps": [
                {"color": "transparent", "value": None}, {"color": "#d9a441", "value": cap}]}
            g["title"] += f" · Max capacity {format_bps(cap)}"
        result["panels"].extend((p, u, g))
    result["description"] = "Traffic-only wallboard: manually configured capacity for each independent link. Both directions are positive."
    return result

def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--config", type=Path, help="Private JSON outside the repository, containing a links array")
    parser.add_argument("--output", type=Path, default=OUTPUT)
    args = parser.parse_args()
    if args.config:
        config = args.config.resolve()
        if config.is_relative_to(ROOT):
            parser.error("Keep the private configuration outside the repository")
        if (ROOT / ".git").exists() and args.output.resolve().is_relative_to(ROOT):
            parser.error("Refusing to write production identities into a Git checkout; use a non-Git deployment copy or output outside the repo")
        payload = json.loads(config.read_text())
        dashboard = build(payload["links"])
    else:
        dashboard = TEMPLATE
    args.output.parent.mkdir(parents=True, exist_ok=True)
    args.output.write_text(json.dumps(dashboard, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
    print("Wrote Link Capacity dashboard (no other dashboards changed)")

if __name__ == "__main__":
    main()
