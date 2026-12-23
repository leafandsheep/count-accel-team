# H1 交接規格：rtl/gray_stage.v ＋ tb/tb_gray.v（灰階站）

> 給接手的同學（和你的 AI）。整份讀完就能從零寫到驗收，不需要再問任何人。
> 難度 ★（半天內）。要會一點 Verilog（always、reg/wire、$readmemh），不需要懂演算法其他站。

---

## 0. 這個模組在專題裡做什麼

**一句話：把每一格彩色像素 (R, G, B) 換成一個 0–255 的亮度值，一拍吃一格、隔幾拍吐一格。**

系統全貌（你只負責第一格）：

```
照片 128×128（PS 寫進 BRAM_IN，每格 32 bit）
 → ①灰階 gray_stage（你）→ ②高斯模糊 gauss_stage → ③直方圖 hist_stage → ④Otsu 門檻 otsu_stage
 → 第二趟：重讀 BRAM_IN 重算 ①② → ⑤二值化 binarize_stage → ⑥CCL 連通標記 ccl_stage
 → 結果寫回 BRAM_OUT → PS 合併等價對＋面積過濾 → 數量＋框
```

- 你的輸入來自 core（core 讀 BRAM_IN，一格 32 bit），輸出送給 gauss_stage。
- **同一顆 gray_stage 兩趟都會用**（第一趟送去直方圖、第二趟送去二值化），你不用管是哪一趟，你只是「進一格、出一格」。
- core 每趟會餵 **16513 筆**（16384 格＋129 筆補推用的任意值）。你一律「每筆有效輸入都產生一筆輸出」，不要自己數到 16384 就停。

---

## 1. 你能動什麼、不能動什麼

| 檔案 | 你要不要動 |
|---|---|
| `rtl/gray_stage.v` | ✅ **你寫**（目前是空檔） |
| `tb/tb_gray.v` | ✅ **你寫**（目前是空檔） |
| `golden/` 裡的所有檔（golden.py、gen_testdata.py、images/） | ⛔ 不要改（golden.py 是標準答案；gen_testdata.py 是 T01 卡的人在寫） |
| `tb/data/` | ⛔ 不要手改內容，它是程式產生的（§2-3 的指令可以重產） |
| 其他 `rtl/*.v`、`tb/*.v`、`tb/run.sh` | ⛔ 不要改（別人的卡） |

---

## 2. 已有的材料

### 2-1 資料夾

```
golden/golden.py            ← 標準答案（gray 函式在這）
golden/gen_testdata.py      ← 產生 tb/data/（T01 卡）
tb/data/<圖名>/gray_in.hex  ← 你的 tb 的輸入
tb/data/<圖名>/gray_out.hex ← 你的 tb 的期望輸出
```

### 2-2 測試資料檔（tb 只讀這兩個）

| 檔 | 內容 | 一行 | 位數 | 行數 |
|---|---|---|---|---|
| `tb/data/<圖名>/gray_in.hex` | 每格像素，逐列（第 k 行＝第 y=k/128 列、第 x=k%128 欄） | `[00｜R｜G｜B]`，32 bit | 8 位十六進位、大寫、無 `0x` | 16384 |
| `tb/data/<圖名>/gray_out.hex` | 每格期望亮度，順序同上 | 8 bit | 2 位 | 16384 |

例（coins 圖）：`gray_in.hex` 第 0 行 `000C0C0D` → `gray_out.hex` 第 0 行 `0C`；第 8256 行（y=64, x=64）`00272926` → `28`。

**6 張測試圖**：`black edge ushape dots coins coins_inv`

| 圖 | 對你來說的意義 |
|---|---|
| black | 全 0 → 輸出全 0（只能抓到「完全沒輸出」或 X） |
| edge、ushape、dots | 只有 `000000` 和 `FFFFFF` 兩種像素 → 只測得到輸出 0 和 255 |
| **coins、coins_inv** | 真實照片（coins_inv＝255−coins），各種顏色都有 → **真正的考驗**。只過前四張不代表對 |

### 2-3 tb/data 還沒有怎麼辦

先看 `tb/data/coins/gray_in.hex` 在不在。
- **在**（T01 已完成）：直接用。要重產：`python3 golden/gen_testdata.py`（Windows/WSL 可能叫 `python`）。
- **不在**（T01 還沒好）：在 repo 根目錄貼下面這段，只產你要的兩個檔，和 T01 做出來的完全一樣（已驗證逐位元相同）：

```bash
python3 - <<'EOF'
import sys, os; sys.path.insert(0, "golden")
from golden import pack_rgb, gray
from gen_testdata import make_images, write_hex
imgs = make_images(); imgs["coins_inv"] = 255 - imgs["coins"]
for n, rgb in imgs.items():
    d = f"tb/data/{n}"; os.makedirs(d, exist_ok=True)
    px = pack_rgb(rgb)
    write_hex(f"{d}/gray_in.hex", px, 8); write_hex(f"{d}/gray_out.hex", gray(px), 2)
    print(n, "ok")
EOF
```

需要 Python 3＋numpy＋Pillow（`pip install numpy pillow`）。

### 2-4 標準答案：golden.py 的 gray（原文照抄）

```python
def gray(px):
    """① 灰階
    輸入 px：128×128，每格 32 bit = [空｜R｜G｜B]，拆成 4 格 byte，只用 R、G、B
    輸出 g ：128×128，(77R + 150G + 29B) >> 8，0–255
    """
    a= np.zeros((128,128),dtype=np.uint32)

    for i in range(128):
        for j in range(128):
            b=px[i][j]
            a[i][j]=((b>>16)*77+((b>>8)&0xFF)*150+(b&0xFF)*29)>>8
    return a
```

輸入 px 由這個函式產生（決定了 bit 排法）：

```python
def pack_rgb(rgb):
    a = np.zeros((128,128),dtype=np.uint32)
    for i in range(128):
        for j in range(128):
            a[i][j]= (int(rgb[i][j][0])<<16|int(rgb[i][j][1])<<8|int(rgb[i][j][2]))
    return a
```

**規則整理**：
- R ＝ `in_rgb[23:16]`、G ＝ `in_rgb[15:8]`、B ＝ `in_rgb[7:0]`；`in_rgb[31:24]` 不用（golden 裡是 0，但硬體**必須忽略它**，不能假設是 0）。
- `out_g ＝ (77×R ＋ 150×G ＋ 29×B) >> 8`，無條件捨去（直接丟掉低 8 bit），不四捨五入。
- 77＋150＋29＝256，所以最大值 256×255＝65280，**16 bit 剛好裝得下**；結果一定在 0–255，不用飽和處理。

---

## 3. 介面（一字不差，不能改名、不能改位寬、不能加減 port）

```verilog
module gray_stage (
    input  wire        clk,
    input  wire        rst,
    input  wire        in_valid,
    input  wire [31:0] in_rgb,
    output reg         out_valid,
    output reg  [7:0]  out_g
);
```

`output reg` 或 `output wire` 你自己選（看你怎麼寫），**名字、方向、位寬、順序不能動**——core 是照這個接線的。

| port | 方向 | 位寬 | 意思 | 哪一拍有效 |
|---|---|:-:|---|---|
| clk | in | 1 | 唯一時脈，posedge 動作 | |
| rst | in | 1 | **同步、高態**重置（clk 上升沿看到 rst=1 才重置） | |
| in_valid | in | 1 | 這拍的 in_rgb 是一筆有效像素 | 每拍 |
| in_rgb | in | 32 | `[空8｜R8｜G8｜B8]` | 只有 in_valid=1 那拍有意義；其他拍是垃圾 |
| out_valid | out | 1 | 這拍的 out_g 是一筆有效輸出 | 每拍 |
| out_g | out | 8 | 亮度 | 只有 out_valid=1 那拍有意義；其他拍隨便 |

**沒有 start、沒有 done、沒有 ready**（純逐格運算，沒有要清的狀態）。

---

## 4. 時序規則

### 4-1 全組共同約定（大家都照這個）

| 規則 | 對你的意思 |
|---|---|
| rst 同步、高態 | `always @(posedge clk) if (rst) ...` |
| 串流只有 valid，**沒有 ready、不會停** | 上游想送就送，你不能叫它等；你也不能「這拍忙不收」 |
| 延遲自己決定，下游只看 valid | 下游不數拍數，只在 out_valid=1 時收 |
| 記憶體同步讀 | 你這站用不到記憶體 |

### 4-2 你這站的規則

1. **一筆進、一筆出、順序不變**：第 n 筆 in_valid 對應第 n 筆 out_valid。不能多、不能少、不能亂序。
2. **延遲（從 in_valid 那拍到對應 out_valid 那拍）由你決定**，建議 1 拍（最簡單）；想切 pipeline 做 2–3 拍也可以。上限：**16 拍以內**（tb 只等 32 拍）。延遲要固定（每筆都一樣），因為輸入可能有空拍，固定延遲最不容易出錯。
3. **輸入中間可能有空拍**（in_valid=0）：空拍不能產生輸出，空拍時 in_rgb 是垃圾。
4. rst 期間及剛放開時：**out_valid 必須是 0**。out_g 的重置值隨便。
5. 一筆都沒有輸入時 out_valid 永遠是 0。

### 4-3 逐拍例子（延遲 1 拍的寫法）

| 拍 | rst | in_valid | in_rgb | → | out_valid | out_g | 說明 |
|---|:-:|:-:|---|---|:-:|---|---|
| 0 | 1 | 0 | xx | | 0 | 隨便 | 重置中 |
| 1 | 0 | 1 | `000C0C0D` | | 0 | 隨便 | 第 0 筆進來 |
| 2 | 0 | 1 | `00272926` | | **1** | `0C` | 第 0 筆出去；第 1 筆進來 |
| 3 | 0 | 0 | `5A5A5A5A`（垃圾） | | **1** | `28` | 第 1 筆出去；空拍 |
| 4 | 0 | 1 | `AAFFFFFF` | | 0 | 隨便 | 空拍不產生輸出；第 2 筆進來（最高 byte 是垃圾要忽略） |
| 5 | 0 | 0 | xx | | **1** | `FF` | 第 2 筆出去 |

驗算：`0C0C0D` → 77×12＋150×12＋29×13＝3101，>>8＝12＝`0C`；`272926` → 77×39＋150×41＋29×38＝10255，>>8＝40＝`28`；`FFFFFF` → 256×255＝65280，>>8＝255＝`FF`。

如果你選延遲 2 拍，表裡的輸出欄整個往下移一拍，其他不變。

### 4-4 你可以自己決定的（不影響別人）

| 項目 | 規定 |
|---|---|
| 延遲幾拍 | 1–16 拍任選，固定 |
| 乘法寫法 | `*` 常數乘（合成成 DSP 或 LUT）或拆成移位加法（77＝64＋8＋4＋1 等），都可以 |
| out_g 在 out_valid=0 時的值 | 隨便（可以維持上一筆、可以是 0） |
| output 宣告成 reg 或 wire | 隨便 |

---

## 5. 遇到 X 就做 Y

| 情況 | 做法 |
|---|---|
| `in_rgb[31:24]` 不是 0 | 忽略，不影響結果 |
| core 餵 16513 筆（多 129 筆） | 照樣每筆都輸出，不要計數、不要截斷 |
| 輸入有空拍 | 空拍不輸出；延遲照算 |
| 結果會不會超過 255 | 不會（最大 65280>>8＝255），不用飽和 |
| 中間和要幾 bit | 至少 16 bit（見 §9 坑 1） |
| rst 時 out_g 給多少 | 隨便；只有 out_valid 必須是 0 |
| 要不要 start 清東西 | 不要，這站沒有 start port |
| 想加 port 輸出除錯訊號 | 不行，port 凍結；除錯用 tb 裡的 `$display` 或看波形 |
| 可合成限制 | rtl 裡不能有 `initial`、`#延遲`、`$display`；只用 Verilog-2001 語法 |

---

## 6. testbench 要求（tb/tb_gray.v）

| # | 要求 |
|---|---|
| 1 | module 名 `tb_gray`，檔頭 `` `timescale 1ns/1ps ``，時脈週期 10 ns |
| 2 | 圖名用 `+IMG=` 傳入，**用 SystemVerilog 的 `string` 收**（見下方示意）。沒給就預設 `coins`。⚠️ 用 `reg [8*32-1:0]` 收字串，前面會補空白 → 路徑變成 `tb/data/   coins/...` → $readmemh 開不到檔 → 記憶體全是 X → 用 `!==` 比 X 和 X 會判成相等 → **假 PASS** |
| 3 | `$readmemh` 讀 `tb/data/<IMG>/gray_in.hex` 到 `reg [31:0] din [0:16383]`、`gray_out.hex` 到 `reg [7:0] gold [0:16383]` |
| 4 | **讀檔失敗或期望值含 X 要 FAIL**：比對前掃一遍 gold，任何一格是 X（例如 `(^gold[i]) === 1'bx`）就算錯並印「答案檔沒讀到或含 X」 |
| 5 | rst=1 維持至少 3 拍再放開，放開後才開始餵 |
| 6 | 照順序餵 16384 筆。**一般模式**：每拍一筆、不間斷 |
| 7 | **`+GAPS=1` 模式**：每拍有 30% 機率是空拍（in_valid=0，此時 in_rgb 給亂數垃圾）；有效筆的 `in_rgb[31:24]` 也換成亂數（測「忽略最高 byte」）。用固定 seed 的 `$random(seed)`，結果可重現 |
| 8 | **依 out_valid 收集，不假設延遲**：每個 posedge 若 `out_valid==1`，把 out_g 存到 `got[oc]`、`oc` 加 1；超過 16384 筆的也要數到（算錯） |
| 9 | 餵完最後一筆後再等 32 拍才比對 |
| 10 | 比對：① 收到的筆數 ≠ 16384 → 算 1 個錯，印「輸出筆數 X，應為 16384」；② 逐筆 `got[i] !== gold[i]` 算錯；前 5 筆不符要印 `idx、期望、實際`（建議加印 y=i/128、x=i%128） |
| 11 | **最後一行**印 `PASS tb_gray <img>` 或 `FAIL tb_gray <img> (N mismatches)`，GAPS 模式在圖名後加 ` (GAPS)`（例：`PASS tb_gray coins (GAPS)`），然後 `$finish` |
| 12 | timeout：另一個 `initial` 等 `#10_000_000`（100 萬拍）還沒結束就印 `FAIL tb_gray <img> (timeout)` 並 `$finish` |
| 13 | 不准用延遲常數（例如「第 n 筆輸入後第 1 拍去看輸出」）來比，這樣改延遲就會壞 |

`+IMG` 與 `$readmemh` 示意（只示意這幾行，其餘自己寫）：

```verilog
string img;
integer gaps;
initial begin
    if (!$value$plusargs("IMG=%s", img)) img = "coins";
    if (!$value$plusargs("GAPS=%d", gaps)) gaps = 0;
    $readmemh({"tb/data/", img, "/gray_in.hex"}, din);
    $readmemh({"tb/data/", img, "/gray_out.hex"}, gold);
end
```

---

## 7. 指令（從 repo 根目錄照抄）

```bash
mkdir -p build
# 只檢查 rtl 是 Verilog-2001 且沒語法錯（沒輸出＝OK）
iverilog -g2001 -Wall -o build/chk_gray rtl/gray_stage.v
# 編譯 tb
iverilog -g2012 -o build/tb_gray rtl/gray_stage.v tb/tb_gray.v
# 跑一張
vvp -n build/tb_gray +IMG=coins
vvp -n build/tb_gray +IMG=coins +GAPS=1
# 6 張 × 兩種模式全跑，只看結果行
for n in black edge ushape dots coins coins_inv; do
  vvp -n build/tb_gray +IMG=$n        | grep -E "^(PASS|FAIL)"
  vvp -n build/tb_gray +IMG=$n +GAPS=1 | grep -E "^(PASS|FAIL)"
done
```

T02（`tb/run.sh`）完成後也可以用 `tb/run.sh gray`。
安裝：Mac `brew install icarus-verilog`；Windows 用 WSL（Ubuntu）`sudo apt install iverilog`。想看波形：tb 裡加 `$dumpfile("build/gray.vcd"); $dumpvars(0, tb_gray);`，用 GTKWave 開。

---

## 8. 驗收（全部做到才算完成，截圖貼在 H1 的 issue）

| # | 操作 | 期望 |
|---|---|---|
| 1 | `iverilog -g2001 -Wall -o build/chk_gray rtl/gray_stage.v` | 沒有 error（warning 也最好沒有） |
| 2 | §7 的 for 迴圈 | **12 行全是 PASS**（6 張 × 一般／GAPS） |
| 3 | `vvp -n build/tb_gray +IMG=nosuch` | 印 `FAIL tb_gray nosuch (...)`，**不能是 PASS**（證明讀檔失敗會被抓到） |
| 4 | 暫時把 rtl 的 77 改成 76，重編重跑 coins | `FAIL`，而且印出前 5 筆不符（證明 tb 真的有在比）；改回來 |
| 5 | 暫時把 rtl 的延遲改成多 1 拍（輸出多打一層暫存器），重編重跑 6 張 | 仍然全 PASS（證明 tb 沒有假設延遲）；可以改回來也可以保留 |
| 6 | 暫時讓 rtl 每筆輸出兩次（或少輸出最後一筆） | `FAIL`，印「輸出筆數 … 應為 16384」；改回來 |
| 7 | rtl 檔裡沒有 `initial`、`#`、`$display` | 用眼睛或 `grep -nE "initial|#|\\$display" rtl/gray_stage.v` 確認沒有 |

完成後 commit `rtl/gray_stage.v`、`tb/tb_gray.v`（**不要** commit `build/`、`tb/data/`）。

---

## 9. 常見坑

1. **位寬截斷（最常見）**：`out_g <= (r*8'd77 + g*8'd150 + b*8'd29) >> 8;` 這行整個運算式只有 8 bit 寬（Verilog 依運算元和左邊決定寬度），乘完就溢位，>>8 後全是 0（實測 coins 16384 格全錯）。解法：先算進一條 `wire [15:0] sum = ...;`（左邊 16 bit，整條運算就用 16 bit 算），再取 `sum[15:8]`。
2. **R、B 拿反**：R 在 [23:16]、B 在 [7:0]。拿反的話 coins 約 3700 格會錯，但 black/edge/ushape/dots 全部照樣 PASS（它們只有黑白兩色）——所以一定要跑 coins。
3. **用四捨五入**：golden 是直接 >>8 丟掉低位。用 round 的話 coins 也會錯約 3700 格。
4. **空拍也輸出**：`out_valid <= 1` 寫死，或者 out_valid 沒跟著 in_valid。GAPS 模式會抓到（筆數變多）。
5. **tb 用 reg 收 +IMG 字串** → 假 PASS（見 §6 第 2 條）。驗收第 3 項就是在抓這個。
6. **tb 在 negedge 或同一拍讀到還沒更新的值**：收集輸出要在 `always @(posedge clk)` 裡做，餵輸入用 `<=`，兩邊才不會搶。
7. **rst 寫成非同步**（`always @(posedge clk or posedge rst)`）：全組約定是同步，請寫 `always @(posedge clk)` 裡面 `if (rst)`。

---

## 10. Q&A 可能被問（助教依你的 commit 出題）

- 為什麼係數是 77、150、29？為什麼最後是 >>8？（提示：77/256≈0.30、150/256≈0.59、29/256≈0.11，和人眼對 R/G/B 的敏感度成比例；加起來 256，所以 >>8 等於除以 256。）
- 中間和最少要幾 bit？怎麼算的？（256×255＝65280＜65536）
- 你的延遲是幾拍？如果改成 2 拍，core 或 gauss 要不要跟著改？為什麼？（不用，下游只看 out_valid。）
- 為什麼這站不需要 start？什麼樣的站才需要？（沒有跨格的狀態：計數器、表格、line buffer 才需要清。）
- 你的 tb 怎麼保證「讀檔失敗不會變成 PASS」？GAPS 模式在測什麼？
- 乘常數在 FPGA 上會變成什麼硬體？（DSP48 或移位加法的 LUT。）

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
9. **時序（上板才會遇到，但請一開始就照做）**：`in_rgb` 直接來自 BRAM_IN，BRAM 讀出本身就慢；如果「讀出 → 三個乘法相加 → out_g」放在同一拍，100 MHz 會差約 0.15 ns（實際建置過）。做法：**先把 `in_valid`、`in_rgb[23:0]` 各存一拍，下一拍再算**，延遲變 2 拍（tb 本來就允許 ≤16 拍）。QA 可能問「為什麼延遲 2 拍不是 1 拍」，答案就是這條。
