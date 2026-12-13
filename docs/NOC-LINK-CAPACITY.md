# NOC — Link Capacity (Branch ISP Wallboard)

UID: `noc-link-capacity` (same as previous release). Only this dashboard is updated. Two ISP slots; no HQ assumptions.

Choose each ISP's **Name**, **Device**, **Interface**, **Max**, and **Unit**. Unit is independent: Mbps or Gbps. Enter a positive number with no suffix; zero = capacity not configured. Example only: 50 Mbps, 40 Mbps. No real circuit capacity is included. Changing unit changes the meaning of the entered number (e.g. 50 Mbps vs 50 Gbps); verify both before saving. An older saved URL without unit variables may contain capacities formerly entered in Gbps; re-enter both capacities and units after upgrade. Bookmark a new configured URL or save current variable values if available. Do not store internal values in Git.

Top: current RX/TX, utilization, peak RX/TX for each ISP. ISP 1 blue, ISP 2 teal. Bottom: one wide graph; solid RX, dashed TX, dotted capacity in each ISP's color. Raw measurements remain bit/s and Grafana formats units automatically. Each capacity is value × selected unit multiplier. No hard maximum, no mirrored traffic, no health monitoring. Reference series depends on the selected RX data; if absent or capacity unset it is not available. Utilization divides each direction separately; no summed RX+TX percentage. Peaks are max returned samples, not guaranteed sub-polling peaks.

Installation after validation: `./install.sh --dashboard noc-link-capacity` from the updated branch/release. No other dashboard or installer changes. Real Grafana validation: check both independent unit choices, max lines, zero and missing samples, percentage greater than 100, names in legend, and wallboard fit. No production Zabbix access assumed.
