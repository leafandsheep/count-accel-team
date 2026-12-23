# P1 交接規格：PYNQ notebook 驅動（照片進 → 叫 IP 跑 → 結果出 → 解析）

> 給接手的同學（和你的 AI）。看完這份應該不用再問就能做完、自己驗收。卡住就在 P1 的 issue 底下留言。
> 難度 ★★。要會 Python＋numpy。**大部分可以在 Mac／Windows 上先寫、先測**（不需要板子）；上板測試等 S1（假 IP）完成。

---

## 0. 這張卡在專題裡做什麼（一句話）

PS（板子上的 ARM＋Python）要負責「指揮」硬體：**把照片轉成 IP 看得懂的格式、搬進 BRAM_IN、按 start、等 done、把 BRAM_OUT 搬回來、解析成 stats／pairs／t**。你寫的是這段驅動程式；之後 P2（後處理＋畫框）、P4（效能）都呼叫你的函式。

**系統全貌**（你負責標 ★ 的部分）：

```
照片 128×128 →★（PS）轉 [空|R|G|B] →★ CDMA 搬進 BRAM_IN →★ 寫 CONFIG、start
  → （PL：count_ip）灰階 → 高斯 → 直方圖 → Otsu 門檻 → 第二趟重算 → 二值化 → CCL 連通標記 → 寫回 BRAM_OUT
  →★ 等 done、CDMA 搬回 DDR →★ 解析成 stats／pairs／t
  →（PS，P2）合併等價對＋面積過濾 → 數量＋框
```

---

## 1. 你能動什麼、不能動什麼

| 檔案 | 你要不要動 |
|---|---|
| `pynq/count_driver.py` | ✅ **你寫**（驅動函式，規格見 §4） |
| `pynq/test_parse_out.py` | ✅ **你寫**（在電腦上測，不需要板子） |
| `pynq/export_test_images.py` | ✅ **你寫**（把 6 張測試圖存成 PNG 給板子用） |
| `pynq/testimg/*.png` | ✅ 上面那支產生，要 commit |
| `pynq/make_notebook.py` → `pynq/count_pynq.ipynb` | ✅ **你建骨架**＋寫第 1、2、3 節（§4-6）。之後 P2／P3／P4 各自加自己那一節 |
| `golden/golden.py` | ⛔ 永遠不改（只 import） |
| `vivado/`、`rtl/` | ⛔ 不改 |

---

## 2. 已有的材料

| 材料 | 在哪 | 用途 |
|---|---|---|
| golden | `golden/golden.py` | 標準答案：`pack_rgb`、`gray`、`gauss`、`hist`、`otsu`、`binarize`、`ccl`、`postprocess`、`run_all`；`MIN_AREA = 20` |
| 測試圖 | `golden/gen_testdata.py` 的 `make_images()` → dict：`black edge ushape dots coins`；`coins_inv`＝`255 - coins`、用 `invert=1` | |
| 照片 | `golden/images/coins.png`（4284×4284 RGB，載入時縮成 128×128） | |
| BRAM_OUT 的整顆 IP 答案檔（**可能有、可能還沒有**） | `tb/data/<圖名>/ip_out.hex`：一行一個 32 bit 字、8 位十六進位大寫、共 `4+2·n_lab+n_pair` 行 | 有就拿來多比一次；沒有也能測（§5） |
| Canny 範例 notebook | `18_範例專題_Canny/pynq/make_notebook.py` | 同一套 CDMA 搬運寫法，已上板跑過 |
| 介面約定 | `27_介面約定_草案.md` §一（暫存器）、§二（BRAM 版面）、§五（溢位） | 下面已抄全 |

**golden 你會用到的兩個函式（原始碼，照抄給你看）**：

```python
def pack_rgb(rgb):
    a = np.zeros((128,128),dtype=np.uint32)
    for i in range(128):
        for j in range(128):
            a[i][j]= (int(rgb[i][j][0])<<16|int(rgb[i][j][1])<<8|int(rgb[i][j][2]))
    return a
```
→ 每格 32 bit ＝ `[空 8｜R 8｜G 8｜B 8]`，像素順序逐列（第 k 格 ＝ y＝k÷128、x＝k mod 128）。

`ccl(b)` 回傳 `(stats, pairs, labels, ovf)`：
- `stats`：每個暫時編號一列 `[面積, xmin, xmax, ymin, ymax]`，編號從 1 起（第 L 號在 `stats[L-1]`）。
- `pairs`：等價對 `[(小, 大), ...]`，照記錄順序。
- `ovf`：等價對超過 4096 筆時為 1。

`run_all(rgb, invert)`：溢位時回傳 `count = -1, objects = []`（不呼叫 postprocess）。**硬體版要照同一條規則**。

---

## 3. 介面：硬體那一側（你要對的規格）

### 3-1 位址與暫存器（全部寫死在 count_driver.py 開頭）

| 名字 | 值 | 是什麼 |
|---|---|---|
| `BRAM_IN_ADDR` | `0xC0000000` | CDMA 眼中的 BRAM_IN（照片），64 KB |
| `BRAM_OUT_ADDR` | `0xC2000000` | CDMA 眼中的 BRAM_OUT（結果），64 KB |
| CDMA：`CDMACR` | `0x00` | 控制；寫 `0x4`（bit2）＝reset CDMA |
| `CDMASR` | `0x04` | 狀態；**bit1＝Idle**（1＝閒著）；bit4／5／6＝內部錯／slave 錯／位址解碼錯 |
| `SA` | `0x18` | 來源位址 |
| `DA` | `0x20` | 目的位址 |
| `BTT` | `0x28` | 要搬幾個 byte；**寫入＝開始搬** |
| IP：`CTRL` | `0x00` | RW，bit0＝start |
| `STATUS` | `0x04` | RO，bit0＝done，**bit1＝ovf（溢位：這張結果不可信）** |
| `CONFIG` | `0x08` | RW，bit0＝invert（0 亮物體／1 暗物體），**start 前寫** |
| `CYCLES` | `0x0C` | RO，start 到 done 的拍數 |

IP 物件名字（block design 固定）：`ol.count_ip_0`、`ol.axi_cdma_0`。

### 3-2 四步握手

PS 寫 CTRL=1 → IP 跑完設 STATUS.done=1 → PS 寫 CTRL=0 → IP 自己清 done。
- 只有 start 的 **0→1** 會觸發；所以每次跑之前**先寫一次 CTRL=0**（防上一次中斷留下 1）。
- done 是位準，會一直是 1 直到你寫 CTRL=0。

### 3-3 BRAM_OUT 版面（27_ §二）

| 格（word） | 內容 |
|---|---|
| 0 | n_lab（暫時編號個數） |
| 1 | n_pair（等價對筆數） |
| 2 | Otsu 門檻 t |
| 3 | 保留（0） |
| 4＋2(L−1) | 第 L 號面積（L 從 1 起） |
| 4＋2(L−1)＋1 | 第 L 號 bbox：`{xmin 8 | xmax 8 | ymin 8 | ymax 8}`，xmin 在最高 byte（bit31–24），ymax 在最低 byte |
| 4＋2·n_lab＋i | 第 i 筆等價對：`{小號 16 | 大號 16}`，小號在高 16 bit（i 從 0 起） |

有效長度 ＝ `4 + 2*n_lab + n_pair` 個 word，最多 12292（n_lab、n_pair 上限都是 4096）；BRAM_OUT 有 16384 格，後面是殘值，**不要讀也不要信**。

例：coins → n_lab 23、n_pair 66、t 81 → 有效 116 格。

### 3-4 cache 規則（一定要做）

CDMA 走 HP0 直接讀寫 DDR，**不經過 ARM 的 cache**：

| 時機 | 做什麼 | 不做會怎樣 |
|---|---|---|
| CPU 寫完 `inbuf`、叫 CDMA 搬**之前** | `inbuf.flush()` | CDMA 搬到 cache 還沒寫回 DDR 的舊資料 |
| CDMA 把結果搬進 `outbuf` **之後**、CPU 讀之前 | `outbuf.invalidate()` | CPU 讀到 cache 裡的舊值（常見症狀：全 0 或上一張的結果） |

---

## 4. 你要寫的東西

### 4-1 `pynq/count_driver.py` 函式清單

**檔案頂端不能 `import pynq`**（要能在電腦上 import 來測）。只 import `numpy`、`PIL.Image`、`time`。

| 函式 | 輸入 | 輸出 | 規則 |
|---|---|---|---|
| `load_rgb(path)` | 圖檔路徑 | `uint8` 陣列 128×128×3 | **固定順序**：`Image.open(path).resize((128,128)).convert('RGB')` → `np.asarray(..., dtype=np.uint8)`（和 gen_testdata 的 `load_image` 同順序，否則像素可能差一點、數量可能變） |
| `pack_px(rgb)` | 128×128×3 uint8 | `uint32` 一維 16384 | 用 numpy 向量化（不要 for 迴圈）：`(R<<16)|(G<<8)|B`，先轉 uint32 再位移，最後 `.ravel()`。結果必須 `== golden.pack_rgb(rgb).ravel()` |
| `out_len(o)` | 至少前 2 格的陣列 | int | `4 + 2*int(o[0]) + int(o[1])` |
| `parse_out(o)` | 陣列（長度 ≥ out_len，可以更長） | `(stats, pairs, t)` | `stats`：list，每列 `[area, xmin, xmax, ymin, ymax]`，全是 Python `int`；`pairs`：list of `(small, big)` tuple，全是 `int`；`t`：int。**只讀有效長度內的格子** |
| `cdma_copy(cdma, src, dst, nbytes, timeout=1.0)` | CDMA 物件、來源／目的實體位址、byte 數 | 無 | 等 `CDMASR & 0x2` → 寫 SA、DA → 寫 BTT → 再等 Idle。兩次等待都有 timeout；逾時或 `CDMASR & 0x70 != 0` → `raise RuntimeError(f"CDMA 錯誤 CDMASR=0x{sr:08X}")` |
| `run_hw(ip, cdma, inbuf, outbuf, rgb, invert=0, timeout=1.0)` | IP、CDMA 物件；兩個 buffer（呼叫者先 allocate）；照片 | dict（下表） | 照 §4-2 的順序 |

`run_hw` 回傳的 dict：

| key | 型別 | 內容 |
|---|---|---|
| `stats`、`pairs`、`t` | 同 parse_out | |
| `ovf` | bool | `STATUS & 2 != 0` |
| `cycles` | int | 讀 CYCLES |
| `times` | dict（秒，`time.perf_counter()` 量） | `xfer_in`（pack＋寫 inbuf＋flush＋CDMA 搬進）、`accel`（寫 CONFIG＋start 到 done、寫回 start=0）、`xfer_out`（搬表頭＋搬全部＋invalidate＋parse） |

`run_hw` **不做**後處理（那是 P2 的 `finish()`），也不判斷 count；它只回報 `ovf`。

### 4-2 `run_hw` 的順序（照這個寫）

| 步 | 動作 |
|---|---|
| 1 | `ip.write(CTRL, 0)`（清乾淨） |
| 2 | `inbuf[:] = pack_px(rgb)`；`inbuf.flush()`；`cdma_copy(cdma, inbuf.physical_address, BRAM_IN_ADDR, 16384*4)` |
| 3 | `ip.write(CONFIG, invert)`；`ip.write(CTRL, 1)` |
| 4 | 輪詢 `ip.read(STATUS) & 1` 直到 1（逾時 → `RuntimeError`，訊息含 STATUS 值） |
| 5 | `st = ip.read(STATUS)`；`cyc = ip.read(CYCLES)` |
| 6 | `ip.write(CTRL, 0)`；輪詢直到 `STATUS & 1 == 0`（逾時 → RuntimeError） |
| 7 | **先搬表頭**：`cdma_copy(cdma, BRAM_OUT_ADDR, outbuf.physical_address, 4*4)`；`outbuf.invalidate()`；`L = out_len(outbuf)`；`L > 16384` → RuntimeError（表頭壞了） |
| 8 | **再搬需要的長度**：`cdma_copy(cdma, BRAM_OUT_ADDR, outbuf.physical_address, L*4)`；`outbuf.invalidate()` |
| 9 | `stats, pairs, t = parse_out(outbuf)` |

為什麼分兩次搬：BRAM_OUT 有 64 KB，但 coins 只有 116 格有效；先拿 4 格知道長度，再只搬需要的，省時間。

### 4-3 呼叫方式（notebook 裡）

```python
from pynq import Overlay, allocate
import count_driver as D, golden as G
ol = Overlay('count.bit')
ip, cdma = ol.count_ip_0, ol.axi_cdma_0
inbuf  = allocate(shape=(16384,), dtype=np.uint32)   # 只要一次，重複用
outbuf = allocate(shape=(16384,), dtype=np.uint32)
res = D.run_hw(ip, cdma, inbuf, outbuf, D.load_rgb('testimg/coins.png'), invert=0)
```

### 4-4 `pynq/export_test_images.py`

在電腦上執行一次，把 6 張測試圖存成 128×128 RGB PNG 到 `pynq/testimg/`：`black.png edge.png ushape.png dots.png coins.png coins_inv.png`（用 `make_images()`，coins_inv＝`255 - coins`）。PNG 是無損的，板上讀回來和電腦上一模一樣。另存 `pynq/testimg/invert.txt`：每行 `圖名 invert`（只有 coins_inv 是 1）。

### 4-5 `pynq/test_parse_out.py`（電腦上跑，不需要板子）

| 項目 | 規定 |
|---|---|
| 執行 | `python pynq/test_parse_out.py`（任何資料夾都能跑：程式自己用 `__file__` 找到 repo 根，把 `golden/` 和 `pynq/` 加進 `sys.path`） |
| 期望的 BRAM_OUT | 測試程式裡自己寫一個 `golden_bram_out(rgb, invert)`：跑 golden 的 gray→gauss→hist→otsu→binarize→ccl，照 §3-3 版面組成 word 清單。若 `tb/data/<圖>/ip_out.hex` 存在，**也讀進來，必須和它完全相同**（不存在就跳過這一項，印一行 `skip ip_out.hex`） |
| 模擬殘值 | 組好的 word 清單放進長度 16384 的 `np.uint32` 陣列，**有效長度之後全部填 `0xDEADBEEF`**（測 parse_out 不會讀超過） |
| 比對 | ① `pack_px(rgb) == G.pack_rgb(rgb).ravel()` ② `out_len == 4+2·len(stats)+len(pairs)` ③ `parse_out` 的 stats／pairs／t 和 golden 的完全相同（golden 是 numpy 整數，先轉 int 再比）④ `G.postprocess(stats, pairs)[0]` 等於下表 |
| 期望數量 | black 0、edge 2、ushape 1、dots 0、coins 10、coins_inv 10（invert=1） |
| 例外 | 每張圖用 `try/except` 包起來，任何例外（例如壞掉的 pairs 讓 postprocess 索引超出範圍）都算這張 FAIL，繼續下一張 |
| 輸出 | 每張圖一行 `PASS test_parse_out <圖>` 或 `FAIL test_parse_out <圖> (原因)`；最後 `==== PASS x / FAIL y ====`；有 FAIL 時 `sys.exit(1)` |

參考數字（拿來對你的 golden_bram_out）：

| 圖 | n_lab | n_pair | t | 有效長度 | 數量 |
|---|---|---|---|---|---|
| black | 0 | 0 | 0 | 4 | 0 |
| edge | 2 | 0 | 63 | 8 | 2 |
| ushape | 2 | 1 | 111 | 9 | 1 |
| dots | 1024 | 0 | 47 | 2052 | 0 |
| coins | 23 | 66 | 81 | 116 | 10 |
| coins_inv | 23 | 66 | 171 | 116 | 10 |

### 4-6 notebook 骨架（`pynq/make_notebook.py` 產生 `pynq/count_pynq.ipynb`）

用 Python 組 notebook（每格內容寫成字串、`json.dump` 成 .ipynb；寫法看 `18_範例專題_Canny/pynq/make_notebook.py`）。**為什麼不直接改 .ipynb**：.ipynb 是 JSON，兩個人同時改一定 merge 衝突；改 .py 再重產就不會。

你建立整份骨架，每一節用 markdown 標題分開，**P2／P3／P4 的節先放一個 markdown 佔位**（`## 4. 後處理與畫框（P2）` 等），他們之後只改自己那節：

| 節 | 誰 | 內容 |
|---|---|---|
| 0. 載入 | P1 | `import time`、`import numpy as np`、`import count_driver as D`、`import golden as G`、`from pynq import Overlay, allocate, Clocks`；`ol = Overlay('count.bit')`、印 `ol.ip_dict.keys()`；`ip, cdma = ol.count_ip_0, ol.axi_cdma_0`；allocate `inbuf`、`outbuf`；印 `Clocks.fclk0_mhz`。**這些變數名（`D G ol ip cdma inbuf outbuf time np`）後面各節都會用，不要改** |
| 1. 跑一張 | P1 | 定義 `IMG = 'testimg/coins.png'`、`INVERT = 0`、`rgb = D.load_rgb(IMG)`；`res = D.run_hw(ip, cdma, inbuf, outbuf, rgb, INVERT)`；印 t、n_lab、n_pair、cycles、ovf、times。**`rgb`、`INVERT`、`res` 給 P2 那節用，名字不要改**；換照片只改 `IMG`／`INVERT` 兩行 |
| 2. 6 張測試圖逐項比對 | P1 | 對 `testimg/` 6 張：硬體 `run_hw` vs golden（gray→…→ccl）比 t、stats、pairs，再比 `postprocess` 數量；每張印 `PASS/FAIL <圖>`＋cycles |
| 3. 假 IP 模式 | P1 | 一個開關 `DUMMY = False`；True 時只跑一次 `run_hw`（任何圖），期望 parse 出 ushape 的答案：n_lab 2、n_pair 1、t 111，`postprocess` 數量 1、物體 `[8090, 10, 126, 10, 119]` |
| 4. 後處理與畫框 | P2 | 佔位 |
| 5. 純軟體 baseline | P3 | 佔位 |
| 6. 效能比較 | P4 | 佔位 |

**板上要放的檔**（Jupyter 新資料夾 `count`，全部放同一層）：`count.bit`、`count.hwh`（S1／S2 產生）、`golden.py`（從 `golden/` 複製，不改）、`count_driver.py`、`count_pynq.ipynb`、`testimg/`（整個資料夾）、`photos/`（P5 的照片，有了再放）。之後 P2／P3／P4 的 .py 也放同一層。

---

## 5. 遇到 X 就做 Y

| 狀況 | 決定 |
|---|---|
| `tb/data/<圖>/ip_out.hex` 不存在 | 正常（測資卡可能還沒產這個檔）→ 只用 `golden_bram_out` 比，印 skip |
| golden 回傳的是 `np.uint32` | 比對前一律 `int()`；parse_out 輸出也一律 Python int（P2 的 postprocess、P4 的表格都吃 int） |
| `STATUS` bit1（ovf）＝1 | `run_hw` 照常搬回、照常 parse，`ovf=True` 回傳；**不要 raise**。是否顯示 −1 由 P2 的 `finish()` 決定（規則：ovf → count＝−1、objects＝[]，同 golden run_all） |
| 等 done 逾時 | raise，訊息含 STATUS、CTRL 讀值。常見原因：上一次沒寫回 CTRL=0（所以步驟 1 先寫 0）、bitstream 不是你以為的那份 |
| CDMASR 有 0x40（位址解碼錯） | 位址和 Address Editor 不一致；先 `cdma.write(CDMACR, 0x4)` reset，再檢查 0xC000_0000／0xC200_0000 |
| 表頭 `out_len > 16384` | raise；通常是沒 invalidate 讀到垃圾，或 IP 根本沒寫 |
| `allocate` 失敗（記憶體不足） | 你在迴圈裡重複 allocate 了 → 只在最上面要一次；必要時 Kernel → Restart |
| 想改成一次搬全部 16384 格 | 可以當除錯手段，但正式版照 §4-2 分兩次 |
| 想用 `pynq.lib.dma` 或 `pynq.mmio` 其他寫法 | 不要。照本規格用 `ip.read/write`、`cdma.read/write`（DefaultIP 的方法） |
| 照片不是正方形 | `load_rgb` 照規定直接 resize（會壓扁）；拍照時取 1:1 是 P5 的事 |
| 板子還沒好／S1 還沒好 | 先做 §4-1（除了 run_hw 的實測）、§4-4、§4-5，全部在電腦上能驗 |
| 函式內部寫法、變數名、notebook 文字 | 自由決定，不影響別人；**函式名、參數、回傳格式照 §4-1**，P2／P4 依賴它 |

---

## 6. 指令

```
python pynq/export_test_images.py        # 產生 pynq/testimg/*.png
python pynq/test_parse_out.py            # 6 張圖 PASS/FAIL
python pynq/make_notebook.py             # 產生 pynq/count_pynq.ipynb
```

環境：Python 3、numpy、Pillow（電腦上）；板上 PYNQ 3.0.x 已內建 numpy、Pillow、matplotlib。
板子連線：電腦有線網路固定 IP 192.168.2.1／255.255.255.0；瀏覽器 `http://192.168.2.99:9090`，密碼 `xilinx`。

---

## 7. 驗收（全部做到就完成，截圖貼在 issue）

| # | 測試 | 期望 |
|---|---|---|
| 1 | `python pynq/test_parse_out.py` | 6 行 PASS，`PASS 6 / FAIL 0`，exit code 0 |
| 2 | 故意把 parse_out 的 bbox 解析改成 xmin 取最低 byte | 除了 black 以外都 FAIL，exit code 非 0（證明測試有在比），改回 |
| 3 | 故意把 parse_out 的 pairs 改成「從 4+2·n_lab 一路讀到陣列結尾」 | 全部 FAIL（0xDEADBEEF 被當成等價對），改回 |
| 4 | `python -c "import sys; sys.path.insert(0,'pynq'); import count_driver"` 在沒裝 pynq 的電腦 | 不報錯 |
| 5 | 板上（S1 假 IP）notebook 第 3 節 | parse 出 n_lab 2、n_pair 1、t 111，postprocess 數量 1 |
| 6 | 板上（S2 真 IP）notebook 第 2 節 | 6 張 PASS（S2 完成後才能做；做完補截圖） |
| 7 | 板上同一個 kernel 連跑第 1 節 5 次 | 每次結果一樣、不報記憶體錯 |

---

## 8. 常見坑

- 忘了 `flush()`／`invalidate()`：第一次可能剛好對（cache 還沒髒），換一張圖才錯。**兩個都要寫**。
- `pack_px` 沒先轉 uint32 就位移：uint8 左移 16 會溢位變 0。
- bbox 的 byte 順序：`xmin` 在最高 byte，`ymax` 在最低（`(bb >> 24) & 0xFF` 是 xmin）。
- pairs 是 `(小, 大)`：小號在高 16 bit。
- 用 `Image.open(...).convert('RGB').resize(...)`（先 convert 再 resize）對 RGBA 圖可能和 golden 差一點 → 一律照 §4-1 的順序。
- 板上 notebook 的工作資料夾就是 notebook 所在資料夾，所有檔放同一層，路徑用相對的。

---

## 9. Q&A 可能被問

- 為什麼要先搬表頭再搬全部？最壞情況要搬幾格？（12292）
- flush 和 invalidate 各在什麼時候做？為什麼 HP0 會有 cache 不一致？
- 四步握手為什麼要 PS 把 start 寫回 0？如果不寫回 0 再按一次 start 會怎樣？
- STATUS bit1 是什麼？為什麼溢位時不退回用軟體算，而是回報 −1？
- `[空|R|G|B]` 這種排法 IP 端怎麼拆？為什麼一格用 32 bit？
- `parse_out` 怎麼確保不會讀到上一張圖留下的殘值？

---

## 冷測試後補充（12-23，和上文衝突時以這節為準）

1. **逾時訊息**：所有等待（CDMA Idle、STATUS done、done 清掉）逾時都丟 `RuntimeError`，訊息裡同時印 CTRL、STATUS、CDMASR 的值。CDMASR 錯誤位（`&0x70`）每次輪詢都要檢查。
2. **計時邊界**：`CTRL=0` 不計時；`xfer_in`＝送入 CDMA 開始到 Idle；`accel`＝寫 CONFIG＋start 到 done 清掉；`xfer_out`＝讀回 CDMA＋parse_out。
3. `invert` 寫 CONFIG 前轉 `int`。
4. **notebook 第 2 節**：比對 `ovf` 和 golden 是否一致；ovf=0 時才比 count。`testimg/invert.txt` 格式＝每行 `圖名 invert`。
5. 第 3 節（dummy 檢查）只在 `DUMMY=True` 時印 `PASS／FAIL dummy IP`；False 時不印。
6. 若 STATUS 顯示 done 但 CYCLES＝0：照常回傳，不特別處理（times 裡照記），在 notebook 印出 CYCLES 讓人看得到。
7. 文中提到的 `27_介面約定_草案.md` 已被本規格與 `docs/02_合約_最終port.md` 取代，找不到不用找。
8. **commit**：`pynq/count_driver.py`、`test_parse_out.py`、`export_test_images.py`、`make_notebook.py`、產生的 `count_pynq.ipynb`、`testimg/`。訊息「P1: driver+notebook」。
