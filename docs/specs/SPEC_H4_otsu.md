# H4 交接規格：rtl/otsu_stage.v ＋ tb/tb_otsu.v、tb/tb_hist_otsu.v（Otsu 門檻站）

> 給接手的同學（和你的 AI）。整份讀完就能從零寫到驗收，不需要再問任何人。卡住就在 H4 的 issue 底下留言。
> 難度 ★★（2～3 天）。沒有難接的線；難在**位寬要算對**、**大乘法在 100 MHz 下要拆**。要會寫 Verilog 的 FSM、計數器、乘法。
> **工作量：1 個 module**（`otsu_stage`，約 100–200 行；可以另外寫 1 個小的輔助 module，放在同一個檔裡）＋ 2 支 tb。不用接別人的模組。
> 你要交 3 個檔：`rtl/otsu_stage.v`、`tb/tb_otsu.v`、`tb/tb_hist_otsu.v`。
> **架構由你決定**（§4）。助教 QA 會問「你為什麼這樣設計」，所以每個設計決定都要能自己說出理由。

---

## 0. 這張卡在系統裡做什麼

**一句話**：Otsu 讀 hist 做好的 256 格直方圖，自動找出一個亮度門檻 t，讓「≤ t 的一群」和「> t 的一群」分得最開；第二趟 binarize 就用 t 把每格變成 0／1。

**系統全貌**（你在第 ④ 站）：

```
照片 128×128（PS 寫進 BRAM_IN）
 → ① gray 灰階 → ② gauss 高斯模糊 → ③ hist 直方圖 → ④ Otsu 算門檻 t（你）
 → 第二趟：重讀 BRAM_IN 重算 ①② → ⑤ binarize 二值化 → ⑥ CCL 連通標記
 → 寫回 BRAM_OUT → PS 合併等價對＋面積過濾 → 印出數量＋畫框
```

接法（core 負責接，你只要照 port 合約）：hist 的 `done`（1 拍脈衝）之後 core 給你 `start`；你用 `h_addr` 去讀 hist 的表（接 hist 的 `rd_addr`），讀出值從 hist 的 `rd_data` 回到你的 `h_data`；hist 的 `S_total` 接你的 `S_total`。你的 `t` 接 binarize 的 `t`，core 在你 `done` 之後才開始第二趟。

---

## 1. 你能動什麼、不能動什麼

| 檔案 | 你要不要動 |
|---|---|
| `rtl/otsu_stage.v` | ✅ **你寫**（目前是空殼或不存在） |
| `tb/tb_otsu.v` | ✅ **你寫** |
| `tb/tb_hist_otsu.v` | ✅ **你新增** |
| `build/` | ✅ 編譯產物、臨時腳本放這裡，不 commit |
| `rtl/hist_stage.v` | ⛔ 不要改（H3 卡的） |
| `golden/` 裡的所有檔 | ⛔ 永遠不能改 |
| `tb/data/` | ⛔ 不要手改、不 commit |
| 其他 `rtl/*.v`、`tb/*.v`、`docs/` | ⛔ 不要改 |
| module 名、port 名、方向、位寬 | ⛔ 不能改（§3） |

---

## 2. 你的材料

### 2-1 測試資料

由 `golden/gen_testdata.py` 產生，放在 `tb/data/<圖名>/`。**6 張測試圖**：`black edge ushape dots coins coins_inv`（全黑／碰邊白塊／U 形／密集小點／硬幣照片／硬幣反相）。

| 檔名 | 內容 | 每行幾位 hex | 行數 | tb 裡怎麼宣告 |
|---|---|:-:|:-:|---|
| `otsu_in.hex` | 直方圖，第 v 行＝亮度 v 的格數 | 4 | 256 | `reg [15:0] mem [0:255]`（給 DUT 時取 [14:0]） |
| `otsu_in_S.hex` | S_total | 6 | 1 | `reg [23:0] s_in [0:0]`（取 [21:0]） |
| `otsu_out.hex` | 標準答案 t | 2 | 1 | `reg [7:0] t_exp [0:0]` |
| `hist_in.hex` | （tb_hist_otsu 用）高斯後亮度串流 | 2 | 16384 | `reg [7:0] img_in [0:16383]` |

一行一個值、十六進位大寫、沒有 0x、沒有空行。

**錨點（golden 實跑）**：

| 圖 | black | edge | ushape | dots | coins | coins_inv |
|---|---|---|---|---|---|---|
| S_total（十進位） | 0 | 70053 | 2057984 | 1032573 | 771525 | 3385270 |
| otsu_in_S.hex | `000000` | `0111A5` | `1F6700` | `0FC17D` | `0BC5C5` | `33A7B6` |
| t（十進位） | 0 | 63 | 111 | 47 | 81 | 171 |
| otsu_out.hex | `00` | `3F` | `6F` | `2F` | `51` | `AB` |

**產生測試資料**（從 repo 根目錄）：

```
python3 golden/gen_testdata.py
ls tb/data/coins/      # 要看得到 otsu_in.hex、otsu_in_S.hex、otsu_out.hex、hist_in.hex
```

⚠️ 如果 `gen_testdata.py` 還沒被別人寫完（跑完看不到上面的檔），**不用等**：把下面這段存成 `build/gen_tmp.py`，從 repo 根目錄 `python3 build/gen_tmp.py`。產出的檔和正式版**逐位元組相同**（已驗證）。不要 commit 它。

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

### 2-2 標準答案（golden.py，原文照抄）

```python
W_total = 128*128

def otsu(h, S_total):
    """④ Otsu
    輸入 h      ：256 格直方圖
         S_total：亮度總和
    輸出 t      ：門檻 0–255（亮度 ≤ t 算一群，> t 算另一群）
    規則：
      t 從 0 掃到 255，ω₀ += h[t]，S₀ += t × h[t]
      ω₁ = N − ω₀，S₁ = S_total − S₀
      D = ω₀S₁ − ω₁S₀；新分子 = D²，新分母 = ω₀ω₁
      新分子 × 舊分母 > 舊分子 × 新分母 才換（平手留舊的）
      ω₀ 或 ω₁ 為 0 也照常算（此時分子分母都是 0，比較結果必為 false，自然不換）
    初始值：舊分子 = 0，舊分母 = 1，t = 0
    """
    max_up = int(0)
    max_down = int(1)
    t = 0
    S0=int(0)
    W0=int(0)
    
    for i in range(256):
        S0+=i*int(h[i])
        W0+=int(h[i])
        S1 = int(S_total)-S0
        W1 = W_total - W0

        D = (W0*S1-W1*S0)
        if(D*D*max_down>max_up*W1*W0):
            max_up = D*D
            max_down = W1*W0
            t = i
        
        
    return t
```

你的硬體要對**每一組輸入**都和這段算出一模一樣的 t（逐位元，不是「差不多」）。

### 2-3 這條公式在算什麼（硬體寫法的根據）

**它要最大化什麼**：Otsu 要找讓「兩群平均亮度差」加權後最大的 t，也就是最大化 ω₀ω₁(μ₁−μ₀)²。代 μ₀＝S₀/ω₀、μ₁＝S₁/ω₁ 整理：

```
ω₀ω₁(μ₁−μ₀)² = ω₀ω₁ (S₁/ω₁ − S₀/ω₀)² = (ω₀S₁ − ω₁S₀)² / (ω₀ω₁) = D² / (ω₀ω₁)
```

**為什麼用交叉相乘、不用除法**：每個 i 的分數是 D²／(ω₀ω₁)。「新分數 > 舊分數」就是

```
D²_新 / den_新  >  max_up / max_down
⇔  D²_新 × max_down  >  max_up × den_新        （兩個分母都 ≥ 0，不等號方向不變）
```

- 硬體除法器要很多拍或一大塊組合電路；
- 除法有捨入，結果可能和 golden 差一格；交叉相乘全是整數、**完全精確**，和 golden 逐位元一樣。

**平手規則：嚴格 `>`**（平手留舊的）。改成 `>=` 會怎樣：平手的 i（同一個分數一路延續）會被換掉；更嚴重的是最後 ω₁＝0 的那些 i，兩邊都是 0，`0 >= 0` 為真 → **t 永遠被換成 255**。驗收 #6 就是在抓這個。

**初始值：舊分子＝0、舊分母＝1、t＝0**，為什麼：
- 舊分母若是 0，左邊＝新分子×0＝0，永遠不會 > 右邊 → 從來不換，t 永遠是 0。設 1 讓**第一個非 0 的候選一定換得進去**（右邊＝0×新分母＝0）。
- 舊分子＝0、t＝0 → 全圖只有一種亮度（black 圖、合成組 A）時每個 i 都是 0>0 為假，答案就是初值 0。

**手算練習（合成組 B）**：直方圖只有兩格：h[10]＝8192、h[200]＝8192；S_total＝10×8192＋200×8192＝1,720,320。

| i | W0 | S0 | W1 | S1 | D＝W0·S1−W1·S0 | 新分母 W0·W1 | 左＝D²×舊分母 | 右＝舊分子×新分母 | 換？ | t |
|:-:|---|---|---|---|---|---|---|---|:-:|:-:|
| 0..9 | 0 | 0 | 16384 | 1720320 | 0 | 0 | 0 | 0 | 否（0>0 為假） | 0 |
| 10 | 8192 | 81920 | 8192 | 1638400 | 12750684160 | 67108864 | 162579946548074905600×1 | 0×67108864＝0 | **是** | 10 |
| 11..199 | 同上 | 同上 | 同上 | 同上 | 同上 | 同上 | D²×67108864 | D²×67108864 | 否（**平手留舊**） | 10 |
| 200..255 | 16384 | 1720320 | 0 | 0 | 0 | 0 | 0 | 舊分子×0＝0 | 否 | 10 |

答案 t＝10（golden 也是 10）。寫成 `>=` 則 t＝255。

### 2-4 位寬（N＝16384，一定要自己推得出來，QA 必問）

**各量的上界**：

| 量 | 上界 | 最少位寬 | 推法 |
|---|---|:-:|---|
| i | 255 | 8 | |
| h[i]、W0、W1 | 16384＝2¹⁴ | **15** | 2¹⁴ 本身要 15 bit（14 bit 最多 16383） |
| S0、S1、S_total | 255×16384＝4,177,920 < 2²² | **22** | |
| i×h[i] | 255×16384 < 2²² | 22 | 8 bit × 15 bit |
| W0·S1、W1·S0 | 2¹⁴×255×2¹⁴ < 2³⁶ | **36** | 只看各自上界 |
| D＝W0·S1−W1·S0 | 只看上式：−2³⁶ < D < 2³⁶ | 37（有號）；\|D\| 36 | 兩個 36 bit 相減可能為負 → 多 1 個符號位 |
| 新分母 W0·W1 | W0＋W1＝16384 → 最大在 W0＝W1＝8192：2²⁶ | **27** | 2²⁶ 本身要 27 bit |
| 新分子 D² | < 2⁷² | 72 | 36 bit 平方 |
| 交叉相乘兩邊 | < 2⁷² × 2²⁷ ＝ 2⁹⁹ | 99 | 72 bit × 27 bit |

**更緊的上界（用數學性質）**：D＝ω₀ω₁(μ₁−μ₀)，μ₁ 是「> i 那群」的平均、μ₀ 是「≤ i 那群」的平均，所以 **D ≥ 0**，而且 D ≤ ω₀ω₁×255 ≤ 2²⁶×255 < 2³⁴ → D² < 2⁶⁸ → 交叉相乘 < 2⁶⁸⁺²⁷＝2⁹⁵。實測 6 張圖＋§6 的合成組：D 最大 17,112,760,320（34 bit，出現在合成組 C）、從來沒有負的；交叉相乘最大 94 bit。

**你要選哪一套**：自己決定。
- 用保守的（D 有號 37 bit、\|D\| 36 bit、交叉相乘 99 bit 以上）：不依賴數學性質，多花一點硬體。
- 用緊的（D 當成無號 34 bit、95 bit）：硬體小，但你要能在 QA 解釋「為什麼 D 不會是負的」。
- 位寬**開大沒關係，開小就錯**。分母開 30 bit、乘積開 102 bit 之類「多留幾位」都可以。
- ⚠️ **位寬要用推的，不能靠測試**：有些位寬不夠的寫法（例如 W0 只開 14 bit、分母只開 26 bit）在這幾組測資上剛好不會出錯，但遇到別的照片就會錯。

**Verilog 乘法位寬規則（最容易默默算錯的地方）**：`a * b` 的結果位寬＝「這個運算式裡（含等號左邊）最寬的那個」，**不是** a、b 位寬相加。
- `p <= a * b;`，p 夠寬（例如 72 bit）→ 乘法在 72 bit 算，正確。
- `if (a*b > c*d)`：比較式兩邊只會被擴到「a、b、c、d 裡最寬的」位寬 → **乘積被截掉，比較結果錯**（實測：a 是 36 bit 全 1 時，`(a*a) > {1'b0,a}` 算出 0）。
- 做法：**每個乘積先存進夠寬的 reg（或宣告夠寬的 wire）再比較**。

---

## 3. 介面（照 `docs/02_合約_最終port.md`，一字不差）

```verilog
module otsu_stage (
    input  wire        clk,
    input  wire        rst,
    input  wire        start,
    output reg  [7:0]  h_addr,
    input  wire [14:0] h_data,
    input  wire [21:0] S_total,
    output reg  [7:0]  t,
    output reg         done
);
```

`output reg` 或 `output wire` 你自己選，**名字、方向、位寬不能動**——core 是照這個接線的。

| port | 方向 | 位寬 | 意思 | 哪一拍有效 |
|---|---|:-:|---|---|
| clk | in | 1 | 唯一時脈 | |
| rst | in | 1 | **同步、高態**重置：回閒置、`done`＝0、`t`＝0 | |
| start | in | 1 | **1 拍脈衝**：開始算一次 | 只在閒置時理會；算到一半又來就忽略（core 不會這樣送） |
| h_addr | out | 8 | 要讀直方圖第幾格 | 任何時候都可以給任何值 |
| h_data | in | 15 | 該格的值 | **h_addr 給出的下一拍**才是那格（同步讀，晚一拍） |
| S_total | in | 22 | 亮度總和 | start 那拍起到 done 都保持不變（hist 保證） |
| t | out | 8 | 門檻 | **done 那拍起**是答案，**保持不變直到下一次 start**；start 到 done 之間的值隨便 |
| done | out | 1 | **1 拍脈衝**：算完 | 每次 start 之後剛好一次 |

**直方圖的表**：在 start 到 done 之間不會變。你要讀哪幾格、照什麼順序、同一格讀幾次，都隨你；每拍給一個位址，下一拍拿到那格。

---

## 4. 設計自由與限制（這節決定你的架構）

### 4-1 你可以自己決定的

| 項目 | 規定 |
|---|---|
| 整體架構 | 自由。最直覺的是「FSM 一次處理一個 i，每個 i 花固定 N 拍」；也可以把不同 i 的計算錯開做管線，或其他你想得到的做法 |
| 每個 i 花幾拍 | 自由，只要總拍數守 §4-2 |
| 乘法怎麼拆 | 自由，但要守 §4-3 的時序原則 |
| 位寬 | ≥ §2-4 的下限即可 |
| D 用有號還是取絕對值／當無號 | 自由（§2-4），QA 要能解釋 |
| 狀態編碼、暫存器名 | 自由 |
| 輔助 module | 可以寫 1 個小的（例如管線乘法器），**放在 `rtl/otsu_stage.v` 同一個檔的檔尾**，這樣編譯時別人只要給這一個檔 |
| start 到 done 之間 t 的值 | 隨便 |

設計時要注意的一個相依性：**第 i 格的比較要用到「第 i−1 格比完之後」可能更新過的舊分子／舊分母**。你的架構要保證比較時用的是更新後的值。

### 4-2 延遲預算：start → done ≤ 10,000 拍

- start 那拍算第 0 拍，done 必須在**第 10,000 拍以內**為 1。
- 為什麼：整顆 IP 兩趟掃描加寫回大約 33,400 拍（coins）；Otsu 限 1 萬拍內，總時間才不會被它拖垮。
- 換算：256 個 i，如果每個 i 花 N 拍，大約 256×N＋幾拍 ≤ 10,000 → **N ≤ 39** 就一定夠。
- 拍數**不需要固定**、不需要剛好某個數，下游（core、tb）只等 done。

### 4-3 時序提示（Zynq-7020、100 MHz，一拍 10 ns）

模擬（iverilog）不管時序，什麼寫法都會 PASS；但上板前 Vivado 會檢查每條「暫存器 → 組合邏輯 → 暫存器」的路徑能不能在 10 ns 內走完。寫的時候就照下面原則，S2 卡才不會卡在你這站：

1. **寬乘法一拍做完很可能時序不過**。FPGA 的乘法器是 DSP48 方塊，一顆大約 25×18 bit。D²（約 36×36）、交叉相乘（約 72×27～72×30）一顆放不下，Vivado 會用好幾顆串接，一拍內訊號走不完。
   - 原則：**讓乘法跨好幾拍**。常見兩種方向（怎麼做你決定）：
     - 在乘法輸出後面接幾級暫存器（管線），讓 Vivado 把暫存器吸進 DSP 內部；FSM 等足夠的拍數再取結果。等待期間乘法器的輸入要保持不變。
     - 自己把運算元切成幾段，分幾拍算部分乘積再移位相加。
   - 如果做管線暫存器：DSP 內部的管線暫存器形式固定，**加了 reset 或 enable 可能吸不進去**，你可以考慮不加（要能解釋為什麼不加也算得對）。
2. **兩個乘法不要串在同一拍**：例如「相減得 D → 平方 → 再乘舊分母」全塞在一拍，路徑一定太長。中間結果先存暫存器。
3. **記憶體讀出值先存一拍再拿去算**：hist 的表是 BRAM，讀出（clock-to-out）本身就慢；「h_data → i×h 乘法 → 22 bit 加法」放在同一拍會很緊。把 h_data 先存進暫存器，下一拍再用。
4. 小乘法（i×h[i] 是 8×15）通常沒問題。

這些在這張卡**不會被模擬驗收抓到**（驗收只看功能），但 QA 可能問「你的乘法在 100 MHz 跑得動嗎？為什麼？」。

---

## 5. 遇到 X 就做 Y（直接照做，不用問）

| 情況 | 決定 |
|---|---|
| tb 的記憶體模型怎麼寫 | 每個上升緣都 `h_data <= mem[h_addr][14:0];`（無條件、每拍都讀），＝同步讀晚一拍，和 hist_stage 的讀埠一樣 |
| S_total 什麼時候給 | tb 在讀檔後、start 之前就設好，整段不動 |
| start 怎麼給 | rst 放掉後隔 1 拍以上，給 1 拍 start（上升緣後 `#1` 拉 1，下一個上升緣後 `#1` 拉 0） |
| 等 done | `while (!done) @(posedge clk);`；done 那拍讀 t。**不可以用固定拍數**（例如 `repeat(N)`）代替等 done |
| 一個模擬裡跑多組 | 要：等 done 後換 mem 內容和 S_total，再給一次 start，**中間不 reset**。每次 start 要重新初始化（這正是 tb 要驗的） |
| 拍數 | PASS／FAIL 看 t；拍數印出來給人看，超過 10,000 算錯（§6-1） |
| 算到一半又收到 start | 忽略（core 不會這樣送，tb 也不測） |
| tb_hist_otsu 裡 Otsu 的 start | 直接接 hist 的 done（都是 1 拍脈衝） |
| tb_hist_otsu 要不要另外比 hist 的表 | 不用，那是 tb_hist 的事；這支只比最後的 t |
| H3（hist_stage.v）還沒寫好 | tb_hist_otsu 先寫好（空殼時 iverilog 會報找不到 module hist_stage，正常）；等 H3 交了再跑驗收 #9、#10，issue 裡註明。可以自己寫一個暫代的假 hist 測 tb 邏輯，但**不要 commit 假 hist** |
| 要不要加進 tb/run.sh | 不用（T02 的對照表只有 tb_otsu）；tb_hist_otsu 手動跑 |
| 想加 port | 不行，port 凍結 |
| 可合成限制 | rtl 裡不能有 `initial`、`#延遲`、`$display`；只用 Verilog-2001 語法（tb 可以用 SystemVerilog） |

---

## 6. testbench 要求

### 6-1 tb/tb_otsu.v

| 項目 | 規定 |
|---|---|
| module 名 | `tb_otsu`，檔頭 `` `timescale 1ns/1ps `` |
| 時脈 | `always #5 clk = ~clk;`（10 ns） |
| 讀圖名 | SystemVerilog `string img;` ＋ `$value$plusargs("IMG=%s", img)`；沒給預設 `coins` |
| 讀檔 | `otsu_in.hex` → mem、`otsu_in_S.hex` → s_in、`otsu_out.hex` → t_exp |
| 讀檔失敗 | `t_exp[0]` 或 `s_in[0]` 或 mem 任一格含 X（`(^x) === 1'bx`）→ 印「答案檔沒讀到」、`FAIL tb_otsu <img> (read error)` |
| 記憶體模型 | 見 §5 第一列 |
| rst | 拉至少 3 拍再放，**整個模擬只 reset 這一次** |
| 第 1 組：照片 | S_total＝s_in[0][21:0]；給 start；**等 done**；`t !== t_exp[0]` 算 1 個 mismatch |
| 第 2～5 組：合成直方圖 | 同一個模擬裡**不 reset** 接著跑下表 4 組（mem 先 256 格全清 0、填入下表的格、S_total 由 tb 用迴圈 `Σ v×h[v]` 算），每組給一次 start、等 done、比 t |
| 拍數 | 每組印 `start→done = N cycles`（量法見下方示意）；**N > 10000 算 1 個 mismatch** |
| done 寬度 | 每組數 done＝1 的拍數，≠ 1 算 1 個 mismatch |
| t 保持 | 每組 done 之後再等 20 拍（這段不給 start），t 和 done 那拍的值不同就算 1 個 mismatch |
| 印錯 | 每組不符印：組名、期望 t、實際 t（只有 5 組，全印即可） |
| timeout | 另一個 `initial`：`#10_000_000;`（100 萬拍，5 組最多 5 萬拍）印 `FAIL tb_otsu <img> (timeout)` 並 `$finish` |
| 最後一行 | 全對：`PASS tb_otsu <img>`；否則 `FAIL tb_otsu <img> (N mismatches)`。印完 `$finish` |

合成直方圖（期望值已用 golden 實跑驗證；總格數都是 16384）：

| 組 | 直方圖（其他格全 0） | S_total | 期望 t | 測什麼 |
|---|---|---|:-:|---|
| A | h[128]＝16384 | 2097152 | 0 | 單一亮度：分子分母一路是 0，從不換 → 留初值 0 |
| B | h[10]＝8192、h[200]＝8192 | 1720320 | 10 | **平手留舊**（i＝11..199 全部平手），手算見 §2-3 |
| C | h[0]＝8192、h[255]＝8192 | 2088960 | 0 | 數字最大的情況（D 達 34 bit 的上限附近），看會不會出 X 或溢位怪值 |
| E | h[20]＝4000、h[100]＝8000、h[240]＝4384 | 1932160 | 100 | 三群，答案在中間；乘積或 D 被截掉時常是這組錯（實測幾種截法 t 會變成 20） |

（只有 A、B、C、E 四組，沒有 D，是編號跳號不是漏了；連照片共 5 組、印 5 次 cycles。）

量拍數示意（只示意這幾行）：

```verilog
integer cyc = 0, t0 = 0;
always @(posedge clk) begin
    cyc <= cyc + 1;
    if (start) t0 <= cyc;                                        // start 被取樣的上升緣
    if (done)  $display("  start→done = %0d cycles", cyc - t0);
end
```

### 6-2 tb/tb_hist_otsu.v（hist_stage 直接接 otsu_stage）

**目的**：證明兩個模組的介面（同步讀晚一拍、done→start、S_total）真的接得起來，不只是各自對 golden。

hist_stage 的完整 port（H3 卡照這個寫；用**具名連接**）：

```verilog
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
```

| 項目 | 規定 |
|---|---|
| module 名 | `tb_hist_otsu` |
| 例化 | `hist_stage` 一顆、`otsu_stage` 一顆 |
| 接線 | `.rd_addr(h_addr), .rd_data(h_data)`；hist.`S_total` → otsu.`S_total`；hist.`done` → otsu.`start` |
| 讀檔 | `hist_in.hex`（16384 筆）、`otsu_out.hex`（答案 t） |
| 流程 | rst → 給 hist 1 拍 `clr` → 等 `clr_done` → 送 16384 筆 hist_in（`+GAPS=1` 時隨機約 25% 空拍，空拍的 in_g 塞亂數）→ in_valid＝0 → 等 hist done → 等 otsu done → 比 t |
| GAPS | `$value$plusargs("GAPS=%d", gaps)`，沒給就 0；亂數用固定 seed（例如 12345） |
| 讀檔失敗 | t_exp 或 img_in 含 X → `FAIL tb_hist_otsu <img> (read error)` |
| timeout | `#10_000_000;` 印 `FAIL tb_hist_otsu <img> (timeout)` |
| 印拍數 | hist done → otsu done 幾拍（除錯用） |
| 最後一行 | `PASS tb_hist_otsu <img>` 或 `FAIL tb_hist_otsu <img> (1 mismatches)`；GAPS 模式圖名後加 ` (GAPS)`。印完 `$finish` |

名字對不上不是錯：hist 那邊叫 `rd_addr`／`rd_data`，你這邊叫 `h_addr`／`h_data`。

### 6-3 兩支 tb 共同

- 讀圖名一定用 `string`：`reg [8*32-1:0]` 會在 "coins" 前面補 0 字元 → 路徑壞掉 → $readmemh 開不到檔、陣列全 X → 如果用 `!=` 比，X 比 X 結果是 X（不是 1）→ **假 PASS**。
- 比較一律 `!==`／`===`。
- 改輸入在上升緣後 `#1`，不要在上升緣同一瞬間用 `=` 改（會和 DUT 搶）。
- **tb 不能假設 otsu 花幾拍**：一律等 done。

---

## 7. 指令（從 repo 根目錄，照抄）

```
mkdir -p build
python3 golden/gen_testdata.py          # 或 T01 還沒好時：python3 build/gen_tmp.py

# 只檢查 rtl 是 Verilog-2001 且沒語法錯
iverilog -g2001 -Wall -o build/chk_otsu rtl/otsu_stage.v

iverilog -g2012 -o build/tb_otsu rtl/otsu_stage.v tb/tb_otsu.v
for i in black edge ushape dots coins coins_inv; do vvp -n build/tb_otsu +IMG=$i | grep -E "cycles|^(PASS|FAIL)"; done

# H3 交了以後：
iverilog -g2012 -o build/tb_hist_otsu rtl/hist_stage.v rtl/otsu_stage.v tb/tb_hist_otsu.v
for i in black edge ushape dots coins coins_inv; do for g in 0 1; do
  vvp -n build/tb_hist_otsu +IMG=$i +GAPS=$g | grep -E "^(PASS|FAIL)"; done; done
```

`tb/run.sh`（T02 卡）寫好後也可以 `tb/run.sh otsu`。
安裝：Mac `brew install icarus-verilog`；Windows 用 WSL（Ubuntu）`sudo apt install iverilog`。看波形：tb 裡加 `$dumpfile("build/otsu.vcd"); $dumpvars(0, tb_otsu);`，用 GTKWave 開。

---

## 8. 驗收（全部做到就完成，截圖貼在 issue）

| # | 做什麼 | 期望 |
|---|---|---|
| 1 | `iverilog -g2001 -Wall -o build/chk_otsu rtl/otsu_stage.v` | 沒有 error |
| 2 | 編譯 tb_otsu | 沒有 error |
| 3 | tb_otsu × 6 張圖 | 6 行 `PASS tb_otsu <圖>` |
| 4 | 確認 5 組都有跑、守預算 | 每張圖的輸出裡看得到 5 次 `start→done = N cycles`（照片＋A、B、C、E），**每個 N ≤ 10000** |
| 5 | `vvp -n build/tb_otsu +IMG=nothing` | 印「答案檔沒讀到」、FAIL（**不能 PASS**） |
| 6 | 刻意弄壞 1：暫時把你 RTL 裡「新分數 > 舊分數」那個比較改成 `>=` | 6 張圖全部 FAIL，A／B／C／E 都印出實際 t＝255。改回來 |
| 7 | 刻意弄壞 2：暫時把舊分母的初值從 1 改成 0 | t 永遠是 0 → edge、ushape、dots、coins、coins_inv FAIL（black 的答案本來就是 0，所以 black 的照片組對、但 B、E 組錯，整體仍 FAIL）。改回來 |
| 8 | 刻意弄壞 3：暫時讓 done 晚 50 拍才發（拍數已接近 10,000 的話改晚 5 拍） | 6 張圖仍然全 PASS（證明 tb 沒假設拍數）。改回來 |
| 9 | （H3 交了以後）tb_hist_otsu × 6 張圖 | 6 行 PASS |
| 10 | （H3 交了以後）tb_hist_otsu × 6 張圖 `+GAPS=1` | 6 行 PASS (GAPS) |
| 11 | rtl 檔裡沒有 `initial`、`#`、`$display` | `grep -nE "initial|#|\\$display" rtl/otsu_stage.v` 沒結果 |
| 12 | 全部改回後再跑 #3 | 全 PASS；commit `rtl/otsu_stage.v`、`tb/tb_otsu.v`、`tb/tb_hist_otsu.v` |
| 13 | 口頭：對組員講一次你的 otsu_stage.v（架構、每個 i 幾拍、乘法怎麼拆、位寬、為什麼 `>`） | 能回答 §10 全部問題 |

---

## 9. 常見坑

| 坑 | 症狀 | 解法 |
|---|---|---|
| 比較式裡直接寫乘法 `if (a*b > c*d)` | 乘積被截在運算元最寬的位寬，t 錯（實測多半是 E 組和照片錯） | 每個乘積先存進夠寬的 reg／wire 再比（§2-4） |
| 位寬只開到「測資剛好過」 | 這 6 張圖＋4 組 PASS，換一張照片就錯 | 照 §2-4 用推的，QA 也會問 |
| 讀表沒等一拍：位址這拍給、這拍就用 h_data | 每格拿到上一格的值，t 錯 | 同步讀：給位址的**下一拍**才有資料 |
| 用了上一個 i 還沒更新完的舊分子／舊分母 | 平手或接近的情況 t 錯 | 比較前確定第 i−1 格的更新已經生效（§4-1） |
| 管線乘法器：輸入在等待期間變了 | 乘積是錯的組合 | 輸入在等結果那幾拍保持不變，或確認你的管線對得上 |
| `>` 寫成 `>=` | t＝255 | 嚴格大於（§2-3） |
| 舊分母初值 0 | t 永遠 0 | 初值 1 |
| start 沒重新初始化（W0、S0、舊分子分母、t） | 第 1 組對、第 2 組起錯 | 每次 start 都把累加量和初值重設 |
| done 拉了好幾拍 | core 被重複觸發；tb 的 done 寬度檢查抓到 | 1 拍脈衝 |
| done 之後 t 又被改 | binarize 第二趟用到錯的 t；tb 的「t 保持」檢查抓到 | t 只在 start 之後才能動 |
| tb 用固定拍數等（`repeat(...)`） | RTL 一改拍數就 FAIL 或讀到中間值 | 一律 `while (!done) @(posedge clk);` |
| 記憶體模型寫成 `assign h_data = mem[h_addr]`（沒延遲） | RTL 可能剛好也 PASS，但沒測到「晚一拍」的介面，接真 hist 就錯 | 用 `always @(posedge clk) h_data <= ...` |
| 記憶體模型只在某些拍讀 | t 錯 | 每拍無條件讀 |
| S_total 在 start 之後才設，或中途改 | t 錯或 X | start 前設好、整段不動 |
| `otsu_in.hex` 用 15 bit 陣列讀 | 4 位 hex＝16 bit，$readmemh 會警告 | 陣列開 16 bit，給 DUT 時取 [14:0] |
| 合成組沒把 mem 清 0 | 上一組的值殘留 → t 錯 | 每組先 256 格清 0 |
| 合成組的 S_total 手打錯 | t 錯 | tb 用迴圈 Σ v×h[v] 算 |
| 等 done 用 `@(posedge done)` | done 是 1 拍脈衝，時機不對會錯過 | `while (!done) @(posedge clk);` |
| tb_hist_otsu 沒先 clr | hist 表是 X → t 是 X → FAIL | 先 clr 等 clr_done |
| 輔助 module 另外開一個 .v 檔 | 別人只給 `rtl/otsu_stage.v` 編譯時找不到 | 放在 otsu_stage.v 檔尾 |
| 驗收 #6～#8 改完忘了改回 | 全組的 otsu 壞掉 | commit 前 `git diff rtl/otsu_stage.v` 看清楚只剩你要的改動 |

---

## 10. Q&A 可能被問（助教依你的 commit 出題，答案在你自己的設計裡）

- **為什麼用交叉相乘、不用除法？** 分母為什麼可以乘過去而不等號不變號？（§2-3）
- **你的架構是什麼？每個 i 花幾拍、總共幾拍？為什麼這樣選？** 在 10,000 拍的預算裡你用掉多少？如果要更快，你會怎麼改？代價是什麼？
- **你的乘法怎麼處理 100 MHz？** 哪幾個乘法最寬、各幾 bit × 幾 bit？你在哪裡加了暫存器、為什麼？如果全部一拍做完會發生什麼？
- **（如果你有做管線暫存器）為什麼加／不加 reset、enable？不加會不會算錯？**
- **位寬怎麼推的？** W0 為什麼 15 bit 不是 14？分母為什麼至少 27 bit？你的交叉相乘開幾 bit？95 和 99（或你用的數字）差在哪？
- **D 你當有號還是無號？** 為什麼可以（或為什麼不敢）假設 D ≥ 0？
- **平手為什麼留舊的？改成 `>=` 會怎樣？** 為什麼結果剛好是 255？（驗收 #6）
- **初始值為什麼舊分母是 1 不是 0？** 舊分子 0、t 0 在 black 圖上產生什麼結果？（驗收 #7）
- **h_data 晚一拍，你的 FSM／管線怎麼對齊？** h_data 讀出後有沒有先存一拍？為什麼？
- **第 i 格的比較要用第 i−1 格更新後的舊分子分母，你怎麼保證？**
- **你的 tb 怎麼證明不依賴拍數？怎麼證明 start 會重新初始化？怎麼證明 done 後 t 不變？**
- **合成組 A、B、C、E 各在測什麼？** 哪一組會抓到 `>=`？為什麼「測資全過」不代表位寬夠？

---

## 冷測試後補充（12-23 改版，和上文衝突時以這節為準）

- **本卡 12-23 改版**：從「讀懂現成的 otsu_stage.v＋寫 tb」改成「**自己寫 otsu_stage.v**＋寫 tb」。舊版的補充已併入上文；之後冷測試發現的補充寫在這裡。
- **檔案不存在就新建**；`build/` 用 `mkdir -p build`。
- **故意改壞的驗收**：檔案是你自己寫的，`git checkout <檔>` 會把還沒 commit 的進度一起丟掉 → **改壞前先 commit 一次，或 `cp` 備份到 `build/`**；測完改回，用 `git diff` 或 `cmp` 確認和備份相同。
- **結果行格式（統一）**：`PASS tb_x <圖名>`；失敗 `FAIL tb_x <圖名> (<原因>)`，原因＝`N mismatches`／`read error`／`timeout`；`+GAPS=1` 時圖名後加 ` (GAPS)`。vvp 在 `$finish` 後自己多印一行是正常的。亂數 seed 自由（固定一個，如 12345）。
- **commit**：只 commit 自己卡的 rtl 與 tb，不要 commit `build/`、`tb/data/`。訊息「H4: 做了什麼」。repo 照組長公布的，沒特別說就在 main 上 commit 後 push。
- **H7（core）不等你**：H7 用自己的假 otsu 開發，你的拍數多少都不影響它；整顆 IP 的 CYCLES 會等於「約 33,400＋你的 otsu 拍數」（coins）。
- **（冷測試 2）測資產不出來**：`golden/gen_testdata.py` 在 T01 完成前跑了不會報錯、也不產檔 → 直接用 §2-1 的 `build/gen_tmp.py` 備案（冷測試用它產出的 6 張錨點全對）。
- **（冷測試 2）hist 還沒寫好時**：`tb_hist_otsu` 要一顆 hist。暫代的假 hist 放 **`build/hist_tmp.v`**（不放 `rtl/`、不 commit），編譯時把 §7 指令裡的 `rtl/hist_stage.v` 換成 `build/hist_tmp.v`；H3 完成後換回真的再跑一次。
- **（冷測試 2）量拍數的寫法（避免競爭）**：用一個每拍加 1 的計數器 `cyc`；**在 tb 的主流程裡**，發 start 的那拍記 `t0 = cyc`，`@(posedge clk)` 等到 `done==1` 那拍記 `t1 = cyc`，拍數＝`t1 − t0`。不要在另一個 `always` 裡記 t0，會和主流程搶同一拍。超過 10,000 拍＝算 1 個 mismatch。
- **（冷測試 2）done 寬度**：從 start 那拍數到 done 之後 20 拍為止，`done==1` 的拍數要剛好 1；同一段 20 拍裡 t 不能變。
- **（冷測試 2）`tb_hist_otsu` 的拍數起點**＝hist 發 done 那拍，比 `tb_otsu` 的數字多 1 是正常的。
- **（冷測試 2）驗收 #6 補充**：改成 `>=` 後**照片組也會變 255**（black 也是），全部 6 張 FAIL 才對。
- **（冷測試 2）驗收 #7 補充**：max_down 初始 0 時，**只有 B、E（和非 black 的照片組）錯，A、C 仍對**——因為 A、C 的正確答案本來就是 0。
- **（冷測試 2）驗收 #8 做法**：在 done 前面多加一個「等 50 拍」的狀態（計數器數到 50 才發 done）。測完改回。
- **（冷測試 2）位址暫存器也算一拍**：`h_addr` 若是 `output reg`，你在第 k 拍寫入位址，位址第 k+1 拍才出去、h_data 第 k+2 拍才回來 → 等待要算兩拍（或用 `assign h_addr = i` 省一拍）。畫拍子表就看得出來。
- **（冷測試 2）iverilog 13 的 bug**：字串三元運算 `tag = gaps ? {img," (GAPS)"} : img;` 會讓 iverilog 當掉（assertion abort）→ 改成 `if (gaps) $display("PASS tb_x %0s (GAPS)", img); else $display("PASS tb_x %0s", img);` 兩行分開印。
- **（冷測試 2）參考**：冷測試照本規格寫出 92 行、每格 19 拍、總 4865 拍，全部驗收 PASS（約 1.5 小時）。你的拍數不必一樣。
