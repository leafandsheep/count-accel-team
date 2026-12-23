# gen_testdata.py 剩餘部分：交接規格

> 給接手的同學。看完這份應該不用再問就能寫完、自己驗收。
> 規格來源：`27_介面約定_草案.md` §六（位寬）、§七（測試資料檔）。標 ⚠️ 的是還沒拍板的項目，先照「暫定」寫，拍板後只改那一行。

---

## 0. 你要做的範圍

| 檔案／函式 | 狀態 | 你要不要動 |
|---|---|---|
| `golden/golden.py` 全部 | ✅ 完成、已驗證 | ⛔ **不要改**（演算法的唯一標準答案） |
| `gen_testdata.py` 的 `load_image`、`make_images` | ✅ 完成、已驗證 | ⛔ 不要改 |
| `gen_testdata.py` 的 `write_hex` | ✅ 完成 | 只改**一行**（見 §2） |
| `gen_testdata.py` 的 `gen_one` | ⬜ 只有 docstring | ✅ **你寫** |
| `gen_testdata.py` 的 `main` | ⬜ 只有 docstring | ✅ **你寫** |

**gen_testdata.py 的角色**：只「呼叫」golden.py 的各站函式，把每一站的輸入和輸出寫成 .hex 檔，給 Verilog testbench 用 `$readmemh` 讀。
- 不重寫任何演算法。
- 不碰 Icarus／Verilog。
- Python 這條鏈在記憶體裡串：上一站的回傳值直接交給下一站，**不要回頭去讀 hex 檔**。

---

## 1. 環境與執行

- Python 3＋numpy＋Pillow。
- 圖片：`golden/images/coins.png`。`make_images()` 已經會用 `Here`（gen_testdata.py 所在資料夾）組路徑去讀，不用改。
- 執行（在任何資料夾都可以）：
  ```
  python golden/gen_testdata.py          # 全部圖
  python golden/gen_testdata.py coins    # 只跑 coins
  ```
- 輸出位置：`tb/data/<圖名>/`。這個資料夾**不 commit**，因為隨時可以重產。

---

## 2. 先改 write_hex 的一行

win3x3 的輸出每格是 72 bit，numpy 最大的整數型別 uint64 放不下，所以要用 `dtype=object` 的陣列（每格存 Python int）。現在 write_hex 的整數檢查會把 object 陣列誤判成小數擋掉，改成：

```python
if(flaaat.dtype != object and not(np.issubdtype(flaaat.dtype, np.integer))):
    raise TypeError("跑進小數啦")
```

其他行不動。

---

## 3. gen_one

### 3-1 介面

```python
def gen_one(name, rgb, invert=0):
```

| 參數 | 意思 |
|---|---|
| `name` | 圖名，例如 `'coins'`，決定子資料夾名稱 |
| `rgb` | 128×128×3 uint8（`make_images()` 字典裡的值） |
| `invert` | 0＝亮物體（預設），1＝暗物體；原樣傳給 `binarize` |

回傳：不用回傳，只寫檔。

### 3-2 開頭

檔頭加 import（和其他 import 放一起）：

```python
from golden import pack_rgb, gray, window3x3, gauss, hist, otsu, binarize, ccl
```

gen_one 一開始先建資料夾：

```python
d = os.path.join(Here, "..", "tb", "data", name)
os.makedirs(d, exist_ok=True)
```

### 3-3 每一站的節奏（範本：gray，已驗證）

```python
px = pack_rgb(rgb)
write_hex(os.path.join(d, "gray_in.hex"), px, 8)
gr = gray(px)
write_hex(os.path.join(d, "gray_out.hex"), gr, 2)
```

規則：**寫 in → 呼叫 golden → 寫 out**。每支 tb 只讀以自己站名開頭的檔，所以上一站的 out 和下一站的 in 內容一樣也要各寫一份（故意的，讓每站可以單獨測）。

⚠️ 變數不要和函式同名（例如 `gray = gray(px)`），否則會出現 UnboundLocalError。

### 3-4 全部要寫的檔（順序照表）

digits 的算法：位寬 ÷ 4，有餘數就進位。

| # | 檔名 | 寫什麼 | 來源 | digits | 行數 |
|---|---|---|---|---|---|
| 1 | `gray_in.hex` | px | `pack_rgb(rgb)` | 8 | 16384 |
| 2 | `gray_out.hex` | gr | `gray(px)` | 2 | 16384 |
| 3 | `win3x3_in.hex` | gr | | 2 | 16384 |
| 4 | `win3x3_out.hex` | w18（見 3-5） | `window3x3(gr)` 的第 1 個回傳值 | 18 | 16384 |
| 5 | `win3x3_out_border.hex` | border | `window3x3(gr)` 的第 2 個回傳值 | 1 | 16384 |
| 6 | `gauss_in.hex` | gr | | 2 | 16384 |
| 7 | `gauss_out.hex` | gs | `gauss(gr)` | 2 | 16384 |
| 8 | `hist_in.hex` | gs | | 2 | 16384 |
| 9 | `hist_out.hex` | h | `hist(gs)` 的第 1 個回傳值 | 4 | 256 |
| 10 | `hist_out_S.hex` | S_total | `hist(gs)` 的第 2 個回傳值 | 6 | 1 |
| 11 | `otsu_in.hex` | h | | 4 | 256 |
| 12 | `otsu_in_S.hex` | S_total | | 6 | 1 |
| 13 | `otsu_out.hex` | t | `otsu(h, S_total)` | 2 | 1 |
| 14 | `binarize_in.hex` | gs | ⚠️ 吃 **gs**（模糊後），不是 gr | 2 | 16384 |
| 15 | `binarize_in_t.hex` | t | | 2 | 1 |
| 16 | `binarize_out.hex` | b | `binarize(gs, t, invert)` | 1 | 16384 |
| 17 | `ccl_in.hex` | b | | 1 | 16384 |
| 18 | `ccl_out_labels.hex` | labels | `ccl(b)` 的第 3 個回傳值 | 4 | 16384 |
| 19 | `ccl_out_stats.hex` | stats（見 3-6） | `ccl(b)` 的第 1 個回傳值 | 11 | n_lab |
| 20 | `ccl_out_pairs.hex` | pairs（見 3-6） | `ccl(b)` 的第 2 個回傳值 | 7 | n_pair |
| 21 | `ccl_out_cnt.hex` | `[n_lab, n_pair]`（見 3-6） | `len(stats)`、`len(pairs)` | 4 | 2 |
| 22 | `ccl_out_ovf.hex` | ovf | `ccl(b)` 的第 4 個回傳值 | 1 | 1 |

`ccl(b)` 回傳順序是 `(stats, pairs, labels, ovf)`。

單一個數（S_total、t、ovf）直接傳給 write_hex 就可以。write_hex 裡的 `np.asarray(...).flatten()` 會把它變成只有 1 格的陣列。

注意 `binarize` 的呼叫要寫成 `binarize(gs, t, invert)`，傳**變數** invert，不要寫死成 `invert=0`。

### 3-5 win3x3_out 的格式（✅ 本人 12-21 定：18 位）

一個像素一行，把 9 個值併成一個 72 bit 的數。**第 0 個值在最左邊**，順序就是 `window3x3` 回傳的 `w[i][j][0..8]`（左上 → 右下，一列一列）。

```python
w18 = np.zeros((128,128), dtype=object)    # 72 bit 放不進 uint64，所以用 object
# 每一格 (i, j)：
v = 0
for k in range(9):
    v = (v << 8) | int(w[i][j][k])        # int() 一定要加，否則 uint32 左移會溢位
w18[i][j] = v
```

- `v = 0` 要放在 j 迴圈裡面、k 迴圈前面。
- 兩個 write_hex 放在 i、j 迴圈**外面**。
- 邊界格只有中心值（第 4 個）有意義，其他 8 個 golden 填 0。tb 會靠 border 檔決定「這格只比中心」，所以照寫就好，不用特別處理。

為什麼是 18 位，不是 9 個 2 位：`$readmemh` 只把連在一起的 hex 當成一個值。18 位連著寫，tb 用 `reg [71:0] mem[0:16383]` 讀，一格就是一個視窗，和硬體每拍吐出 72 bit 對得上。

### 3-6 ccl 的 stats／pairs／cnt 格式（⚠️ 暫定，待本人確認）

和硬體內部的表格位寬一致（27_ §四、§五：統計表 43 bit／列、等價對 26 bit／筆、號碼 13 bit）：

| 檔 | 一行 | 位元排法（高 → 低） | 位寬 | digits |
|---|---|---|---|---|
| `ccl_out_stats.hex` | 一個暫時號碼一行，號碼 1 在第 1 行 | `[面積 15｜xmin 7｜xmax 7｜ymin 7｜ymax 7]` | 43 | 11 |
| `ccl_out_pairs.hex` | 一筆等價對一行，照 golden 產生的順序 | `[小號 13｜大號 13]` | 26 | 7 |
| `ccl_out_cnt.hex` | 第 1 行 n_lab、第 2 行 n_pair | 各 13 bit | 13 | 4 |

- 欄位順序和 golden 的 stats 一列 `[面積, xmin, xmax, ymin, ymax]` 相同。
- 併法和 3-5 一樣，用 `<<` 和 `|`；要先用 `int()` 轉型。stats 的 43 bit 在 int64 範圍內，用一般的 list 轉陣列就可以。
- 如果 stats 或 pairs 是空的（例如 black 圖），write_hex 會寫出一個 0 行的空檔，這是正常的。tb 要先讀 `ccl_out_cnt.hex`，才知道要比幾行。
- **溢位時（ovf＝1）**：照樣寫檔。pairs 只有前 4096 筆，因為 golden 本來就只存 4096 筆。

---

## 4. main

### 4-1 行為

```python
def main():
```

| 執行方式 | 清單 |
|---|---|
| `python golden/gen_testdata.py` | `make_images()` 的全部 5 張（coins_inv 先不做，見 4-2） |
| `python golden/gen_testdata.py coins` | 只有那一張；其他子資料夾不動，舊的 hex 保留 |
| 給了不存在的圖名 | 印出錯誤訊息和可用的圖名，然後結束，不要默默跳過 |

對清單裡每一張呼叫 `gen_one(name, rgb, invert)`，每張跑完印一行進度，例如 `coins done`。

命令列參數用 `sys.argv`：`sys.argv[0]` 是檔名，`sys.argv[1]` 開始才是你給的參數。`len(sys.argv) == 1` 就代表沒給參數。

檔尾：

```python
if __name__ == "__main__":
    main()
```

### 4-2 coins_inv（⏸ 本人 12-22：之後再補，這次先不用寫）

五張測試圖都是亮物體，所以 invert 永遠是 0，硬體 binarize 的 `XOR invert` 那條路測不到。暫定多一組：

```python
gen_one('coins_inv', 255 - imgs['coins'], invert=1)
```

`255 - 圖` 會變成白底黑幣，用 invert=1 數出來應該一樣是 10 枚（已驗證，見 §5）。

---

## 5. 驗收：跑完自己對這張表

### 5-1 每張圖的錨點值（golden 已實跑，12-22）

| 圖 | S_total | t | 二值圖 1 的格數 | n_lab | n_pair | ovf | 最後數量（參考） |
|---|---|---|---|---|---|---|---|
| black | 0 | 0 | 0 | 0 | 0 | 0 | 0 |
| edge | 70053 | 63 | 275 | 2 | 0 | 0 | 2 |
| ushape | 2057984 | 111 | 8090 | 2 | 1 | 0 | 1 |
| dots | 1032573 | 47 | 4096 | 1024 | 0 | 0 | 0 |
| coins | 771525 | 81 | 2514 | 23 | 66 | 0 | 10 |
| coins_inv（invert=1，之後再補時用） | 3385270 | 171 | 2513 | 23 | 66 | 0 | 10 |

對法：
- `hist_out_S.hex` 的值換成十進位要等於 S_total 欄。
- `otsu_out.hex` 換成十進位要等於 t 欄。
- `binarize_out.hex` 裡 `1` 的行數要等於「1 的格數」欄。
- `ccl_out_cnt.hex` 要等於 n_lab、n_pair 欄。

### 5-2 格式檢查（每個檔都要過）

- 行數等於 §3-4 表的「行數」欄（stats／pairs 等於 n_lab／n_pair）。
- 每一行的長度都等於 digits，沒有空行、沒有 `0x` 前綴、hex 字母是大寫。

### 5-3 抽格比對（coins）

- `gray_in.hex` 第 1 行＝`000C0C0D`；第 (64,64) 格（第 64×128＋64＝8256 行，從 0 算）＝`00272926`。
- `gray_out.hex` 第 1 行＝`0C`；第 8256 行＝`28`。
- `win3x3_out.hex`：抽一個內圈格，把 18 位每 2 位切開成 9 個值，要等於 `gray_out` 在那格周圍 3×3 的值（上排左到右、中排、下排）。抽一個邊界格，只有中間 2 位（第 9–10 位）有值，其他全是 `0`；而且 border 檔那一行是 `1`。
- `ccl_out_labels.hex` 裡出現的最大號碼要等於 n_lab。

### 5-4 不可以做的事

- ⛔ 不要為了讓數字對上去改 golden.py；數字對不上就回報。
- ⛔ 不要讀 hex 檔來串下一站。
- ⛔ 不要 commit `tb/data/`。

---

## 6. 交回時附上

1. `gen_testdata.py`（只改了 write_hex 那一行、gen_one、main、檔頭 import）。
2. §5-1 那張表，你跑出來的版本。
3. 有任何對不上的地方：哪張圖、哪個檔、預期多少、實際多少。
