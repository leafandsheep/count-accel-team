# P2 交接規格：PS 後處理＋在原圖上畫框＋印數量

> 給接手的同學（和你的 AI）。看完這份應該不用再問就能做完、自己驗收。卡住就在 P2 的 issue 底下留言。
> 難度 ★（一個晚上）。要會一點 Python、matplotlib。**完全不需要板子就能做完並驗收**（板上只是最後再跑一次）。

---

## 0. 這張卡在專題裡做什麼（一句話）

硬體只給「暫時編號的統計表＋等價對」，**PS 要把同一個物體的碎片合併、丟掉太小的雜點，得到數量和每個物體的框，畫在照片上給人看**。這就是 demo 時大家看到的那張圖。

**系統全貌**（你負責標 ★ 的部分）：

```
照片 128×128 →（PS）轉 [空|R|G|B] → CDMA 搬進 BRAM_IN
  → （PL）灰階 → 高斯 → 直方圖 → Otsu 門檻 → 第二趟重算 → 二值化 → CCL 連通標記 → 寫回 BRAM_OUT
  → CDMA 搬回 DDR →（PS，P1）解析成 stats／pairs
  →★（PS）合併等價對＋面積過濾（呼叫 golden.postprocess）→★ 數量＋框畫在原圖
```

---

## 1. 你能動什麼、不能動什麼

| 檔案 | 你要不要動 |
|---|---|
| `pynq/display.py` | ✅ **你寫** |
| `pynq/test_display.py` | ✅ **你寫**（電腦上驗收用） |
| `pynq/make_notebook.py` 的「4. 後處理與畫框（P2）」那一節 | ✅ 你寫（只改自己那節） |
| `out/result_<圖名>.png` | ✅ 你的程式產生，給報告／簡報用，要 commit |
| `golden/golden.py` | ⛔ 永遠不改（後處理**直接呼叫** `golden.postprocess`，不要自己重寫） |
| `pynq/count_driver.py` | ⛔ P1 的，只 import |

---

## 2. 已有的材料

| 材料 | 在哪 |
|---|---|
| golden | `golden/golden.py`：`postprocess(stats, pairs)`、`run_all(rgb, invert)`、`MIN_AREA = 20` |
| 測試圖 | `golden/gen_testdata.py` 的 `make_images()` → `black edge ushape dots coins`；`coins_inv`＝`255 - coins`、`invert=1` |
| 載入照片 | P1 的 `count_driver.load_rgb(path)`（固定順序 `Image.open(path).resize((128,128)).convert('RGB')`）。P1 還沒好時，你在自己檔案裡用同一行 |
| P1 `run_hw` 回傳 | dict：`stats`（list of `[面積, xmin, xmax, ymin, ymax]`）、`pairs`（list of `(小, 大)`）、`t`、`ovf`（bool）、`cycles`、`times` |

**golden.postprocess 的規則（完整）**：

```
輸入 stats：每個暫時編號一列 [面積, xmin, xmax, ymin, ymax]（第 L 號在 stats[L-1]，L 從 1 起）
     pairs：等價對 [(小, 大), ...]
步驟：
  1. 合併：並查集，小號當代表；同一組的面積相加，bbox 取 min(xmin)、max(xmax)、min(ymin)、max(ymax)
  2. 過濾：合併「之後」面積 < MIN_AREA（20）的丟掉
輸出 count  ：物體數量
     objects：count 列，每列 [面積, xmin, xmax, ymin, ymax]（照代表號由小到大）
回傳 (count, objects)
```

**溢位規則（同 golden.run_all，27_ §五）**：硬體 STATUS bit1＝1（P1 回傳 `ovf=True`）→ 結果不可信 → **不呼叫 postprocess，count＝−1、objects＝[]**。

座標規則：x＝橫向位置（由左到右 0–127），y＝直向位置（由上到下 0–127），左上角 (0,0)。bbox 的 xmin／xmax 是**包含**的（像素 xmax 也屬於物體）。

---

## 3. 你要寫的函式（`pynq/display.py`）

頂端只 import `numpy`、`matplotlib`、`golden`；**不能 import pynq**（要能在電腦上跑）。

| 函式 | 輸入 | 輸出 | 規則 |
|---|---|---|---|
| `finish(stats, pairs, ovf=False)` | P1 的解析結果 | `(count, objects)` | `ovf` 為真 → `(-1, [])`；否則 `return golden.postprocess(stats, pairs)` |
| `draw_result(rgb, count, objects, title='', save=None, ax=None)` | 128×128×3 照片、finish 的結果 | matplotlib `Figure` | 見下表 |
| `show_hw_vs_sw(rgb, hw, sw, save=None)` | `hw`、`sw` 都是 `(count, objects)` | Figure | 左右兩張 `draw_result`，左「hardware count = N」、右「software count = N」；下方或標題印「一致」／「不一致」（比較 count 與 objects 完全相同） |

`draw_result` 的畫法：

| 項目 | 規定 |
|---|---|
| 底圖 | `ax.imshow(rgb, interpolation='nearest')`（128 px 放大顯示不要糊掉）；`figsize=(5, 5)`；`ax.axis('off')` |
| 框 | 每個物體 `matplotlib.patches.Rectangle((xmin-0.5, ymin-0.5), xmax-xmin+1, ymax-ymin+1, fill=False, edgecolor='lime', linewidth=1.5)`（−0.5／+1 是因為 imshow 的像素中心在整數座標，框要包住整個像素） |
| 編號 | 每個框左上角寫序號 1、2、3…（`ax.text`，小字、lime 色），方便 demo 時一個一個對 |
| 標題 | `f'{title} count = {count}'`；count＝−1 時標題改成 `'{title} OVERFLOW: result untrustworthy'`，不畫框 |
| 存檔 | `save` 有給 → `fig.savefig(save, dpi=150, bbox_inches='tight')` |
| 回傳 | Figure（notebook 裡會自動顯示；腳本裡用 `plt.close(fig)` 避免開一堆視窗） |

另外印文字（`print`）：`數量 = N`，以及每個物體一行 `#i 面積 a  x [xmin, xmax]  y [ymin, ymax]`。

---

## 4. notebook 的「4. 後處理與畫框（P2）」節

（`pynq/make_notebook.py` 裡只改這一節；骨架由 P1 建。）

```python
import display as V
count_hw, objs_hw = V.finish(res['stats'], res['pairs'], res['ovf'])
count_sw, objs_sw, _ = G.run_all(rgb, INVERT)
V.show_hw_vs_sw(rgb, (count_hw, objs_hw), (count_sw, objs_sw), save='result_coins.png')
```

`res` 是第 1 節 P1 `run_hw` 的回傳；`rgb`、`INVERT` 也在第 1 節定義（換照片只改第 1 節的 `IMG`／`INVERT`）。

板上 `G.run_all` 是純 Python，ARM 上一張要好幾秒，正常；它在這裡只是拿來對答案（「一致」），速度比較是 P4 的事。

---

## 5. `pynq/test_display.py`（電腦上跑，不需要板子）

| 項目 | 規定 |
|---|---|
| 執行 | `python pynq/test_display.py`（任何資料夾都能跑；用 `__file__` 找 repo 根，把 `golden/`、`pynq/` 加進 `sys.path`） |
| 做什麼 | 對 6 張測試圖：跑 golden 的 gray→gauss→hist→otsu→binarize→ccl 得到 stats、pairs（模擬「硬體解析結果」），`finish` → (count, objects)；同時 `run_all` 得到軟體的 (count, objects)；**count 和 objects 都要完全相同**（objects 每格轉 int 再比），且 count 等於下一列的期望數量 |
| 期望數量 | black 0、edge 2、ushape 1、dots 0、coins 10、coins_inv 10 |
| 圖 | 每張存 `out/result_<圖名>.png`（用 `draw_result`）；coins 另存 `out/result_coins_hw_vs_sw.png`（用 `show_hw_vs_sw`） |
| 溢位 | 另測一行：`finish(stats, pairs, ovf=True)` 必須回傳 `(-1, [])`，`draw_result(rgb, -1, [])` 不報錯 |
| 檢查框數 | 讀回 Figure：`len(ax.patches) == count`（每張圖） |
| 輸出 | 每張一行 `PASS test_display <圖>`／`FAIL ...`，加一行 `PASS test_display overflow`；最後 `==== PASS x / FAIL y ====`；有 FAIL 時 `sys.exit(1)` |
| matplotlib | 開頭 `import matplotlib; matplotlib.use('Agg')`（不開視窗，存檔就好） |

---

## 6. 遇到 X 就做 Y

| 狀況 | 決定 |
|---|---|
| 想改 MIN_AREA、想改合併規則 | ⛔ 不行。golden 是唯一標準答案，硬體和軟體共用同一份後處理 |
| P1 的 `count_driver` 還沒寫 | 你的測試直接用 golden 產生 stats／pairs（§5 就是這樣），不用等 |
| stats 裡是 numpy 整數 | postprocess 吃得下；但比較 objects 前一律轉 `int` |
| 想畫在原始高解析度照片上 | 不要。畫在**實際送進硬體的那張 128×128**；這樣框和像素一一對應，Q&A 好解釋 |
| count＝0 | 照常畫圖，標題 `count = 0`，沒有框 |
| 物體很多、編號字疊在一起 | 字體改小（`fontsize=6`）即可，自由決定 |
| 框的顏色、字體、版面 | 自由決定（lime 只是建議），不影響別人 |
| 函式名、參數、回傳格式 | ⛔ 照 §3，P4／G3 依賴它 |

---

## 7. 指令

```
python pynq/test_display.py
python pynq/make_notebook.py      # 重新產生 notebook（改完你那節後）
```

板上：把 `pynq/display.py` 上傳到板子的 `count` 資料夾（和 `golden.py`、`count_driver.py`、notebook 同一層）。

---

## 8. 驗收（全部做到就完成，截圖貼在 issue）

| # | 測試 | 期望 |
|---|---|---|
| 1 | `python pynq/test_display.py` | 7 行 PASS（6 張＋overflow），exit code 0 |
| 2 | 打開 `out/result_coins.png` | **10 個框**，每個框包住一枚硬幣，標題 `count = 10` |
| 3 | 打開 `out/result_coins_inv.png` | 也是 10 個框（白底黑幣、invert=1） |
| 4 | 故意把 `finish` 改成忽略 pairs（`postprocess(stats, [])`） | ushape（數量變 2）、coins、coins_inv（數量剛好還是 10，但物體的面積／框不同）會 FAIL，exit code 非 0；改回。這一項證明「只比數量不夠，要比 objects」 |
| 5 | 板上（P1＋S2 完成後）notebook 第 4 節 | 左右兩張都是 10 個框，顯示「一致」 |

---

## 9. 常見坑

- 框差半格：`Rectangle` 的左上角要 `-0.5`，寬高要 `+1`，否則框會切掉物體邊緣一排像素。
- x、y 搞反：`stats` 一列是 `[面積, xmin, xmax, ymin, ymax]`，Rectangle 要的是 `(x, y)`＝`(xmin, ymin)`。
- 在迴圈裡 `plt.figure()` 不關 → 記憶體爆、跑很慢 → 存完 `plt.close(fig)`。
- 溢位時還去呼叫 postprocess：規則是**不呼叫**，直接 −1。

---

## 10. Q&A 可能被問

- 為什麼合併等價對放在 PS 做，不放在硬體？（資料量小、順序不規則、並查集不好平行化）
- 為什麼要「先合併再過濾」？反過來會怎樣？（一個物體被切成幾塊、每塊都 <20 會被誤丟）
- MIN_AREA 為什麼是 20？（模糊後雜點很小；dots 測試圖每點面積 <20，全被濾掉）
- 溢位時為什麼回報 −1 而不是照算？
- 框座標從哪裡來？為什麼 bbox 合併是取 min／max？

---

## 冷測試後補充（12-23，和上文衝突時以這節為準）

1. **`pynq/make_notebook.py` 是 P1 的產出**。P1 還沒合併前：把你第 4 節的 `md()`／`code()` 內容先存成 `pynq/notebook_section4_P2.py`（不要自己另建 make_notebook.py），P1 進 repo 後再貼進去重產 notebook。`pynq/` 不存在就自己建。⚠️ repo 裡 `18_範例專題_Canny/pynq/make_notebook.py` 是別的專案，不要用。
2. **coins_inv**：在測試裡自己做 `255 - coins`、`invert=1`，不要改 make_images()。
3. `golden.run_all` 回傳 **三個值** `(count, objects, times)`；上文某些地方只寫兩個，以三個為準。
4. **字型**：板子上可能沒有中文字型 → 圖上文字一律用英文（例如 `match`／`MISMATCH`、`OVERFLOW`）；中文只用在 print 輸出。
5. `show_hw_vs_sw` 的標題用 `hardware count = N`／`software count = N`；count＝-1 時改成 `hardware: OVERFLOW`。
6. 「數量＝N」與每個物件那幾行由 `draw_result` 印。圖由呼叫端關閉。
7. 驗收 #4（忽略 pairs）：coins 的數量碰巧仍是 10，所以測試**必須比對物件清單**，不能只比數量。
8. **commit**：`pynq/display.py`、`test_display.py`、`notebook_section4_P2.py`（P1 合併後可刪）、`out/result_*.png`。訊息「P2: display」。
