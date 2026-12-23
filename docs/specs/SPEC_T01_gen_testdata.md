# T01 交接規格：golden/gen_testdata.py 的 gen_one＋main（產生全部測試資料）

> 給接手的同學（和你的 AI）。整份讀完就能從零寫到驗收，不需要再問任何人。
> 難度 ★★（一個晚上）。要會 Python、numpy 基本操作、位元運算（`<<`、`|`）。不用懂 Verilog。
> 這份是最終版：所有檔名、位數、格式都已定案，沒有「暫定」項目。

---

## 0. 這支程式在專題裡做什麼

**一句話：把 6 張測試圖丟進標準答案 golden.py，把每一站的輸入和輸出都寫成 `.hex` 檔，讓每個硬體模組的 testbench 可以單獨拿來對答案。**

系統全貌（硬體要做的事，golden.py 是它的 Python 標準答案）：

```
照片 128×128（PS 寫進 BRAM_IN，每格 32 bit）
 → ①灰階 → ②高斯模糊（內含 3×3 視窗）→ ③直方圖 → ④Otsu 門檻 t
 → 第二趟：重讀 BRAM_IN 重算 ①② → ⑤二值化 → ⑥CCL 連通標記
 → 結果寫回 BRAM_OUT → PS 合併等價對＋面積過濾 → 數量＋框
```

**為什麼你這張卡排第一**：全組 8 支 testbench 都靠你產的檔對答案。每站都有自己的 `站名_in.hex`／`站名_out.hex`，所以寫 hist 的人不用等寫 gauss 的人——前提是你的檔先出來。

---

## 1. 你能動什麼、不能動什麼

| 檔案／函式 | 狀態 | 你要不要動 |
|---|---|---|
| `golden/golden.py` 全部 | ✅ 完成、已驗證 | ⛔ **不要改**（演算法的唯一標準答案；數字對不上也不能改它） |
| `golden/images/coins.png` | ✅ | ⛔ 不要動 |
| `gen_testdata.py` 的 `load_image`、`make_images` | ✅ 完成、已驗證 | ⛔ 不要改 |
| `gen_testdata.py` 的 `write_hex` | ✅ 完成 | 只改**一行**（§4） |
| `gen_testdata.py` 檔頭 import | 缺兩行 | ✅ 補上（§3-2） |
| `gen_testdata.py` 的 `gen_one` | ⬜ 只有 docstring＋`pass` | ✅ **你寫**（簽名要改成 `gen_one(name, rgb, invert=0)`；docstring 可以更新） |
| `gen_testdata.py` 的 `main` | ⬜ 只有 docstring＋`pass` | ✅ **你寫** |
| `.gitignore`（repo 根目錄） | 可能還沒有 | ✅ 確認裡面有 `tb/data/` 和 `build/` 兩行，沒有就加 |
| `rtl/`、`tb/*.v`、`tb/run.sh` | | ⛔ 不要動（別人的卡） |

**gen_testdata.py 的角色**：只「呼叫」golden.py 的各站函式，把結果寫成 .hex。
- ⛔ 不重寫任何演算法（灰階、高斯…全部呼叫 golden）。
- ⛔ 不碰 Icarus／Verilog。
- ⛔ 不回頭讀 hex 檔來串下一站：Python 這條鏈在記憶體裡串，上一站的回傳值直接交給下一站。hex 只是寫給 Verilog 的副本。

---

## 2. 已有的材料

### 2-1 環境

- Python 3＋numpy＋Pillow（`pip install numpy pillow`）。Pillow 建議 ≥ 9（實測用 12.1）；coins 是照片縮圖，Pillow 版本太舊縮出來的像素可能不同（見 §8-3）。
- Mac 或 WSL（Ubuntu）跑。**不要在原生 Windows 的 Python 跑**：換行會變 `\r\n`，§8 的檢查會報格式錯。
- 指令裡的 `python3` 在某些系統叫 `python`，同一個東西。

### 2-2 gen_testdata.py 現在長什麼樣

| 東西 | 做什麼 |
|---|---|
| `write_hex(path, arr, digits)` | 把 arr 攤平（`np.asarray(arr).flatten()`），一行一個值，寫成固定 `digits` 位、大寫、無 `0x` 的十六進位。單一個數（例如 t）直接傳進去也行，會寫成 1 行。空陣列會寫出 0 行的空檔 |
| `load_image(path)` | 讀照片 → 縮成 128×128 → RGB → 回傳 128×128×3 uint8 |
| `Here` | gen_testdata.py 所在資料夾（即 `golden/`）的絕對路徑 |
| `make_images()` | 回傳 dict：`{'black', 'edge', 'ushape', 'dots', 'coins'}` → 各一張 128×128×3 uint8 |
| `gen_one(name, rgb)` | 空的，你寫 |
| `main()` | 空的，你寫 |

5 張圖的意義（`make_images` 已畫好）：

| 圖 | 內容 | 測什麼 |
|---|---|---|
| black | 全黑 | Otsu 單一亮度 → t=0；什麼物體都沒有 |
| edge | 左右各一塊碰到邊的白塊 | 高斯邊界、CCL 在 x=0／x=127 的鄰居 |
| ushape | 三塊白矩形拼成 U 形 | 等價對與合併 |
| dots | 2×2 小點、間距 4，共 1024 點 | CCL 號碼位寬（開 1024 號、0 筆等價對） |
| coins | 真實照片（黑底硬幣） | 端到端 |

再加你在 main 產的第 6 張：**coins_inv ＝ 255 − coins**（白底黑幣，invert＝1），唯一測到硬體 `XOR invert` 那條路的圖。

### 2-3 要呼叫的 golden 函式（只呼叫，不改）

| 呼叫 | 回傳 | 形狀／型別 |
|---|---|---|
| `pack_rgb(rgb)` | px | 128×128 uint32，每格 `R<<16 \| G<<8 \| B` |
| `gray(px)` | gr | 128×128 uint32，0–255 |
| `window3x3(gr)` | `(w, border)` | w：128×128×9 uint32，每格 9 個值，順序 左上、上、右上、左、中、右、左下、下、右下；border：128×128，最外一圈＝1。邊界格的 w 只有第 4 個（中心）有值，其他 8 個填 0 |
| `gauss(gr)` | gs | 128×128 uint32，0–255 |
| `hist(gs)` | `(h, S_total)` | h：256 格 uint32；S_total：一個整數 |
| `otsu(h, S_total)` | t | 一個 int，0–255 |
| `binarize(gs, t, invert)` | b | 128×128，0／1 |
| `ccl(b)` | `(stats, pairs, labels, ovf)` | stats：list，每個暫時編號一列 `[面積, xmin, xmax, ymin, ymax]`，編號 1 在 index 0；pairs：list of `(小號, 大號)`，照記錄順序；labels：128×128 暫時編號（0＝背景）；ovf：0／1 |

⚠️ 注意 **ccl 的回傳順序是 `(stats, pairs, labels, ovf)`**，labels 是第 3 個。
⚠️ **binarize 吃的是 gs（模糊後），不是 gr。**

golden.py 中 ccl 的上限規則（原文）：「上限：編號 4096（13 bit，數學上不會超過）、等價對 4096。溢位：要寫第 4097 筆時不寫、ovf＝1 且維持；照樣掃完，stats／labels 照常。」→ 你不用處理溢位，golden 回傳的 pairs 最多就是 4096 筆，照寫就好。

---

## 3. 執行方式與檔頭

### 3-1 執行（從任何資料夾都要能跑）

```bash
python3 golden/gen_testdata.py                 # 6 張全部產
python3 golden/gen_testdata.py coins           # 只產 coins
python3 golden/gen_testdata.py edge coins_inv  # 只產這兩張
```

輸出位置：`golden/` 上一層的 `tb/data/<圖名>/`。用 `Here` 組路徑：`os.path.join(Here, "..", "tb", "data", name)`，**不能用目前工作資料夾組路徑**，否則從別的資料夾執行會寫錯地方。資料夾不存在要自己建（`os.makedirs(..., exist_ok=True)`）。
全部跑完約 10–20 秒（golden 是純 Python 迴圈，慢是正常的）。

### 3-2 檔頭要補的 import

和其他 import 放在一起：

```python
import os, sys
from golden import pack_rgb, gray, window3x3, gauss, hist, otsu, binarize, ccl
```

用 `python3 golden/gen_testdata.py` 執行時，Python 會自動把 `golden/` 放進搜尋路徑，所以 `from golden import` 找得到。

---

## 4. 先改 write_hex 的一行

win3x3 的輸出一格 72 bit、超過 numpy 最大整數 uint64，所以要用 `dtype=object` 的陣列（每格存 Python int）。現在 write_hex 的整數檢查會把 object 陣列誤判成小數擋掉。把

```python
if(not(np.issubdtype(flaaat.dtype, np.integer))):
```

改成

```python
if(flaaat.dtype != object and not(np.issubdtype(flaaat.dtype, np.integer))):
```

下一行 `raise TypeError("跑進小數啦")` 和其他行都不動。

---

## 5. gen_one(name, rgb, invert=0)

### 5-1 介面

| 參數 | 意思 |
|---|---|
| `name` | 圖名，例如 `'coins'`，決定子資料夾 `tb/data/<name>/` |
| `rgb` | 128×128×3 uint8 |
| `invert` | 0＝亮物體（預設），1＝暗物體；原樣傳給 `binarize`，並寫進 `binarize_in_inv.hex`、`ip_cfg.hex` |

不用回傳值，只寫檔。

### 5-2 每一站的節奏

**寫 in → 呼叫 golden → 寫 out → 結果交給下一站**。每支 tb 只讀以自己站名開頭的檔，所以上一站的 out 和下一站的 in 內容一樣也要**各寫一份**（故意的，讓每站可以單獨測）。

### 5-3 每張圖要寫的 26 個檔（全部定案）

digits＝位寬 ÷ 4 無條件進位。N＝16384。L＝n_lab＝`len(stats)`，P＝n_pair＝`len(pairs)`。
128×128 的陣列 write_hex 會逐列攤平（第 k 行＝第 y=k/128 列、第 x=k%128 欄），你不用自己攤平。

| # | 檔名 | 寫什麼 | digits | 行數 |
|---|---|---|---|---|
| 1 | `gray_in.hex` | px ＝ `pack_rgb(rgb)` | 8 | N |
| 2 | `gray_out.hex` | gr ＝ `gray(px)` | 2 | N |
| 3 | `win3x3_in.hex` | gr | 2 | N |
| 4 | `win3x3_out.hex` | w 每格 9 值併成一個 72 bit 數（§5-4） | 18 | N |
| 5 | `win3x3_out_border.hex` | border | 1 | N |
| 6 | `gauss_in.hex` | gr | 2 | N |
| 7 | `gauss_out.hex` | gs ＝ `gauss(gr)` | 2 | N |
| 8 | `hist_in.hex` | gs | 2 | N |
| 9 | `hist_out.hex` | h | 4 | 256 |
| 10 | `hist_out_S.hex` | S_total | 6 | 1 |
| 11 | `otsu_in.hex` | h | 4 | 256 |
| 12 | `otsu_in_S.hex` | S_total | 6 | 1 |
| 13 | `otsu_out.hex` | t ＝ `otsu(h, S_total)` | 2 | 1 |
| 14 | `binarize_in.hex` | gs（⚠️ 不是 gr） | 2 | N |
| 15 | `binarize_in_t.hex` | t | 2 | 1 |
| 16 | `binarize_in_inv.hex` | invert（0 或 1） | 1 | 1 |
| 17 | `binarize_out.hex` | b ＝ `binarize(gs, t, invert)` | 1 | N |
| 18 | `ccl_in.hex` | b | 1 | N |
| 19 | `ccl_out_labels.hex` | labels | 4 | N |
| 20 | `ccl_out_stats.hex` | stats 每列併成 43 bit（§5-5） | 11 | L |
| 21 | `ccl_out_pairs.hex` | pairs 每筆併成 26 bit（§5-5） | 7 | P |
| 22 | `ccl_out_cnt.hex` | 兩行：L、P | 4 | 2 |
| 23 | `ccl_out_ovf.hex` | ovf | 1 | 1 |
| 24 | `ip_in.hex` | px（和 gray_in 內容相同） | 8 | N |
| 25 | `ip_out.hex` | 整顆 IP 寫回 BRAM_OUT 的內容（§5-6） | 8 | 4＋2L＋P |
| 26 | `ip_cfg.hex` | 三行：invert、要比幾格（＝4＋2L＋P）、ovf（§5-6） | 8 | 3 |

### 5-4 win3x3_out 的併法（72 bit，18 位）

一格一行。把 `w[y][x][0..8]` 九個 8 bit 值接起來，**第 0 個（左上）在最高位**：

```
值 ＝ w0<<64 | w1<<56 | w2<<48 | w3<<40 | w4<<32 | w5<<24 | w6<<16 | w7<<8 | w8
```

- 每個值先 `int(...)` 轉成 Python int 再移位（uint32 左移 64 會溢位成錯的數）。
- 結果放進 `np.zeros((128,128), dtype=object)` 的陣列再交給 write_hex（所以才要 §4 那一行）。
- 邊界格只有中間（第 9–10 位）有值、其他全 0，照 golden 寫就好，tb 會靠 border 檔決定只比中心。
- 為什麼不寫成 9 個 2 位：`$readmemh` 一行讀一個值，tb 用 `reg [71:0] mem[0:16383]` 讀，一行剛好是硬體一拍吐出的 72 bit 視窗。

### 5-5 ccl 三個檔的併法（定案，和 ccl_stage 讀埠的位寬一致）

| 檔 | 一行 | 位元排法（高 → 低） | 公式 | digits |
|---|---|---|---|---|
| `ccl_out_stats.hex` | 一個暫時號碼一行，號碼 1 在第 0 行 | `[面積15｜xmin7｜xmax7｜ymin7｜ymax7]`＝43 bit | `面積<<28 \| xmin<<21 \| xmax<<14 \| ymin<<7 \| ymax` | 11 |
| `ccl_out_pairs.hex` | 一筆等價對一行，照 golden 的順序 | `[小號13｜大號13]`＝26 bit | `小<<13 \| 大` | 7 |
| `ccl_out_cnt.hex` | 第 0 行 n_lab、第 1 行 n_pair | 各 13 bit | | 4 |

- 欄位順序就是 golden stats 一列 `[面積, xmin, xmax, ymin, ymax]` 的順序。
- 每個欄位先 `int()` 再移位。
- ⚠️ 併好的 list 一定要包成 `np.array(你的list, dtype=object)` 再交給 write_hex。**空 list 直接傳會被 numpy 當成小數陣列（float64）→ write_hex 丟 `TypeError: 跑進小數啦`**（black 圖第一個就會炸）。
- stats／pairs 是空的（black 兩個都空；edge、dots 沒有 pairs）→ 寫出 **0 行的空檔**，這是正確的。不要跳過不寫、也不要寫一行 0。tb 會先讀 cnt 才知道要比幾行。

### 5-6 整顆 IP 的三個檔（給 tb_ip 用）

**`ip_in.hex`**：和 `gray_in.hex` 一模一樣（px，8 位，16384 行）。tb_ip 把它當成 BRAM_IN 的內容。

**`ip_out.hex`**：IP 跑完後 BRAM_OUT 從 word 0 開始應該長的樣子，一個 32 bit word 一行、8 位：

| word 位置 | 內容 |
|---|---|
| 0 | n_lab（＝L） |
| 1 | n_pair（＝P） |
| 2 | t |
| 3 | 0（保留） |
| 4＋2i | 第 i 列 stats（暫時號碼 i＋1，i 從 0）的面積 |
| 4＋2i＋1 | 同一號碼的框：`xmin<<24 \| xmax<<16 \| ymin<<8 \| ymax`（各 8 bit） |
| 4＋2L＋j | 第 j 筆等價對（j 從 0）：`小號<<16 \| 大號`（各 16 bit） |

總行數＝4＋2L＋P。注意這裡框是**各 8 bit**、等價對是**各 16 bit**，和 §5-5 的 7 bit／13 bit 不同（BRAM_OUT 是給 PS 讀的，對齊 byte 好解析）。

**`ip_cfg.hex`**：固定 3 行、各 8 位：

| 行 | 內容 |
|---|---|
| 0 | invert（0／1） |
| 1 | ip_out.hex 的行數（＝4＋2L＋P，tb_ip 只比這麼多格） |
| 2 | ovf（0／1） |

ovf＝1 時也照寫：pairs 本來就只有前 4096 筆，ip_out 照上表寫，第 1 行仍是 ip_out 的行數。

---

## 6. main()

| 執行方式 | 要做的事 |
|---|---|
| 沒給參數（`len(sys.argv) == 1`） | 6 張全做：`make_images()` 的 5 張（invert＝0）＋ `coins_inv`＝`255 - imgs['coins']`（invert＝1） |
| 給一個或多個圖名（`sys.argv[1:]`） | 只做那幾張；其他子資料夾不動（舊的 hex 保留） |
| 有任何一個圖名不存在 | 印出「哪些名字不存在」和「可用的 6 個名字」，以**結束碼 1** 結束（`sys.exit(1)`），一張都不產 |

- 每張跑完印一行進度，例如 `coins done`。
- `255 - imgs['coins']` 是 uint8 陣列運算，結果仍是 0–255，不用另外處理。
- 檔尾一定要有 `if __name__ == "__main__":` 底下呼叫 `main()`。別的同學的臨時腳本會 `from gen_testdata import make_images, write_hex`，沒有這個保護，一 import 就會把全部圖重產一次。

---

## 7. 遇到 X 就做 Y

| 情況 | 做法 |
|---|---|
| stats 或 pairs 是空的 | 照樣呼叫 write_hex，寫出 0 行空檔；但要傳 `np.array([], dtype=object)`，傳裸的 `[]` 會被判成小數而丟 TypeError |
| 單一個數（S_total、t、ovf、invert） | 直接傳給 write_hex（它會變成 1 行）；numpy 整數或 Python int 都行 |
| `[L, P]`、`[invert, 行數, ovf]` 這種短 list | 直接傳給 write_hex |
| 72 bit／43 bit／32 bit 併出來的值 | 用 Python int 計算，一律放進 `dtype=object` 的 numpy 陣列再交給 write_hex（72 bit 是因為 uint64 放不下；stats、pairs 是因為可能是空的） |
| 數字和 §8 錨點對不上 | **不要改 golden.py**。先查：binarize 是不是吃到 gr、ccl 回傳順序有沒有拿錯、invert 有沒有傳進去。還是不對，在 T01 issue 寫「哪張圖、哪個檔、預期、實際」 |
| 變數想取名 gray、hist… | 不行（§9 坑 1），用 gr、gs、h 這種 |
| 檔案已經存在 | 直接覆蓋 |
| 想多產別的檔（除錯用） | 不要放進 tb/data；自己的除錯輸出放別處 |
| 想改檔名、位數、行數 | 不行，8 支 tb 都照這張表寫，改一個字就有人讀不到 |

---

## 8. 驗收（全部做到才算完成，截圖貼在 T01 的 issue）

### 8-1 跑起來

| # | 操作 | 期望 |
|---|---|---|
| 1 | `python3 golden/gen_testdata.py` | 印 6 行 `… done`（black edge ushape dots coins coins_inv），沒有錯誤 |
| 2 | `ls tb/data` | 正好這 6 個資料夾 |
| 3 | `ls tb/data/coins \| wc -l` | `26` |
| 4 | `python3 golden/gen_testdata.py nosuch; echo $?` | 印出錯誤和可用圖名，最後一行 `1`；`tb/data/nosuch` **不存在** |
| 5 | `cd /tmp && python3 <repo 絕對路徑>/golden/gen_testdata.py edge; cd -` | 正常產出，寫進 repo 的 `tb/data/edge/`，`/tmp/tb` **不存在** |
| 6 | §8-2 的檢查腳本 | 最後一行 `ALL OK` |

### 8-2 檢查腳本（從 repo 根目錄整段貼上執行）

會檢查：26 個檔都在、每行位數與大寫格式、行數、錨點數值、上下站的檔內容一致、ip 三個檔和 ccl 檔互相對得上、幾個檔的內容指紋。

```bash
python3 - <<'EOF'
import os, re, sys, hashlib
D = "tb/data"; N = 16384
# 圖名: (S_total, t, binarize 1 的格數, n_lab, n_pair, ovf, invert)
A = {"black": (0, 0, 0, 0, 0, 0, 0), "edge": (70053, 63, 275, 2, 0, 0, 0),
     "ushape": (2057984, 111, 8090, 2, 1, 0, 0), "dots": (1032573, 47, 4096, 1024, 0, 0, 0),
     "coins": (771525, 81, 2514, 23, 66, 0, 0), "coins_inv": (3385270, 171, 2513, 23, 66, 0, 1)}
bad = 0
def rd(n, f, dig, cnt):
    global bad
    p = f"{D}/{n}/{f}.hex"
    if not os.path.exists(p): print("缺檔", p); bad += 1; return []
    L = open(p).read().split("\n")
    if L and L[-1] == "": L.pop()
    if len(L) != cnt: print(p, "行數", len(L), "應為", cnt); bad += 1
    for i, s in enumerate(L):
        if not re.fullmatch(f"[0-9A-F]{{{dig}}}", s): print(p, "第", i, "行格式錯:", repr(s)); bad += 1; break
    return [int(s, 16) for s in L]
def eq(a, b, msg):
    global bad
    if a != b: print("不符:", msg); bad += 1
for n, (S, t, ones, nl, npr, ovf, inv) in A.items():
    F = {}
    for f, dig, cnt in [("gray_in",8,N),("gray_out",2,N),("win3x3_in",2,N),("win3x3_out",18,N),
            ("win3x3_out_border",1,N),("gauss_in",2,N),("gauss_out",2,N),("hist_in",2,N),("hist_out",4,256),
            ("hist_out_S",6,1),("otsu_in",4,256),("otsu_in_S",6,1),("otsu_out",2,1),("binarize_in",2,N),
            ("binarize_in_t",2,1),("binarize_in_inv",1,1),("binarize_out",1,N),("ccl_in",1,N),
            ("ccl_out_labels",4,N),("ccl_out_stats",11,nl),("ccl_out_pairs",7,npr),("ccl_out_cnt",4,2),
            ("ccl_out_ovf",1,1),("ip_in",8,N),("ip_out",8,4+2*nl+npr),("ip_cfg",8,3)]:
        F[f] = rd(n, f, dig, cnt)
    eq(F["hist_out_S"], [S], f"{n} S_total"); eq(F["otsu_out"], [t], f"{n} t")
    eq(sum(F["binarize_out"]), ones, f"{n} 1 的格數"); eq(F["ccl_out_cnt"], [nl, npr], f"{n} n_lab/n_pair")
    eq(F["ccl_out_ovf"], [ovf], f"{n} ovf"); eq(F["binarize_in_inv"], [inv], f"{n} invert")
    for a, b in [("gray_out","win3x3_in"),("gray_out","gauss_in"),("gauss_out","hist_in"),("gauss_out","binarize_in"),
                 ("hist_out","otsu_in"),("hist_out_S","otsu_in_S"),("otsu_out","binarize_in_t"),
                 ("binarize_out","ccl_in"),("gray_in","ip_in")]:
        eq(F[a], F[b], f"{n} {a} 和 {b} 內容應相同")
    st, pr = F["ccl_out_stats"], F["ccl_out_pairs"]
    exp = [nl, npr, t, 0]
    for v in st: exp += [v >> 28, (((v>>21)&127)<<24) | (((v>>14)&127)<<16) | (((v>>7)&127)<<8) | (v&127)]
    exp += [((v >> 13) << 16) | (v & 8191) for v in pr]
    eq(F["ip_out"], exp, f"{n} ip_out 和 ccl_out_stats/pairs 對不上")
    eq(F["ip_cfg"], [inv, 4+2*nl+npr, ovf], f"{n} ip_cfg")
    print(n, "檢查完")
# 指紋：整個檔的 sha256 前 16 碼（coins 系列和 Pillow 版本有關，見 §8-3）
H = {"edge/win3x3_out": "292bc993213d5a8f", "edge/ccl_out_stats": "769bc331c9a93c28",
     "ushape/ccl_out_pairs": "a3d6c7a5f12494b2", "ushape/ip_out": "187b559322a64741",
     "dots/ip_out": "1dac33061f5ed06f", "dots/ccl_out_labels": "f97a068843b4bdac",
     "coins/win3x3_out": "e6987d5f73fbb7d7", "coins/ip_out": "a62ebdaf72cc9dca",
     "coins_inv/ip_out": "5a36208d03bc33ad"}
for f, h in H.items():
    p = f"{D}/{f}.hex"
    if os.path.exists(p) and hashlib.sha256(open(p, "rb").read()).hexdigest()[:16] != h:
        print("指紋不符:", p); bad += 1
print("ALL OK" if bad == 0 else f"有 {bad} 個問題")
sys.exit(1 if bad else 0)
EOF
```

### 8-3 錨點表（golden 實跑值，檢查腳本已內建，這裡給你看懂用）

| 圖 | invert | S_total | t | 二值圖 1 的格數 | n_lab | n_pair | ovf | ip_out 行數 | 最後數量（參考） |
|---|:-:|---|---|---|---|---|:-:|---|---|
| black | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 4 | 0 |
| edge | 0 | 70053 | 63 | 275 | 2 | 0 | 0 | 8 | 2 |
| ushape | 0 | 2057984 | 111 | 8090 | 2 | 1 | 0 | 9 | 1 |
| dots | 0 | 1032573 | 47 | 4096 | 1024 | 0 | 0 | 2052 | 0 |
| coins | 0 | 771525 | 81 | 2514 | 23 | 66 | 0 | 116 | 10 |
| coins_inv | 1 | 3385270 | 171 | 2513 | 23 | 66 | 0 | 116 | 10 |

抽行對照（coins，行號從 0 數）：

| 檔 | 行 | 應為 | 意思 |
|---|---|---|---|
| gray_in.hex | 0 | `000C0C0D` | R=12 G=12 B=13 |
| gray_in.hex | 8256（y=64,x=64） | `00272926` | |
| gray_out.hex | 0／8256 | `0C`／`28` | |
| ccl_out_stats.hex | 0 | `00C09768497` | 號碼 1：面積 192、xmin 75、xmax 90、ymin 9、ymax 23 |
| ccl_out_pairs.hex | 0、1 | `0002002`、`000A007` | (1,2)、(5,7) |
| ip_out.hex | 0–5 | `00000017` `00000042` `00000051` `00000000` `000000C0` `4B5A0917` | n_lab=23、n_pair=66、t=81、保留 0、號碼 1 面積 192、框 (75,90,9,23) |
| ip_cfg.hex | 0–2 | `00000000` `00000074` `00000000` | invert=0、比 116 格、ovf=0 |
| coins_inv 的 ip_cfg.hex | 0–2 | `00000001` `00000074` `00000000` | |

**只有 coins／coins_inv 對不上、其他 4 張全對**：多半是 Pillow 版本不同（照片縮圖的像素不一樣）。`python3 -c "import PIL; print(PIL.__version__)"` 看版本，升級到 ≥ 9 再跑；還是不對，把版本號和不符的那幾行寫進 T01 issue。black／edge／ushape／dots 和 Pillow 無關，**必須全對**。

### 8-4 收尾

- `.gitignore` 有 `tb/data/` 和 `build/`。
- commit 只含 `golden/gen_testdata.py`（＋`.gitignore`）。**不要** commit `tb/data/`。

---

## 9. 常見坑

1. **變數和函式同名**：`gray = gray(px)` 會讓 Python 把整個函式裡的 `gray` 當區域變數 → `UnboundLocalError`。用 gr、gs、h、b。
2. **binarize 吃到 gr**：t 對、但二值圖 1 的格數會錯。golden 的流程是 gray → gauss → binarize。
3. **ccl 回傳順序拿錯**：是 `(stats, pairs, labels, ovf)`。
4. **invert 寫死成 0**：要寫 `binarize(gs, t, invert)` 傳變數，`binarize_in_inv.hex`、`ip_cfg.hex` 也用同一個變數。否則 coins_inv 的二值圖整個反掉（1 的格數變成 16384−2513）。
5. **沒先 `int()` 就移位**：numpy uint32 左移超過 32 位會出錯，72 bit 視窗、43 bit stats 都會錯。每個欄位先 `int(...)`。
6. **write_hex 那行沒改**：object 陣列會丟 `TypeError: 跑進小數啦`。
7. **用工作資料夾組輸出路徑**（例如 `"tb/data/"+name`）：從 repo 根目錄跑沒事，從別處跑就寫錯地方。要用 `Here`。
8. **少了 `if __name__ == "__main__":`**：別人 import 你的檔時會整批重產。
9. **空 stats 不寫檔，或直接傳裸 `[]`**：前者 tb 打不開檔；後者 `np.asarray([])` 是 float64，write_hex 會丟 `TypeError: 跑進小數啦`。要傳 `np.array(list, dtype=object)`，寫出 0 行空檔。
10. **ip_out 用了 7 bit／13 bit 的併法**：BRAM_OUT 是 8 bit 框、16 bit 等價對，和 ccl_out_* 不同。檢查腳本的「ip_out 和 ccl_out_stats/pairs 對不上」就是在抓這個。

---

## 10. Q&A 可能被問（助教依你的 commit 出題）

- 為什麼每一站的 in 和上一站的 out 內容一樣還要各寫一份？（讓每支 tb 只讀自己站名的檔，可以單獨測、不用等別人。）
- 為什麼 win3x3_out 要寫成一行 18 位，而不是 9 行 2 位？為什麼要 `dtype=object`？
- `ccl_out_stats` 的 43 bit 是怎麼來的？（面積最大 16384 需要 15 bit；座標 0–127 需要 7 bit；15＋7×4＝43。）
- ip_out 的框為什麼用 8 bit 而不是 7 bit？等價對為什麼是 16 bit？（BRAM_OUT 給 PS 讀，對齊 byte／半個 word，Python 解析最簡單。）
- coins_inv 是怎麼做出來的？為什麼需要它？invert 寫進了哪幾個檔？
- 為什麼 Python 這條鏈不回頭讀 hex？（hex 只是給 Verilog 的副本；讀回來多一個出錯點，也慢。）

---

## 冷測試後補充（12-23，和上文衝突時以這節為準）

1. 檔頭原本就有一行較晚出現的 `import os`（在 `Here` 上面）：可以刪掉、併到最上面；留著也不影響。檔頭舊註解「規格見 27_…第七節」可以改成「規格見 docs/specs/SPEC_T01_gen_testdata.md」。
2. `gen_one` 的舊 docstring 裡的「待定」字樣已過時，換成新的說明。
3. 同一個圖名在命令列打兩次：跑兩次即可，不用特別處理。只跑部分圖時 `make_images()` 照樣建 5 張也沒關係（很快）。
4. 實際執行時間約 4 秒（上文估 10–20 秒偏保守）。
5. repo 根目錄若有 `18_範例專題_Canny/`，那是參考範例，裡面也有一支 gen_testdata.py，**不要動、不要搞混**。
6. **commit**：只 commit `golden/gen_testdata.py` 和 `.gitignore`（不要 commit `tb/data/`）。訊息「T01: gen_testdata gen_one/main」。repo 照組長公布的，沒特別說就在 main 上 commit 後 push。
