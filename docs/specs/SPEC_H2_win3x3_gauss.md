# H2 交接規格：rtl/win3x3.v＋rtl/gauss_stage.v（3×3 視窗＋高斯模糊）

> 給接手的同學（和你的 AI）。看完這份應該不用再問就能寫完、自己驗收。卡住就在 H2 的 issue 底下留言。
> 難度 ★★（2～3 天）。要會寫 Verilog 的暫存器、計數器、`always @(posedge clk)`；line buffer 的觀念本文從頭講。
> 你要交 4 個檔：`rtl/win3x3.v`、`rtl/gauss_stage.v`、`tb/tb_win3x3.v`、`tb/tb_gauss.v`。

---

## 0. 這張卡在系統裡做什麼

**一句話**：灰階像素一個一個流進來，win3x3 每收到一個就吐出「某一格和它周圍 8 格」共 9 個值（3×3 視窗）；gauss_stage 拿這 9 個值做加權平均（模糊），去掉雜訊。

**系統全貌**（你在第 ② 站）：

```
照片 128×128（PS 寫進 BRAM_IN）
 → ① gray 灰階 → ② gauss 高斯模糊（內含 win3x3）→ ③ hist 直方圖 → ④ Otsu 算門檻 t
 → 第二趟：重讀 BRAM_IN 重算 ①② → ⑤ binarize 二值化 → ⑥ CCL 連通標記
 → 寫回 BRAM_OUT → PS 合併等價對＋面積過濾 → 印出數量＋畫框
```

gauss 在兩趟都會用到（第一趟餵 hist、第二趟餵 binarize）。每一趟開始前，core 會給你一個 `start` 脈衝。

---

## 1. 你能動什麼、不能動什麼

| 檔案 | 你要不要動 |
|---|---|
| `rtl/win3x3.v` | ✅ **你寫**（目前是空檔） |
| `rtl/gauss_stage.v` | ✅ **你寫**（目前是空檔），裡面要 instantiate（例化）你的 win3x3 |
| `tb/tb_win3x3.v`、`tb/tb_gauss.v` | ✅ **你寫**（目前是空檔） |
| `build/` | ✅ 編譯產物、臨時腳本放這裡，不 commit |
| `golden/` 裡的所有檔 | ⛔ 永遠不能改（演算法的標準答案） |
| `tb/data/` | ⛔ 不要手改、不 commit，它是程式產生的 |
| 其他 `rtl/*.v`、`tb/*.v`、`docs/` | ⛔ 不要改（別人的） |
| module 名、port 名、位寬 | ⛔ 不能改（§3，core 會照這個名字接線） |

---

## 2. 你的材料

### 2-1 測試資料

測試資料由 `golden/gen_testdata.py` 產生，放在 `tb/data/<圖名>/`。**6 張測試圖**：`black edge ushape dots coins coins_inv`

| 圖 | 用途 |
|---|---|
| black | 全黑，所有值 0 |
| edge | 白塊碰到左右邊界（測邊界格） |
| ushape | U 形大物體 |
| dots | 2×2 小點、間距 4（亮暗變化很密） |
| coins | 真實照片（10 枚硬幣） |
| coins_inv | coins 黑白反過來 |

你會用到的檔（每張圖一份，**一行一個值、十六進位大寫、沒有 0x、沒有空行**）：

| 檔名 | 內容 | 每行幾位 hex | 行數 | tb 裡怎麼宣告 |
|---|---|:-:|:-:|---|
| `win3x3_in.hex` | 灰階 g，第 k 行＝第 k 格 | 2 | 16384 | `reg [7:0] din [0:16383]` |
| `win3x3_out.hex` | 第 p 格的 9 個值併成一個 72 bit 數 | 18 | 16384 | `reg [71:0] gold [0:16383]` |
| `win3x3_out_border.hex` | 第 p 格是不是最外一圈（1／0） | 1 | 16384 | `reg [0:0] goldb [0:16383]` |
| `gauss_in.hex` | 灰階 g（和 win3x3_in 一樣，故意各寫一份） | 2 | 16384 | `reg [7:0]` |
| `gauss_out.hex` | 高斯後的值 | 2 | 16384 | `reg [7:0]` |

**像素順序**：逐列、由左到右。第 k 格 ＝ 第 y 列第 x 欄，`y = k >> 7`、`x = k & 127`（k＝0..16383）。

**產生測試資料**（從 repo 根目錄）：

```
python3 golden/gen_testdata.py
ls tb/data/coins/      # 要看得到 win3x3_out.hex、gauss_out.hex
```

⚠️ 如果 `gen_testdata.py` 還沒被別人寫完（跑完 `tb/data/coins/` 不存在或沒有上面的檔），**不用等**：把下面這段存成 `build/gen_tmp.py`，從 repo 根目錄 `python3 build/gen_tmp.py`。它只呼叫 golden 的函式，產出的檔和正式版**逐位元組相同**（已驗證）。不要 commit 它。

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

需要 Python 3＋numpy＋Pillow（`pip install numpy pillow`）。約 3 秒跑完 6 張。

### 2-2 標準答案（golden.py，原文照抄）

```python
def window3x3(g):
    """②-0 3×3 視窗（對應 win3x3.v；給 tb_win3x3 當答案，gauss 也呼叫它）
    輸入 g：128×128，每格 0–255（gray 的輸出）
    輸出 w：128×128，每格 9 個值 = g[y−1..y+1][x−1..x+1]（直接查表，不模擬 line buffer）
    另輸出 border：128×128，最外一圈（x=0、x=127、y=0、y=127）為 1，其餘 0
    邊界位置：只保證中心格 = g[y][x] 與 border = 1；其餘 8 格填 0 佔位（硬體是殘值，tb 不比）
    內圈位置：9 格全保證，tb 全比
    回傳 (w, border)
    """
    border = np.zeros((128,128),dtype=np.uint32)
    a=np.zeros((128,128,9),dtype=np.uint32)
    for i in range(128):
        for j in range(128):
            if not (i==0 or j==0 or i==127 or j ==127):
                for x in range(3):
                    for y in range(3):
                        a[i][j][3*x+y]=g[i+x-1][j+y-1]
            else:
                a[i][j][4]=g[i][j]
                border[i][j]=1

    return a,border


def gauss(g):
    """② 高斯
    輸入 g ：128×128，每格 0–255（gray 的輸出）
    輸出 gs：128×128，每格 0–255
    9 格由 window3x3(g) 取得
    內圈：3×3 權重 [1 2 1; 2 4 2; 1 2 1]，九格加權和 >> 4（無條件捨去）
    邊界：最外一圈（x=0、x=127、y=0、y=127）不做加權，直接輸出原灰階值
    """
    a = np.zeros((128,128),dtype=np.uint32)
    w,border =window3x3(g)
    for i in range(128):
        for j in range(128):
            if border[i][j]==1 :
                a[i][j]=w[i][j][4] 
            else:
                a[i][j] = (w[i][j][0]+w[i][j][1]*2+w[i][j][2]*1+w[i][j][3]*2+w[i][j][4]*4+w[i][j][5]*2+w[i][j][6]*1+w[i][j][7]*2+w[i][j][8])>>4

    return a
```

⚠️ 讀 golden 的小陷阱：`window3x3` 裡迴圈變數 `x` 其實是**列的位移**、`y` 是**欄的位移**（名字取反了）。結論是：`w[i][j][3*dr+dc] = g[i+dr−1][j+dc−1]`，dr＝列位移 0..2（上→下），dc＝欄位移 0..2（左→右）。

`win3x3_out.hex` 怎麼來的（gen_testdata 裡的寫法）：9 個值依 `w[i][j][0]`…`w[i][j][8]` 的順序，**第 0 個放最高位**，每個 8 bit 接起來：

```python
v = 0
for k in range(9):
    v = (v << 8) | int(w[i][j][k])
```

### 2-3 抽格對照（coins，可以拿來手算驗證你懂了）

| 行號 p（從 0 算） | (y,x) | win3x3_out | border | gauss_out |
|---|---|---|:-:|:-:|
| 0 | (0,0) | `000000000C00000000` | 1 | `0C` |
| 129 | (1,1) | `0C0D0D0E0E0E0E0F10` | 0 | `0D` |
| 8256 | (64,64) | `2928292A2828282827` | 0 | `28` |

p＝129 驗算：9 個值 0C 0D 0D／0E 0E 0E／0E 0F 10 → 12＋2·13＋13＋2·14＋4·14＋2·14＋14＋2·15＋16 ＝ 223 → 223>>4 ＝ 13 ＝ `0D` ✓。
p＝0 是邊界：只有中間兩位 `0C` 有意義，其他 golden 填 0（你的硬體那幾位是什麼都可以）。

---

## 3. 介面（照 `docs/02_合約_最終port.md`，一字不差）

```verilog
module win3x3 (
    input  wire        clk,
    input  wire        rst,
    input  wire        start,
    input  wire        in_valid,
    input  wire [7:0]  in_g,
    output reg         out_valid,
    output reg  [71:0] out_win,
    output reg         out_border
);

module gauss_stage (
    input  wire        clk,
    input  wire        rst,
    input  wire        start,
    input  wire        in_valid,
    input  wire [7:0]  in_g,
    output reg         out_valid,
    output reg  [7:0]  out_g
);
```

output 宣告成 `reg` 或 `wire` 都可以（看你怎麼寫），**名字、方向、位寬不能改**。

| port | 意思 | 哪一拍有效 |
|---|---|---|
| clk | 單一時脈 | — |
| rst | **同步、高態** reset | rst＝1 的那拍上升緣起 out_valid 要是 0 |
| start | 1 拍脈衝：每趟開始前給一次。清掉「輸入計數」和所有 valid 管線 | 只有 1 拍為 1 |
| in_valid | 1＝這拍 in_g 是一筆有效輸入 | 每拍看 |
| in_g | 灰階 0–255 | in_valid＝1 那拍 |
| out_valid | 1＝這拍 out_win／out_g 是一筆有效輸出 | 每拍看 |
| out_win | 第 p 格的 3×3 視窗（位元排法見 §4-3） | out_valid＝1 那拍 |
| out_border | 1＝第 p 格在最外一圈 | out_valid＝1 那拍 |
| out_g | 第 p 格的高斯值 | out_valid＝1 那拍 |

gauss_stage 內部：例化 win3x3（輸入直接接過去），拿它的 out_win／out_border／out_valid 算出 out_g。gauss 不需要自己再數像素。

---

## 4. 時序規則

### 4-1 全組共同約定

- `rst` 同步高態；`start`／`done`＝1 拍脈衝。
- 串流**只有 valid、沒有 ready、不會停**：上游有資料就送，你不能叫它等。你**每拍都要能收一筆**。
- 上游可能有空拍（in_valid＝0 的拍），你要正確處理（§4-5）。
- 延遲（從收到輸入到吐出輸出隔幾拍）**你自己決定**，下游只看 out_valid。
- 記憶體如果用 `reg [W-1:0] mem [0:N-1]` 寫，要寫成**同步讀**（位址這拍給、資料下一拍才出來）。

### 4-2 補推規則（最重要，一定要懂）

要算第 p 格的視窗，需要它**右下角**那格 (y+1, x+1) 已經進來。右下角的編號是 p＋128＋1 ＝ **p＋129**。

所以：

| 規則 | 內容 |
|---|---|
| 上游每趟餵幾筆 | **16384＋129 ＝ 16513 筆**（後 129 筆內容任意，是用來把最後 129 格「推」出來的假資料） |
| 你什麼時候輸出第 p 格 | **收到第 k＝p＋129 筆輸入時**輸出第 p 格（可以晚幾拍，但「由第 k 筆觸發」） |
| 前 129 筆（k＝0..128） | 不輸出任何東西 |
| 第 129..16512 筆 | 每筆輸出一格，p＝k−129，**剛好 16384 筆** |
| 第 16513 筆起（多的） | **不輸出**，計數停住，直到下一次 start |
| 輸入計數位寬 | 要數到 16513 → **至少 15 bit**（14 bit 只到 16383） |

一張表看懂（k＝第幾筆輸入）：

| 第 k 筆輸入 | 它是哪格 (y,x) | 這筆觸發輸出哪格 p | p 的 (y,x) | border |
|---|---|---|---|:-:|
| 0..128 | (0,0)..(1,0) | 無 | — | — |
| 129 | (1,1) | 0 | (0,0) | 1 |
| 130 | (1,2) | 1 | (0,1) | 1 |
| 257 | (2,1) | 128 | (1,0) | 1 |
| 258 | (2,2) | 129 | (1,1) | **0**（第一個內圈格） |
| 16383 | (127,127) | 16254 | (126,126) | 0 |
| 16384 | 補推第 1 筆 | 16255 | (126,127) | 1 |
| 16512 | 補推最後一筆 | 16383 | (127,127) | 1 |
| ≥16513 | — | 無 | — | — |

### 4-3 out_win 的位元排法（＝golden `w[...][0..8]`，第 0 個在最高位）

| 位元 | golden 索引 | 位置 | 值（中心＝第 p 格，(y,x)） |
|---|:-:|---|---|
| [71:64] | 0 | 左上 | g[y−1][x−1] |
| [63:56] | 1 | 上 | g[y−1][x] |
| [55:48] | 2 | 右上 | g[y−1][x+1] |
| [47:40] | 3 | 左 | g[y][x−1] |
| [39:32] | 4 | **中** | g[y][x] |
| [31:24] | 5 | 右 | g[y][x+1] |
| [23:16] | 6 | 左下 | g[y+1][x−1] |
| [15:8] | 7 | 下 | g[y+1][x] |
| [7:0] | 8 | 右下 | g[y+1][x+1] |

就是 `win3x3_out.hex` 那 18 位從左到右每 2 位一個值。

### 4-4 line buffer：怎麼做出視窗（觀念）

**問題**：像素一次只來一個，但視窗要同時看到 3 列。上面兩列早就流過去了 → 要自己存起來。
**答案**：只要存「最近 2 列」（2×128 個 byte），不用存整張圖（16384 byte）。這就是 2 行 line buffer。

**直條觀念**（推薦用這個想）：

1. 第 k 筆輸入是 (y, x)。從 line buffer 第 x 格拿出「第 y−2 列、第 y−1 列在 x 欄」的兩個值，加上剛進來的 g[y][x]，就是**一條直條**：x 欄的 {y−2, y−1, y} 三個值。
2. 把這條直條推進一個「3 條直條」的移位暫存器（最新的在右邊）。三條直條＝x−2、x−1、x 欄 → 正好是一個 3×3 視窗，中心在 **(y−1, x−1)**。
3. (y−1, x−1) 的編號 ＝ k−128−1 ＝ **k−129**。這就是 129 的由來。
4. 同時把 line buffer 第 x 格改寫成 {舊的 y−1 列值, 新的 y 列值}（往上滾一列），給下一列用。

**兩種做法都可以（自由選，不影響別人）**：

| 做法 | 怎麼存 | 優點 | 注意 |
|---|---|---|---|
| A：長移位暫存器 | 259 個 byte 串成一條，每收一筆整條往後推一格 | 最好寫、不會有讀延遲問題 | 用 FF 約 2072 個（Zynq 有 10 萬個，沒問題） |
| B：2 列記憶體＋3 條直條 | `reg [15:0] lb [0:127]`（每格存上兩列），同步讀 | 省 FF，是業界標準寫法 | 同步讀晚一拍 → 要多一級管線等它 |

**做法 A 的位置對照**（設 s[0]＝剛收進來的第 k 筆、s[1]＝第 k−1 筆…s[258]＝第 k−258 筆）：

| 視窗位置 | 是第幾筆 | 取 |
|---|---|---|
| 右下／下／左下 | k、k−1、k−2 | s[0]、s[1]、s[2] |
| 右／中／左 | k−128、k−129、k−130 | s[128]、s[129]、s[130] |
| 右上／上／左上 | k−256、k−257、k−258 | s[256]、s[257]、s[258] |

**做法 B 的讀寫衝突**：寫 lb[x] 的同一拍，下一筆讀的是 lb[x+1]；同一格要隔 128 筆才再讀 → 不會撞，不用轉送。

**border 怎麼算**：用要輸出的 p 的座標（p＝k−129，`py = p>>7`、`px = p&127`），`border = (py==0)||(py==127)||(px==0)||(px==127)`。不要用輸入 k 的座標算。

**邊界格的殘值為什麼沒關係**：x＝0 那格的視窗左邊一條其實是上一列尾巴（繞回去）；y＝0 那列的上面是 line buffer 裡的舊資料（記憶體不能 reset）。這些都只會落在 border＝1 的格子的「非中心」位置，合約規定那裡不比 → **line buffer 不用清**。

### 4-5 有空拍時

- in_valid＝0 的拍：**什麼都不動**（計數不加、移位暫存器不推、line buffer 不寫、不輸出）。
- 輸出只在「有效輸入觸發」時出現。空拍不能產生輸出。
- 也就是「一切都以 in_valid 為節拍，不以 clk 為節拍」。

### 4-6 逐拍小例子（以延遲 2 拍為例；延遲是你自訂的，1 拍、3 拍都可以）

前面已收了 129 筆（k＝0..128），從第 129 筆開始，中間有一個空拍：

| 拍 | start | in_valid | 這拍輸入的 k | out_valid | 這拍輸出的 p | out_border |
|:-:|:-:|:-:|:-:|:-:|:-:|:-:|
| t | 0 | 1 | 129 | 0 | — | x |
| t+1 | 0 | 1 | 130 | 0 | — | x |
| t+2 | 0 | 0 | — | **1** | 0 | 1 |
| t+3 | 0 | 1 | 131 | **1** | 1 | 1 |
| t+4 | 0 | 0 | — | 0 | — | x |
| t+5 | 0 | 0 | — | **1** | 2 | 1 |

（x＝out_valid＝0 時，其他輸出是什麼都可以。）

一趟從頭：

| 拍 | 事件 |
|:-:|---|
| 0 | start＝1（這拍 in_valid 一定是 0，core 保證） |
| 1 起 | 上游送 16513 筆（可能夾空拍） |
| 收到第 129 筆後 L 拍 | 第一筆 out_valid（p＝0） |
| 收到第 16512 筆後 L 拍 | 最後一筆 out_valid（p＝16383） |
| 之後 | 再來的輸入一律不輸出，直到下一個 start |

### 4-7 gauss_stage

- 內圈：`out_g = (1·左上 + 2·上 + 1·右上 + 2·左 + 4·中 + 2·右 + 1·左下 + 2·下 + 1·右下) >> 4`（無條件捨去）。乘 2、乘 4 用左移就好，不用乘法器。
- 加權和最大 16×255＝4080 → 要 **12 bit**，結果取 `[11:4]`。
- border 格：`out_g = 中心值`（out_win[39:32]），不做加權。
- out_valid 跟著 win3x3 的 out_valid 走（可以再晚 1 拍，自訂）。gauss 也**剛好輸出 16384 筆**。

---

## 5. 遇到 X 就做 Y（直接照做，不用問）

| 情況 | 決定 |
|---|---|
| rst＝1 時輸出值 | out_valid＝0；out_win／out_g／out_border 是什麼都可以 |
| start 那拍 in_valid＝1 | 不會發生（core 保證 start 那拍不送）。你的設計可以直接丟掉那筆 |
| 一趟中途又來 start | 計數、valid 管線全部歸零，從頭開始算（line buffer 內容不用清） |
| line buffer 要不要 reset | 不用（殘值只出現在邊界格非中心位置，不比） |
| 邊界格 out_win 的 8 個非中心值 | 隨便，不用填 0。**中心 [39:32] 一定要對、out_border 一定要＝1** |
| 內圈格的 out_border | 一定要是 0 |
| 第 16513 筆之後還有輸入 | 不輸出、計數停住不要繞回 0（繞回會多吐輸出） |
| 輸入少於 16513 筆 | 就是少輸出（不用處理）；core 一定會送滿 |
| 延遲幾拍 | 自由決定（參考：win3x3 2 拍、gauss 3 拍），不影響別人 |
| 要不要 out_valid 以外的握手 | 不要，沒有 ready |
| 做法 A 或 B | 自由選 |
| gauss 能不能不用 win3x3、自己另寫 | 不行，gauss_stage 要例化 win3x3（tb_gauss 編譯時會一起編 win3x3.v） |
| 乘法 | 不用 `*`，用移位＋加法 |
| `` `timescale `` | rtl 檔可以不寫；tb 寫 `` `timescale 1ns/1ps `` |

---

## 6. testbench 要求

兩支 tb 結構一樣，下面以 tb_win3x3 為主，tb_gauss 只有比對方式不同（見表最後）。

| 項目 | 規定 |
|---|---|
| 檔名／module 名 | `tb/tb_win3x3.v` → `module tb_win3x3`；`tb/tb_gauss.v` → `module tb_gauss` |
| 時脈 | `always #5 clk = ~clk;`（週期 10 ns） |
| 讀圖名 | 用 SystemVerilog `string img;` ＋ `$value$plusargs("IMG=%s", img)`；沒給就預設 `coins` |
| 讀檔 | `$readmemh({"tb/data/", img, "/win3x3_in.hex"}, din);` 等（路徑相對 repo 根目錄） |
| 讀 GAPS | `$value$plusargs("GAPS=%d", gaps)`；沒給＝0 |
| 流程 | rst＝1 幾拍 → rst＝0 → 給 1 拍 start → 送 **16513 筆**（前 16384 筆＝din[i]，**後 129 筆＝0**）→ in_valid＝0 → 再等 20 拍以上 → 比對 |
| GAPS＝1 | 送的過程中**隨機約 30% 的拍 in_valid＝0**（用固定 seed 的 `$random(seed)`，每次跑結果一樣） |
| 收集輸出 | 每個 out_valid＝1 的上升緣，把 out_win、out_border 存進 `got[oc]`、`gotb[oc]`，oc 加 1。**依 out_valid 順序收集，不假設延遲**。存之前檢查 oc＜16384 免得陣列越界，但 oc 照樣加（才知道多吐） |
| 比幾筆 | 收到的筆數 oc **必須剛好 16384**，不是就算 1 個 mismatch 並印出筆數 |
| tb_win3x3 比法 | goldb[i]＝1（邊界）：只比 `got[i][39:32] === gold[i][39:32]` 和 `gotb[i] === 1`。goldb[i]＝0（內圈）：72 bit 全比 `got[i] === gold[i]`，且 `gotb[i] === 0` |
| tb_gauss 比法 | 讀 `gauss_in.hex`、`gauss_out.hex`；16384 筆 8 bit 全比 |
| 讀檔失敗檢查 | 比之前掃一遍答案陣列，任何一筆含 X（`(^gold[i]) === 1'bx`）→ 算 mismatch、印「答案檔沒讀到」。**理由**：檔名打錯時 $readmemh 只印警告，陣列全是 X；如果用 `!=` 比，X 和 X 比會得到 X（不是 1）→ 被當成相等 → **假 PASS** |
| 比較運算子 | 一律用 `!==`／`===`（DUT 輸出 X 才會被抓到） |
| 印錯 | 前 5 筆不符印：index、(y,x)、期望、實際（win3x3 用 `%018h`） |
| timeout | 另一個 `initial` 裡 `#10_000_000;`（10 ms，正常約 0.25 ms 跑完）印 `FAIL tb_win3x3 <img> (timeout)` 後 `$finish` |
| 最後一行 | 全對：`PASS tb_win3x3 coins`；有錯：`FAIL tb_win3x3 coins (N mismatches)`；GAPS 模式在圖名後加 ` (GAPS)`，例如 `PASS tb_win3x3 coins (GAPS)`。印完 `$finish` |

**讀圖名為什麼一定要用 `string`**：`reg [8*32-1:0] img` 讀到 "coins" 會在前面補 0（空字元），接進路徑後檔名不對 → $readmemh 開不到檔 → 陣列全 X → 配合 `!=` 會假 PASS。`string` 沒這問題（iverilog 要 `-g2012`）。

**送資料的寫法**：在 `@(posedge clk)` 之後用非阻塞 `<=` 改 in_valid／in_g（或在上升緣後 `#1` 再改）。不要在上升緣同一瞬間用 `=` 改，會和 DUT 搶（race）。

示意（≤10 行，不是完整 tb）：

```verilog
i = 0;
while (i < 16513) begin
    if (gaps && ($unsigned($random(seed)) % 10) < 3) in_valid <= 0;
    else begin in_valid <= 1; in_g <= (i < 16384) ? din[i] : 8'd0; i = i + 1; end
    @(posedge clk);
end
in_valid <= 0;
```

---

## 7. 指令（從 repo 根目錄，照抄）

```
mkdir -p build
python3 golden/gen_testdata.py          # 或 T01 還沒好時：python3 build/gen_tmp.py

iverilog -g2012 -o build/tb_win3x3 rtl/win3x3.v tb/tb_win3x3.v
vvp -n build/tb_win3x3 +IMG=coins
vvp -n build/tb_win3x3 +IMG=coins +GAPS=1

iverilog -g2012 -o build/tb_gauss rtl/win3x3.v rtl/gauss_stage.v tb/tb_gauss.v
vvp -n build/tb_gauss +IMG=coins

# 6 張圖 × 有無 GAPS 一次跑
for t in win3x3 gauss; do for i in black edge ushape dots coins coins_inv; do for g in 0 1; do
  vvp -n build/tb_$t +IMG=$i +GAPS=$g | grep -E "^(PASS|FAIL)"; done; done; done
```

安裝：Mac `brew install icarus-verilog`；Windows 用 WSL（Ubuntu）`sudo apt install iverilog`。
`tb/run.sh`（T02 卡）寫好後也可以 `tb/run.sh win3x3`、`tb/run.sh gauss`。

---

## 8. 驗收（全部做到就完成，截圖貼在 issue）

| # | 做什麼 | 期望 |
|---|---|---|
| 1 | §7 兩行 iverilog | 沒有 error、沒有 warning 說 port 寬度不符 |
| 2 | tb_win3x3 × 6 張圖 | 6 行 `PASS tb_win3x3 <圖>` |
| 3 | tb_win3x3 × 6 張圖 × `+GAPS=1` | 6 行 `PASS tb_win3x3 <圖> (GAPS)` |
| 4 | tb_gauss × 6 張圖，有無 GAPS 各一次 | 12 行 PASS |
| 5 | 刻意弄壞 1：暫時把 out_win 的左上和右上對調 | tb_win3x3 coins 印 `FAIL ... (N mismatches)` 且列出前 5 筆（改回來） |
| 6 | 刻意弄壞 2：暫時讓 win3x3 收到第 16513 筆也輸出 | tb 印「輸出筆數 16385，應為 16384」並 FAIL（改回來） |
| 7 | 刻意弄壞 3：`vvp -n build/tb_win3x3 +IMG=nothing`（不存在的圖） | 印「答案檔沒讀到」、最後一行 FAIL（**不能 PASS**） |
| 8 | 刻意弄壞 4：gauss 的 `>>4` 暫時改成取 `[10:3]` | tb_gauss FAIL（改回來） |
| 9 | 全部改回後再跑 #2～#4 | 全 PASS，然後 commit 4 個檔 |

---

## 9. 常見坑

| 坑 | 症狀 | 解法 |
|---|---|---|
| 輸入計數只開 14 bit | 數到 16383 繞回 0，補推的 129 筆被當成新一趟 | 開 15 bit，到 16513 停住 |
| tb 只送 16384 筆 | 只收到 16255 筆輸出 | 送 16513 筆，後 129 筆＝0 |
| border 用輸入 k 的座標算 | border 整片錯位 | 用輸出 p＝k−129 的座標 |
| 空拍也推移位暫存器／也數 | GAPS＝1 才 FAIL | 所有動作都包在 `if (in_valid)` 裡 |
| 窗的位元順序反了（右下放最高位） | 內圈全錯，邊界 PASS | 對 §4-3 的表，左上在 [71:64] |
| 做法 B 忘了同步讀晚一拍 | 直條上兩值和下值錯開一欄 | 把 g、x 等值多存一拍再和讀出值對齊 |
| 加權和用 8 bit 存 | 亮的地方結果偏小 | 和要 12 bit |
| tb 用 `reg` 存圖名 | 檔開不到但顯示 PASS | 用 `string` |
| tb 用 `!=` 比較 | 輸出 X 也 PASS | 用 `!==` |
| tb 在上升緣用 `=` 改輸入 | 結果飄忽、差一拍 | 用 `<=` 或 `#1` 後改 |
| 收集輸出時 `got[oc]` 用 oc 當 index 沒擋上限 | 多吐輸出時寫越界 | `if (oc < 16384)` 才存，oc 照加 |

---

## 10. Q&A 可能被問（助教依 commit 出題）

- **為什麼是 129？** 第 p 格的視窗要用到右下角 (y+1,x+1)，它的編號是 p＋128＋1。用直條觀念講：收到 (y,x) 時湊出的視窗中心在 (y−1,x−1)，差 129 筆。
- **為什麼上游要多送 129 筆？最後那 129 筆是什麼？** 串流沒有 ready，模組只在收到輸入時才吐輸出。最後 129 格的右下角已經在圖外，要靠 129 筆假資料把它們「推」出來；內容任意，因為它們只會出現在 border 格的非中心位置。
- **line buffer 為什麼只要存 2 列？** 視窗要 3 列，其中第 3 列就是正在流進來的那列，所以只要存上面 2 列（2×128 byte），比存整張圖（16384 byte）省 64 倍。
- **邊界格為什麼只保證中心？gauss 的邊界怎麼辦？** 邊界格的鄰居有一部分在圖外，硬體那裡是殘值；golden 規定邊界不做加權、直接輸出原值（中心），所以只有中心值有用。
- **有空拍時你的設計怎麼保證不出錯？** 所有狀態（計數、移位、寫 line buffer、out_valid）都只在 in_valid＝1 時動，輸出由輸入觸發。
- **延遲幾拍？為什麼下游不在乎？** （答你自己的設計）下游只看 out_valid，合約規定延遲自訂。

---

## 冷測試後補充（12-23，和上文衝突時以這節為準）

1. **檔案不存在就新建**（4 個檔＋`build/`）；有 git 就用 `git checkout` 還原改壞的檔，沒有就先 `cp` 備份到 `build/`。
2. `docs/02_合約_最終port.md` 若不在你的 repo，就以本規格 §3 的 port 清單為準（兩者內容相同）。
3. **驗收 #6（超過 16513 筆不能多輸出）**：兩支 tb 都要加一個 plusarg `+EXTRA=n`（預設 0）：送完 16513 筆後再多送 n 筆亂數。驗收 #6 用 `+EXTRA=5` 跑：正確的設計仍 PASS；把「計數到 16513 停住」拿掉的壞設計會印輸出筆數 >16384 而 FAIL。
4. repo 裡的 `18_範例專題_Canny/` 也有 win3x3.v、gauss_stage.v，但 port 不同（`rst_n`、`clear`、`in_data`）：只能參考寫法，**不要直接複製**。
5. 「左上、右上互換」的改壞方式自由選，只要 FAIL 就算通過。結果行格式、seed、timeout 等同其他規格的補充（`FAIL tb_x <圖名> (<原因>)`）。
6. **commit**：只 commit 4 個檔（2 rtl＋2 tb），不要 commit `build/`、`tb/data/`。訊息「H2: win3x3+gauss」。
