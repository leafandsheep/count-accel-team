# P4 交接規格：效能分析（硬體 vs 純軟體，拆搬運／運算／後處理）

> 給接手的同學（和你的 AI）。看完這份應該不用再問就能做完、自己驗收。卡住就在 P4 的 issue 底下留言。
> 難度 ★★。要會 Python、matplotlib。前置：**P1**（`run_hw`）、**P3**（`time_baseline`）、**S2**（真 IP 上板、timing 過）。前置還沒好時可以先在電腦上用假數字把表和圖的程式寫好（§5）。

---

## 0. 這張卡在專題裡做什麼（一句話）

評分裡「效能分析」佔 6%，簡報規定要有「效能比較（純軟體 vs 軟硬體協同）」。你量出**硬體版每一段花多少時間、純軟體花多少時間**，做成報告用的**一張表＋一張長條圖**，並寫出「瓶頸在哪一段」。

**系統全貌**（你量的是每一段的時間）：

```
照片 128×128 →【搬進】PS 轉 [空|R|G|B]、flush、CDMA 搬進 BRAM_IN
  →【加速器】寫 CONFIG、start → PL：灰階 → 高斯 → 直方圖 → Otsu → 第二趟重算 → 二值化 → CCL → 寫回 BRAM_OUT → done
  →【搬出解析】CDMA 搬回 DDR、invalidate、解析 stats／pairs
  →【PS 後處理】合併等價對＋面積過濾 → 數量＋框
```

---

## 1. 你能動什麼、不能動什麼

| 檔案 | 你要不要動 |
|---|---|
| `pynq/perf.py` | ✅ **你寫** |
| `pynq/make_notebook.py` 的「6. 效能比較（P4）」那一節 | ✅ 你寫（只改自己那節） |
| `out/perf_table.csv`、`out/perf_table.md`、`out/perf_bar.png` | ✅ 板上產生、下載回來 commit |
| `golden/`、`pynq/count_driver.py`、`pynq/baseline.py`、`pynq/display.py` | ⛔ 只 import（別人的卡） |
| `vivado/build.tcl` 的頻率 | ⛔ 不改（S2／組長的事）；你只**讀**實際頻率 |

---

## 2. 已有的材料

| 來源 | 給你什麼 |
|---|---|
| P1 `count_driver.run_hw(ip, cdma, inbuf, outbuf, rgb, invert)` | dict：`stats`、`pairs`、`t`、`ovf`、`cycles`、`times`＝`{'xfer_in', 'accel', 'xfer_out'}`（秒） |
| P2 `display.finish(stats, pairs, ovf)` | `(count, objects)`（就是 golden.postprocess＋溢位規則） |
| P3 `baseline.time_baseline(rgb, invert, n)` | dict：`count`、`objects`、`n`、`median`（key：`pack gray gauss hist otsu binarize ccl post six total`，秒）、`runs` |
| P3 `baseline.run_all_fast` | 主 baseline（gauss 不建表）；若 P3 做了選做還有 `run_all_numpy` |
| CYCLES 暫存器 | 加速器從 start 到 done 的**拍數**（硬體自己數的，最準） |
| 實際時脈 | `from pynq import Clocks; Clocks.fclk0_mhz`（Overlay 載入後讀） |

**時脈現況**：FCLK0 **目前 100 MHz**。若之後改了（例如 50 MHz），只動 build.tcl 一個數字與報告數字；你的程式**用 `Clocks.fclk0_mhz` 讀實際值**，所以不用改程式。

---

## 3. 要量的東西（定義表——報告就照這個寫）

| 名稱（表格列名） | 怎麼算 | 意義 |
|---|---|---|
| 加速器本體（CYCLES 換算） | `cycles / (fclk0_mhz × 10⁶)` 秒 | 純 PL 運算時間，沒有任何 Python 開銷 |
| 搬進 | `times['xfer_in']` | pack＋flush＋CDMA DDR→BRAM_IN |
| 加速器（PS 看到的） | `times['accel']` | 寫 start 到看到 done 再寫回 0；＝加速器本體＋Python 輪詢開銷 |
| 搬出＋解析 | `times['xfer_out']` | CDMA 表頭＋本體、invalidate、parse_out |
| PS 後處理 | 自己用 `time.perf_counter()` 包住 `display.finish(...)` | 並查集合併＋過濾 |
| 硬體端到端 | 上面四段（搬進、加速器 PS 看到的、搬出＋解析、PS 後處理）相加 | 使用者實際等待的時間 |
| 軟體六站 | P3 `median['six']` | 對照「加速器本體」 |
| 軟體端到端 | P3 `median['total']` | 對照「硬體端到端」 |
| 加速比（運算） | 軟體六站 ÷ 加速器本體 | |
| 加速比（端到端） | 軟體端到端 ÷ 硬體端到端 | **報告主數字用這個**（課程說的是端到端效能） |

量測規則：

| 規則 | 值 |
|---|---|
| 硬體次數 | 暖身 1 次（不記）＋ **20 次**，每段各自取**中位數** |
| 軟體次數 | P3 的 `time_baseline`，**n=5**（暖身 1 次已內建） |
| 圖 | 主表用 `coins`（invert=0）；另外 6 張測試圖各跑一次加速器，列 CYCLES 表（§4-2） |
| 正確性 | 每次硬體結果的 count 必須等於軟體 count（不等就停，回報 P1／S2） |
| 環境紀錄 | 表格下方寫：PYNQ 版本（`import pynq; pynq.__version__`）、`fclk0_mhz`、圖名、invert、次數 |

---

## 4. 你要寫的東西

### 4-1 `pynq/perf.py`

頂端只 import `time`、`numpy`、`matplotlib`；**不在頂端 import pynq**（`Clocks` 由呼叫者傳進來的頻率數字代替，這樣電腦上也能測表格與畫圖）。

| 函式 | 規則 |
|---|---|
| `measure_hw(run_once, n=20)` | `run_once()` 是呼叫者包好的函式，回傳 `(res, post_seconds, count)`（`res`＝run_hw 的 dict）。先呼叫 1 次暖身，再 n 次；回傳 dict：`median`（`xfer_in`、`accel`、`xfer_out`、`post`、`e2e` 各自中位數，秒）、`cycles`（list，n 個，應該全部相同）、`counts`（list） |
| `make_table(hw, sw, fclk_mhz, sw_numpy=None)` | `hw`＝measure_hw 的回傳、`sw`＝P3 time_baseline 的回傳；產生 list of dict（每列：`item`、`ms`、`note`），列順序照 §3 定義表；`sw_numpy` 有給就多兩列（numpy 版六站、端到端）與對應加速比 |
| `save_table(rows, csv_path, md_path)` | CSV（`item,ms,note`）＋ Markdown 表格（給報告直接貼），毫秒保留 3 位小數，加速比保留 1 位、單位寫「×」 |
| `plot_bar(hw, sw, fclk_mhz, path)` | 兩條**橫向堆疊長條**：「硬體（軟硬體協同）」＝搬進＋加速器＋搬出解析＋PS 後處理四段不同顏色；「純軟體」＝ gray、gauss、hist、otsu、binarize、ccl、post 各段。x 軸毫秒，**用對數座標**（兩者可能差兩三個數量級，線性座標硬體那條會看不見）——若改用線性，就另外再畫一張只有硬體四段的放大圖。圖上標每條總長的數值。存 `path`（dpi 150） |

### 4-2 notebook「6. 效能比較（P4）」節

```python
import perf as Pf, display as V, baseline as B
from pynq import Clocks
f = Clocks.fclk0_mhz
rgb_c = D.load_rgb('testimg/coins.png')

def run_once():
    res = D.run_hw(ip, cdma, inbuf, outbuf, rgb_c, invert=0)
    t0 = time.perf_counter(); count, objs = V.finish(res['stats'], res['pairs'], res['ovf']); post = time.perf_counter() - t0
    return res, post, count

hw = Pf.measure_hw(run_once, n=20)
sw = B.time_baseline(rgb_c, invert=0, n=5)
rows = Pf.make_table(hw, sw, f)
Pf.save_table(rows, 'perf_table.csv', 'perf_table.md')
Pf.plot_bar(hw, sw, f, 'perf_bar.png')
```

另一格：6 張測試圖各跑一次 `run_hw`，印 `圖名 | cycles | 加速器本體 µs | n_lab | n_pair`（看 CYCLES 隨物體數量變多少——寫回 BRAM_OUT 的格數不同）。

跑完下載 `perf_table.csv`、`perf_table.md`、`perf_bar.png` 放進 `out/` commit。

### 4-3 瓶頸分析（寫進 `out/perf_table.md` 最下方，3–6 句）

照這個順序寫，每句都要有數字：

1. 硬體端到端裡**佔比最大的是哪一段**（百分比）。
2. 加速器本體（CYCLES 換算）和「加速器（PS 看到的）」差多少 → 差的就是 Python 輪詢／MMIO 開銷。
3. 加速器本體的拍數，大約等於「清直方圖＋兩趟各讀 16384＋129 格＋Otsu 掃 256 階（每階幾拍看 otsu_stage 的設計）＋寫回 4＋2·n_lab＋n_pair 格」——用板上 CYCLES 和這個估計對照，說明「一拍處理一個像素」。
4. 如果瓶頸在 PS 端（搬運、Python、後處理），說明「再把 PL 做快也沒用，下一步該優化的是 X」。
5. 運算加速比 vs 端到端加速比為什麼不一樣。

---

## 5. 前置還沒好時：先用假數字把程式寫完

在電腦上：

```python
fake_hw = {'median': {'xfer_in': 0.004, 'accel': 0.002, 'xfer_out': 0.001, 'post': 0.003, 'e2e': 0.010},
           'cycles': [12345]*20, 'counts': [10]*20}
fake_sw = {'median': {'pack':0.1,'gray':0.3,'gauss':0.9,'hist':0.2,'otsu':0.01,'binarize':0.1,'ccl':0.3,'post':0.005,'six':1.81,'total':1.815},
           'count': 10, 'n': 5}
rows = make_table(fake_hw, fake_sw, 100.0)
```

（數字是假的，只用來測程式；**不能進報告**。）把它寫成 `pynq/test_perf.py`：檢查表格列數、加速比＝軟體÷硬體算對、CSV／MD／PNG 都產生得出來，最後印 `PASS test_perf`。

---

## 6. 遇到 X 就做 Y

| 狀況 | 決定 |
|---|---|
| 20 次的 cycles 不全相同 | 同一張圖硬體拍數應該固定 → 回報 S2／H7（可能時序沒過、或 IP 沒清乾淨狀態） |
| 硬體 count ≠ 軟體 count | 停，先不要做效能；回報 P1（看 notebook 第 2 節的逐項比對） |
| WNS < 0 的 bitstream | ⛔ 不量（S2 規則：不可信） |
| 頻率改了（例如 50 MHz） | 程式不用改（讀 `Clocks.fclk0_mhz`）；重跑、重新 commit 三個檔，commit 訊息寫頻率 |
| 端到端加速比 < 1（硬體反而慢） | 照實寫，並用 §4-3 說明瓶頸在哪；不要調整量法讓數字好看 |
| 想加 Bonus「效能提升」 | 規則（課程原文）：①要附改善**前後**的量測數據（時間／fps、utilization／timing 截圖）②**改善前必須是合理的實作**，刻意先做差再優化不計分（助教判斷）③前後兩版都必須是**軟硬體協同版**，不能拿純軟體 baseline 當「前」④前後兩版在 GitHub 都要有 commit ⑤報告附兩版關鍵程式、說明改了什麼、為什麼變快。→ 你的 perf.py 要能對任一個 commit 的 bitstream 重跑出同格式的表，檔名加後綴 `_before`／`_after` |
| 軟體要不要用 golden 原版 run_all | 不用。主 baseline＝P3 的 `run_all_fast`（gauss 不建表，避免灌水）；表格的 note 欄寫「gauss 不建 window 表」 |
| P3 做了 numpy 選做 | `make_table(..., sw_numpy=...)` 多列出來，兩個加速比都寫 |
| 圖的配色、字型 | 自由決定；中文字型在板上可能缺 → 圖上的字用英文（`HW`、`SW`、`xfer in`…），報告裡再用中文說明 |

---

## 7. 指令

```
python pynq/test_perf.py          # 電腦上，用假數字測程式
python pynq/make_notebook.py      # 改完你那節後重產 notebook
```

板上：`pynq/perf.py` 上傳到 `count` 資料夾（和其他 .py、notebook、`testimg/` 同一層）。

---

## 8. 驗收（全部做到就完成，截圖貼在 issue）

| # | 測試 | 期望 |
|---|---|---|
| 1 | `python pynq/test_perf.py` | `PASS test_perf`，產生測試用的 csv／md／png |
| 2 | 板上第 6 節 | 20 次 counts 全是 10、cycles 全部相同 |
| 3 | `out/perf_table.md` | §3 定義表每一列都有數字＋環境紀錄＋瓶頸分析 3–6 句（每句有數字） |
| 4 | `out/perf_bar.png` | 兩條堆疊長條、對數座標、標了總長 |
| 5 | CYCLES 表（6 張圖） | 已寫進 `out/perf_table.md` |
| 6 | 「加速器本體」用的頻率 | ＝ 板上 `Clocks.fclk0_mhz`，並和 `out/timing.rpt` 那份 bitstream 的設定一致 |

---

## 9. 常見坑

- 把 CYCLES 當成時間：CYCLES 是拍數，要除以頻率。
- 時間單位混用：程式內部全用秒，只有輸出表格轉毫秒（或微秒，表格註明）。
- 平均被一次異常拖垮 → 一律中位數。
- 量硬體時第一次特別慢（載入、cache）→ 暖身不記。
- 只報運算加速比（很漂亮）不報端到端：助教會問「使用者實際等多久」。兩個都報，端到端當主數字。

---

## 10. Q&A 可能被問

- 加速器本體和 PS 看到的加速器時間差在哪？
- 端到端的瓶頸在哪一段？要再快該改哪裡？
- CYCLES 大約多少？從演算法推得出來嗎？（兩趟掃描各 16384＋129 拍、Otsu、寫回）
- 為什麼軟體 baseline 要把 gauss 的建表拿掉？
- 如果頻率從 100 降到 50 MHz，哪些數字會變、哪些不會？

---

## 冷測試後補充（12-23，和上文衝突時以這節為準）

先讀 `docs/specs/_共同資訊.md`（組長、repo、Vivado 機器、板子、notebook 節號、27_ 檔已被 02 合約取代）。

1. **pack 的算法（統一）**：軟體端到端＝`total + pack`（硬體的 `xfer_in` 含 pack，兩邊都要含，才公平）。報告主數字用這個。
2. `e2e`＝每一次 run 四段相加，再取 20 次的中位數（不是各段中位數相加）。
3. 加速比列：`{item:'speedup …', ms: <倍數>, note:'x'}`；`ms` 欄放倍數、note 寫 `x`。
4. 做了 numpy 強基準就多 4 列（numpy 時間 2 列＋對應加速比 2 列）。
5. `plot_bar` 用線性座標就好（不用對數）；差太多時另畫一張只放硬體四段的放大圖（選做）。
6. 硬體數量和軟體數量不同就停下：由呼叫端（notebook 第 6 節）比對，`measure_hw` 不管。
7. 頻率填板上 `Clocks.fclk0_mhz` 讀到的值；加速器時間＝CYCLES ÷ 頻率。
8. `make_notebook.py` 是 P1 的產出；P1 還沒合併前，第 6 節內容先存 `pynq/notebook_section6_P4.py`。
