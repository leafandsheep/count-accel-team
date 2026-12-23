#!/bin/bash
# 用法：docs/issues/create_issues.sh <owner/repo>
# 例：docs/issues/create_issues.sh leafandsheep/count-accel-vanguard
# 會建立：5 個 label（測試／硬體／整合／軟體／交付）＋「可開工」「等依賴」＋ 22 張卡的 issue。H6 自動 assign 給執行的人。
set -e
R="$1"; [ -z "$R" ] && { echo "用法：$0 <owner/repo>"; exit 2; }
D="$(cd "$(dirname "$0")" && pwd)"
for l in 測試:1d76db 硬體:0e8a16 整合:5319e7 軟體:fbca04 交付:d93f0b 可開工:2ea44f 等依賴:cfd3d7; do
  gh label create "${l%%:*}" --color "${l##*:}" -R "$R" --force >/dev/null
done
python3 - "$R" "$D" <<'PY'
import json, subprocess, sys
R, D = sys.argv[1], sys.argv[2]
for c in json.load(open(f"{D}/cards.json")):
    cmd = ["gh","issue","create","-R",R,"--title",c["title"],"--body-file",f"{D}/{c['id']}.md",
           "--label",c["label"],"--label","可開工" if c["now"] else "等依賴"]
    if c["id"] == "H6": cmd += ["--assignee","@me"]
    url = subprocess.check_output(cmd, text=True).strip()
    print(c["id"], url)
PY
