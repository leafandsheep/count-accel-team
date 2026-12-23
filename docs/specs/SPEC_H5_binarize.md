# H5 交接規格：rtl/binarize_stage.v ＋ tb/tb_binarize.v（二值化站）

> 給接手的同學（和你的 AI）。整份讀完就能從零寫到驗收，不需要再問任何人。
> 難度 ★（半天內）。要會一點 Verilog（always、計數器、$readmemh），不需要懂其他站。

---

## 0. 這個模組在專題裡做什麼

**一句話：把每一格模糊後的亮度和門檻 t 比，變成 0／1（物體＝1、背景＝0），同時附上這一格的座標 (y, x) 交給 CCL。**

系統全貌（你負責第 ⑤ 格）：

```
照片 128×128（PS 寫進 BRAM_IN，每格 32 bit）
 → ①灰階 → ②高斯模糊 → ③直方圖 → ④Otsu 算出門檻 t
 → 第二趟：重讀 BRAM_IN 重算 ①② → ⑤二值化 binarize_stage（你）→ ⑥CCL 連通標記 ccl_stage
 → 結果寫回 BRAM_OUT → PS 合併等價對＋面積過濾 → 數量＋框
```

- 你**只在第二趟**工作。輸入是 gauss_stage 的輸出串流（一趟剛好 16384 筆有效），t 來自 otsu_stage，invert 來自 PS 設定的 CONFIG 暫存器 bit0。
- 你的輸出直接接 ccl_stage 的 `in_valid, in_b, in_y, in_x`。CCL 靠你給的座標知道這格在哪（全組約定：延遲不固定，**需要座標的站自己數 valid**，所以由你來數）。
- 第二趟開始前，core 會送你一拍 `start`，你把座標計數歸零。

---

## 1. 你能動什麼、不能動什麼

| 檔案 | 你要不要動 |
|---|---|
| `rtl/binarize_stage.v` | ✅ **你寫**（目前是空檔） |
| `tb/tb_binarize.v` | ✅ **你寫**（目前是空檔） |
| `golden/` 裡的所有檔（golden.py、gen_testdata.py、images/） | ⛔ 不要改（golden.py 是標準答案；gen_testdata.py 是 T01 卡的人在寫） |
| `tb/data/` | ⛔ 不要手改內容，它是程式產生的（§2-3 的指令可以重產） |
| 其他 `rtl/*.v`、`tb/*.v`、`tb/run.sh` | ⛔ 不要改（別人的卡） |

---

## 2. 已有的材料

### 2-1 測試資料檔（tb 只讀這四個）

| 檔 | 內容 | 一行 | 位數 | 行數 |
|---|---|---|---|---|
| `tb/data/<圖名>/binarize_in.hex` | 每格模糊後亮度 gs，逐列（第 k 行＝y=k/128、x=k%128） | 8 bit | 2 位十六進位、大寫、無 `0x` | 16384 |
| `tb/data/<圖名>/binarize_in_t.hex` | 門檻 t | 8 bit | 2 位 | 1 |
| `tb/data/<圖名>/binarize_in_inv.hex` | invert（0 或 1） | 1 bit | 1 位 | 1 |
| `tb/data/<圖名>/binarize_out.hex` | 每格期望的 0／1，順序同上 | 1 bit | 1 位 | 16384 |

座標沒有答案檔：第 k 筆輸出的期望座標就是 `out_y＝k>>7`、`out_x＝k&127`（k 從 0 數），tb 自己算。

**6 張測試圖**（各圖的 t、invert、和「剛好等於 t 的格數」——這欄專門抓 `>` 寫成 `>=` 的錯）：

| 圖 | t（十進位） | invert | 輸出 1 的格數 | gs 剛好＝t 的格數 |
|---|---|:-:|---|---|
| black | 0 | 0 | 0 | 16384 |
| edge | 63 | 0 | 275 | 60 |
| ushape | 111 | 0 | 8090 | 4 |
| dots | 47 | 0 | 4096 | 7938 |
| coins | 81 | 0 | 2514 | 22 |
| **coins_inv** | 171 | **1** | 2513 | 9 |

coins_inv＝255−coins（白底黑幣），是**唯一測到 invert=1 的圖**。

### 2-2 資料夾

```
golden/golden.py                   ← 標準答案（binarize 函式在這）
golden/gen_testdata.py             ← 產生 tb/data/（T01 卡）
tb/data/<圖名>/binarize_*.hex      ← 你的 tb 的輸入與期望輸出
```

### 2-3 tb/data 還沒有怎麼辦

先看 `tb/data/coins_inv/binarize_in_inv.hex` 在不在。
- **在**（T01 已完成）：直接用。要重產：`python3 golden/gen_testdata.py`（Windows/WSL 可能叫 `python`）。
- **不在**（T01 還沒好）：在 repo 根目錄貼下面這段，只產你要的四個檔，和 T01 做出來的完全一樣（已驗證逐位元相同，約 10 秒）：

```bash
python3 - <<'EOF'
import sys, os; sys.path.insert(0, "golden")
from golden import pack_rgb, gray, gauss, hist, otsu, binarize
from gen_testdata import make_images, write_hex
imgs = make_images(); imgs["coins_inv"] = 255 - imgs["coins"]
for n, rgb in imgs.items():
    d = f"tb/data/{n}"; os.makedirs(d, exist_ok=True); inv = 1 if n == "coins_inv" else 0
    gs = gauss(gray(pack_rgb(rgb))); h, S = hist(gs); t = otsu(h, S)
    write_hex(f"{d}/binarize_in.hex", gs, 2); write_hex(f"{d}/binarize_in_t.hex", t, 2)
    write_hex(f"{d}/binarize_in_inv.hex", inv, 1); write_hex(f"{d}/binarize_out.hex", binarize(gs, t, inv), 1)
    print(n, "t =", t)
EOF
```

需要 Python 3＋numpy＋Pillow（`pip install numpy pillow`）。印出的 t 應該和 §2-1 表一致。

### 2-4 標準答案：golden.py 的 binarize（原文照抄）

```python
def binarize(gs, t, invert=0):
    """⑤ 二值化（第二趟）
    輸入 gs    ：128×128，每格 0–255（第二趟重算的高斯值）
         t     ：門檻 0–255（otsu 的輸出）
         invert：0 = 亮物體（預設），1 = 暗物體；對應 CONFIG 暫存器 bit0
    輸出 b     ：128×128，每格 0／1
         invert=0：gs > t 為 1
         invert=1：gs ≤ t 為 1（硬體：(gs > t) XOR invert）
    """
    a = np.zeros((128,128),dtype = np.uint32)
    for i in range (128):
        for j in range(128):
            if(invert == 0):
                if(gs[i][j]>t):
                    a[i][j]=1
                else:
                    a[i][j]=0
            else:
                if(gs[i][j]<=t):
                    a[i][j]=1
                else:
                    a[i][j]=0
    return a
```

**規則整理**：
- `out_b ＝ (in_g > t) ^ invert`。**嚴格大於**：等於 t 的格子在 invert=0 時是 0、invert=1 時是 1。
- 兩個都是無號 8 bit 比較。
- 座標：start 之後的第 k 筆輸出（k 從 0 起）帶 `out_y＝k>>7`（第幾列）、`out_x＝k&127`（第幾欄）。即一列 128 格，x 從 0 數到 127 後換下一列 x 歸 0、y 加 1。

---

## 3. 介面（一字不差，不能改名、不能改位寬、不能加減 port）

```verilog
module binarize_stage (
    input  wire       clk,
    input  wire       rst,
    input  wire       start,
    input  wire [7:0] t,
    input  wire       invert,
    input  wire       in_valid,
    input  wire [7:0] in_g,
    output reg        out_valid,
    output reg        out_b,
    output reg  [6:0] out_y,
    output reg  [6:0] out_x
);
```

`output reg` 或 `output wire` 你自己選，**名字、方向、位寬、順序不能動**——core 是照這個接線的。

| port | 方向 | 位寬 | 意思 | 哪一拍有效 |
|---|---|:-:|---|---|
| clk | in | 1 | 唯一時脈 | |
| rst | in | 1 | **同步、高態**重置 | |
| start | in | 1 | **1 拍脈衝**：座標計數歸零（新的一趟開始） | 第二趟第一筆 in_valid 之前 |
| t | in | 8 | 門檻 | start 之前就已經準備好，整趟不變 |
| invert | in | 1 | 0＝亮物體、1＝暗物體 | start 之前就已經準備好，整趟不變 |
| in_valid | in | 1 | 這拍 in_g 是一筆有效亮度 | 每拍 |
| in_g | in | 8 | 模糊後亮度 | 只有 in_valid=1 那拍有意義 |
| out_valid | out | 1 | 這拍的 out_b／out_y／out_x 是一筆有效輸出 | 每拍 |
| out_b | out | 1 | 0／1 | 只有 out_valid=1 那拍有意義 |
| out_y | out | 7 | **這一筆**的列號 0–127 | 和 out_b 同一拍 |
| out_x | out | 7 | **這一筆**的欄號 0–127 | 和 out_b 同一拍 |

---

## 4. 時序規則

### 4-1 全組共同約定（大家都照這個）

| 規則 | 對你的意思 |
|---|---|
| rst 同步、高態 | `always @(posedge clk) if (rst) ...` |
| start／done 是 1 拍脈衝 | start 只會高 1 拍 |
| 串流只有 valid，**沒有 ready、不會停** | 上游想送就送，你不能叫它等 |
| 延遲自己決定，下游只看 valid | CCL 不數拍數，只在 out_valid=1 時收，靠 out_y/out_x 知道位置 |
| 記憶體同步讀 | 你這站用不到記憶體 |

### 4-2 你這站的規則

1. **一筆進、一筆出、順序不變**：第 n 筆 in_valid 對應第 n 筆 out_valid。
2. **延遲由你決定**，建議 1 拍；上限 **16 拍以內**（tb 只等 32 拍）。延遲要固定。
3. **out_b、out_y、out_x 必須是同一筆的**，在同一拍和 out_valid 一起出現。延遲超過 1 拍的話，座標要跟著資料一起往後送，不能錯開。
4. **座標只數有效筆**：空拍（in_valid=0）不能讓座標前進。
5. **start**：下一筆有效輸入的座標從 (0,0) 開始。**rst 也要把座標歸零**。
6. 一趟剛好 16384 筆。第 16385 筆以後（正常不會發生）座標自然繞回 (0,0) 即可（14 bit 計數器溢位就是這個效果），不用特別處理。
7. rst 期間及剛放開時 **out_valid 必須是 0**。其他輸出的重置值隨便。

### 4-3 逐拍例子（t＝`51`（81）、invert＝0、延遲 1 拍）

| 拍 | start | in_valid | in_g | → | out_valid | out_b | out_y, out_x | 說明 |
|---|:-:|:-:|---|---|:-:|:-:|---|---|
| 0 | 1 | 0 | xx | | 0 | 隨便 | 隨便 | 座標歸零 |
| 1 | 0 | 1 | `0C`（12） | | 0 | | | 第 0 筆進來 |
| 2 | 0 | 1 | `52`（82） | | **1** | 0 | 0, 0 | 12>81 不成立 → 0 |
| 3 | 0 | 0 | `FF`（垃圾） | | **1** | 1 | 0, 1 | 82>81 → 1；這拍是空拍 |
| 4 | 0 | 1 | `51`（81） | | 0 | | | 空拍不輸出、座標不前進 |
| 5 | 0 | 0 | xx | | **1** | 0 | 0, 2 | 81>81 不成立 → 0（**等於 t 算 0**） |

同一段若 invert＝1，out_b 依序變成 1、0、1，座標不變。
第 128 筆（k＝127）是 (0,127)，第 129 筆（k＝128）是 (1,0)；最後一筆（k＝16383）是 (127,127)。

### 4-4 你可以自己決定的（不影響別人）

| 項目 | 規定 |
|---|---|
| 延遲幾拍 | 1–16 拍任選，固定 |
| 座標怎麼數 | 數輸入的 in_valid（再跟著資料延遲）或數輸出的 out_valid，都可以，結果要一樣 |
| 計數器寫法 | 一個 14 bit `k`（y＝k[13:7]、x＝k[6:0]），或 y、x 兩個 7 bit，都可以 |
| t、invert 要不要在 start 時鎖存 | 都可以（core 保證整趟不變） |
| start 那拍正好有 in_valid／管線裡還有上一趟的資料 | core 保證不會發生（start 前上一趟早已結束，start 和第一筆 in_valid 不同拍），你怎麼處理都行，tb 也不測這個 |
| out_valid=0 時其他輸出的值 | 隨便 |

---

## 5. 遇到 X 就做 Y

| 情況 | 做法 |
|---|---|
| in_g 剛好等於 t | invert=0 → 0；invert=1 → 1 |
| t＝0（black 圖） | 照公式：gs=0 → 0>0 不成立 → 0（invert=0） |
| t＝255 | 照公式，任何 in_g 都不 >255 → 全 0（invert=0） |
| 輸入有空拍 | 不輸出、座標不前進 |
| 沒收到 start 就有輸入（例如 rst 後直接餵） | rst 已經把座標歸零，照常從 (0,0) 數 |
| start 之前上游送了一些垃圾筆 | 那些筆照樣輸出（tb 會丟掉不比），但 start 之後座標要重新從 (0,0) 開始 |
| 想加 port | 不行，port 凍結 |
| 可合成限制 | rtl 裡不能有 `initial`、`#延遲`、`$display`；只用 Verilog-2001 語法 |

---

## 6. testbench 要求（tb/tb_binarize.v）

| # | 要求 |
|---|---|
| 1 | module 名 `tb_binarize`，檔頭 `` `timescale 1ns/1ps ``，時脈週期 10 ns |
| 2 | 圖名用 `+IMG=`，**用 SystemVerilog 的 `string` 收**（見下方示意），沒給就預設 `coins`。⚠️ 用 `reg [8*32-1:0]` 收字串會補空白 → 路徑壞掉 → $readmemh 開不到檔 → 記憶體全 X → `!==` 比 X 和 X 判相等 → **假 PASS** |
| 3 | `$readmemh` 讀四個檔：`binarize_in.hex` → `reg [7:0] din [0:16383]`；`binarize_in_t.hex` → `reg [7:0] tt [0:0]`；`binarize_in_inv.hex` → `reg [0:0] inv [0:0]`；`binarize_out.hex` → `reg [0:0] gold [0:16383]`。⚠️ `$readmemh` 只能讀進「陣列」，單一個值也要宣告成 `[0:0]` 的陣列再取 `[0]` |
| 4 | **讀檔失敗或含 X 要 FAIL**：tt[0]、inv[0]、gold 任何一格是 X 就算錯並印「答案檔沒讀到或含 X」 |
| 5 | t、invert 在放開 rst 前就設好（`t = tt[0]; invert = inv[0];`），整個模擬不變 |
| 6 | rst=1 至少 3 拍再放開 |
| 7 | **驗 start**：放開 rst 後，先送 5 筆垃圾有效輸入（in_valid=1，in_g 任意），再空等 32 拍（讓這 5 筆的輸出全部出來），然後送 1 拍 start。**start 之前收到的輸出全部丟掉不比**；從 start 之後第一筆 out_valid 開始算第 0 筆 |
| 8 | start 後照順序餵 16384 筆。一般模式每拍一筆；**`+GAPS=1` 模式**每拍 30% 機率空拍（in_valid=0，in_g 給亂數垃圾），用固定 seed 的 `$random(seed)` |
| 9 | **依 out_valid 收集，不假設延遲**：每個 posedge 若 out_valid=1，存 `got[oc] = out_b`、`gotyx[oc] = {out_y, out_x}`，oc 加 1；超過 16384 筆也要數到 |
| 10 | 餵完最後一筆後再等 32 拍才比對 |
| 11 | 比對：① 收到筆數 ≠ 16384 → 算 1 個錯並印出筆數；② 第 i 筆：`got[i] !== gold[i]` 或 `gotyx[i] !== i[13:0]`（等於 y＝i>>7、x＝i&127）就算錯；前 5 筆不符印 `idx、期望 b/(y,x)、實際 b/(y,x)` |
| 12 | **最後一行**印 `PASS tb_binarize <img>` 或 `FAIL tb_binarize <img> (N mismatches)`，GAPS 模式在圖名後加 ` (GAPS)`，然後 `$finish` |
| 13 | timeout：另一個 `initial` 等 `#10_000_000` 還沒結束就印 `FAIL tb_binarize <img> (timeout)` 並 `$finish` |
| 14 | 不准用固定延遲去對輸出 |

`+IMG` 與 `$readmemh` 示意（只示意這幾行，其餘自己寫）：

```verilog
string img;
integer gaps;
initial begin
    if (!$value$plusargs("IMG=%s", img)) img = "coins";
    if (!$value$plusargs("GAPS=%d", gaps)) gaps = 0;
    $readmemh({"tb/data/", img, "/binarize_in.hex"},   din);
    $readmemh({"tb/data/", img, "/binarize_in_t.hex"}, tt);
end
```

---

## 7. 指令（從 repo 根目錄照抄）

```bash
mkdir -p build
# 只檢查 rtl 是 Verilog-2001 且沒語法錯
iverilog -g2001 -Wall -o build/chk_binarize rtl/binarize_stage.v
# 編譯 tb
iverilog -g2012 -o build/tb_binarize rtl/binarize_stage.v tb/tb_binarize.v
# 跑一張
vvp -n build/tb_binarize +IMG=coins_inv
vvp -n build/tb_binarize +IMG=coins_inv +GAPS=1
# 6 張 × 兩種模式全跑
for n in black edge ushape dots coins coins_inv; do
  vvp -n build/tb_binarize +IMG=$n        | grep -E "^(PASS|FAIL)"
  vvp -n build/tb_binarize +IMG=$n +GAPS=1 | grep -E "^(PASS|FAIL)"
done
```

T02（`tb/run.sh`）完成後也可以用 `tb/run.sh binarize`。
安裝：Mac `brew install icarus-verilog`；Windows 用 WSL（Ubuntu）`sudo apt install iverilog`。看波形：tb 裡加 `$dumpfile("build/binarize.vcd"); $dumpvars(0, tb_binarize);`，用 GTKWave 開。

---

## 8. 驗收（全部做到才算完成，截圖貼在 H5 的 issue）

| # | 操作 | 期望 |
|---|---|---|
| 1 | `iverilog -g2001 -Wall -o build/chk_binarize rtl/binarize_stage.v` | 沒有 error |
| 2 | §7 的 for 迴圈 | **12 行全是 PASS** |
| 3 | `vvp -n build/tb_binarize +IMG=nosuch` | `FAIL`，不能是 PASS |
| 4 | 暫時把 rtl 的 `>` 改成 `>=`，重編重跑 6 張 | **6 張全部 FAIL**（不符筆數≈§2-1 表最後一欄：black 16384、edge 60、ushape 4、dots 7938、coins 22、coins_inv 9）；改回來 |
| 5 | 暫時拿掉 rtl 裡「start 讓座標歸零」那一句，重跑 coins | `FAIL`（tb 先送了 5 筆垃圾，座標會整個偏 5 格）；改回來 |
| 6 | 暫時讓座標每拍都前進（不管 in_valid），跑 coins `+GAPS=1` | `FAIL`（一般模式可能也 FAIL，因為 start 後到第一筆之間有空拍）；改回來 |
| 7 | 暫時把 rtl 延遲多加 1 拍（資料和座標都多打一層），重跑 6 張 | 仍然全 PASS（證明 tb 沒假設延遲） |
| 8 | rtl 檔裡沒有 `initial`、`#`、`$display` | `grep -nE "initial|#|\\$display" rtl/binarize_stage.v` 沒結果 |

完成後 commit `rtl/binarize_stage.v`、`tb/tb_binarize.v`（**不要** commit `build/`、`tb/data/`）。

---

## 9. 常見坑

1. **`>` 寫成 `>=`**：black、dots 這種很多格剛好等於 t 的圖會大錯；coins 只錯 22 格，容易以為「差不多」——差一格就是錯。
2. **invert 寫成「invert=1 時用 `<`」**：golden 是「≤ t 為 1」，等於 t 的格子會錯。直接寫 `(in_g > t) ^ invert` 最不會錯。
3. **座標和資料錯開一拍**：延遲 1 拍時，如果 `out_y/out_x <= k` 和 `k <= k+1` 寫的時機不對，會變成每筆座標多 1（第 0 筆變 (0,1)）。tb 第 0 筆就會報錯，看前 5 筆不符就知道。
4. **空拍也數座標**：一般模式 PASS 但 GAPS 模式 FAIL，最常見的原因就是這個。
5. **start 沒清座標**：tb 在 start 前故意送 5 筆，沒清就整個偏移。
6. **tb 把 start 前的輸出也收進去**：會多 5 筆 → 筆數錯。start 前的輸出要丟掉（例如設一個「已 start」旗標，旗標起來才收）。
7. **tb 用 reg 收 +IMG** → 假 PASS（驗收第 3 項在抓）。
8. **`$readmemh` 讀單一值**：要讀進 `reg [7:0] tt [0:0]` 這種一格陣列，不能直接讀進 `reg [7:0] t`。
9. **rst 寫成非同步**：全組約定同步，寫在 `always @(posedge clk)` 裡面 `if (rst)`。

---

## 10. Q&A 可能被問（助教依你的 commit 出題）

- 為什麼用 `(g > t) XOR invert` 就能同時處理亮物體和暗物體？等於 t 的格子在兩種模式下各是什麼？
- 為什麼座標由你這站自己數，而不是 core 給？如果 gauss 的延遲改了，你要不要改？（全組約定 valid 跟著資料走，下游只看 valid；你數 valid 就不受上游延遲影響。）
- start 在做什麼？為什麼 gray 不需要 start、你需要？（你有跨格的狀態：座標計數器。）
- 座標計數器幾 bit？為什麼 out_y、out_x 各 7 bit？（128＝2^7。）
- 你的 tb 怎麼證明 start 真的有效？怎麼證明空拍不會讓座標前進？
- coins_inv 是什麼圖？為什麼需要它？（255−coins，唯一測 invert=1 的圖，數出來應該一樣是 10 枚硬幣。）

---

## 冷測試後補充（12-23，和上文衝突時以這節為準）

1. **檔案不存在就新建**。上文說「目前是空檔」，但你拿到的 repo 裡可能根本沒有這個檔，直接建立即可；`build/` 用 `mkdir -p build` 建。
2. **結果行格式（統一）**：`PASS tb_x <圖名>`；失敗 `FAIL tb_x <圖名> (<原因>)`，原因是 `N mismatches`、`read error`、`timeout` 三選一。`+GAPS=1` 時在圖名後加 ` (GAPS)`，例如 `FAIL tb_x coins (GAPS) (3 mismatches)`。run.sh 只看開頭的 PASS／FAIL，所以只要開頭對，其他細節不影響別人。
3. vvp 在 `$finish` 後會自己多印一行 `...: $finish called at ...`，這是正常的，結果行不必是輸出的最後一行。
4. **亂數 seed 自由決定**（固定一個就好，例如 12345），GAPS 機率約 30%。空拍那幾拍的資料線可以塞亂數（建議塞，能抓到「沒看 valid」的錯）。
5. reset 拉幾拍、比對時間點錯開 clock 邊緣 1 ns 等 tb 細節：自由決定。
6. **start 和 in_valid 同一拍**：core 保證不會發生，tb 不測，RTL 怎麼處理都可以。
7. rst 時除了 out_valid＝0，其他輸出值自由（建議也清 0）。
8. **commit**：檔案寫好、驗收全過後，只 commit 自己卡的 rtl 與 tb 檔（不要 commit `build/`、`tb/data/`）。commit 訊息寫「H?: 做了什麼」。repo 與分支照組長公布的（看板／說明書上的 repo 連結），沒有特別說就直接在 main 上 commit 後 push。
