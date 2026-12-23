# P3 交接規格：純軟體 baseline（同一套演算法全在 ARM 上跑）＋計時

> 給接手的同學（和你的 AI）。看完這份應該不用再問就能做完、自己驗收。卡住就在 P3 的 issue 底下留言。
> 難度 ★★。要會 Python＋numpy。**電腦上就能寫完、驗完正確性**；板上只是量時間。

---

## 0. 這張卡在專題裡做什麼（一句話）

課程**規定**要有「同一個核心功能、全部在 PS（ARM）上跑的純軟體版本」當效能比較基準。你做出這個 baseline，並**公平地**量出每一站花多少時間，給 P4 做「硬體 vs 軟體」的比較。

**系統全貌**（baseline 把這整條都用軟體跑，不碰 PL）：

```
照片 128×128 → 灰階 → 高斯 → 直方圖 → Otsu 門檻 → 二值化 → CCL 連通標記 → 合併等價對＋面積過濾 → 數量＋框
（硬體版：灰階～CCL 在 PL 的 count_ip 裡跑，前後由 PS 搬資料、後處理）
```

---

## 1. 你能動什麼、不能動什麼

| 檔案 | 你要不要動 |
|---|---|
| `pynq/baseline.py` | ✅ **你寫** |
| `pynq/test_baseline.py` | ✅ **你寫**（電腦上驗正確性） |
| `pynq/make_notebook.py` 的「5. 純軟體 baseline（P3）」那一節 | ✅ 你寫（只改自己那節） |
| `out/baseline_times.csv` | ✅ 板上量完下載回來 commit |
| `golden/golden.py` | ⛔ **永遠不改**——即使你發現它慢。要改的版本寫在 `pynq/baseline.py` |

---

## 2. 已有的材料

`golden/golden.py` 的 `run_all(rgb, invert)`（原始碼節錄）：

```python
def run_all(rgb, invert=0):
    """流程：pack_rgb → gray → gauss → hist → otsu → binarize → ccl → postprocess
    溢位（ccl 的 ovf＝1）：不呼叫 postprocess，回傳 count＝−1、objects＝[]；times 照樣回傳，post＝0、total＝six
    times：每站花的秒數 dict
      {'pack'（只記錄，不算進 six／total；硬體端是 PS 寫 BRAM 前做的事）,
       'gray', 'gauss', 'hist', 'otsu', 'binarize', 'ccl', 'post',
       'six'  （gray～ccl 前六站合計，對照 IP 運算時間）,
       'total'（全部合計，對照硬體端到端）}
    回傳 (count, objects, times)
    """
    t0 = time.perf_counter(); px = pack_rgb(rgb)
    t1 = time.perf_counter(); gr = gray(px)
    t2 = time.perf_counter(); gs = gauss(gr)
    t3 = time.perf_counter(); hi, S_total = hist(gs)
    t4 = time.perf_counter(); t = otsu(hi, S_total)
    t5 = time.perf_counter(); bi = binarize(gs, t, invert)
    t6 = time.perf_counter(); stats, pairs, labeled, ovf = ccl(bi)
    t7 = time.perf_counter()
    if ovf == 1:  ... return -1, [], times（post=0, six=t7-t1, total=t7-t1）
    totalcount, obj = postprocess(stats, pairs)
    t8 = time.perf_counter()
    times = {pack:t1-t0, gray:t2-t1, gauss:t3-t2, hist:t4-t3, otsu:t5-t4,
             binarize:t6-t5, ccl:t7-t6, post:t8-t7, six:t7-t1, total:t8-t1}
    return totalcount, obj, times
```

**問題：golden 的 `gauss()` 會先呼叫 `window3x3(g)`**，它建一整張 128×128×9 的表（還有 border 表）再查表。這是為了產生 win3x3 的測試資料，**不是合理的軟體寫法**；用它量時間，軟體會被灌慢、加速比被灌水（助教會問）。

golden 的 gauss 規則（你的新版必須逐格一樣）：
```
輸入 g ：128×128，每格 0–255（gray 的輸出）
內圈：3×3 權重 [1 2 1; 2 4 2; 1 2 1]，九格加權和 >> 4（無條件捨去）
邊界：最外一圈（x=0、x=127、y=0、y=127）不做加權，直接輸出原灰階值
輸出 128×128，dtype np.uint32
```

參考（在一台 Mac 上量的，只看比例）：golden `gauss` 約 155 ms，不建表的同風格版本約 46 ms（約 3.4 倍）；golden `run_all` 的 `six` 約 207 ms。ARM Cortex-A9 會慢很多倍（板上自己量）。

其他：`golden/gen_testdata.py` 的 `make_images()` → `black edge ushape dots coins`；`coins_inv`＝`255 - coins`、`invert=1`。P1 的 `count_driver.load_rgb(path)` 載照片。

---

## 3. 你要寫的東西

### 3-1 `pynq/baseline.py`

頂端只 import `time`、`numpy`、`golden as G`；不能 import pynq。

| 函式 | 規則 |
|---|---|
| `gauss_notable(g)` | 和 `G.gauss(g)` **逐格相同**的結果，但**不建 window 表**：直接雙層迴圈，內圈用 `g[i-1][j-1] + 2*g[i-1][j] + …` 九項加權 `>> 4`，邊界直接抄 `g[i][j]`。**保持和 golden 同樣的逐格 Python 迴圈風格**（不要改成 numpy 向量化——那是 §3-3 的選做） |
| `run_all_fast(rgb, invert=0)` | 和 `G.run_all` **完全同結構、同 times 的 key、同溢位規則**，唯一差別是 gauss 那一行換成 `gauss_notable`。其他站都直接呼叫 `G.pack_rgb`、`G.gray`、`G.hist`、`G.otsu`、`G.binarize`、`G.ccl`、`G.postprocess` |
| `time_baseline(rgb, invert=0, n=5, fn=run_all_fast)` | 先跑 1 次暖身（不記），再跑 n 次；回傳 dict：`count`、`objects`（最後一次的）、`n`、`median`（每個 key 各自取中位數的 dict）、`runs`（n 份原始 times，list） |
| `save_times_csv(path, results)` | `results` 是 `{圖名: time_baseline 的回傳}`；寫 CSV：欄位 `image, key, median_ms, n`，一列一個（圖, key），毫秒保留 3 位小數 |

為什麼每站各自取中位數，而不是取「total 中位數那一次」的各站：每站自己的雜訊不一樣，各自取中位數比較穩；`six`、`total` 也各自取中位數（所以各站中位數加起來不一定剛好等於 total 中位數，正常，報告註明即可）。

### 3-2 `pynq/test_baseline.py`（電腦上跑）

| 項目 | 規定 |
|---|---|
| 執行 | `python pynq/test_baseline.py`（任何資料夾都能跑；用 `__file__` 找 repo 根，把 `golden/`、`pynq/` 加進 `sys.path`） |
| 比對 1 | 6 張圖：`gauss_notable(g)` 和 `G.gauss(g)` 逐格相同（`np.array_equal`），g＝`G.gray(G.pack_rgb(rgb))` |
| 比對 2 | 6 張圖：`run_all_fast` 和 `G.run_all` 的 count、objects 完全相同；count 等於期望 black 0、edge 2、ushape 1、dots 0、coins 10、coins_inv 10（invert=1） |
| 比對 3 | `run_all_fast` 回傳的 times 的 key 集合 ＝ `{'pack','gray','gauss','hist','otsu','binarize','ccl','post','six','total'}` |
| 速度 | coins 上 `time_baseline(n=3)`：印 golden gauss 與 gauss_notable 的中位數，**gauss_notable 必須比較快**（否則你沒真的拿掉建表） |
| 輸出 | 每項一行 `PASS test_baseline <項目> <圖>`／`FAIL ...`；最後 `==== PASS x / FAIL y ====`；有 FAIL 時 `sys.exit(1)` |

### 3-3 選做：numpy 向量化版（「強 baseline」）

助教可能問「你的軟體版是純 Python 迴圈，本來就慢，加速比是不是假的？」誠實的回答是再給一個用 numpy 寫的版本：

- `run_all_numpy(rgb, invert=0)`：gray、gauss、hist、binarize 用 numpy 陣列運算（例如 gauss 用切片 `g[:-2,:-2] + 2*g[:-2,1:-1] + …`，hist 用 `np.bincount`），otsu、ccl、postprocess 沿用 golden（ccl 有順序相依，不好向量化）。
- 正確性要求同 §3-2 比對 2（6 張 count、objects 全同）；times key 同。
- 報告裡**兩個 baseline 都列**，不要只挑對自己有利的。做不做由你決定；做了在 P4 的表多一列。

### 3-4 notebook「5. 純軟體 baseline（P3）」節

```python
import baseline as B
names = ['black','edge','ushape','dots','coins','coins_inv']
results = {}
for name in names:
    rgb_i = D.load_rgb(f'testimg/{name}.png')
    results[name] = B.time_baseline(rgb_i, invert=1 if name == 'coins_inv' else 0, n=5)
    print(name, results[name]['count'], {k: round(v*1e3, 1) for k, v in results[name]['median'].items()})
B.save_times_csv('baseline_times.csv', results)
```

跑完在 Jupyter 檔案列表把 `baseline_times.csv` 下載回電腦，放到 `out/baseline_times.csv` commit。

---

## 4. 遇到 X 就做 Y

| 狀況 | 決定 |
|---|---|
| 板上一次 run_all_fast 要好幾秒，跑 6 張×(1+5) 次很久 | 正常（ARM＋純 Python）。先只跑 coins 確認流程；最後一次跑全部時可以去做別的事。若單次 >20 秒，n 改 3，CSV 的 n 欄會記下來 |
| 中位數 vs 平均 | 一律中位數（不受偶發的系統中斷影響） |
| 要不要把 `pack` 算進軟體時間 | 不算（golden 的定義：pack 只記錄，不進 six／total）。純軟體版本來就不需要打包成 32 bit |
| 想順便把 gray、ccl 也改快 | 主 baseline（run_all_fast）只改 gauss，因為只有 gauss 有「建不必要的表」這個不合理處；其他站已經是合理的逐格寫法。想要更快的版本請做 §3-3 選做，另列一列 |
| `ovf` 出現（count＝−1） | 6 張測試圖都不會溢位；若你的照片出現，照 golden 規則回報 −1，times 照記 |
| 電腦上和板上時間差很多 | 正常，報告只用**板上**的數字 |
| Jupyter 其他 cell 正在跑硬體 | 量軟體時不要同時跑別的 cell；量之前 Kernel 不必重啟 |
| CSV 格式、print 樣式 | 只要欄位照 §3-1，其他自由決定 |

---

## 5. 指令

```
python pynq/test_baseline.py
python pynq/make_notebook.py      # 改完你那節後重產 notebook
```

板上：把 `pynq/baseline.py` 上傳到 `count` 資料夾（和 `golden.py`、`count_driver.py`、`testimg/` 同一層）。

---

## 6. 驗收（全部做到就完成，截圖貼在 issue）

| # | 測試 | 期望 |
|---|---|---|
| 1 | `python pynq/test_baseline.py` | 全部 PASS，exit code 0 |
| 2 | 故意把 `gauss_notable` 的中心權重 4 改成 3 | gauss 比對全部 FAIL（black 例外：全 0 圖不受影響也可以），exit code 非 0；改回 |
| 3 | 測試印出的 gauss 時間 | `gauss_notable` 明顯比 golden `gauss` 快（Mac 上約 3 倍） |
| 4 | 板上 notebook 第 5 節 | 6 張的 count 都正確，印出每站中位數（毫秒） |
| 5 | `out/baseline_times.csv` | 已 commit，6 張 × 10 個 key，有 n 欄 |

---

## 7. 常見坑

- `g[i-1][j]` 這種寫法的 g 若是 `np.uint32`，加總不會溢位（最大 16×255）；但**不要**轉成 uint8 再加，會溢位。
- 邊界判斷用 `i==0 or j==0 or i==127 or j==127`，四個條件都要。
- `time.perf_counter()` 才是量短時間用的；不要用 `time.time()`。
- 暖身那一次不要算進去（第一次會載入、配置記憶體，比較慢）。

---

## 8. Q&A 可能被問

- 你的 baseline 和 golden 有什麼不同？為什麼這樣改是「公平」的，而不是故意讓軟體變快或變慢？
- 為什麼用中位數？跑幾次？暖身是什麼？
- 軟體版裡哪一站最慢？為什麼？（對照 P4：硬體為什麼能一拍處理一個像素）
- `six` 和 `total` 各自對照硬體的哪個時間？`pack` 為什麼不算？
- （做了選做的話）numpy 版快多少？為什麼 ccl 沒辦法向量化？

---

## 冷測試後補充（12-23，和上文衝突時以這節為準）

1. **`pynq/make_notebook.py` 與 `pynq/testimg/` 是 P1 卡的產出**。P1 還沒合併前：先完成 `baseline.py` 和 `test_baseline.py`（這兩個不依賴 P1），notebook 第 5 節等 P1 進 repo 後再貼上（程式片段照上文）。`pynq/` 資料夾不存在就自己建。
2. **影像來源**：`from gen_testdata import make_images`（golden/ 底下）拿 5 張；coins_inv＝`255 - coins`、`invert=1` 自己補。
3. **中位數**：n 為偶數取中間兩個的平均；暖身那一次不算進 runs。
4. **只量 gauss 的速度測試**：用一個小包裝函式當 `fn` 傳給 time_baseline，只計 gauss 那段時間、回傳 `(0, [], {'gauss': t})`。
5. **速度檢查是軟門檻**：筆電忙的時候可能只有 1.5 倍；只要 notable 比 golden 快就算過。若低於 1 倍，重跑一次再判。
6. numpy 強基準是選做，不做不扣分；做了就在 P4 表多一列。
7. 筆電上跑出的時間 CSV **不要 commit**，只 commit 板子上量的 `out/baseline_times.csv`。
