# H7 交接規格：rtl/core.v（主控 FSM＋把所有站串起來）

> 給接手的同學（和你的 AI）。看完這份應該不用再問就能寫完、自己驗收。卡住就在 H7 的 issue 底下留言。
> 難度 ★★（2–3 天）。要會寫 Verilog 的 FSM、計數器、模組實例化；**不需要懂各站內部怎麼算**。

---

## 0. 這張卡在專題裡做什麼（一句話）

core.v 是 IP 的「指揮」：收到 start 後，**照順序叫每一站做事、把 BRAM_IN 的照片餵進站與站串成的流水線兩次、最後把 CCL 的結果表寫進 BRAM_OUT**，然後發 done。它自己不做任何影像運算。

**系統全貌**：照片 128×128（PS 用 CDMA 搬進 BRAM_IN）→ 灰階 → 高斯 → 直方圖 → Otsu 門檻 t → **第二趟重讀照片重算**灰階＋高斯 → 二值化 → CCL 連通標記（暫時編號、統計表、等價對）→ **寫回 BRAM_OUT** → PS 合併等價對＋面積過濾 → 數量＋框。

core.v 負責的就是上面粗體的部分加上「誰先誰後」：

```
            ┌──────────── 第一趟（P1）────────────┐
BRAM_IN ─讀→ gray ─→ gauss ─→ hist                       （hist 收滿 16384 格 → done）
                                 │
                          otsu 掃 256 格 → t             （OTSU）
            ┌──────────── 第二趟（P2）────────────┐
BRAM_IN ─重讀→ gray ─→ gauss ─→ binarize ─→ ccl          （ccl 處理完 → done）
                                               │
                     寫回：n_lab、n_pair、t、0、統計表、等價對 → BRAM_OUT（WB）→ done
```

**gray 和 gauss 只有一份硬體，兩趟共用**：第一趟 gauss 的輸出送 hist，第二趟送 binarize。

---

## 1. 你能動什麼、不能動什麼

| 檔案 | 你要不要動 |
|---|---|
| `rtl/core.v` | ✅ **你寫**（目前是空檔） |
| `tb/stubs/stubs.v` | ✅ 你新增：假的各站模組（§6-1），讓你不用等別人 |
| `tb/tb_core_stub.v` | ✅ 你新增：用假站測 core 的 tb（§6-2） |
| `golden/` 裡的所有檔 | ⛔ 不要改（演算法的標準答案） |
| `rtl/` 其他檔（gray_stage、win3x3、gauss_stage、hist_stage、otsu_stage、binarize_stage、ccl_stage、count_ip） | ⛔ 不要改（別人的卡）。只能「照 port 接線」 |
| `tb/tb_ip.v`、其他 `tb/tb_*.v` | ⛔ 不要改（H8 和各站的卡） |
| `tb/data/` | ⛔ 不要手改，它是程式產生的 |

---

## 2. 我們已經有什麼（你的材料）

### 2-1 檔案

| 檔 | 是什麼 | 你怎麼用 |
|---|---|---|
| `rtl/*_stage.v`（含 `otsu_stage.v`） | 別人正在寫（otsu 是 H4 卡），可能還是空檔 | 先用 `tb/stubs/stubs.v` 代替（§6）；**每一站（包括 otsu）都用假的** |
| `golden/golden.py` 的 `run_all()` | 整條流程的 Python 版 | core 的流程＝它去掉 postprocess |
| `tb/data/<圖>/ip_in.hex`、`ip_out.hex`、`ip_cfg.hex` | 整顆 IP 的輸入照片／BRAM_OUT 標準答案／設定（H8 的 `tb/gen_ip_data.py` 產生） | I1 整合時用；格式見 SPEC_H8 §2 |

6 張測試圖：`black edge ushape dots coins coins_inv`

### 2-2 golden 的流程（core 要做的順序就是這個）

`golden.py` 的 `run_all()`（只列運算行）：

```python
px = pack_rgb(rgb)            # PS 端做，照片進 BRAM_IN 時已經是這個格式
gr = gray(px)                 # ① 第一趟
gs = gauss(gr)                # ②
hi, S_total = hist(gs)        # ③
t  = otsu(hi, S_total)        # ④
bi = binarize(gs, t, invert)  # ⑤ 第二趟（硬體：重讀 BRAM_IN、重算 gray＋gauss 再二值化）
stats, pairs, labeled, ovf = ccl(bi)   # ⑥
# postprocess 是 PS 的事，硬體不做
```

硬體寫進 BRAM_OUT 的內容，等於下面這段 Python 產生的 `out`（這就是 `ip_out.hex` 的產生方式）：

```python
out = [len(stats), len(pairs), int(t), 0]
for a, x0, x1, y0, y1 in stats:              # 一個暫時號碼兩格，號碼 1 在最前面
    out.append(int(a))                                            # 面積
    out.append((x0 << 24) | (x1 << 16) | (y0 << 8) | y1)         # bbox
for s, b in pairs:                           # 照 ccl 記錄的順序
    out.append((s << 16) | b)                                     # (小號, 大號)
```

### 2-3 每張圖的錨點（golden 實跑）

| 圖 | t | n_lab | n_pair | ovf | BRAM_OUT 要寫幾格（4＋2·n_lab＋n_pair） |
|---|---|---|---|---|---|
| black | 0 | 0 | 0 | 0 | 4 |
| edge | 63 | 2 | 0 | 0 | 8 |
| ushape | 111 | 2 | 1 | 0 | 9 |
| dots | 47 | 1024 | 0 | 0 | 2052 |
| coins | 81 | 23 | 66 | 0 | 116 |
| coins_inv（invert＝1） | 171 | 23 | 66 | 0 | 116 |

---

## 3. 介面

### 3-1 core 的 module 宣告（port 名、方向、位寬一字不差；`reg`／`wire` 自己決定）

```verilog
module core (
    input             clk,
    input             rst,          // 同步、高態
    input             start,        // 1 拍脈衝（count_ip 把 CTRL.start 的 0→1 轉成脈衝）
    input             invert,       // CONFIG bit0：0 亮物體、1 暗物體
    output reg        done,         // 1 拍脈衝：BRAM_OUT 已全部寫完
    output            ovf,          // 等價對溢位（直接接 ccl 的 ovf）
    output reg [31:0] cycles,       // start 到 done 的拍數
    // BRAM_IN（照片，只讀；word 位址，同步讀：位址這拍給、資料下一拍出）
    output     [13:0] in_addr,
    input      [31:0] in_data,
    // BRAM_OUT（結果，只寫；word 位址）
    output reg [13:0] out_addr,
    output reg [31:0] out_din,
    output reg        out_we
);
```

| port | 語意 | 哪一拍有效 |
|---|---|---|
| `start` | 開始跑一張圖 | 只亮 1 拍；只在 IDLE 時理它 |
| `invert` | 原樣接到 binarize 的 `invert` | PS 在 start 前寫好、跑的時候不變；要不要在 start 時鎖存自己決定 |
| `done` | 全部做完 | 1 拍脈衝；**不能早於最後一筆 out_we 那一拍**（同一拍可以） |
| `ovf` | ccl 的 ovf 直接拉出來 | done 之後有效（ccl 在第二趟 start 才清，所以跑的前半段看到的是上一張的值，沒關係，PS 只在 done 後讀） |
| `cycles` | 計數器 | start 那拍重新開始數，done 之後凍結不動，直到下一次 start |
| `in_addr` | 要讀 BRAM_IN 第幾格（word） | 這拍給 → **下一拍** `in_data` 是那格的內容 |
| `in_data` | BRAM_IN 讀出的 32 bit `[空8｜R8｜G8｜B8]` | 直接接 gray 的 `in_rgb` |
| `out_addr`／`out_din`／`out_we` | 寫 BRAM_OUT | `out_we`＝1 那拍，`out_addr` 那格在這拍結束的時脈邊緣被寫成 `out_din` |

BRAM_IN 沒有 `en` 給你：count_ip 把 BRAM 的 en 一直接 1，讀什麼完全由 `in_addr` 決定。

### 3-2 你要實例化的 6 個模組（port 照合約，一字不差）

> win3x3 在 gauss_stage 裡面，core **不用**實例化 win3x3。
> **實例名稱規定**（I1 整合的除錯程式會用階層名字去偷看訊號，名字錯了它就找不到）：`u_gray`、`u_gauss`、`u_hist`、`u_otsu`、`u_bin`、`u_ccl`。

```verilog
module gray_stage (
    input  wire        clk,
    input  wire        rst,
    input  wire        in_valid,
    input  wire [31:0] in_rgb,      // [空8｜R8｜G8｜B8]
    output reg         out_valid,
    output reg  [7:0]  out_g        // (77R+150G+29B)>>8
);
// 不需要 start。每一筆 in_valid 對應一筆 out_valid（包含補推那 129 筆）

module gauss_stage (
    input  wire        clk,
    input  wire        rst,
    input  wire        start,       // 1 拍脈衝：清內部計數（每一趟開始都要給）
    input  wire        in_valid,
    input  wire [7:0]  in_g,
    output reg         out_valid,
    output reg  [7:0]  out_g
);
// 收到第 k 筆（k≥129，從 0 算）時輸出第 k−129 格 → 餵 16513 筆剛好輸出 16384 筆

module hist_stage (
    input  wire        clk,
    input  wire        rst,
    input  wire        clr,         // 1 拍脈衝：清 256 格＋S_total＋計數
    output reg         clr_done,    // 1 拍脈衝：清完了
    input  wire        in_valid,
    input  wire [7:0]  in_g,
    output reg         done,        // 1 拍脈衝：收滿 16384 筆且最後一筆已寫入
    output reg  [21:0] S_total,
    input  wire [7:0]  rd_addr,     // done 之後才被讀；rd_addr → 下一拍 rd_data
    output wire [14:0] rd_data
);

module otsu_stage (                 // H4 卡寫
    input  wire        clk,
    input  wire        rst,
    input  wire        start,       // 1 拍脈衝：hist done 之後給
    output reg  [7:0]  h_addr,      // 接 hist 的 rd_addr
    input  wire [14:0] h_data,      // 接 hist 的 rd_data
    input  wire [21:0] S_total,     // 接 hist 的 S_total
    output reg  [7:0]  t,           // done 那拍起有效，直到下次 start
    output reg         done         // 1 拍脈衝（start 後幾拍由 H4 的設計決定，規格上限 10,000；core 不能寫死，只能等 done）
);

module binarize_stage (
    input  wire       clk,
    input  wire       rst,
    input  wire       start,        // 1 拍脈衝：座標計數歸零（第二趟開始給）
    input  wire [7:0] t,
    input  wire       invert,
    input  wire       in_valid,
    input  wire [7:0] in_g,
    output reg        out_valid,
    output reg        out_b,        // (g>t)^invert
    output reg  [6:0] out_y,        // 這筆的座標（它自己數 valid）
    output reg  [6:0] out_x
);

module ccl_stage (
    input  wire        clk,
    input  wire        rst,
    input  wire        start,       // 1 拍脈衝：清編號、n_pair、ovf、內部狀態（第二趟開始給）
    input  wire        in_valid,
    input  wire        in_b,
    input  wire [6:0]  in_y,
    input  wire [6:0]  in_x,
    input  wire [11:0] st_addr,     // 讀統計表：給 L−1 → 下一拍 st_data 是第 L 號
    input  wire [11:0] pr_addr,     // 讀等價對：給 i → 下一拍 pr_data 是第 i 筆
    output reg         done,        // 1 拍脈衝：第 16384 筆處理完且內部佇列清空
    output reg  [12:0] n_lab,       // 暫時號碼個數（done 後有效）
    output reg  [12:0] n_pair,      // 等價對筆數（done 後有效）
    output reg         ovf,
    output reg  [42:0] st_data,     // {面積15, xmin7, xmax7, ymin7, ymax7}
    output reg  [25:0] pr_data,     // {小號13, 大號13}
    output reg         dbg_valid,   // 只給 tb_ccl 用，core 不接
    output reg  [12:0] dbg_label
);
// 寫 ccl 的人可能加了 parameter（例如 P_MAX）。你實例化時不要給 #(...)，用它的預設值。
```

### 3-3 接線表（每一根線接到哪）

| 模組.port | 接到 |
|---|---|
| `u_gray.in_valid` | **讀發出旗標延遲 1 拍**（§4-3）。不是 rd_on 本身 |
| `u_gray.in_rgb` | `in_data` |
| `u_gauss.in_valid`／`in_g` | `u_gray.out_valid`／`out_g` |
| `u_gauss.start` | 你發的脈衝，**每一趟開始各一次**（P1、P2） |
| `u_hist.clr` | 你發的脈衝，IDLE 收到 start 時 |
| `u_hist.in_valid` | `u_gauss.out_valid & (第一趟)` |
| `u_hist.in_g` | `u_gauss.out_g` |
| `u_hist.rd_addr`／`rd_data`／`S_total` | 直接接 `u_otsu.h_addr`／`h_data`／`S_total`（core 不碰） |
| `u_otsu.start` | 你發的脈衝，hist done 之後 |
| `u_bin.in_valid` | `u_gauss.out_valid & (第二趟)` |
| `u_bin.in_g` | `u_gauss.out_g` |
| `u_bin.t` | `u_otsu.t` |
| `u_bin.invert` | `invert` |
| `u_bin.start`、`u_ccl.start` | 同一根脈衝，第二趟開始時（和第二趟的 gauss start 同一拍即可） |
| `u_ccl.in_valid`／`in_b`／`in_y`／`in_x` | `u_bin.out_valid`／`out_b`／`out_y`／`out_x` |
| `u_ccl.st_addr`／`pr_addr` | 寫回時由計數器**組合**出來（§4-5） |
| `u_ccl.dbg_valid`／`dbg_label` | 不接：`.dbg_valid(), .dbg_label()` |
| `ovf`（core 輸出） | `u_ccl.ovf` |

建議內部線名（不強制，但 I1 的人讀你的碼會快很多）：gray 輸出 `g_v`／`g_y`、gauss 輸出 `s_v`／`s_y`、binarize 輸出 `b_v`／`b_b`／`b_y`／`b_x`、第二趟旗標 `pass2`。

---

## 4. 時序規則

### 4-1 全組共同約定（每個模組都照這個）

| 規則 | 內容 |
|---|---|
| reset | `rst` 同步、高態（`always @(posedge clk) if (rst) ...`） |
| 控制脈衝 | `start`／`done`／`clr`／`clr_done` 都是**剛好 1 拍**的脈衝 |
| 串流 | 只有 `valid`，**沒有 ready、不會停**。每站延遲自己決定，下游只看 valid → **core 不能假設任何一站的延遲是幾拍**，只能等 done |
| 記憶體 | 同步讀：位址這拍給，資料下一拍出（BRAM_IN、hist 表、ccl 兩張表都是） |
| 像素順序 | 逐列，第 k 格＝(y＝k>>7, x＝k&127) |
| 補推 | 3×3 窗要看到下一列：每一趟要餵 **16384＋129＝16513** 筆，後 129 筆內容任意。gauss 剛好輸出 16384 筆 |

### 4-2 主 FSM

| 狀態 | 進來時（上一拍做的事） | 這個狀態在等什麼 | 等到時做什麼（都是在同一拍設定，下一拍生效） | 下一個狀態 |
|---|---|---|---|---|
| IDLE | reset 或上一張做完 | `start` | 發 `hist.clr` 脈衝；cycles 重新開始數 | CLR |
| CLR | hist 正在清表 | `u_hist.clr_done` | 第一趟旗標（pass2＝0）；發 `gauss.start`；讀計數歸 0、開始讀 | P1 |
| P1 | 讀 BRAM_IN 16513 筆，流過 gray→gauss→hist | `u_hist.done` | 發 `otsu.start` | OTSU |
| OTSU | otsu 讀 hist 表 | `u_otsu.done` | pass2＝1；發 `gauss.start`＋`bin.start`＋`ccl.start`；讀計數歸 0、開始讀 | P2 |
| P2 | 重讀 16513 筆，流過 gray→gauss→binarize→ccl | `u_ccl.done` | 算要寫幾格 `4+2·n_lab+n_pair`；寫回計數歸 0、開始寫 | WB |
| WB | 照 §4-5 寫 BRAM_OUT | 最後一格的 out_we 已送出 | 發 `done` 脈衝 | IDLE |

- 狀態編碼、要不要多加中間狀態：自由決定，不影響別人。
- 「等到 done」時不用再確認讀完了沒：hist 的第 16384 筆來自第 16513 筆輸入，hist done 時讀早就結束；ccl 同理。

### 4-3 讀 BRAM_IN（每趟一樣）

用一個 15 bit 計數器 `rd_cnt`（0…16512，16513 超過 14 bit）和一個「這一趟還在發讀」的旗標 `rd_on`。

| 規則 | 內容 |
|---|---|
| 位址 | `in_addr = (rd_cnt < 16384) ? rd_cnt[13:0] : 0`（補推那 129 筆讀哪格都行，選 0 最單純） |
| 資料何時有效 | 位址第 n 拍給，`in_data` 第 n＋1 拍才是那一格 |
| gray 的 in_valid | `rd_issued`＝`rd_on` **延遲 1 拍**的暫存器（「上一拍有發讀」）。用 `rd_on` 本身會整串錯一格 |
| 結束 | `rd_cnt`＝16512 那拍發完最後一讀，下一拍 `rd_on`＝0 |

逐拍例子（CLR 狀態在第 0 拍看到 clr_done）：

| 拍 | rd_on | rd_cnt | in_addr | in_data（BRAM 吐的） | rd_issued＝gray.in_valid | gray 收到的是 |
|---|---|---|---|---|---|---|
| 0 | 0 | – | – | – | 0 | – |
| 1 | 1 | 0 | 0 | 舊值 | 0 | – |
| 2 | 1 | 1 | 1 | 第 0 格 | 1 | 第 0 格 ✅ |
| 3 | 1 | 2 | 2 | 第 1 格 | 1 | 第 1 格 ✅ |
| … | | | | | | |
| 16385 | 1 | 16384 | 0（補推） | 第 16383 格 | 1 | 第 16383 格（最後一個真像素） |
| 16513 | 1 | 16512 | 0 | 補推 | 1 | 補推第 128 筆 |
| 16514 | 0 | – | – | 補推 | 1 | 補推第 129 筆（最後一筆） |
| 16515 | 0 | – | – | – | 0 | – |

gauss 的 start 在第 1 拍亮（第 0 拍設定），gray 第 2 拍才收到第一筆、gauss 更晚 → **start 一定比第一筆 valid 早**。這是規則：每一站的 start／clr 都必須比它收到的第一筆 valid 至少早 1 拍。

### 4-4 一份 gray／gauss，兩趟共用

- 第一趟：`hist.in_valid = s_v & ~pass2`、`bin.in_valid = s_v & pass2`。
- pass2 在 OTSU→P2 那拍才變 1；此時第一趟的資料早已全部流完（hist done 已經來過），所以不會有「上一趟的尾巴送錯地方」的問題。
- gauss 的 start 每趟都要給：它內部數「收到第幾筆」，不清的話第二趟會從 16513 繼續數，輸出全錯。

### 4-5 寫回 BRAM_OUT（最容易錯的地方）

**版面**（word 位址，全部 32 bit）：

| 格 | 內容 | 32 bit 組法 |
|---|---|---|
| 0 | n_lab | `{19'b0, n_lab}` |
| 1 | n_pair | `{19'b0, n_pair}` |
| 2 | Otsu 門檻 t | `{24'b0, t}` |
| 3 | 保留 | `32'b0`（**一定要寫**，tb 會比這格） |
| 4＋2(L−1) | 第 L 號面積（L＝1…n_lab） | `{17'b0, st_data[42:28]}` |
| 4＋2(L−1)＋1 | 第 L 號 bbox | `{1'b0, st_data[27:21], 1'b0, st_data[20:14], 1'b0, st_data[13:7], 1'b0, st_data[6:0]}`＝`{0,xmin7, 0,xmax7, 0,ymin7, 0,ymax7}` |
| 4＋2·n_lab＋i | 第 i 筆等價對（i＝0…n_pair−1） | `{3'b0, pr_data[25:13], 3'b0, pr_data[12:0]}`＝`{0,小號13, 0,大號13}` |

總共寫 `wb_total = 4 + 2·n_lab + n_pair` 格（最多 4＋8192＋4096＝12292，14 bit 放得下）。第 wb_total 格以後**一格都不能寫**。

**讀 ccl 表的位址**（用寫回計數器 `wb_cnt` 算）：

| wb_cnt 落在 | 讀哪張表 | 位址 |
|---|---|---|
| 0–3 | 不讀（表頭） | – |
| 4 ≤ wb_cnt < 4＋2·n_lab | 統計表 | `st_addr = (wb_cnt − 4) >> 1`；`(wb_cnt−4)` 的最低位 0＝面積格、1＝bbox 格 |
| 之後 | 等價對 | `pr_addr = wb_cnt − (4 + 2·n_lab)` |

**做法：兩級管線**

| 級 | 這拍做什麼 |
|---|---|
| A 級（決定） | `wb_cnt` 指著第 k 格。**這一拍就用組合邏輯**把 `st_addr`／`pr_addr` 從 `wb_cnt` 算出來送給 ccl；同時把「k、這格是哪一種、面積還是 bbox、表頭值」存進 A→B 的暫存器；`wb_cnt`＋1 |
| B 級（寫） | 這拍 ccl 吐出的 `st_data`／`pr_data` 正好是 A 級上一拍給的位址 → 依存下來的種類組出 32 bit → `out_addr`＝k、`out_din`、`out_we`＝1 |

`out_addr`／`out_din`／`out_we` 要不要再多存一拍（變成第 3 拍才出 port）自由決定：位址和資料一起延遲，對 BRAM 沒差。**唯一不能多延遲的是「送給 ccl 的讀位址」**。

✅ 正確（位址組合送出）逐拍：

| 拍 | A 級 wb_cnt | 這拍送給 ccl 的位址 | ccl 這拍的 st_data | B 級寫哪格、用什麼 |
|---|---|---|---|---|
| c | 4 | st_addr＝0 | （無關） | 寫第 3 格＝0 |
| c+1 | 5 | st_addr＝0 | 第 1 號（位址 0） | 寫第 4 格＝第 1 號面積 ✅ |
| c+2 | 6 | st_addr＝1 | 第 1 號（位址 0） | 寫第 5 格＝第 1 號 bbox ✅ |
| c+3 | 7 | st_addr＝1 | 第 2 號（位址 1） | 寫第 6 格＝第 2 號面積 ✅ |
| c+4 | 8 | … | 第 2 號（位址 1） | 寫第 7 格＝第 2 號 bbox ✅ |

❌ 錯誤（把位址先存進暫存器再送 ccl，例如 `always @(posedge clk) st_addr_r <= (wb_cnt-4)>>1;`）：位址晚 1 拍到 ccl，資料就晚 1 拍出來，但 B 級還是在原來那拍用 → **每格拿到的是前一格的位址的資料**：

| 拍 | A 級 wb_cnt | ccl 實際收到的位址 | ccl 這拍的 st_data | B 級寫的 |
|---|---|---|---|---|
| c+1 | 5 | 0（wb_cnt＝4 的） | 位址 (3−4)>>1＝亂碼 | 第 4 格＝亂碼 ❌ |
| c+2 | 6 | 0（wb_cnt＝5 的） | 第 1 號 | 第 5 格＝第 1 號 bbox（剛好對） |
| c+3 | 7 | 1（wb_cnt＝6 的） | 第 1 號 | 第 6 格＝第 1 號面積 ❌（應該是第 2 號） |

症狀：表頭 4 格對、第 4 格是怪數字、bbox 格都對、面積格全部錯一號、等價對整串錯一筆。看到這個 pattern 就是這個坑。（§6-2 的假站測試會直接抓到，見那裡的對照表。）

### 4-6 done 與 cycles

| 項目 | 規定 |
|---|---|
| done | 最後一筆 out_we 送出的那拍或之後發 1 拍；然後回 IDLE |
| cycles 歸零 | 收到 start 那拍重新開始（從 0 或 1 開始數都可以，差 1 拍沒人在乎） |
| cycles 累加 | 不在 IDLE 的每一拍＋1 |
| cycles 凍結 | 回 IDLE 後不動，PS 在 done 之後讀；下一次 start 才重數 |
| reset | cycles＝0、done＝0、out_we＝0、狀態 IDLE |

**cycles 大概多少**（coins，一種實作的實測，作參考）：

| 段 | 大約拍數 | 從哪來 |
|---|---|---|
| CLR | ~257 | hist 一拍清一格，256 格（hist 的人可能做得更快，那就更少） |
| P1 | ~16,520 | 16513 筆讀＋各站延遲幾拍 |
| OTSU | 看 H4 的版本 | otsu 掃 256 格；每格幾拍由 H4 的人決定（規格上限 start→done ≤ 10,000 拍） |
| P2 | ~16,530 | 16513 筆讀＋各站延遲＋ccl 收尾（ccl 內部有管線，done 在最後一筆後幾拍才來；幾拍不固定，core 只等 done） |
| WB | ~116＋2 | coins 要寫 116 格，管線多 2–3 拍 |
| **合計** | **≈ 33,400＋otsu 的拍數**（一種實作實測：otsu 以外約 33,430） | otsu 用滿上限也不到 43,500 拍，100 MHz 約 0.43 ms |

dots 要寫 2052 格 → 多約 1,936 拍（約 35,360＋otsu）；black 只寫 4 格（約 33,310＋otsu）。

這些都是**大約值**：hist 清表、各站延遲、ccl 收尾都是各卡自己決定的，差幾十到幾百拍都正常。差上萬拍（例如少一趟、多一趟）才是錯。

---

## 5. 遇到 X 就做 Y

| 情況 | 決定 |
|---|---|
| 不在 IDLE 時又來一個 start | 忽略（count_ip 保證不會這樣送，但你也別理它） |
| 補推那 129 筆讀哪一格 | 隨便，建議 in_addr＝0 |
| 不在讀的時候 in_addr 給什麼 | 隨便（BRAM 一直開著，讀了也沒人用） |
| n_lab＝0（black 圖） | 不寫統計表，直接接等價對；n_pair 也 0 → 只寫 4 格 |
| n_pair＝0 | 不寫等價對 |
| wb_cnt＜4 時 `(wb_cnt−4)` 會變負數（溢位成很大的數） | 沒關係，那幾拍 B 級不用 st_data |
| `4 + 2·n_lab + n_pair` 的位寬 | 至少 14 bit；`2·n_lab` 寫成 `{n_lab, 1'b0}`（14 bit），別在 13 bit 裡算 |
| invert 要不要鎖存 | 自由決定（PS 保證跑的時候不改） |
| ovf 要不要自己存 | 不要，直接接 ccl 的 ovf |
| t 要不要自己存 | 不用，otsu 的 t 在 done 後一直有效到下次 otsu start（第二趟和寫回都還在有效期） |
| 第二張圖不 reset 直接再 start | 必須正常：每次 start 都重新 clr hist、每趟重給 gauss start、第二趟重給 bin／ccl start、所有計數器重設 |
| 某站的 done 永遠不來 | 那是那一站的 bug（或你沒給它 start／餵的筆數不對）。core 不用做 timeout |
| ccl 有 parameter | 實例化不要給 `#()` |
| 輸出 port 用 reg 還是 wire | 自由決定 |
| 表頭 4 格要不要走跟統計表一樣的兩級管線 | 自由決定；走同一條最單純（寫的順序就是 0,1,2,…） |

---

## 6. 不用等別人：用假站開發＋你的 testbench

core 依賴所有站，但它**只看 port 和 done**，不在乎站裡算得對不對。所以先寫一組「照 port 合約行為、但內容是假的」模組，名字和真的一樣，編譯時用假的代替真的。

### 6-1 `tb/stubs/stubs.v`：假站（每個都只要幾行）

| 假模組（module 名＝真的） | 行為（全部同步 rst） |
|---|---|
| `gray_stage` | `out_valid <= in_valid; out_g <= in_rgb[7:0];`（延遲 1 拍） |
| `gauss_stage` | 16 bit 計數 n（不能用 15 bit，見文末補充 5），`start` 時歸 0；每筆 in_valid：n＋1，且若 n≥129 就 `out_valid<=1, out_g<=in_g`，否則 out_valid＝0 → 16513 筆進、16384 筆出 |
| `hist_stage` | `clr` 後隔 2 拍發 1 拍 `clr_done`，並把計數歸 0；數 in_valid，第 16384 筆那拍的下一拍發 1 拍 `done`，多的不數；`S_total`＝0；`rd_data` 每拍 `<= 0`（同步讀出 0） |
| `otsu_stage` | **也用假的**：收到 `start`（閒置時）後，start 那拍算第 0 拍、**第 100 拍**發 1 拍 `done`；`t` 在 rst 和 start 時設 0、一直是 0；`h_addr` 固定 0；`h_data`、`S_total` 不用 |
| `binarize_stage` | `out_valid <= in_valid`；14 bit 計數 k（start 歸 0、每筆 valid＋1）；`{out_y,out_x} <= k`；`out_b <= in_g[0] ^ invert` |
| `ccl_stage` | 見下方；n_lab＝3、n_pair＝2 固定；統計表與等價對的內容由位址算出來（同步讀） |

ccl 假站的關鍵幾行（`7'(...)`、`13'(...)` 是 SystemVerilog 的截位寫法，iverilog -g2012 可用）：

```verilog
assign n_lab = 13'd3;  assign n_pair = 13'd2;  assign ovf = 1'b0;
assign dbg_valid = 1'b0;  assign dbg_label = 13'd0;
always @(posedge clk) begin   // 同步讀：位址這拍給、下一拍出
    st_data <= {15'd100 + st_addr, 7'(st_addr+1), 7'(st_addr+2), 7'(st_addr+3), 7'(st_addr+4)};
    pr_data <= {13'(pr_addr+1), 13'(pr_addr+10)};
end
// 另外：start 時計數歸 0，數 in_valid，第 16384 筆的下一拍發 1 拍 done（和 hist 假站一樣）
```

（假站裡 n_lab 等是 `assign` 出來的，所以 port 要宣告成 `output [12:0] n_lab` 而不是 `output reg`；假站自己的宣告寫法隨意，只要 port 名和位寬對。）

otsu 假站的關鍵幾行（真的 otsu 是 H4 卡在寫，拍數由他們決定；core 只等 done，所以假站用固定 100 拍就夠）：

```verilog
reg busy; reg [6:0] c;
always @(posedge clk) if (rst) begin busy<=0; c<=0; h_addr<=0; t<=0; done<=0; end
else begin
    done <= 0;
    if (!busy && start) begin busy<=1; c<=0; t<=0; end
    else if (busy) begin
        c <= c + 1;
        if (c == 7'd98) begin done <= 1; busy <= 0; end   // start 那拍算第 0 拍 → done 在第 100 拍為 1
    end
end
```

### 6-2 `tb/tb_core_stub.v`：用假站測 core

**它做的事**：

1. 時脈 10 ns；rst 拉 3 拍再放。
2. BRAM_IN 模型：`mem_in[k] = k`（k＝0…16383）；每個 posedge `in_data <= mem_in[in_addr]`（同步讀、en 一直開）。
3. BRAM_OUT 模型：16384 格先全部填 `32'hDEADBEEF`（哨兵）；posedge 時 `if (out_we) mem_out[out_addr] <= out_din`。
4. 給 1 拍 start，等 done（timeout：200 萬拍沒 done 就 `FAIL tb_core_stub (timeout)`）。
5. 檢查下表全部，每一項錯算 1 個 mismatch，前 5 個印出（項目、期望、實際）。
6. **不 reset，再 start 一次**，第 5 步再檢查一遍（第二次前把 BRAM_OUT 重新填哨兵、計數器歸 0）。
7. 最後一行印 `PASS tb_core_stub` 或 `FAIL tb_core_stub (N mismatches)`，然後 `$finish`。

**要檢查的項目**：

| # | 檢查 | 期望 | 怎麼看 |
|---|---|---|---|
| 1 | BRAM_OUT 第 0–11 格 | 見下表 | done 之後讀 mem_out |
| 2 | BRAM_OUT 第 12–16383 格 | 全部還是 `DEADBEEF` | 沒有多寫 |
| 3 | 每一趟 gray 收到的前 16384 筆 | 依序等於 0,1,2,…,16383 | 在 tb 裡看 `dut.u_gray.in_valid`／`dut.u_gray.in_rgb`（階層名字，所以實例名一定要叫 u_gray） |
| 4 | gray 的 in_valid 總數 | 33026（＝2×16513） | 同上 |
| 5 | hist 的 in_valid 總數 | 16384（只在第一趟） | `dut.u_hist.in_valid` |
| 6 | binarize 的 in_valid 總數 | 16384（只在第二趟） | `dut.u_bin.in_valid` |
| 7 | done 的寬度 | 剛好 1 拍 | 數 done＝1 的拍數＝1 |
| 8 | cycles | 33,050～33,250 | done 之後讀 `cycles`（一種 core 實作配這組假站實測 33,155；兩次 start 都一樣） |

**BRAM_OUT 期望值**（t＝0，因為假 otsu 的 t 固定 0）：

| 格 | 期望 | 由來 |
|---|---|---|
| 0 | `00000003` | n_lab |
| 1 | `00000002` | n_pair |
| 2 | `00000000` | t |
| 3 | `00000000` | 保留 |
| 4 | `00000064` | 第 1 號面積＝100＋0 |
| 5 | `01020304` | 第 1 號 bbox：位址 0 → 1,2,3,4 |
| 6 | `00000065` | 第 2 號面積＝101 |
| 7 | `02030405` | 第 2 號 bbox |
| 8 | `00000066` | 第 3 號面積 |
| 9 | `03040506` | 第 3 號 bbox |
| 10 | `0001000A` | 第 0 筆等價對：(1, 10) |
| 11 | `0002000B` | 第 1 筆：(2, 11) |
| 12 | `DEADBEEF` | 不能寫 |

**如果你犯了 §4-5 的「位址多存一拍」**，會看到（可以拿來對照）：

| 格 | 錯的值 |
|---|---|
| 4 | `00001063`（位址變成 4095 → 面積 100＋4095） |
| 6 | `00000064`（拿到第 1 號） |
| 8 | `00000065` |
| 10 | `10001009`（位址變成 4095） |
| 11 | `0001000A`（拿到第 0 筆） |

**真正的驗收是整顆 IP**：所有真站都好了以後，在 I1 卡跑 `tb_ip`（6 張圖 BRAM_OUT 全對）。你這張卡完成的標準是 §8。

---

## 7. 指令（從 repo 根目錄照抄）

```bash
mkdir -p build

# 只編 core（檢查語法、接線、port 名）——用假站
iverilog -g2012 -o build/tb_core_stub tb/stubs/stubs.v rtl/core.v tb/tb_core_stub.v
vvp -n build/tb_core_stub

# 所有真站都寫好以後：整顆 IP（tb_ip 是 H8 寫的；測資先跑 python tb/gen_ip_data.py）
iverilog -g2012 -o build/tb_ip rtl/gray_stage.v rtl/win3x3.v rtl/gauss_stage.v rtl/hist_stage.v \
    rtl/otsu_stage.v rtl/binarize_stage.v rtl/ccl_stage.v rtl/core.v rtl/count_ip.v tb/tb_ip.v
vvp -n build/tb_ip +IMG=coins
```

⚠️ 編假站時**不要**同時編任何真的 `rtl/*_stage.v`（包括 `rtl/otsu_stage.v`；同名 module 會重複定義報錯）。

---

## 8. 驗收（全部做到就完成，截圖貼在 issue）

| # | 測試 | 期望 |
|---|---|---|
| 1 | §7 第一組指令 | 編譯沒有 error；最後一行 `PASS tb_core_stub` |
| 2 | 故意把 st_addr 改成「先存一拍再送」再跑 | `FAIL`，且第 4、6、8、10、11 格的錯值和 §6-2 的「錯的值」表一樣（證明 tb 有在比、你也懂這個坑）。改回來 |
| 3 | 故意把 gray 的 in_valid 接成 rd_on（不延遲）再跑 | `FAIL`（檢查 #3 抓到）。改回來 |
| 4 | 故意拿掉第二趟的 gauss start 再跑 | `FAIL` 或 timeout（不能 PASS）。改回來 |
| 5 | 所有真站都 PASS 自己的 tb 之後（I1） | `tb_ip` 6 張圖 `PASS tb_ip <圖>`；`+IMG=coins +IMG2=edge` 兩行都 PASS |
| 6 | coins 的 CYCLES（tb_ip 會印） | 約 **33,400＋otsu 的拍數**（你們 H4 寫的版本；H4 的 tb_otsu 會印 `start→done = N cycles`）。容許 ±500；不知道 otsu 拍數時，寬範圍 33,500～44,000 都算量級對。CYCLES 因各站實作而異，不是固定值 |

完成後 commit `rtl/core.v`、`tb/stubs/stubs.v`、`tb/tb_core_stub.v`。

---

## 9. 常見坑

1. **寫回讀位址多存一拍**（§4-5）。最常見、最難看出來。
2. **gray 的 in_valid 用 rd_on 而不是延遲 1 拍的版本** → 每格都拿到「下一格」的位址的資料，gray 全錯。
3. **第二趟忘了給 gauss start** → gauss 內部計數接著第一趟數，第二趟輸出錯位／不輸出，ccl 永遠不 done。
4. **hist／binarize 的 in_valid 沒用 pass 分開** → 第二趟 hist 又收（雖然合約說多的忽略，但不要依賴）、第一趟 binarize／ccl 被灌資料。
5. **每趟只餵 16384 筆，忘了補推 129 筆** → gauss 只吐 16255 筆，hist 永遠收不滿 → 卡死。
6. **rd_cnt 只開 14 bit** → 數不到 16512，永遠停不了或提早停。
7. **wb_total 在 13 bit 裡算** → `2·n_lab` 溢位，dots 圖（n_lab＝1024）寫錯長度。
8. **第 3 格沒寫** → tb 讀到哨兵 `DEADBEEF`，FAIL。
9. **done 比最後一筆 out_we 早** → tb_core_stub 可能讀到少一格。
10. **cycles 在 done 後還在數** → PS 讀到的數字跟著時間變大。
11. **編假站時同時編了真站** → `module gray_stage already declared`。
12. 不要用 `initial` 給暫存器初值代替 reset：板子上 reset 才是可靠的。

---

## 10. Q&A 可能被問

- 為什麼要讀 BRAM_IN 兩次，不把第一趟的高斯結果存起來？（存要 16 KB 的 BRAM；重算只多花 16513 拍，而且 gray／gauss 硬體本來就在，不用多做）
- 為什麼一趟要餵 16513 筆而不是 16384？最後 129 筆是什麼？
- BRAM 是同步讀，你怎麼讓 gray 的 in_valid 和資料對齊？
- 寫回時讀 ccl 的表為什麼位址要用組合邏輯直接給？如果多存一拍會發生什麼？
- gray 和 gauss 只有一份，兩趟怎麼共用？第二趟的資料為什麼不會跑進 hist？
- CYCLES 大約多少？分別花在哪幾段？哪一段可以再優化？

---

## 冷測試前補充（12-23，和上文衝突時以這節為準）

1. **ip_in／ip_out／ip_cfg 的正式來源是 T01**：`golden/gen_testdata.py` 寫好後會連同其他站一起產生（含 coins_inv）。上文的 `tb/gen_ip_data.py` 只是 **T01 還沒好時的暫代**：可以照抄來用，但**不要 commit**；T01 完成後以 gen_testdata 產的為準（兩者內容逐位元組相同）。run.sh 不會呼叫 gen_ip_data.py。
2. **檔案不存在就新建**；`build/` 用 `mkdir -p build`。
3. **結果行格式（統一）**：`PASS tb_x <圖名>`；失敗 `FAIL tb_x <圖名> (<原因>)`，原因＝`N mismatches`／`read error`／`timeout`。vvp 在 `$finish` 後自己多印一行是正常的。
4. **commit**：只 commit 自己卡的 rtl 與 tb（stubs 可以一起 commit，放 `tb/stubs/`），不要 commit `build/`、`tb/data/`。訊息「H?: 做了什麼」。repo 照組長公布的，沒特別說就在 main 上 commit 後 push。

5. **假 gauss 的計數器要 16 位元**（上文 §6-1 若寫 15 位元，改成 `reg [15:0] n`）：兩趟共 33026 筆會超過 32767，15 位元會繞回 0，導致驗收 #4（拿掉第二趟 gauss_start）誤判 PASS。
6. **ccl 的 n_lab／n_pair**：從 ccl done 那一拍起就有效、之後保持不變。你要在 done 那拍直接用，或多等一拍再用都可以（多一拍只差 1 個 cycle，CYCLES 範圍容得下）。
7. **n_lab 最多 4096**（ccl 的上限，超過就 ovf），所以 `st_addr` 12 位元夠用；§4-5 提到的 14 位元是 wb_total 的寬度，不是 label 數上限。
8. 寫回多加一級輸出暫存器可以（讀位址仍要組合邏輯直接送）；done 和最後一筆 out_we 同拍或晚一拍都可以。
