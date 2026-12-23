#!/bin/bash
# tb/run.sh：一鍵跑全部 testbench（T02 卡）
# 規格：docs/specs/SPEC_T02_run_sh.md　｜　這是組長給的框架：把每個 TODO 填完就好，結構不用改。
#
# 用法：
#   tb/run.sh                 先產測資 → 8 站 × 6 張圖全跑
#   tb/run.sh hist            只跑 hist 這站，6 張圖
#   tb/run.sh hist coins      只跑 hist × coins
#   NOGEN=1 tb/run.sh         跳過產測資（tb 照樣全跑）
#   tb/run.sh dummy           測 run.sh 自己（期望 PASS 5 / FAIL 1）

# ---------- 0. 從任何資料夾執行都能跑：先切到 repo 根目錄 ----------
cd "$(dirname "$0")/.." || exit 1
mkdir -p build

IMGS="black edge ushape dots coins coins_inv"
STATIONS="gray win3x3 gauss hist otsu binarize ccl ip"     # 預設清單（不含 dummy）
PASS=0
FAIL=0

# ---------- 1. 站名 → 要一起編譯的 rtl 檔（對照規格 §2 的表）----------
# Mac 的 bash 3.2 沒有關聯陣列，所以用 case。
rtl_of() {
    case "$1" in
        gray)  echo "rtl/gray_stage.v" ;;
        # TODO：照規格 §2 的表，把 win3x3 gauss hist otsu binarize ccl ip 補上
        dummy) echo "" ;;                                  # 假 tb 不需要 rtl
        *)     return 1 ;;                                 # 不認識的站名
    esac
}

# ---------- 2. 產測資（NOGEN=1 時跳過）----------
gen_data() {
    if [ "$NOGEN" = "1" ]; then return 0; fi
    # TODO：執行 golden/gen_testdata.py
    #       python 指令名稱：用 $PYTHON，沒設就先試 python3 再試 python（規格「冷測試後補充」第 2 點）
    #       python 失敗（結束碼非 0）→ 印錯誤、exit 1
    :
}

# ---------- 3. 跑一站：先編譯，再逐張圖執行 ----------
# 參數：$1＝站名　$2＝要跑的圖（空白分隔的清單）
run_station() {
    local st="$1" imgs="$2"
    # TODO a. 編譯：iverilog -g2012 -o build/tb_$st <rtl_of 的檔> tb/tb_$st.v
    #         失敗 → 印「COMPILE FAIL tb_$st」、FAIL 加 1、return（不要整支停掉）
    for img in $imgs; do
        # TODO b. 執行：vvp -n build/tb_$st +IMG=$img
        #         一張圖超過 120 秒就殺掉（Mac 沒有 timeout 指令：背景執行＋sleep＋kill，規格補充第 3 點）
        # TODO c. 從輸出找開頭是 PASS 或 FAIL 的那一行：
        #         有 FAIL 行 → 印那行、FAIL 加 1；只有 PASS 行 → 印那行、PASS 加 1
        #         兩種都沒有 → 印「FAIL tb_$st $img (no result)」、FAIL 加 1
        echo "TODO tb_$st $img"
    done
}

# ---------- 4. 主程式：看參數決定跑哪些（這段已寫好）----------
st_list="$STATIONS"
img_list="$IMGS"
if [ -n "$1" ]; then
    rtl_of "$1" >/dev/null || { echo "沒有這個站：$1　可用的有：$STATIONS dummy"; exit 2; }
    st_list="$1"
fi
if [ -n "$2" ]; then
    case " $IMGS " in *" $2 "*) img_list="$2" ;; *) echo "沒有這張圖：$2　可用的有：$IMGS"; exit 2 ;; esac
fi

gen_data
for st in $st_list; do
    run_station "$st" "$img_list"
done

echo "==== PASS $PASS / FAIL $FAIL ===="
[ "$FAIL" -eq 0 ]          # 全過 → 結束碼 0；有 FAIL → 非 0
