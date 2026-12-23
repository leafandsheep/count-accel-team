#!/bin/bash
# 用法：docs/issues/add_labels.sh <owner/repo>：建立「新手向」「需要板子」兩個 label 並貼到對應的卡
set -e
R="$1"; [ -z "$R" ] && { echo "用法：$0 <owner/repo>"; exit 2; }
D="$(cd "$(dirname "$0")" && pwd)"
gh label create 新手向 --color 7ee787 --description "第一次寫專題也做得完" -R "$R" --force >/dev/null
gh label create 需要板子 --color f9a03f --description "有步驟要在 PYNQ-Z2 上做" -R "$R" --force >/dev/null
python3 - "$R" "$D" <<'PY'
import json, subprocess, sys
R, D = sys.argv[1], sys.argv[2]
for n, c in enumerate(json.load(open(f"{D}/cards.json")), 1):
    for l in c.get("extra", []):
        subprocess.check_call(["gh","issue","edit",str(n),"-R",R,"--add-label",l], stdout=subprocess.DEVNULL)
        print(c["id"], "+", l)
PY
