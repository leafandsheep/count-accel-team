# S2 交接規格：換上真 IP、重出 bitstream、檢查 timing、匯出報告

> 給接手的同學（和你的 AI）。看完這份應該不用再問就能做完、自己驗收。卡住就在 S2 的 issue 底下留言。
> 難度 ★★。前置：**S1 完成**（`vivado/build.tcl` 能跑 dummy）、**I1 完成**（`tb/run.sh ip` 6 張圖全 PASS）。I1 還沒好時，你可以先做 §5-1 的「試跑」熟悉流程，但結果不能當最終版。

---

## 0. 這張卡在專題裡做什麼（一句話）

把 S1 走通的流程裡的假 IP 換成組員寫好的真 RTL，重跑同一支 `build.tcl`，**確認時序過得了（WNS ≥ 0）**，把 utilization／timing 報告和 count.bit／count.hwh 放進 repo 的 `out/`，並整理出報告要用的資源數字。這些報告是課程**規定的繳交物**。

**系統全貌**：

```
照片 128×128 →（PS）轉 [空|R|G|B] → CDMA 搬進 BRAM_IN
  → （PL：count_ip）灰階 → 高斯 → 直方圖 → Otsu 門檻 → 第二趟重算 → 二值化 → CCL 連通標記 → 寫回 BRAM_OUT
  → CDMA 搬回 DDR →（PS）合併等價對＋面積過濾 → 數量＋框
```

你負責的是「PL 那一段能不能在 FPGA 上以目標時脈正確跑」。

---

## 1. 你能動什麼、不能動什麼

| 檔案 | 你要不要動 |
|---|---|
| `out/`（count.bit、count.hwh、*.rpt） | ✅ 腳本產生，**你 commit** |
| `out/f50/` 之類的試算資料夾 | ✅ 可以產生；要不要 commit 見 §6 |
| `vivado/build.tcl` | ⚠️ 只在兩種情況改：①真 RTL 檔名清單變了（第 1 段的 9 個檔）②組長決定改頻率 → 改開頭 `set FCLK_MHZ 100` 這**一個數字**。其他段不動（S1 的卡） |
| `docs/report/` 裡的資源表（§5-4） | ✅ 你寫 |
| `rtl/*.v` | ⛔ 不改。timing 不過時，**你負責找出是哪個模組、哪條路徑**，修法由該模組負責人做、做不做由組長決定 |
| `golden/` | ⛔ 永遠不改 |

---

## 2. 已有的材料

| 材料 | 在哪 |
|---|---|
| 建置腳本 | `vivado/build.tcl`（S1 寫的）：`vivado -mode batch -source vivado/build.tcl [-tclargs <mode> <freq>]`，mode 預設 `real`、freq 預設 100 |
| 真 RTL（9 個檔） | `rtl/gray_stage.v win3x3.v gauss_stage.v hist_stage.v otsu_stage.v binarize_stage.v ccl_stage.v core.v count_ip.v` |
| 整顆 IP 模擬 | `tb/run.sh ip`（6 張圖：black edge ushape dots coins coins_inv） |
| 板上驅動 | `pynq/count_driver.py`＋`pynq/count_pynq.ipynb`（P1 的卡）；6 張測試圖 PNG 在 `pynq/testimg/`（P1 產生） |
| Canny 範例的 timing 經驗 | `18_範例專題_Canny/README.md` 最後一節：第一次 WNS −3.021 ns（全在 Sobel，13 層邏輯），中間插一層暫存器後 +0.550 ns |
| 課程要求 | 繳交「utilization report 與 timing report」；Bonus 降資源／提效能要附**前後兩版**的 report 截圖與 commit |

**時脈現況**：FCLK0 **目前 100 MHz**（週期 10 ns）。若之後改了（例如 50 MHz），只動 build.tcl 一個數字與報告裡的數字。

---

## 3. 名詞（讀報告會用到）

| 名詞 | 意思 | 我們要的值 |
|---|---|---|
| WNS（Worst Negative Slack） | 最慢那條路徑還剩多少時間 ＝ 週期 − 路徑延遲 | **≥ 0** |
| TNS | 所有失敗路徑的 slack 加總 | 0 |
| Failing Endpoints | 有幾個終點不及格 | 0 |
| WHS／THS | hold 檢查（太快） | WHS ≥ 0 |
| Data Path Delay | 這條路徑從起點暫存器到終點暫存器要幾 ns | ＜ 週期 |
| Logic Levels | 中間經過幾層 LUT／CARRY | 越少越快 |
| 可達頻率估計 | 1000 ÷ (週期 ns − WNS) MHz | 例：週期 10、WNS −2.1 → 1000÷12.1 ≈ 82.6 MHz |

---

## 4. 規則

- 只拿 **I1 已經 6/6 PASS 的 RTL commit** 去跑 Vivado；在 issue 寫下你用的是哪個 commit hash。
- WNS < 0 的 bitstream **可以產生、可以上板試**，但結果不可信（可能偶爾對、偶爾錯），⛔ **不能拿來 demo 或量效能**。
- 時序修法只有兩種，**由組長決定**用哪一種（你提供數據）：

| 選項 | 做法 | 代價 | 誰做 |
|---|---|---|---|
| A. 在最慢的模組插 pipeline | 把那條長組合邏輯中間切一刀，多存一拍。因為串流只看 valid，valid 跟著多延遲一拍即可，下游不用改 | 該模組要重跑自己的 tb＋`tb/run.sh ip`；CYCLES 多幾拍 | 該模組負責人 |
| B. 降 FCLK0 | `vivado/build.tcl` 開頭 `set FCLK_MHZ 100` 改成 50 | 加速器時間 ×2（CYCLES 不變），報告數字要跟著改 | 你 |

---

## 5. 步驟

### 5-1 跑建置

```
cd <repo 根目錄>
git log -1 --format=%h        # 記下 commit
vivado -mode batch -source vivado/build.tcl
```

約 15–30 分鐘（4 核）。跑完 `out/` 應有：`count.bit count.hwh utilization.rpt utilization_hier.rpt timing.rpt timing_paths.rpt`。
`grep -n "ERROR" vivado.log` 要沒有東西（log 在你執行指令的資料夾）。

### 5-2 先做合成健康檢查（5 分鐘，防止「全部被優化掉」）

| 檢查 | 怎麼看 | 不對的話 |
|---|---|---|
| count_ip 沒被整顆刪掉 | `out/utilization_hier.rpt` 找 `count_ip_0` 那一列，LUT 要有**上千**、FF 上千 | 只有幾十／幾百 → 輸出沒接到（例如 BRAM_OUT 的 we/din 沒接）被 Vivado 當成沒用的邏輯刪掉 → 回報 H7／H8 負責人 |
| 大陣列有變成 BRAM | `count_ip_0` 那列的 RAMB36／RAMB18 不是 0 | 是 0 且 LUT 爆多 → 某個 `reg [] mem []` 寫成非同步讀，被做成暫存器 → 回報該模組 |
| 沒有 latch | `grep -n "Synth 8-327" vivado.log`（inferring latch） | 有 → 回報該模組（通常是組合 always 少了 else／default） |
| 沒有多重驅動 | `grep -n "multi-driven\|Synth 8-6859" vivado.log` | 有 → 回報該模組 |

### 5-3 讀 timing

```
grep -n -A3 "WNS(ns)" out/timing.rpt | head -8
grep -n "constraints are" out/timing.rpt
```

- 看到 `All user specified timing constraints are met.` 且 WNS ≥ 0、WHS ≥ 0 → 跳到 §5-4。
- 看到 `Timing constraints are not met.` → 做下面的「負 WNS 診斷」，**結果貼到 issue**：

**負 WNS 診斷（照做）**

1. 打開 `out/timing_paths.rpt`，第一條路徑長這樣（範例格式）：
   ```
   Slack (VIOLATED) :        -2.100ns
     Source:          system_i/count_ip_0/inst/u_core/u_stageX/sum_reg[12]/C
     Destination:     system_i/count_ip_0/inst/u_core/u_stageX/best_reg[3]/D
     Data Path Delay: 11.900ns  (logic 4.500ns (37.8%)  route 7.400ns (62.2%))
     Logic Levels:    14  (CARRY4=6 LUT3=2 LUT4=1 LUT6=5)
   ```
2. **判斷是哪個模組**：路徑名 `count_ip_0/inst/` 後面是 instance 名一層一層往下（上例 `u_core` → `u_stageX` → 暫存器 `sum`；`u_stageX` 是假想的名字）。打開 `rtl/core.v` 找那個 instance 名是哪個 module（例如 core.v 裡寫 `ccl_stage u_ccl (...)`，那 `u_ccl` 就是 ccl_stage）。最後一段（`sum_reg[12]`）是那個模組裡的暫存器 `sum` 第 12 位（Vivado 會在暫存器名後面加 `_reg`）。起點也可能是乘法器（名字像 `D__0`，是 Vivado 把乘法放進 DSP 後取的名字）或 BRAM（`mem_reg`），一樣看它前面那段 instance 名。
3. 30 條路徑全部歸類：一個指令列出起點所在的模組 instance（去掉最後兩段＝暫存器名和腳位名）：
   ```
   grep "Source:" out/timing_paths.rpt | sed 's|.*inst/||; s|/[^/]*/[^/]*$||' | sort | uniq -c
   ```
4. 估可達頻率：1000 ÷ (10 − WNS)。
5. **試算降頻**（不改預設、不會蓋掉 out/）：
   ```
   vivado -mode batch -source vivado/build.tcl -tclargs real 50
   grep -n -A3 "WNS(ns)" out/f50/timing.rpt | head -8
   ```
6. 貼到 issue 的格式：

```
S2 timing（commit abc1234，FCLK0 100 MHz）
WNS = -2.100 ns，TNS = -xxx ns，Failing Endpoints = N，WHS = +0.0xx ns
最慢路徑：u_core/u_stageX/sum_reg → u_core/u_stageX/best_reg，14 層邏輯，11.90 ns
30 條路徑起點分佈：u_core/u_stageX 27 條、u_core 3 條
可達頻率估計：≈ 1000/12.1 ≈ 82.6 MHz
50 MHz 試算：WNS = +x.xxx ns（out/f50/）
選項 A（pipeline 哪個模組的哪一段）／選項 B（降到 50 MHz）→ 請組長決定
```

（上面數字只是示範格式，用你自己跑出來的。）

7. 組長決定後：
   - 選 A：等模組負責人修完、`tb/run.sh ip` 6/6 PASS → 回到 §5-1 重跑。
   - 選 B：改 `set FCLK_MHZ 100` → `50`，重跑 §5-1（輸出回到 `out/`），commit 訊息寫「FCLK0 100→50 MHz（WNS 原 −x.xxx）」，並通知 P4（效能數字的頻率）與 G1（報告）。

注意 PS 產生的 FCLK 只能是 1000 MHz 除以整數組合（100、50、約 66.7、62.5…），Vivado 會選最接近的；**實際頻率**看 PS 設定視窗或板上 `Clocks.fclk0_mhz`，報告用實際值。

### 5-4 整理資源數字（報告用）

從 `out/utilization.rpt` 抄**整個系統**、從 `out/utilization_hier.rpt` 抄 **count_ip_0 單獨**：

| 資源 | 報告裡的名字 | 整個系統 Used | count_ip_0 Used | 總量（xc7z020） | 系統 % |
|---|---|---|---|---|---|
| LUT | Slice LUTs | | | 53200 | |
| FF | Slice Registers | | | 106400 | |
| BRAM | Block RAM Tile | | | 140 | |
| DSP | DSPs | | | 220 | |

寫進 `docs/report/resources.md`（G1 會貼進報告），並附：
- 用的 commit、FCLK0 頻率、WNS／WHS。
- `utilization_hier.rpt` 裡 count_ip_0 底下各子模組（u_core 下的每一站）的 LUT／BRAM，排前三名 → 報告「哪個模組最吃資源」用。
- 預期參考（27_ §五的估算）：BRAM_IN、BRAM_OUT 兩塊緩衝 + CCL 統計表＋等價對 ≈ 38 塊 BRAM 上下；差很多（例如 0 或 >100）要回頭查 §5-2。

### 5-5 上板確認（需要 P1 完成）

1. 板上新資料夾 `count`，上傳 `out/count.bit`、`out/count.hwh`、`golden/golden.py`、`pynq/*.py`、`pynq/count_pynq.ipynb`、`pynq/testimg/*.png`。
2. 跑 P1 notebook 的「6 張測試圖逐項比對」那一節：每張圖的 t、stats、pairs、數量都要和 golden 一樣。
3. 記下每張圖板上讀到的 CYCLES；若 `tb_ip` 模擬有印 CYCLES，同一張圖要一樣。

---

## 6. 遇到 X 就做 Y

| 狀況 | 決定 |
|---|---|
| I1 還沒 6/6 PASS | 可以試跑熟悉流程，但不 commit 進 `out/`，報告也不用那份數字 |
| WNS ≥ 0 但只剩很少（例如 +0.05 ns） | 算過；照常 commit。在 issue 註明餘裕很小 |
| WNS < 0 | §5-3 診斷 → 貼 issue → 等組長決定。⛔ 不要自己改 RTL、⛔ 不要自己改預設頻率 |
| WHS < 0（hold 失敗） | 很少見（單一時脈）；貼報告的 hold 那段到 issue，先不要上板 |
| `out/f50/` 要不要 commit | 若組長選 B，commit 它當「改善前後」證據（命名照舊）；選 A 則不用 |
| 只改了一個模組又要重跑 | 整支 build.tcl 重跑（它會重新打包 IP），不要在 GUI 裡局部更新 |
| 合成報 module not found | 第 1 段的 9 個檔名和 `rtl/` 實際檔名對不上 → 只改那個清單 |
| 跑完 bitstream 但板上全 0／數量錯 | 先在 Mac 跑 `tb/run.sh ip` 同一個 commit；模擬對、板上錯 → 查 P1 的 flush／invalidate、位址；再查 WNS 是否真的 ≥ 0 |
| 報告的「Bonus 降資源／提效能」 | 每一版 rpt 都要留（改善前後兩個 commit 各一份），檔名加後綴例如 `utilization_before.rpt`；改善前版本必須是合理實作（不能刻意做差） |

---

## 7. 指令總表

```
vivado -mode batch -source vivado/build.tcl                     # 真 IP，FCLK0 = build.tcl 預設
vivado -mode batch -source vivado/build.tcl -tclargs real 50    # 試算 50 MHz → out/f50/
grep -n -A3 "WNS(ns)" out/timing.rpt | head -8
grep "Source:" out/timing_paths.rpt | sed 's|.*inst/||; s|/[^/]*/[^/]*$||' | sort | uniq -c
grep -n "Slice LUTs\|Slice Registers\|Block RAM Tile\|DSPs" out/utilization.rpt
grep -n "count_ip_0" out/utilization_hier.rpt
```

---

## 8. 驗收（全部做到就完成，截圖貼在 issue）

| # | 測試 | 期望 |
|---|---|---|
| 1 | issue 寫了用的 commit，且該 commit `tb/run.sh ip` 6/6 PASS | 有截圖 |
| 2 | `out/` 六個檔都在、時間是這次跑的 | `ls -l out/` |
| 3 | §5-2 四項健康檢查 | 全部正常 |
| 4 | `grep -A3 "WNS(ns)" out/timing.rpt` | WNS ≥ 0、WHS ≥ 0（若 <0：§5-3 診斷已貼 issue、組長已決定、照決定修完後重跑到 ≥ 0） |
| 5 | `docs/report/resources.md` | 表格填滿＋前三名吃資源的子模組＋頻率＋commit |
| 6 | 板上 6 張測試圖（P1 完成後） | 全部和 golden 一致；coins 數量 10、coins_inv 10 |
| 7 | commit | `out/*` 與 `docs/report/resources.md` 已 commit，訊息寫頻率與 WNS |

---

## 9. 常見坑

- 拿到最新 RTL 但忘了 `git pull` 到跑 Vivado 的那台機器 → 跑的是舊版。每次先 `git log -1` 對 hash。
- 只看 `write_bitstream` 成功就以為好了：Vivado 時序不過**照樣產生 bitstream**，只多一行 critical warning。一定要看 timing.rpt。
- 看 `timing.rpt` 只看到 Inter-Clock 那段空白就以為沒事：要看最上面 **Design Timing Summary** 那一行。
- utilization 的 BRAM 單位是 **tile**（RAMB36 一塊算 1、RAMB18 算 0.5），報告寫「BRAM 36Kb tile」。
- 降頻後 CYCLES 不會變（拍數一樣），變的是每拍的時間；不要把 CYCLES 當成時間。

---

## 10. Q&A 可能被問

- WNS 是什麼？負的代表什麼？為什麼負的 bitstream 不能 demo？
- 最慢路徑在哪個模組？為什麼那裡慢（幾層邏輯、為什麼有 CARRY4）？插 pipeline 為什麼不影響下游？
- 降頻和插 pipeline 各自的代價？我們為什麼選了現在這個？
- 資源裡哪一項用最多？哪個模組最吃 BRAM、為什麼（從 27_ §五的上限推）？
- BRAM_IN／BRAM_OUT 每格 32 bit 但像素只用 24 bit、結果只用一部分，有沒有浪費？可以怎麼省？

---

## 冷測試後補充（12-23，和上文衝突時以這節為準）

先讀 `docs/specs/_共同資訊.md`（組長、repo、Vivado 機器、板子、notebook 節號、27_ 檔已被 02 合約取代）。

1. **時脈只在一個地方決定**：`build.tcl` 裡的 `set FCLK_MHZ 100` 是正式值；命令列 `real 50` 只用來試跑（輸出到 `out/f50/`），不會改正式值。要不要把正式值改成 50 由組長在 issue 決定，決定後由**你**改那一行並 commit。
2. 實際生效的頻率：Vivado 裡 `get_property CONFIG.PCW_ACT_FPGA0_PERIPHERAL_FREQMHZ [get_bd_cells processing_system7_0]`；板上 `Clocks.fclk0_mhz`。填不到的頻率會被自動取最接近值，以這兩個讀回的為準，寫進 `docs/report/resources.md`。
3. 「哪個 commit 算 I1 6/6 PASS」：I1 卡關 issue 時留言的 commit hash。你就用那個 commit 建置。
4. 合成健康檢查：在 `vivado.log` 裡搜 `latch`、`multi-driven`、`CRITICAL WARNING`；看到 PS7 DDR 相關的 critical warning（`PSU-` 或 DDR 參數）是 PYNQ 板子預設造成的，可以忽略，其他的貼進 issue。
5. 資源表：BD 層級的 CDMA、SmartConnect、BRAM 控制器另列一列「系統 IP」，`count_ip_0` 底下的子模組列前三名。總 LUT 幾千到一萬多都正常。
6. 6 張比對＝notebook 第 2 節。
