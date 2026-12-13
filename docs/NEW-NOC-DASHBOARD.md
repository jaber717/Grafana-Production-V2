# طلب داشبورد NOC جديدة من ChatGPT

1. افتح `chatgpt.com/codex`، اربط GitHub، واختر الريبو `jaber717/Grafana-Production-V2`. الدردشة العادية ما تشغّل الفحوصات.
2. انسخ الطلب التالي وعبّي الأسطر.
3. راجع الـ pull request واعمل merge.
4. على السيرفر: نزّل `main` ثم `./install.sh --dashboard noc-<name>`.

```
Read AGENTS.md first and follow it.
New NOC dashboard: noc-<name>, title "NOC — <Title>"
Goal: <what decision it helps with>
Devices: <Device Type, or host name pattern>
Items: <exact Zabbix item names>
Panels: <list>, default range 24h
Do not want: <...>
Run all checks, open a pull request, and list what you did not test.
```

`Items` أهم سطر: انسخ أسماء الـ items من Zabbix كما هي. بدونها يخمّن وتطلع الـ panels فاضية. لا تحط passwords ولا IPs.
