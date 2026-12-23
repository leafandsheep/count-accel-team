# H3 交接規格：rtl/hist_stage.v（直方圖＋亮度總和）

> 給接手的同學（和你的 AI）。看完這份應該不用再問就能寫完、自己驗收。卡住就在 H3 的 issue 底下留言。
> 難度 ★★（2 天）。要會寫 Verilog 的暫存器、記憶體陣列、`always @(posedge clk)`；「讀改寫衝突」和「轉送」本文從頭講。
> 你要交 2 個檔：`rtl/hist_stage.v`、`tb/tb_hist.v`。

---

## 0. 這張卡在系統裡做什麼

**一句話**：高斯後的亮度值一個一個流進來，hist_stage 數「每種亮度（0–255）各出現幾次」存成 256 格的表，同時把所有亮度加總成 S_total；收滿 16384 個後通知 Otsu 來讀表。

**系統全貌**（你在第 ③ 站）：

```
照片 128×128（PS 寫進 BRAM_IN）
 → ① gray 灰階 → ② gauss 高斯模糊 → ③ hist 直方圖 → ④ Otsu 算門檻 t
 → 第二趟：重讀 BRAM_IN 重算 ①② → ⑤ binarize 二值化 → ⑥ CCL 連通標記
 → 寫回 BRAM_OUT → PS 合併等價對＋面積過濾 → 印出數量＋畫框
```

hist 只在第一趟用。core 的順序：給你 `clr` → 等你回 `clr_done` → 第一趟送 16384 筆給你 → 等你的 `done` → 拿你的 done 當 Otsu 的 start → Otsu 用 `rd_addr`／`rd_data` 讀你的表、讀 `S_total`。

---

## 1. 你能動什麼、不能動什麼

| 檔案 | 你要不要動 |
|---|---|
| `rtl/hist_stage.v` | ✅ **你寫**（目前是空檔） |
| `tb/tb_hist.v` | ✅ **你寫**（目前是空檔） |
| `build/` | ✅ 編譯產物、臨時腳本放這裡，不 commit |
| `golden/` 裡的所有檔 | ⛔ 永遠不能改（演算法的標準答案） |
| `tb/data/` | ⛔ 不要手改、不 commit，它是程式產生的 |
| `rtl/otsu_stage.v` | ⛔ 不要改（H4 卡在寫；它會讀你的表） |
| 其他 `rtl/*.v`、`tb/*.v`、`docs/` | ⛔ 不要改（別人的） |
| module 名、port 名、位寬 | ⛔ 不能改（§3） |

---

## 2. 你的材料

### 2-1 測試資料

測試資料由 `golden/gen_testdata.py` 產生，放在 `tb/data/<圖名>/`。**6 張測試圖**：`black edge ushape dots coins coins_inv`（全黑／碰邊白塊／U 形／密集小點／硬幣照片／硬幣反相）。

你會用到的檔（每張圖一份，**一行一個值、十六進位大寫、沒有 0x、沒有空行**）：

| 檔名 | 內容 | 每行幾位 hex | 行數 | tb 裡怎麼宣告 |
|---|---|:-:|:-:|---|
| `hist_in.hex` | 高斯後的亮度，第 k 行＝第 k 筆輸入 | 2 | 16384 | `reg [7:0] img_in [0:16383]` |
| `hist_out.hex` | 第 v 行＝亮度 v 出現幾次（v＝0..255） | 4 | 256 | `reg [15:0] img_h [0:255]`（比的時候取 [14:0]） |
| `hist_out_S.hex` | S_total（所有亮度的總和） | 6 | 1 | `reg [23:0] img_S [0:0]`（比的時候取 [21:0]） |

**產生測試資料**（從 repo 根目錄）：

```
python3 golden/gen_testdata.py
ls tb/data/coins/      # 要看得到 hist_in.hex、hist_out.hex、hist_out_S.hex
```

⚠️ 如果 `gen_testdata.py` 還沒被別人寫完（跑完看不到上面的檔），**不用等**：把下面這段存成 `build/gen_tmp.py`，從 repo 根目錄 `python3 build/gen_tmp.py`。它只呼叫 golden 的函式，產出的檔和正式版**逐位元組相同**（已驗證）。不要 commit 它。

```python
# build/gen_tmp.py：T01 還沒好時用的臨時測資產生器（格式同正式版）。不要 commit。
import os, sys
sys.path.insert(0, "golden")
import numpy as np
from golden import pack_rgb, gray, window3x3, gauss, hist, otsu
from gen_testdata import make_images

def W(d, f, arr, n):
    with open(os.path.join(d, f), "w") as fp:
        for v in np.asarray(arr, dtype=object).flatten():
            fp.write(f"{int(v):0{n}X}\n")

imgs = make_images()
imgs["coins_inv"] = 255 - imgs["coins"]
for name, rgb in imgs.items():
    d = os.path.join("tb", "data", name)
    os.makedirs(d, exist_ok=True)
    gr = gray(pack_rgb(rgb))
    w, b = window3x3(gr)
    w18 = [[sum(int(w[i][j][k]) << (8 * (8 - k)) for k in range(9)) for j in range(128)] for i in range(128)]
    W(d, "win3x3_in.hex", gr, 2); W(d, "win3x3_out.hex", w18, 18); W(d, "win3x3_out_border.hex", b, 1)
    gs = gauss(gr)
    W(d, "gauss_in.hex", gr, 2); W(d, "gauss_out.hex", gs, 2)
    h, S = hist(gs)
    W(d, "hist_in.hex", gs, 2); W(d, "hist_out.hex", h, 4); W(d, "hist_out_S.hex", S, 6)
    W(d, "otsu_in.hex", h, 4); W(d, "otsu_in_S.hex", S, 6); W(d, "otsu_out.hex", otsu(h, S), 2)
    print(name, "done")
```

需要 Python 3＋numpy＋Pillow（`pip install numpy pillow`）。

**錨點（拿來確認資料對不對）**：`hist_out_S.hex` 換成十進位：

| 圖 | black | edge | ushape | dots | coins | coins_inv |
|---|---|---|---|---|---|---|
| S_total | 0 | 70053 | 2057984 | 1032573 | 771525 | 3385270 |

### 2-2 標準答案（golden.py，原文照抄）

```python
def hist(gs):
    """③ 直方圖（第一趟）
    輸入 gs     ：128×128，每格 0–255（gauss 的輸出）
    輸出 h      ：256 格，h[v] = 亮度等於 v 的格數，每格最大 16384（15 bit）
         S_total：所有格的亮度總和，最大 255×16384（22 bit），邊建直方圖邊累加
    回傳 (h, S_total)
    """
    S_total=0
    h = np.zeros(256,dtype=np.uint32)
    for i in range(128):
        for j in range(128):
            h[gs[i][j]]+=1
            S_total+=gs[i][j]

    return h,S_total
```

位寬：一格最多 16384＝2¹⁴（全圖同一亮度），14 bit 只到 16383 差 1 → **15 bit**。S_total 最多 255×16384＝4,177,920 → **22 bit**。

---

## 3. 介面（照 `docs/02_合約_最終port.md`，一字不差）

```verilog
module hist_stage (
    input  wire        clk,
    input  wire        rst,
    input  wire        clr,
    output reg         clr_done,
    input  wire        in_valid,
    input  wire [7:0]  in_g,
    output reg         done,
    output reg  [21:0] S_total,
    input  wire [7:0]  rd_addr,
    output wire [14:0] rd_data
);
```

output 宣告成 `reg` 或 `wire` 都可以，**名字、方向、位寬不能改**。

| port | 意思 | 哪一拍有效 |
|---|---|---|
| clk | 單一時脈 | — |
| rst | **同步、高態** reset：clr_done、done 歸 0，計數歸 0 | — |
| clr | 1 拍脈衝：清 256 格＋S_total＋所有內部計數 | 只有 1 拍為 1 |
| clr_done | 1 拍脈衝：清完了，下一拍起可以收輸入 | 只有 1 拍為 1 |
| in_valid | 1＝這拍 in_g 是一筆有效輸入 | 每拍看 |
| in_g | 亮度 0–255 | in_valid＝1 那拍 |
| done | 1 拍脈衝：第 16384 筆已經**寫進表**了 | 只有 1 拍為 1 |
| S_total | 已收樣本的亮度總和 | **done 那拍起**一定是最終值，維持到下次 clr |
| rd_addr | 讀表位址（Otsu 給） | 只在 done 之後才會被使用 |
| rd_data | 表第 rd_addr 格的值 | **位址給出的下一拍**（同步讀） |

---

## 4. 時序規則

### 4-1 全組共同約定

- `rst` 同步高態；`clr`／`clr_done`／`done`＝1 拍脈衝。
- 串流**只有 valid、沒有 ready、不會停**：你**每拍都要能收一筆**，不能叫上游等。上游可能有空拍（in_valid＝0）。
- 記憶體用 `reg [14:0] mem [0:255]` 寫，要寫成**同步讀**（位址這拍給、資料下一拍才出來）。這樣綜合器才會推成 BRAM。
- 延遲（最後一筆進來到 done 隔幾拍、清表要幾拍）**你自己決定**，別人只看脈衝。

### 4-2 核心問題：同步讀的「讀改寫」衝突

每來一筆亮度 v，要做 `mem[v] = mem[v] + 1`。但同步讀的記憶體一拍做不完：

| 拍 | 做什麼 |
|---|---|
| 第 1 拍 | 給讀位址 v |
| 第 2 拍 | 讀出值才出來 → 加 1 → 寫回 mem[v] |

輸入每拍都可能來一筆，所以這兩步要**管線化**：第 2 筆的「讀」和第 1 筆的「寫」同一拍發生。**如果連續兩筆是同一個值，第 2 筆讀到的是還沒寫回的舊值。**

**沒有轉送時的錯誤例子**（連續兩筆都是 5，mem[5] 原本是 0）：

| 拍 | 輸入 | 讀口 | 讀出（上一拍給的位址） | 寫口 | mem[5] 拍末 |
|:-:|:-:|---|---|---|:-:|
| c0 | 5（第 1 筆） | 讀 mem[5] | — | — | 0 |
| c1 | 5（第 2 筆） | 讀 mem[5]（**這拍還是 0**，寫入要拍末才生效） | 0 | mem[5] ← 0＋1 | 1 |
| c2 | — | — | **0（舊值！）** | mem[5] ← 0＋1 | **1** ❌ 應為 2 |

連續 3 筆同值也只會得到 1。

**解法：轉送（forwarding）**：記住「最後一次寫入的 (位址, 值)」。算新值時，如果這筆要改的位址＝最後一次寫入的位址，就**用記住的值取代讀出值**。

| 拍 | 輸入 | 讀出 | 最後一次寫入 | 實際用的舊值 | 寫口 | mem[5] |
|:-:|:-:|:-:|---|:-:|---|:-:|
| c0 | 5 | — | 無 | — | — | 0 |
| c1 | 5 | 0 | 無 | 0 | mem[5] ← 1 | 1 |
| c2 | — | 0（舊） | (5, 1) | **1**（轉送） | mem[5] ← 2 | **2** ✓ |

- 為什麼記「最後一次寫入」就夠：那筆永遠是該格最新的值；中間夾空拍也一樣成立（空拍時記錄不動）。
- 不同值（a, b）不衝突；**a, 空拍, a** 也不衝突（第 2 個 a 讀的時候第 1 個已經寫進去了），但用「最後一次寫入」比對會一起處理掉，不必特別區分。
- ⚠️ 如果你的管線更長（例如 讀→加 1→寫 三級），**相隔 2 筆的同值（a, b, a）也會衝突**，兩級都要轉送。建議用上面的兩級寫法：讀一拍、下一拍算＋寫。
- coins 的 hist_in.hex 裡「相鄰兩筆相同」有 8464 處（模糊後的影像大片同值），所以沒轉送的話照片測資一定 FAIL。

S_total 不用記憶體，就是一個 22 bit 暫存器，每收一筆加 in_g，沒有衝突問題。

### 4-3 clr（清表）

- 收到 clr：S_total、樣本計數、寫入計數、轉送記錄全部歸 0，**256 格表也要清成 0**。
- 記憶體一拍只能寫一格 → 建議**用 256 拍逐格寫 0**（位址 0→255），掃完發 clr_done 一拍。
- 做法自訂（也可以用別的方式，例如每格附「這輪有沒有寫過」的旗標），**只要 clr_done 之後讀到的表是乾淨的**。
- clr_done 之前來的輸入：**一律丟掉**（core 不會這樣做，tb 不測）。
- clr_done 的**下一拍**起要能收輸入。
- 為什麼一定要清：記憶體不能用 rst 清；不清的話第二張照片會疊在第一張上面。

逐拍（256 拍掃描的做法；拍數是你自訂的，參考值 clr 後第 257 拍出 clr_done）：

| 拍 | clr | 你在做什麼 | clr_done |
|:-:|:-:|---|:-:|
| 0 | 1 | 收到 clr，計數／S_total 歸 0 | 0 |
| 1 | 0 | mem[0] ← 0 | 0 |
| 2 | 0 | mem[1] ← 0 | 0 |
| … | | | |
| 256 | 0 | mem[255] ← 0 | 0 |
| 257 | 0 | 清完 | **1** |
| 258 起 | | 可以收輸入 | 0 |

### 4-4 done 與多餘輸入

- 只收**前 16384 筆**；第 16385 筆起**忽略**（不寫表、不加 S_total），直到下一次 clr。（樣本計數要數到 16384 → **15 bit**。）
- done 的條件：**第 16384 筆已經寫進表**（不是「收到」），然後脈衝**一次**。
- done 只能出現一次：之後再來多少輸入都不能再發 done。
- 從 done 那拍起：S_total 是最終值；rd_addr 給位址，下一拍 rd_data 就是該格的最終值。

逐拍（兩級管線的做法；延遲自訂）：

| 拍 | in_valid | 第幾筆 | 讀口 | 寫口 | done |
|:-:|:-:|:-:|---|---|:-:|
| c | 1 | 第 16384 筆（值 v） | 讀 mem[v] | 寫第 16383 筆 | 0 |
| c+1 | 1 | 第 16385 筆 → **忽略** | （rd_addr） | 寫 mem[v]（第 16384 筆） | 0 |
| c+2 | 0 | | | | **1** |
| c+3 | 0 | | rd_addr＝0 | | 0 |
| c+4 | 0 | | rd_addr＝1 | | 0（rd_data＝h[0]） |

### 4-5 讀表埠（給 Otsu）

- rd_addr → rd_data **下一拍**（同步讀）。每拍都可以換位址，連續讀 256 拍讀完整張表。
- 只在 done 之後才會被讀。收輸入期間 rd_data 是什麼都可以 → **讀口可以和「收輸入的讀」共用**（有輸入要處理時讀 in_g 那格、沒有時讀 rd_addr 那格）。也可以不共用，自由。
- Otsu 在 done 之後才讀；什麼時候開始、每格隔幾拍、同一格讀幾次，由 H4 的設計決定（可能每拍都換位址），你的讀口每拍都要能正確回應。S_total 要從 done 起一直維持到下次 clr。

---

## 5. 遇到 X 就做 Y（直接照做，不用問）

| 情況 | 決定 |
|---|---|
| rst 時表要不要清 | 不用（記憶體不能 reset）。core 每趟前一定會 clr；tb 也要先 clr 再送 |
| rst 時輸出值 | clr_done＝0、done＝0、S_total＝0；rd_data 什麼都可以 |
| 清表期間來輸入 | 丟掉 |
| 清表期間又來 clr | 重新從位址 0 開始清（或繼續清完都可以），最後只發一次 clr_done |
| 收輸入中途來 clr | 全部重來（停止收、開始清） |
| 第 16385 筆起的輸入 | 忽略，表和 S_total 不變，不再發 done |
| 輸入不滿 16384 筆 | 不發 done（core 一定送滿；tb 會因 timeout FAIL） |
| done 之後到下一次 clr 之間 | 表和 S_total 保持不變，rd_addr 隨時可讀 |
| done 延遲幾拍、清表幾拍 | 自由決定，不影響別人 |
| 一格會不會溢位 | 不會：15 bit 最大 32767 ≥ 16384 |
| 用不用乘法 | 不用 |
| 能不能用 256 個暫存器代替記憶體（就不用轉送） | 不行：合約要求表是同步讀記憶體（推 BRAM），而且 256×15 個 FF 加 256 選 1 的大 mux 很浪費 |

---

## 6. testbench 要求

| 項目 | 規定 |
|---|---|
| 檔名／module 名 | `tb/tb_hist.v` → `module tb_hist` |
| 時脈 | `always #5 clk = ~clk;`（週期 10 ns） |
| 讀圖名 | SystemVerilog `string img;` ＋ `$value$plusargs("IMG=%s", img)`；沒給預設 `coins` |
| 讀 GAPS | `$value$plusargs("GAPS=%d", gaps)`；沒給＝0。GAPS＝1 時每一趟送資料都隨機約 25% 的拍 in_valid＝0（固定 seed 的 `$random(seed)`） |
| 讀檔 | `hist_in.hex`、`hist_out.hex`、`hist_out_S.hex`（路徑 `{"tb/data/", img, "/hist_in.hex"}`） |
| 讀檔失敗檢查 | 檢查 `img_S[0]` 和 `img_h[]` 有沒有 X（`(^x) === 1'bx`）→ 有就 FAIL、印「答案檔沒讀到」。理由：檔名錯時 $readmemh 只警告、陣列全 X，用 `!=` 比 X 會假 PASS |
| 比較運算子 | 一律 `!==`／`===` |

**同一個模擬裡依序跑 3 趟**（每趟：clr → 等 clr_done → 送 16384 筆 → 等 done → 讀 256 格比對＋比 S_total）：

| 趟 | 送什麼 | 期望值從哪來 | 證明什麼 |
|---|---|---|---|
| 1 | 照片：`hist_in.hex` | `hist_out.hex`、`hist_out_S.hex` | 基本功能 |
| 2 | **對抗序列**（tb 自己產生，見下表），送完 16384 筆後**緊接著不停**再送 300 筆值＝1 的多餘輸入 | **tb 自己算**：迴圈 `exp_h[seq[k]]++`、`exp_S += seq[k]`，只算前 16384 筆 | 轉送、多餘輸入被忽略 |
| 3 | 再送一次照片 | 同第 1 趟 | **clr 真的有清**（沒清的話會是兩趟疊加） |

對抗序列（共 16384 筆，照這個切）：

| k 範圍 | 值 | 測什麼 |
|---|---|---|
| 0–2999 | 全部 200 | 連續同值（最典型的衝突） |
| 3000–5999 | k 奇數 10、偶數 11（a,b,a,b） | 相隔 2 筆同值 |
| 6000–8999 | 依 k%3 輪流 5,6,7 | 相隔 3 筆同值 |
| 9000–10999 | 每兩筆換一次：0,0,255,255,… | 同值連 2 筆後換 |
| 11000–12999 | 77,77,77,99 循環 | 連 3 筆同值 |
| 13000–16383 | `$random(seed) & 8'h07`（0–7 亂數） | 隨機碰撞 |

**比對細節**：

- 讀表：`rd_addr = k;` 等一個上升緣後讀 `rd_data`，和 `exp_h[k][14:0]` 比；k＝0..255。讀的時候 in_valid＝0。
- S_total：和期望值 [21:0] 比。
- 每一趟另外檢查：這一趟 done 恰好出現 1 次、clr_done 恰好出現 1 次（多了算 mismatch）。
- 印出每趟資訊（除錯用）：清表幾拍、最後一筆到 done 幾拍、該趟錯幾筆。
- 前 5 筆不符印：趟別、格號、期望、實際。
- ⚠️ 第 2 趟的多餘輸入送完時 done 可能**早就閃過了**，所以不能事後才 `while (!done)` 等（會卡到 timeout）。做法：另寫一個 `always @(posedge clk)` 計數器數 done 脈衝（clr_done 同理），每趟開始前記下目前次數，送完資料後等「次數比開始時多 1」，再多等 5 拍確認沒有第 2 次。
- 建議 3 趟都用這個計數器方式等 done（寫法統一，也順便完成上一條「恰好 1 次」的檢查）。
- timeout 防卡死：`#50_000_000;`（50 ms）印 `FAIL tb_hist <img> (timeout)` 並 `$finish`。
- 最後一行：`PASS tb_hist coins` 或 `FAIL tb_hist coins (N mismatches)`（3 趟錯誤數加總）；GAPS 模式圖名後加 ` (GAPS)`。印完 `$finish`。

送資料示意（≤10 行，不是完整 tb）：

```verilog
for (k = 0; k < 16384; k = k + 1) begin
    while (gaps && ($random(seed) & 3) == 0) begin in_valid = 0; @(posedge clk); #1; end
    in_valid = 1; in_g = seq[k];
    @(posedge clk); #1;
end
in_valid = 0;
```

（在上升緣後 `#1` 再改輸入，避免和 DUT 搶同一瞬間。）

---

## 7. 指令（從 repo 根目錄，照抄）

```
mkdir -p build
python3 golden/gen_testdata.py          # 或 T01 還沒好時：python3 build/gen_tmp.py

iverilog -g2012 -o build/tb_hist rtl/hist_stage.v tb/tb_hist.v
vvp -n build/tb_hist +IMG=coins
vvp -n build/tb_hist +IMG=coins +GAPS=1

# 6 張圖 × 有無 GAPS
for i in black edge ushape dots coins coins_inv; do for g in 0 1; do
  vvp -n build/tb_hist +IMG=$i +GAPS=$g | grep -E "^(PASS|FAIL)"; done; done
```

`tb/run.sh`（T02 卡）寫好後也可以 `tb/run.sh hist`。

---

## 8. 驗收（全部做到就完成，截圖貼在 issue）

| # | 做什麼 | 期望 |
|---|---|---|
| 1 | iverilog 編譯 | 沒有 error |
| 2 | 6 張圖 | 6 行 `PASS tb_hist <圖>` |
| 3 | 6 張圖 `+GAPS=1` | 6 行 `PASS tb_hist <圖> (GAPS)` |
| 4 | 刻意弄壞 1：暫時拿掉轉送（直接用讀出值） | 6 張圖都 FAIL（每張圖都有大量相鄰同值，black 更是全部同值）；改回來 |
| 5 | 刻意弄壞 2：暫時讓 clr 不清表（只清計數） | 第 3 趟 FAIL；改回來 |
| 6 | 刻意弄壞 3：暫時拿掉「只收 16384 筆」的限制 | 第 2 趟 FAIL（h[1] 多 300）；改回來 |
| 7 | `vvp -n build/tb_hist +IMG=nothing` | 印「答案檔沒讀到」、FAIL（**不能 PASS**） |
| 8 | 全部改回後再跑 #2、#3 | 全 PASS，commit 2 個檔 |
| 9 | H4 卡的 `rtl/otsu_stage.v` 和 `tb/tb_hist_otsu.v` 都存在時 | `iverilog -g2012 -o build/tb_hist_otsu rtl/hist_stage.v rtl/otsu_stage.v tb/tb_hist_otsu.v` 後 6 張圖 PASS（證明你的表能被 Otsu 正確讀；還沒有就跳過，在 issue 註明） |

---

## 9. 常見坑

| 坑 | 症狀 | 解法 |
|---|---|---|
| 沒轉送 | 照片 FAIL，h 某些格偏小 | §4-2 |
| 讀用非同步（`assign q = mem[a]`） | 模擬可能 PASS，但違反合約、綜合不成 BRAM | 讀寫在 `always @(posedge clk)` 裡 |
| 轉送比對的是「上一拍的輸入」而不是「最後一次寫入」 | 只有 GAPS＝1 才 FAIL | 比對最後一次**寫入**的位址，空拍時保持 |
| 樣本計數 14 bit | 16384 數不到，done 永遠不來 → timeout | 15 bit |
| done 在「收到」第 16384 筆就發 | Otsu 讀到最後一格少 1 | 等它寫入後才發 |
| done 用位準不是脈衝 | Otsu 被重複啟動 | 只亮 1 拍 |
| 多餘輸入還在加 S_total | 第 2 趟 S_total 錯 | 收滿後全部忽略 |
| clr 沒清轉送記錄 | 新一趟第 1 筆剛好和上一趟最後一筆同格 → 錯 | clr 時轉送記錄也作廢 |
| tb 用 `reg` 存圖名、用 `!=` 比 | 假 PASS | `string`、`!==` |
| tb 讀表時 in_valid 還是 1 | 讀到被改中的值 | 讀之前 in_valid＝0 |

---

## 10. Q&A 可能被問（助教依 commit 出題）

- **為什麼連續同值會算錯？畫拍子表說明。** 同步讀晚一拍，第 2 筆的讀和第 1 筆的寫同一拍，讀到舊值（§4-2 表）。
- **轉送怎麼做？為什麼記「最後一次寫入」就夠？** 那筆永遠是該格最新值；位址相同就用它取代讀出值，空拍也成立。
- **為什麼不用 256 個暫存器就好？** 合約規定同步讀記憶體推 BRAM；暫存器版要 3840 個 FF 加 256 選 1 mux，資源和時序都差。
- **一格為什麼 15 bit？S_total 為什麼 22 bit？** 16384＝2¹⁴ 要 15 bit；255×16384＝4,177,920 < 2²²。
- **clr 為什麼要另外一個訊號，不能用 rst？** 記憶體內容不能被 rst 清；每趟開始前要逐格清，要花 256 拍，所以有 clr／clr_done 握手。
- **done 為什麼要等「寫入」而不是「收到」？** Otsu 收到 done 下一拍就讀表，最後一筆還沒寫進去就會讀到少 1 的值。

---

## 冷測試後補充（12-23，和上文衝突時以這節為準）

- **檔案不存在就新建**（上文說「目前是空檔」，你的 repo 裡可能根本沒有）；`build/` 用 `mkdir -p build`。
- **故意改壞的驗收**：有 git 就改完用 `git checkout <檔>` 還原；沒有 git 就先 `cp` 備份到 `build/`，改壞測完再 `cp` 回來，最後用 `cmp` 確認和備份相同。
- **結果行格式（統一）**：`PASS tb_x <圖名>`；失敗 `FAIL tb_x <圖名> (<原因>)`，原因＝`N mismatches`／`read error`／`timeout`；`+GAPS=1` 時圖名後加 ` (GAPS)`。vvp 在 `$finish` 後自己多印一行是正常的。亂數 seed 自由（固定一個，如 12345）。
- **commit**：只 commit 自己卡的 rtl 與 tb，不要 commit `build/`、`tb/data/`。訊息「H?: 做了什麼」。repo 照組長公布的，沒特別說就在 main 上 commit 後 push。
- **驗收「clr 不清表」那項**：模擬裡記憶體一開始是 X，所以拿掉清表後**三趟都會 FAIL**（不只第 3 趟）。只要有 FAIL 就算這項通過。
- **名字對不上不是錯**：你的讀表口叫 `rd_addr`／`rd_data`，Otsu 那邊叫 `h_addr`／`h_data`，由 core 把它們接起來（`.rd_addr(h_addr), .rd_data(h_data)`）。你照本規格 §3 的名字即可。
- `rtl/otsu_stage.v` 和 `tb/tb_hist_otsu.v` 都是 H4 卡寫的；你的 repo 裡還沒有就跳過那項，在 issue 註明「等 H4」。
