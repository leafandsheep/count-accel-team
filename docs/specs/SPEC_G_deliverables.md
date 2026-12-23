# G 交接規格：期末交付（G1 報告／G2 簡報／G3 demo 影片／G4 個人 Q&A 準備）

> 給接手的同學（和你的 AI）。看完這份應該不用再問就能做完、自己驗收。卡住就在 G 卡的 issue 底下留言。
> G1–G3 各由一人負責「組裝」，但**每個人都要寫自己卡的那一節、準備自己的 Q&A**（G4 全員）。
> 期末報告日：**2027-01-06**（10 分鐘簡報＋5–10 分鐘助教 Q&A＋現場 demo）。

---

## 0. 這幾張卡在專題裡做什麼（一句話）

把整組做的東西變成課程規定的繳交物：**書面報告 PDF、10 分鐘簡報（含 demo 影片）、現場 demo、每個人的 Q&A**。配分：系統完整性 35%（現場 demo 判定）、SoC 架構與協同 20%、文件與簡報 15%（簡報 8＋報告與原始碼 7）、**助教 Q&A 30%（個人分數）**、Bonus 最多 20%。

**系統全貌**（報告、簡報都要能用這一段講清楚）：

```
照片 128×128 →（PS）轉 [空|R|G|B] → CDMA 搬進 BRAM_IN
  → （PL：count_ip，自寫 Verilog）灰階 → 高斯 → 直方圖 → Otsu 門檻 → 第二趟重算 → 二值化 → CCL 連通標記 → 寫回 BRAM_OUT
  → CDMA 搬回 DDR →（PS）合併等價對＋面積過濾 → 數量＋框；同一份演算法的純軟體版當 baseline 比速度
```

---

## 1. 能動什麼、不能動什麼

| 檔案 | 誰 |
|---|---|
| `docs/report/<卡號>.md`（例如 `H6.md`、`P1.md`） | ✅ **每張卡的負責人寫自己那份**（§2-3 模板） |
| `docs/report/report.md` → `docs/report/report.pdf` | ✅ G1 組裝 |
| `docs/slides/slides.pdf`（＋原始檔） | ✅ G2 |
| `docs/demo/demo.mp4` | ✅ G3 |
| `docs/qa/<你的名字>.md` | ✅ 每人自己（G4） |
| `docs/report/resources.md` | S2 寫，G1 只引用 |
| `out/perf_table.md`、`out/perf_bar.png` | P4 寫，G1／G2 只引用 |
| `rtl/`、`golden/`、`pynq/` | ⛔ G 卡不改程式 |

---

## 2. G1 書面報告

### 2-1 課程規定必須有的內容（缺一項就扣）

課程原文：「書面報告（PDF）：系統架構、軟硬體任務分配理由、AXI 介面設計、效能與資源分析、遇到的問題與解法、分工」；另外「使用 AI 時，需在報告中註明使用的工具與用途」、「參考網路程式碼、使用 Xilinx IP 必須註明來源與用途」。

### 2-2 報告大綱（`docs/report/report.md`，照這個順序）

| 章 | 內容 | 素材從哪來 | 誰寫 |
|---|---|---|---|
| 1. 題目與情境 | 一段：數桌上的物體（硬幣等）並畫框；為什麼適合軟硬體協同（像素級運算大量、規則 → PL；合併等價對不規則、量小 → PS） | 提案簡報 | G1 |
| 2. 功能清單 | 核心功能逐項列、標「完成／未完成」（系統完整性照提案清單評分）；延伸功能本學期不做，照實寫 | 提案簡報 | G1 |
| 3. 系統架構 | **SoC 架構圖**（PS、PL、count_ip、CDMA、BRAM×2、Interconnect／SmartConnect、HP0、GP0），標出資料流和控制流；IP 內部方塊圖（7 站＋core 控制＋兩趟） | S1 的 block design 截圖（Vivado：File → Export → Export Block Design 或直接截圖）＋自己畫 | G1＋S1 |
| 4. 軟硬體任務分配與理由 | 表：每一步在 PS 還是 PL、理由 | §2-4 | G1 |
| 5. AXI 介面設計 | AXI-Lite 4 個暫存器表（CTRL／STATUS／CONFIG／CYCLES）、四步握手、為什麼資料走 CDMA＋BRAM 而不是 AXI-Lite 一格一格寫、為什麼不用 AXI-Stream DMA；位址表（BRAM_IN 0xC000_0000、BRAM_OUT 0xC200_0000，各 64 KB）；BRAM_OUT 版面表 | 27_ §一 §二、S1 | H8＋S1 |
| 6. 驗證方法 | golden（Python 整數版）→ 每站 .hex 標準答案 → 每站 testbench 逐格比 → 整顆 IP tb → 板上 6 張測試圖逐項比對；`tb/run.sh` 一鍵 PASS 表截圖 | T01、T02、I1、P1 | T01＋I1 |
| 7. 效能分析 | P4 的表＋長條圖＋瓶頸分析；定義（加速器本體、端到端）要寫清楚 | `out/perf_table.md`、`out/perf_bar.png` | P4 |
| 8. 資源使用 | S2 的資源表（整個系統＋count_ip 單獨）、頻率、WNS；最吃資源的前三個模組 | `docs/report/resources.md` | S2 |
| 9. 各模組說明 | **每張卡一節**，直接貼各人的 `docs/report/<卡號>.md` | 各人 | 各卡 |
| 10. 遇到的問題與解法 | 每人至少 1 條，格式「現象 → 怎麼找到原因 → 怎麼修 → 怎麼驗證修好」 | 各人的節裡挑 | G1 收集 |
| 11. 分工表 | 每人：負責的卡、檔案、commit 數（`git shortlog -sn`）、一句話貢獻 | git | G1 |
| 12. 參考資料與來源 | Xilinx IP（Zynq PS7、AXI CDMA、AXI BRAM Controller、Block Memory Generator、AXI Interconnect／SmartConnect）；助教模板 repo（NCKU-CSIE-Digital-System-Proj）與 Xilinx-FPGA-tutorial；`18_範例專題_Canny`（範例專題，參考了哪些部分要寫）；PYNQ 文件；Otsu、CCL 演算法出處 | | G1 |
| 13. AI 使用揭露 | 用了哪些 AI 工具、每項用在哪（寫程式／除錯／文件／查資料）、誰用的；**照實寫** | 每人自己報 | G1 收集 |
| 附錄 | Bonus（若有）：改善前後兩版的關鍵 RTL、前後 report 截圖、量測數據、兩個 commit hash | | 相關卡 |

### 2-3 每張卡的個人節模板（`docs/report/<卡號>.md`）

每個人照這 7 段寫，1–2 頁：

```markdown
## <卡號> <模組／工作名稱>（負責人：<名字>）

1. 在系統裡的角色：一句話＋它在系統全貌的哪一格
2. 介面：port 表或函式表（名字、位寬／型別、哪一拍有效／回傳什麼）
3. 內部設計：方塊圖或流程；關鍵暫存器／記憶體；延遲幾拍
4. 設計取捨（最重要）：至少 2 個「為什麼這樣做、不那樣做」，各附判準（資源、時序、正確性、簡單）
5. 驗證：怎麼測（tb／測試程式）、測了哪些圖、PASS 截圖、刻意弄壞會 FAIL 的證明
6. 遇到的問題與解法：現象 → 原因 → 修法 → 驗證
7. 我的 commit：列出主要 commit（hash 前 7 碼＋一句話）
```

### 2-4 軟硬體分工表（第 4 章用，G1 直接用）

| 步驟 | 放哪 | 理由 |
|---|---|---|
| 讀照片、縮圖、打包 `[空|R|G|B]` | PS | 檔案 I/O、一次性的格式轉換 |
| 搬照片進 BRAM_IN | CDMA（PL，PS 設定） | 64 KB 大量資料，CPU 不用一格一格寫 |
| 灰階、高斯、直方圖、Otsu、二值化、CCL | PL（count_ip） | 每個像素同一套規則、只看鄰居 → 可以一拍一個像素流水線處理；Otsu 用乘法比較避開除法 |
| 兩趟掃描（第二趟重讀 BRAM_IN 重算） | PL | Otsu 要整張直方圖才知道門檻；重讀比多存一張 16 KB 中間圖省 BRAM |
| 合併等價對（並查集）＋面積過濾 | PS | 資料量小（≤4096 筆）、順序相依、不規則，硬體化不划算 |
| 畫框、顯示、計時、baseline | PS | 使用者介面與量測 |

### 2-5 組裝成 PDF

- 各節是 Markdown；G1 把它們依 §2-2 順序合併成 `report.md`，轉 PDF 工具自由選（Typora／VS Code「Markdown PDF」擴充／貼到 Google 文件再匯出 PDF）。圖片用相對路徑放 `docs/report/img/`。
- 檢查：PDF 每張圖都看得到、表格沒有被切壞、中文字型正常。
- commit `docs/report/report.pdf`。

### 2-6 繳交清單（G1 最後對一次）

| 項目 | 在哪 |
|---|---|
| 書面報告 PDF | `docs/report/report.pdf` |
| Verilog RTL | `rtl/*.v` |
| testbench | `tb/*.v`、`tb/run.sh` |
| PS 端程式 | `pynq/*.py`、`pynq/count_pynq.ipynb` |
| utilization／timing report | `out/utilization.rpt`、`out/utilization_hier.rpt`、`out/timing.rpt`、`out/timing_paths.rpt` |
| bitstream | `out/count.bit`、`out/count.hwh` |
| GitHub repo 連結 | 助教已是 collaborator（組長確認） |

---

## 3. G2 10 分鐘簡報

課程規定簡報要有：系統功能與 demo 影片、SoC 架構圖（PS、PL、各 IP 與 AXI 介面）、軟硬體任務分配、效能比較（純軟體 vs 軟硬體協同）與資源使用量、分工。

| # | 頁 | 時間 | 內容 |
|---|---|---|---|
| 1 | 題目 | 0:30 | 一句話題目＋一張成果圖（coins 10 個框） |
| 2 | demo 影片 | 1:30 | G3 的影片（嵌入，不要外連） |
| 3 | 演算法流程 | 1:00 | 7 站一排的流程圖，每站一張小圖（灰階、模糊、二值、標記、框） |
| 4 | SoC 架構圖 | 1:30 | PS／PL、count_ip、CDMA、BRAM×2、GP0／HP0、AXI-Lite vs AXI4 標清楚；資料流用一種顏色、控制流另一種 |
| 5 | 軟硬體分工 | 1:00 | §2-4 的表精簡成 3 列（PS 前處理／PL 七站／PS 後處理）＋理由 |
| 6 | IP 內部 | 1:00 | 兩趟掃描時間軸；一拍一像素；CYCLES 數字 |
| 7 | 效能 | 1:30 | P4 的長條圖＋兩個加速比（運算、端到端）＋瓶頸一句話 |
| 8 | 資源 | 0:30 | S2 的資源表（LUT／FF／BRAM／DSP、頻率、WNS） |
| 9 | 問題與解法 | 0:45 | 挑 2 個最有代表性的（例如時序不過怎麼修、照片數錯怎麼解） |
| 10 | 分工 | 0:30 | 每人一列：名字、負責模組（和報告一致——**助教依這頁出題**） |
| 11 | 結語 | 0:15 | 完成了什麼、限制（全圖單一門檻） |

規則：
- 總長 10:00，**整組至少完整排練 2 次並計時**。
- 每頁字少圖多；數字一律和報告相同（同一份 perf_table、resources）。
- 誰講哪一頁自由決定，但每人講自己負責的部分最自然（Q&A 也會接著問）。
- 交 PDF（`docs/slides/slides.pdf`）＋原始檔；影片另存 mp4，簡報軟體內嵌一份、隨身碟再帶一份。

---

## 4. G3 demo 影片（60–90 秒）

| 段 | 秒 | 畫面 |
|---|---|---|
| 1 | 5 | 實體：PYNQ-Z2 板子＋網路線接筆電（手機拍或截圖） |
| 2 | 10 | Jupyter 開 `count_pynq.ipynb`，執行第 0 節（載入 overlay，印出 `count_ip_0`、`axi_cdma_0`） |
| 3 | 20 | 執行第 1、4 節跑 coins：硬體數到 10、左右兩張框圖、「一致」 |
| 4 | 20 | 換一張 P5 的自拍照片（改檔名重跑），數量正確 |
| 5 | 10 | （選）coins_inv＋invert=1，展示 CONFIG |
| 6 | 15 | 執行第 6 節：效能表／長條圖、加速比 |

規則：
- 螢幕錄影：Mac `Cmd+Shift+5`；Windows `Win+G`（Xbox Game Bar）或 OBS。
- 字幕或旁白二選一，說明每段在做什麼；剪掉等待時間（但**不要剪成看起來比實際快**的效能數字——數字就是 notebook 印出來的）。
- 1080p、mp4、< 100 MB；commit 到 `docs/demo/demo.mp4`（太大就放雲端、repo 放連結）。
- 影片只是說明用；**系統完整性以現場操作為準**（課程規定）。

### 4-1 現場 demo 檢查清單（1/6 當天）

| 項目 | ✔ |
|---|---|
| PYNQ-Z2、已燒好 PYNQ 3.0.x 的 SD 卡、電源（或 micro-USB 供電線）、網路線、筆電的 USB 網路轉接頭（筆電沒 RJ45 時） | |
| 筆電有線網路設好固定 IP 192.168.2.1／255.255.255.0；`ping 192.168.2.99` 通 | |
| 板子 `count` 資料夾裡檔案前一天就上傳好：`count.bit`、`count.hwh`、`golden.py`、`pynq/*.py`、`count_pynq.ipynb`、`testimg/`、`photos/` | |
| 前一天在同一台筆電、同一塊板子完整跑過一次 notebook（Kernel → Restart & Run All） | |
| 備援：demo 影片在本機（不靠網路）；第二台筆電也設好網路 | |
| 開場前：板子提早上電（開機約 1 分鐘）、瀏覽器分頁先開好 `http://192.168.2.99:9090`（密碼 `xilinx`） | |

---

## 5. G4 個人 Q&A 準備（每個人都要做）

### 5-1 助教怎麼出題（課程與助教公告）

- Q&A 是**個人分數**，每人至少回答 1 題自己負責部分的問題；題目涵蓋**系統架構、自己負責的模組、軟硬體任務分配的理由**。
- 助教**依報告與簡報裡寫的分工出題**，並且**會看你的 commit、針對你的 commit 問**。
- 助教公告：專題可以用 AI agent 寫程式和文件，代價是**假設每個人對自己的子模組完全了解**（程式碼＋文件，從架構到 RTL 取捨）；講不出合理理由，Q&A 分數會非常低。commit 看起來像 AI 生成又講不出來：個人扣分，嚴重者 Q&A 0 分。

### 5-2 準備方法（產出 `docs/qa/<你的名字>.md`）

**第 1 步：五層講稿**——你的模組從上講到下，每層 2–4 句，寫下來：

| 層 | 要能回答 |
|---|---|
| ① 系統角色 | 它在整條流程的哪一格？前一站給它什麼、它交給下一站什麼？拿掉它會怎樣？ |
| ② 介面 | 每個 port／函式參數的名字、位寬／型別、哪一拍有效；start／done／valid 的時序 |
| ③ 內部結構 | 有哪些暫存器、記憶體、狀態機；資料在裡面怎麼走；延遲幾拍、為什麼 |
| ④ 設計取捨 | 至少 3 個「為什麼這樣、不那樣」，每個附判準（資源、時序、正確性、簡單）。例：為什麼同步讀晚一拍、為什麼用乘法比較不用除法、為什麼位寬是 N bit |
| ⑤ 驗證 | tb 怎麼比、測了哪些圖、哪個邊界情況最難、刻意弄壞會不會 FAIL |

**第 2 步：commit 逐條講**——`git log --author="<你的名字>" --oneline` 列出你所有 commit，每條寫一句「改了什麼、為什麼」。助教隨便點一條你都要能講；講不出來的那段程式，現在回去讀懂。

**第 3 步：系統題每人都要會**（不論你負責哪張卡）：

| 題目 | 參考答案要點 |
|---|---|
| PS 和 PL 各做什麼？為什麼這樣分？ | §2-4 的表 |
| 為什麼資料用 CDMA＋BRAM，而不是 AXI-Lite 一格一格寫？ | 64 KB 資料，AXI-Lite 每次一個 word 要 CPU 參與，太慢；CDMA 是硬體搬運，CPU 只設定 SA／DA／BTT |
| 為什麼不用 AXI-Stream＋AXI DMA？ | 演算法要掃兩趟（Otsu 要整張直方圖才知道門檻），放在 BRAM 裡 IP 可以自己重讀；串流只能流一次。另外和助教模板同骨架，整合風險低 |
| 暫存器有哪些？四步握手怎麼走？ | CTRL／STATUS／CONFIG／CYCLES；PS 寫 start=1 → IP done=1 → PS 寫 start=0 → IP 清 done |
| HP0 是什麼？為什麼要 flush／invalidate？ | PL 主動存取 DDR 的高效能埠，不經過 CPU cache → CPU 寫完要 flush 才真的進 DDR；CDMA 寫完 CPU 要 invalidate 才不會讀到 cache 舊值 |
| byte 位址和 word 位址？ | AXI／BRAM Controller 用 byte 位址；一格 32 bit＝4 byte，所以第 k 格位址＝k×4 |
| BRAM_OUT 裡放什麼？為什麼不直接放結果數量？ | 暫時編號統計表＋等價對；合併要並查集，交給 PS |
| 溢位（STATUS bit1）是什麼？ | 等價對超過 4096 筆時不再寫入、旗標拉 1；結果不可信，PS 回報 −1 |
| 加速比多少？瓶頸在哪？ | P4 的數字與瓶頸分析 |
| 時脈多少？timing 有沒有過？ | S2 的頻率與 WNS |

助教模板的問題清單（去年報告要寫的 7 題）也要能答——**自己查證後寫進你的 qa 檔**：①PYNQ-Z2 上 125 MHz 時脈的來源 ②BRAM 的 byte vs word addressing ③MMIO 是什麼 ④CDMA 接 HP port 的用途與位址範圍 ⑤cache incoherence ⑥6-input LUT 怎麼由兩個 5-input LUT＋MUX 組成 ⑦為什麼一邊用 AXI Interconnect、一邊用 SmartConnect。

**第 4 步：對練**——兩人一組，A 依 B 的 qa 檔和 commit 隨機問 5 題（至少 2 題是「為什麼」），B 不看稿回答；答不出來的記下來、回去補，再問一次。報告日前至少做 1 輪。

### 5-3 規則

- ⛔ 不要背別人的答案：問題會追問到你的程式細節；用自己的話講。
- 答案裡的數字（拍數、位寬、資源、加速比）要和報告一致。
- 「不知道」比亂講好；但自己模組的①–⑤層不能有「不知道」。

---

## 6. 遇到 X 就做 Y

| 狀況 | 決定 |
|---|---|
| 某張卡沒完成 | 報告照實寫「未完成、做到哪、卡在哪」；系統完整性照提案清單評分，誠實比硬湊好 |
| 效能／資源數字還沒出來 | 報告先留表格框，P4／S2 完成後填；⛔ 不要先放估計值不標註 |
| 個人節的格式 | 照 §2-3 的 7 段；字數、圖自由決定 |
| 簡報模板、配色 | 自由決定 |
| 有人用了 AI 但不想寫 | 必須寫（課程規定），照實寫工具與用途 |
| 引用 `18_範例專題_Canny` 的寫法（AXI-Lite、CDMA notebook、build.tcl 骨架） | 可以，報告第 12 章註明參考了哪些部分 |
| 分工表和實際 commit 對不上 | 以實際為準修分工表；助教會對照 commit |

---

## 7. 驗收

| # | 卡 | 期望 |
|---|---|---|
| 1 | G1 | `docs/report/report.pdf` 有 §2-2 全部 13 章、每張卡一節、AI 揭露、參考來源；§2-6 清單全部打勾 |
| 2 | G2 | `docs/slides/slides.pdf`；整組計時排練 2 次，都在 10:00 ± 0:30 |
| 3 | G3 | `docs/demo/demo.mp4` 60–90 秒，包含 §4 表裡 1–4、6 段；§4-1 清單前一天全部打勾 |
| 4 | G4 | 每人 `docs/qa/<名字>.md`：五層講稿＋commit 逐條＋系統題＋模板 7 題；至少完成 1 輪對練 |

---

## 8. Q&A 可能被問（G 卡負責人自己）

- 報告裡的效能數字是怎麼量的？用哪個 commit 的 bitstream？
- 分工表怎麼確定每個人做的部分？和 commit 對得上嗎？
- demo 影片裡的結果和現場一樣嗎？

---

## 冷測試後補充（12-23，和上文衝突時以這節為準）

先讀 `docs/specs/_共同資訊.md`（組長、repo、Vivado 機器、板子、notebook 節號、27_ 檔已被 02 合約取代）。

1. BRAM_OUT 排列、PS 端位址規則：見 `docs/02_合約_最終port.md`；PS 端實際位址（`count_ip_0`、`axi_cdma_0`）在 S2 產出 `.hwh` 後用 `ol.ip_dict` 印出來填。
2. 每個人的 `docs/report/<卡號>.md`、`docs/qa/<名字>.md`：所有卡都要寫（不只 G 卡）。
3. **AI 規則**：見 `_共同資訊.md`。AI 可以出題考你、檢查你寫的答案；QA 檔裡「自己的話」那部分必須自己寫。
4. 繳交清單加上：`out/dummy/`（S1 證據）、`out/f50/`（若有降頻試跑）、`out/photos/*_debug.png`（P5）、`out/perf_*`（P4）。
5. PDF：Markdown 轉 PDF 若中文變方塊，用 VS Code 的「Markdown PDF」外掛或貼到 Google Docs 匯出；不要折騰無頭轉檔管線。
6. 助教模板的 7 題要自己查資料寫答案（例如板上 125 MHz 時脈來源、LUT 結構），AI 可以幫你找資料來源、不能代寫。
