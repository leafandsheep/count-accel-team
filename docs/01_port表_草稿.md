# 01 port 表（草稿 12-23，Claude 起草、本人審）

> 用途：待做清單 D4。凍結後每個人照這張寫自己的模組，寫 core.v 的人照這張接線 → 互不等待。
> 依據：`27_介面約定_草案.md`（位寬、格式）、golden.py 各函式。
> 結構：**先定 4 條全域約定（K1–K4）→ 各模組 port 照約定推出來**。K 定了，下面大多是機械推導。

---

## 一、全域約定（本人決定這 4 條）

### K1　串流要不要能「停」？　← 和 D3（CCL 一格 3 筆）綁在一起

| 選項 | 做法 | 代價 |
|---|---|---|
| **A 永不停**（只有 valid，沒有 ready） | 每拍一定進一格；CCL 一格 3 筆等價對在 CCL **內部**解決（小 FIFO 先收、空閒時慢慢寫進等價對 RAM） | 所有站最簡單；CCL 要多一顆 FIFO，FIFO 滿了怎麼辦要定（＝也算溢位） |
| **B 全線可停**（core 發一根 `en`，所有站 `en=0` 時凍住） | CCL 要寫第 2、3 筆時拉 `stall`，core 停讀 BRAM_IN、全線 en=0 | 每一站每個暫存器都要多一個 `if (en)`；line buffer、forwarding 都要顧到停拍 → 錯誤面大很多 |

**判準**：哪個選項讓「出錯的地方只在一個模組」？A 把難處關在 CCL 裡；B 把難處攤到 6 個模組、5 個人身上。→ **我推 A**。
FIFO 會不會滿可以用 golden 實測（每格 pairs 數的分布），跟 12-20 定 P 上限同一套判準：實測＋最惡劣圖。

### K2　每站的延遲怎麼對齊？

| 選項 | 做法 |
|---|---|
| **A valid 跟著資料走** | 每站輸出自帶 `out_valid`，下游只看 valid、不數拍數；需要 (y,x) 的站（binarize→CCL）自己數 valid 算座標 |
| B 每站宣告固定延遲 | 每站寫 `localparam LAT=N`，core 拿 N 去延遲座標與控制訊號 |

**判準**：改一站內部時，會不會逼別人跟著改？A 不會（延遲變了 valid 自己跟著變）；B 會（core 要改 N）。→ **我推 A**。

### K3　記憶體放在誰家、怎麼讀？

**約定**：表格放在**產生它的模組裡面**（hist 的 256 格在 hist_stage，統計表／等價對在 ccl_stage），**對外開一個讀埠**：`rd_addr` 進、`rd_data` 出，**位址給出的下一拍資料才有效**（同步讀，和 BRAM 一樣）。
**判準**：Otsu 已經照這個寫（D5）；FPGA 的 BRAM 本來就是同步讀，非同步讀會被合成成 LUT 而吃資源。→ 這條其實沒有好的替代方案，**請本人確認即可**。

### K4　控制訊號的形狀

**約定**：`start`、`done` 一律 **1 拍脈衝**；`rst` 同步、高態有效；所有模組同一個 `clk`。
例外：**只有 count_ip** 把 done 轉成 STATUS 的位準（四步握手要 PS 讀得到，見 27_ §一）。
**判準**：脈衝在模組之間最不會被重複觸發；PS 讀不到脈衝（太短），所以只在最外層轉位準。

---

## 二、各模組 port（假設 K1=A、K2=A）

位寬來源標在右欄；**（待）** ＝ 該模組認領人可以自己決定，不影響別人。

### gray_stage（H1）　對照 `gray()`

| port | 方向 | 位寬 | 說明 |
|---|---|:-:|---|
| clk, rst | in | 1 | |
| in_valid | in | 1 | |
| in_rgb | in | 32 | `[空｜R｜G｜B]`（D1 定了才算數） |
| out_valid | out | 1 | |
| out_g | out | 8 | (77R+150G+29B)>>8 |

延遲：（待）1–2 拍。

### win3x3（H2）　對照 `window3x3()`

| port | 方向 | 位寬 | 說明 |
|---|---|:-:|---|
| clk, rst | in | 1 | |
| in_valid | in | 1 | |
| in_g | in | 8 | |
| out_valid | out | 1 | |
| out_win | out | 72 | 9 值，**第 0 值（左上）在最高位**，順序 左上、上、右上、左、中、右、左下、下、右下（＝golden 的 3·列+行，＝win3x3_out.hex 的最左到最右） |
| out_border | out | 1 | 最外圈＝1；border＝1 時只保證中心值 |

⚠️ **補推**：要輸出第 (y,x) 格，得先收到 (y+1,x+1) → 最後 129 格的窗要靠**多餵 129 拍假資料**推出來。→ 這是 core 的責任（rd_cnt 15 bit 就是為了這個，27_ §六），win3x3 只要「in_valid 來了就推」。**本人確認：補推由 core 做。**

### gauss_stage（H2，內含 win3x3）　對照 `gauss()`

| port | 方向 | 位寬 | 說明 |
|---|---|:-:|---|
| clk, rst | in | 1 | |
| in_valid, in_g | in | 1, 8 | 灰階串流（= gauss_in.hex） |
| out_valid, out_g | out | 1, 8 | border 格直接輸出中心值（27_ §四） |

### hist_stage（H3）　對照 `hist()`

| port | 方向 | 位寬 | 說明 |
|---|---|:-:|---|
| clk, rst | in | 1 | |
| clr | in | 1 | 脈衝：清空 256 格＋S_total |
| clr_done | out | 1 | 脈衝：清完（（待）可以 256 拍逐格清，或其他做法） |
| in_valid, in_g | in | 1, 8 | 高斯串流 |
| S_total | out | 22 | 邊收邊累加，最後一格進來後下一拍有效 |
| rd_addr | in | 8 | 給 Otsu 讀（K3） |
| rd_data | out | 15 | 下一拍有效 |

⚠️ 每次 start 都要清表（不然第二張圖會疊上第一張）→ 加了 `clr`。**這是 27_ 沒寫到的，本人確認。**

### otsu_stage（H4）　對照 `otsu()`

| port | 方向 | 位寬 | 說明 |
|---|---|:-:|---|
| clk, rst, start | in | 1 | start＝1 拍脈衝 |
| h_addr | out | 8 | 接 hist 的 rd_addr |
| h_data | in | 15 | 接 hist 的 rd_data |
| S_total | in | 22 | |
| t | out | 8 | done 那拍起有效，維持到下次 start |
| done | out | 1 | 脈衝 |

### binarize_stage（H5）　對照 `binarize()`

| port | 方向 | 位寬 | 說明 |
|---|---|:-:|---|
| clk, rst | in | 1 | |
| t | in | 8 | 第二趟期間不變 |
| invert | in | 1 | CONFIG bit0 |
| in_valid, in_g | in | 1, 8 | 第二趟的高斯串流 |
| out_valid | out | 1 | |
| out_b | out | 1 | (g > t) XOR invert |
| out_y, out_x | out | 7, 7 | **自己數 out_valid 算出**（K2=A）；需要一個 `start` 清計數器 → 加 `start` port |

### ccl_stage（H6）　對照 `ccl()`

| port | 方向 | 位寬 | 說明 |
|---|---|:-:|---|
| clk, rst | in | 1 | |
| start | in | 1 | 脈衝：編號從 1 重來、n_pair 歸零、ovf 清 0 |
| in_valid, in_b, in_y, in_x | in | 1,1,7,7 | 二值串流 |
| done | out | 1 | 脈衝：最後一格處理完**且內部 FIFO 清空** |
| n_lab | out | 13 | 暫時編號個數（next_label−1） |
| n_pair | out | 13 | 等價對筆數（最多 4096 → 13 bit） |
| ovf | out | 1 | 溢位，維持到下次 start |
| st_addr | in | 12 | 讀統計表第 L 號（位址＝L−1） |
| st_data | out | 43 | `{面積15, xmin7, xmax7, ymin7, ymax7}`（（待）bit 順序，但要和 core 寫回一致） |
| pr_addr | in | 12 | 讀第 i 筆等價對 |
| pr_data | out | 26 | `{小號13, 大號13}` |
| dbg_label | out | 13 | 每格的暫時編號（只給 tb_ccl 比 ccl_out_labels.hex，core 不接） |

統計表不用清：編號照順序開，開新號那拍直接**寫入**該列（不是讀改寫）→ 舊資料自然被蓋掉。

### core（H7）

| port | 方向 | 位寬 | 說明 |
|---|---|:-:|---|
| clk, rst | in | 1 | |
| start | in | 1 | 脈衝（count_ip 把 CTRL bit0 的 0→1 轉成脈衝） |
| invert | in | 1 | |
| done | out | 1 | 脈衝 |
| ovf | out | 1 | 從 ccl 轉出 |
| cycles | out | 32 | start 到 done 的拍數 |
| in_addr | out | 14 | BRAM_IN 第 k 格（word 位址） |
| in_data | in | 32 | 下一拍有效 |
| out_addr | out | 14 | BRAM_OUT 第 k 格 |
| out_din | out | 32 | |
| out_we | out | 1 | |

流程：清 hist → 第一趟（讀 16384＋補推 129）→ Otsu → 第二趟（重讀重算，D2）→ 等 ccl done → 寫回 4＋2·n_lab＋n_pair 格（27_ §二）→ done。

### count_ip（H8）　頂層，給 Vivado 打包

AXI-Lite slave 那一組照模板不動（S_AXI_*）。另外對外開：

| port | 方向 | 位寬 | 說明 |
|---|---|:-:|---|
| bram_in_addr | out | 32 | **byte 位址**＝in_addr×4（BRAM 原生埠吃 byte 位址，27_ §二「第 k 格＝k×4」） |
| bram_in_dout | in | 32 | |
| bram_in_en | out | 1 | |
| bram_out_addr | out | 32 | ＝out_addr×4 |
| bram_out_din | out | 32 | |
| bram_out_we | out | 4 | 寫時 4'b1111 |
| bram_out_en | out | 1 | |

（待確認）BRAM 埠的名字與 clk／rst 接法照 Canny 範例（`18_範例專題_Canny/`）的 block design 抄，S1 卡做假 IP 時會順便驗。

---

## 三、本人要回覆的（共 7 項）

1. K1：A（永不停、CCL 內 FIFO）還是 B（全線可停）？
2. K2：A（valid 跟著走）還是 B（固定延遲）？
3. K3：確認（同步讀、表放在產生者家）
4. K4：確認（脈衝、同步高態 rst）
5. 補推由 core 做？
6. hist 加 `clr`／`clr_done`？
7. binarize 加 `start`（清座標計數器）？
