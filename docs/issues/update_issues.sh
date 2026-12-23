#!/bin/bash
# 用法：docs/issues/update_issues.sh <owner/repo>
# 把 docs/issues/<卡>.md 的最新內容覆蓋到已經建好的 issue（依 cards.json 的順序：T01=#1 … G4=#22）
set -e
R="$1"; [ -z "$R" ] && { echo "用法：$0 <owner/repo>"; exit 2; }
D="$(cd "$(dirname "$0")" && pwd)"
python3 - "$R" "$D" <<'PY'
import json, subprocess, sys
R, D = sys.argv[1], sys.argv[2]
for n, c in enumerate(json.load(open(f"{D}/cards.json")), 1):
    subprocess.check_call(["gh","issue","edit",str(n),"-R",R,"--body-file",f"{D}/{c['id']}.md"], stdout=subprocess.DEVNULL)
    print(c["id"], f"#{n} updated")
PY
