# I1 交接規格：整顆 IP 模擬（所有模組接起來，從 start 跑到 done，BRAM_OUT 全對）

> 給接手的同學（和你的 AI）。看完這份應該不用再問就能做完、自己驗收。卡住就在 I1 的 issue 底下留言。
> 難度 ★★（1–2 天，大部分時間花在「萬一不對，找出是哪一站」）。要會跑 iverilog、會讀 testbench 的輸出；會寫一點 Verilog testbench。

---

## 0. 這張卡在專題裡做什麼（一句話）

每一站都已經用自己的 tb 對過 golden 了，但「接起來」還沒驗過：時序對不對齊、start 有沒有給、兩趟有沒有送錯地方、寫回版面對不對。**I1 就是把 9 個 rtl 一起編、用 tb_ip 跑 6 張圖，全部 PASS 才算硬體完成**；不 PASS 的話，用一支「偷看探針」逐站比對，找出第一個出錯的站。

**系統全貌**：照片 128×128（PS 用 CDMA 搬進 BRAM_IN）→ 灰階 → 高斯 → 直方圖 → Otsu 門檻 → 第二趟重算 → 二值化 → CCL 連通標記 → 寫回 BRAM_OUT → PS 合併等價對＋面積過濾 → 數量＋框。

```
tb_ip（假裝 PS＋兩塊 BRAM）
 └ dut：count_ip（AXI-Lite 暫存器、四步握手）
    └ u_core：core（FSM：CLR → P1 → OTSU → P2 → WB）
       ├ u_gray   gray_stage
       ├ u_gauss  gauss_stage（裡面有 win3x3）
       ├ u_hist   hist_stage
       ├ u_otsu   otsu_stage
       ├ u_bin    binarize_stage
       └ u_ccl    ccl_stage
```

上面的實例名是規定（H7、H8 的規格裡都有寫）。你的探針靠這些名字偷看訊號。

---

## 1. 你能動什麼、不能動什麼

| 檔案 | 你要不要動 |
|---|---|
| `tb/probe_ip.v` | ✅ **你寫**（新增）：逐站偷看探針（§6） |
| `golden/` 裡的所有檔 | ⛔ 不要改 |
| `rtl/*.v`、`tb/tb_ip.v`、其他 `tb/tb_*.v` | ⛔ 不要改（各卡的人負責）。找到 bug → 在**那張卡**的 issue 貼探針輸出＋重現指令，由負責人修；如果那張卡就是你自己的，直接修 |
| `tb/data/` | ⛔ 不要手改，它是程式產生的 |

---

## 2. 我們已經有什麼（你的材料）

### 2-1 開始前要先成立的條件

| # | 條件 | 怎麼確認 |
|---|---|---|
| 1 | 各站測資已產生（T01） | `python golden/gen_testdata.py`，`tb/data/coins/` 底下有 `gray_out.hex` 等檔 |
| 2 | 整顆 IP 測資已產生（H8） | `python tb/gen_ip_data.py`，每張圖底下有 `ip_in.hex`、`ip_out.hex`、`ip_cfg.hex`，印出的錨點見 §2-3 |
| 3 | 7 個站各自的 tb 都 PASS | `tb/run.sh gray`、`win3x3`、`gauss`、`hist`、`otsu`、`binarize`、`ccl`（T02 的 run.sh）每站 6 張圖（或 coins_inv 以外的 5 張）全 PASS |
| 4 | core 的假站測試 PASS（H7） | `PASS tb_core_stub` |
| 5 | count_ip 的假 core 測試 PASS（H8） | 假 core `+IMG=black` PASS |

**條件 3 沒過就不要開始 I1**：單站錯了，整合一定錯，而且整合時更難找。

### 2-2 每站的標準答案檔（`tb/data/<圖>/`，一行一個值、大寫十六進位）

| 檔 | 行數 | 每行 | 是哪一站的輸出 |
|---|---|---|---|
| `gray_out.hex` | 16384 | 2 位 | gray（每趟都一樣） |
| `gauss_out.hex` | 16384 | 2 位 | gauss（每趟都一樣） |
| `hist_out.hex` | 256 | 4 位 | hist 表第 0～255 格 |
| `hist_out_S.hex` | 1 | 6 位 | S_total |
| `otsu_out.hex` | 1 | 2 位 | t |
| `binarize_out.hex` | 16384 | 1 位 | binarize 的 out_b |
| `ccl_out_labels.hex` | 16384 | 4 位 | ccl 每格的暫時編號（＝dbg_label） |
| `ccl_out_cnt.hex` | 2 | 4 位 | 第 1 行 n_lab、第 2 行 n_pair |
| `ccl_out_ovf.hex` | 1 | 1 位 | ovf |
| `ccl_out_stats.hex` | n_lab | 11 位 | `{面積15, xmin7, xmax7, ymin7, ymax7}`，號碼 1 在第 1 行 |
| `ccl_out_pairs.hex` | n_pair | 7 位 | `{小號13, 大號13}` |
| `ip_out.hex` | 4＋2·n_lab＋n_pair | 8 位 | BRAM_OUT 全部（§2-4） |

⚠️ `coins_inv` 的各站檔要等 T01 補上 invert 那組才有；沒有的話探針對 coins_inv 會跳過（§6-4），用 coins 除錯即可（兩張只差 invert）。

### 2-3 錨點（golden 實跑）

| 圖 | S_total | t | n_lab | n_pair | ovf | BRAM_OUT 格數 |
|---|---|---|---|---|---|---|
| black | 0 | 0 | 0 | 0 | 0 | 4 |
| edge | 70053 | 63 | 2 | 0 | 0 | 8 |
| ushape | 2057984 | 111 | 2 | 1 | 0 | 9 |
| dots | 1032573 | 47 | 1024 | 0 | 0 | 2052 |
| coins | 771525 | 81 | 23 | 66 | 0 | 116 |
| coins_inv（invert＝1） | 3385270 | 171 | 23 | 66 | 0 | 116 |

### 2-4 BRAM_OUT 版面（看 tb_ip 的錯誤格號時用）

| 格 k | 內容 | 錯了先懷疑 |
|---|---|---|
| 0 / 1 | n_lab / n_pair | ccl（對 `ccl_out_cnt.hex`） |
| 2 | t | otsu 或 hist |
| 3 | 0 | core 沒寫第 3 格（會是哨兵 `DEADBEEF`） |
| 4 ≤ k ＜ 4＋2·n_lab，(k−4) 偶數 | 第 L＝(k−4)/2＋1 號面積 `{17'b0, 面積}` | ccl 統計表或 core 寫回對齊 |
| 同上，(k−4) 奇數 | 第 L 號 bbox `{0,xmin7,0,xmax7,0,ymin7,0,ymax7}` | 同上，或 core 的 bit 排法 |
| k ≥ 4＋2·n_lab | 第 i＝k−(4＋2·n_lab) 筆等價對 `{0,小13,0,大13}` | ccl 等價對或 core 寫回 |
| k ≥ 總格數 | 必須是哨兵 `DEADBEEF` | core 的 `4+2·n_lab+n_pair` 算錯 |

---

## 3. 介面（你會偷看的訊號：全部是合約裡的 port，名字固定）

| 想看的 | 階層路徑（從 tb_ip 開始） | 何時有效 |
|---|---|---|
| core 的 start／done／cycles | `tb_ip.dut.u_core.start`、`.done`、`.cycles` | 脈衝；cycles 在 done 後 |
| gray 輸出 | `tb_ip.dut.u_core.u_gray.out_valid`、`.out_g` | out_valid＝1 那拍 |
| gauss 輸出 | `tb_ip.dut.u_core.u_gauss.out_valid`、`.out_g` | 同上 |
| hist 清完／收滿 | `tb_ip.dut.u_core.u_hist.clr_done`、`.done`、`.S_total` | 脈衝；S_total 在 done 後 |
| otsu | `tb_ip.dut.u_core.u_otsu.start`、`.done`、`.t`、`.h_addr`、`.h_data` | t 在 done 後；h_data 是上一拍 h_addr 那格 |
| binarize 輸出 | `tb_ip.dut.u_core.u_bin.out_valid`、`.out_b`、`.out_y`、`.out_x` | out_valid＝1 那拍 |
| ccl | `tb_ip.dut.u_core.u_ccl.dbg_valid`、`.dbg_label`、`.done`、`.n_lab`、`.n_pair`、`.ovf` | dbg 每格一筆；其餘 done 後 |

core 沒接 ccl 的 dbg port，但 ccl 裡面照樣在產生，階層路徑讀得到。

---

## 4. 時序規則（整顆 IP 該長什麼樣子）

### 4-1 每一站一趟該吐幾筆

| 站 | 第一趟（P1） | 第二趟（P2） | 為什麼 |
|---|---|---|---|
| gray out_valid | 16513 | 16513 | 每趟餵 16384＋129（補推），gray 一筆進一筆出 |
| gauss out_valid | 16384 | 16384 | 補推的 129 筆只用來推出最後一列，不輸出 |
| hist 收的（in_valid） | 16384 | 0 | 第二趟 gauss 的輸出改送 binarize |
| binarize out_valid | 0 | 16384 | |
| ccl dbg_valid | 0 | 16384 | |

gray 的前 16384 筆對 `gray_out.hex`，後 129 筆（補推）內容任意、不比。

### 4-2 事件的順序和大約時間（coins，從 start 那拍算起）

**以下都是大約值**：hist 清表的做法、各站延遲、ccl 收尾多久，都是各卡自己決定的，差幾十到幾百拍正常。這組數字是一種實作的實測，給你判斷「量級對不對」。**O＝你們 H4 寫的 otsu 的 start→done 拍數**（tb_otsu 會印 `start→done = N cycles`；規格上限 10,000），每個實作都不一樣。

| 事件 | 大約第幾拍 | 這段在做什麼 | 這段大約多長 |
|---|---|---|---|
| core start | 0 | | |
| hist clr_done | ~258 | CLR：hist 清 256 格 | ~258 |
| hist done | ~16,780 | P1：讀 16513 筆 → gray → gauss → hist | ~16,520 |
| otsu done | ~16,780＋O | OTSU：otsu 掃 256 格 | O |
| ccl done | ~33,300＋O | P2：重讀 16513 筆 → gray → gauss → binarize → ccl（ccl 內部有管線，done 在最後一筆後幾拍才來） | ~16,530 |
| core done | ~33,430＋O | WB：寫 116 格＋管線幾拍 | ~119 |

| 圖 | CYCLES 大約 | 差在哪 |
|---|---|---|
| black | ~33,310＋O | WB 只寫 4 格 |
| coins／coins_inv | ~33,430＋O | WB 116 格 |
| dots | ~35,360＋O | WB 2052 格 |

**判斷法**：coins 的總數在 33,430＋O 的 ±500 內就是量級對了（不知道 O 時，33,500～44,000 都算量級對）。如果差了約 16,500 → 少跑或多跑了一趟；差了約 O → otsu 沒跑或跑了兩次；只差 WB 那段 → 寫回格數算錯（tb_ip 也會報「寫超過範圍」或少格）。

---

## 5. 遇到 X 就做 Y

| 情況 | 決定 |
|---|---|
| tb_ip 全 PASS | 不用跑探針，直接做 §8 驗收 |
| tb_ip FAIL 或 timeout | 跑探針（§6），找**管線順序上第一個**報錯的站；後面的站錯是被連累的，先別管 |
| 探針全 OK 但 tb_ip FAIL | 錯在寫回（core 的 WB）或 count_ip；看 tb_ip 印的格號對 §2-4，再對 §7 的症狀表 |
| 第一張 PASS、`+IMG2=` 第二張 FAIL | 某個模組沒有被 start／clr 完整重設。探針只看第一張，所以改用「`+IMG=第二張`單獨跑」確認單獨跑會過，再對 §7 症狀表「第二張才錯」那列 |
| coins_inv 沒有各站檔 | 探針印「跳過」；用 coins 除錯（coins_inv 只多了 invert 這根線） |
| 找到是哪一站 | 到那一站的 issue 貼：探針輸出、指令、第一筆不符的 index／期望／實際 |
| 那一站自己的 tb PASS，但整合時探針說它錯 | 九成是**輸入不一樣**：看它上一站探針 OK 嗎？OK 的話，看 core 給它的 start／valid 對不對（§7） |
| CYCLES 不在範圍但 6 張都 PASS | 先看探針印的事件時間，找哪一段長度和 §4-2 差很多；功能對就不擋驗收，但在 issue 記一筆給 H7 |

---

## 6. 你要寫的：tb/probe_ip.v（逐站偷看探針）

### 6-1 做法

寫成一個**獨立的 module `probe_ip`**，不被任何人實例化；編譯時和 tb_ip 一起丟進 iverilog，它就變成第二個頂層模組，用階層路徑（`tb_ip.dut.u_core.u_gray.out_g` 這種）讀訊號。**不用改 tb_ip、也不用改任何 rtl**。

```verilog
module probe_ip;
    string img;  reg [7:0] gray_gold [0:16383];  // 其他站同理
    initial begin
        if (!$value$plusargs("IMG=%s", img)) img = "coins";
        $readmemh({"tb/data/", img, "/gray_out.hex"}, gray_gold);
    end
    always @(posedge tb_ip.clk) begin
        if (tb_ip.dut.u_core.u_gray.out_valid) ... // 數第幾筆、比對、記第一筆錯
    end
endmodule
```

用 SystemVerilog `string` 讀 `+IMG=`（和 tb 一樣的理由：reg 會補空白、檔案開不到）。檔案讀不到（第 0 格是 X）→ 那一站印「跳過（沒有測資）」，不要拿 X 去比。

### 6-2 要比的項目

全部在 `always @(posedge tb_ip.clk)` 裡做，用 posedge 當下取樣到的值（＝上一拍穩定的值）。

| 站 | 什麼時候比 | 比什麼 | 標準答案 |
|---|---|---|---|
| gray | 每次 `u_gray.out_valid`＝1 | 計數 n（從 0 起，兩趟一直數）；j＝n mod 16513；趟＝n / 16513；j＜16384 時比 `out_g` | `gray_out.hex[j]`（兩趟都比同一份） |
| gauss | 每次 `u_gauss.out_valid`＝1 | j＝n mod 16384，趟＝n / 16384 | `gauss_out.hex[j]` |
| hist | `u_hist.done`＝1 那拍 | `S_total` | `hist_out_S.hex[0]` |
| hist 表 | 從 `u_otsu.start` 的下一拍起、到 `u_otsu.done` 為止，每拍 | `u_otsu.h_data` 要等於 `hist_out[上一拍取樣到的 u_otsu.h_addr]` | `hist_out.hex` |
| otsu | `u_otsu.done`＝1 的**下一拍** | `u_otsu.t` | `otsu_out.hex[0]` |
| binarize | 每次 `u_bin.out_valid`＝1 | 第 j 筆：`out_b`；`{out_y, out_x}` 要＝j | `binarize_out.hex[j]` |
| ccl 編號 | 每次 `u_ccl.dbg_valid`＝1 | 第 j 筆 `dbg_label` | `ccl_out_labels.hex[j]` |
| ccl 計數 | `u_ccl.done` 的下一拍 | `n_lab`、`n_pair`、`ovf` | `ccl_out_cnt.hex[0]`、`[1]`、`ccl_out_ovf.hex[0]` |
| 筆數 | core done 那拍 | gray＝33026、gauss＝32768、binarize＝16384、ccl dbg＝16384 | §4-1 |

另外記錄事件時間（相對 core start 的拍數）：`u_hist.clr_done`、`u_hist.done`、`u_otsu.done`、`u_ccl.done`、`u_core.done`。

### 6-3 輸出格式

每站只印**第一筆**不符（站名、趟、index j、期望、實際）和不符總數，不要洗版。core done 那拍印總結（下面是示意，事件時間假設 otsu 花 5,000 拍；N＝otsu 讀表的次數，看 H4 的設計）：

```
PROBE 事件: clr_done +258  hist_done +16778  otsu_done +21778  ccl_done +38304  done +38423
PROBE gray     OK (33026 筆)
PROBE gauss    OK (32768 筆)
PROBE hist     OK (S_total, 表 N 次讀)
PROBE otsu     OK (t=81)
PROBE binarize OK (16384 筆)
PROBE ccl      錯 1205 筆；第一筆：j=3071 期望 0005 實際 0004
PROBE 筆數     OK
```

（上面數字是示意；「錯」那行是假想例子。）每行都以 `PROBE` 開頭，**絕不以 PASS／FAIL 開頭**（免得 run.sh 誤判成 tb 結果）。

### 6-4 限制（照這樣做，不用擴充）

- 只檢查**第一張**（`+IMG=`）。有 `+IMG2=` 時，第二次 start 之後探針不再比對（看到第二次 `u_core.start` 就停止比對）。
- 各站檔讀不到 → 那站印 `PROBE <站> 跳過（沒有測資）`。
- 如果某站的 done 一直沒來（timeout），探針在 tb_ip 的 timeout `$finish` 之前就已經印過的事件會留在畫面上：**最後一個印出的事件之後的那一段就是卡住的地方**。為了這點，事件請「發生當下就印」（例如 `PROBE 事件 hist_done +16778`），不要只在最後總結。

---

## 7. 症狀 → 原因 → 去看哪裡

| 症狀 | 最可能的原因 | 去看 |
|---|---|---|
| tb_ip timeout，探針最後的事件是 core start（沒有 clr_done） | hist 沒收到 clr，或 hist 的 clr_done 沒發 | core 的 CLR；hist |
| 最後事件是 clr_done（hist done 永遠不來） | gauss 吐不滿 16384 筆：core 每趟沒餵 16513 筆、沒給 gauss start、或 hist.in_valid 沒接到 gauss | 探針的 gauss 筆數；core 的讀計數 |
| 最後事件是 hist done（otsu done 不來） | core 沒給 otsu start | core 的 P1→OTSU |
| 最後事件是 otsu done（ccl done 不來） | 第二趟沒開始讀、binarize／ccl 沒 start、binarize.in_valid 沒切到第二趟 | 探針的 binarize 筆數；core 的 OTSU→P2 |
| 最後事件是 ccl done（core done 不來） | core 的 WB 結束條件錯 | core 的 WB |
| core done 有來，但 tb_ip 一直 polling 到 timeout | count_ip 的 done 位準沒設 | count_ip |
| gray 第一筆（j＝0）就錯，而且看起來像是「下一格」或「上一格」的值 | BRAM_IN 讀延遲沒對齊（gray.in_valid 不是「發讀延遲 1 拍」） | core 的 rd_issued |
| gray 對、gauss 錯，gauss 自己的 tb 卻 PASS | 第二趟才錯 → 第二趟沒給 gauss start；第一趟就錯 → gauss start 和第一筆 valid 同拍或更晚 | 探針印的「趟」；core |
| hist S_total 對、表對，t 錯 | otsu 在 hist done 之前就被 start；或 S_total 沒接到 otsu | core 的 P1→OTSU；接線 |
| binarize 全部反相 | invert 沒接或接反（coins_inv 才會看出來） | core／count_ip 的 invert 接線 |
| binarize 的 (y,x) 錯一格 | binarize 沒被 start 歸零，或第一趟有 valid 漏進去 | core 的 in_valid gating |
| ccl 編號全對、tb_ip 第 4 格怪、面積格錯一號、等價對錯一筆 | core 寫回時把 ccl 的讀位址多存了一拍（讀延遲沒對齊） | core 的 WB（SPEC_H7 §4-5 有對照表） |
| bbox 格錯、面積格對 | core 組 bbox 的 bit 排法錯 | core 的 WB |
| tb_ip 報「寫超過範圍」 | `4+2·n_lab+n_pair` 算錯（常見：13 bit 裡算 2·n_lab，dots 才會爆） | core |
| 第 3 格是 `DEADBEEF` | core 沒寫保留格 | core |
| 「握手後 done 沒清」 | count_ip 清 done 的條件錯 | count_ip |
| 「CONFIG 寫再讀不一致」 | count_ip 寫 case 或讀出 mux 錯 | count_ip |
| 「STATUS.ovf 錯」 | ovf 沒從 ccl 接出來，或 ccl 的 ovf 沒被 start 清掉 | core／count_ip／ccl |
| 單獨跑都 PASS，`+IMG2=` 的第二張才錯 | 某模組沒被重設：hist 沒 clr、gauss 某趟沒 start、ccl／binarize 沒 start、core 計數器沒歸零 | 用第二張的圖名單獨跑 vs 連跑比較；對各模組 start 時清了什麼 |

---

## 8. 指令（從 repo 根目錄照抄）

```bash
mkdir -p build
python golden/gen_testdata.py          # 各站測資（T01）
python tb/gen_ip_data.py               # 整顆 IP 測資（H8）

RTL="rtl/gray_stage.v rtl/win3x3.v rtl/gauss_stage.v rtl/hist_stage.v rtl/otsu_stage.v \
     rtl/binarize_stage.v rtl/ccl_stage.v rtl/core.v rtl/count_ip.v"

# 1. 整顆 IP，6 張圖
iverilog -g2012 -o build/tb_ip $RTL tb/tb_ip.v
for i in black edge ushape dots coins coins_inv; do vvp -n build/tb_ip +IMG=$i | grep -E "^(PASS|FAIL)"; done

# 2. 不 reset 連跑
vvp -n build/tb_ip +IMG=coins +IMG2=edge | grep -E "^(PASS|FAIL)"
vvp -n build/tb_ip +IMG=dots  +IMG2=coins | grep -E "^(PASS|FAIL)"

# 3. 加探針（除錯用；PASS 時也可以跑來看事件時間）
iverilog -g2012 -o build/tb_ip_probe $RTL tb/tb_ip.v tb/probe_ip.v
vvp -n build/tb_ip_probe +IMG=coins | grep -E "^(PROBE|PASS|FAIL)|格"
```

`$readmemh` 會印 `WARNING: Not enough words in the file` → 正常（ip_out.hex 比陣列短），不用理。

---

## 9. 驗收（全部做到就完成，截圖貼在 issue）

| # | 測試 | 期望 |
|---|---|---|
| 1 | §8 第 1 組 | 6 行 `PASS tb_ip <圖>` |
| 2 | §8 第 2 組 | 4 行 PASS（兩組各兩張） |
| 3 | §8 第 3 組（coins） | `PASS tb_ip coins`；探針每站都 `OK`、筆數 OK；事件時間和 §4-2 量級相符；CYCLES 在 33,430＋O 的 ±500 內（O 見 §4-2） |
| 4 | 證明探針有在比：暫時把 `tb/data/coins/gauss_out.hex` 第 1 行改成 `FF`（改之前先備份），跑第 3 組 | `PROBE gauss 錯 2 筆；第一筆：趟 0 j=0 期望 FF …`（兩趟各錯一筆）。改回來（或重跑 gen_testdata） |
| 5 | 證明 tb_ip 有在比：暫時把 `tb/data/coins/ip_out.hex` 第 1 行改掉 | `FAIL tb_ip coins (1 mismatches)`。改回來（或重跑 gen_ip_data） |
| 6 | `tb/run.sh ip`（T02 的 run.sh 有 ip 那列時） | 6 張圖 PASS |

完成後 commit `tb/probe_ip.v`；在 I1 issue 貼 6 張圖的 PASS、連跑的 PASS、coins 的探針輸出（含事件時間和 CYCLES）。這組數字也是報告「效能」那節（P4）的資料來源。

---

## 10. 常見坑

1. **單站 tb 還沒全過就開始整合** → 整合錯誤會混在一起，探針會報一堆站錯。先回去把單站弄過。
2. **只看最後一站錯就去改那一站** → 錯誤會往下游傳。永遠從**管線最前面**第一個錯的站開始。
3. **探針用 reg 存圖名** → 檔案開不到、陣列全 X、`!==` 比 X 會一直報錯或（用 `!=`）一直假 OK。用 `string`，並檢查第 0 格不是 X。
4. **探針對 gray 不分趟** → 第二趟從 index 16513 開始，對不上 16384 行的檔。要 mod 16513。
5. **hist 表在 otsu start 之前就比** → hist done 那一拍前後表還在寫，可能誤報。照 §6-2 的時間窗。
6. **otsu 的 t 在 done 同一拍取樣** → 可能還是舊值；在 done 的下一拍取樣。
7. **改了測資做 §9 #4／#5 忘了改回來** → 之後所有人都 FAIL。改之前先 `cp` 備份，或做完重跑產生程式。
8. **CYCLES 拿來當 PASS 條件** → 不是。它是大約值，功能對才是驗收；量級不對時才拿來找哪一段多了／少了。

---

## 11. Q&A 可能被問

- 每一站自己的 tb 都過了，為什麼還需要整合測試？整合時最常錯在哪？
- 整顆 IP 跑一張圖大約幾拍？分別花在哪幾段？哪一段最大、能怎麼加速？
- 探針怎麼在不改 tb、不改 rtl 的情況下看到內部訊號？
- 整合失敗時，你怎麼決定先查哪一站？
- 為什麼要測「不 reset 連跑兩張」？它抓得到什麼單張測不到的錯？
- tb_ip 怎麼保證 core 沒有多寫、也沒有讀不到測資而假 PASS？

---

## 冷測試前補充（12-23，和上文衝突時以這節為準）

1. **ip_in／ip_out／ip_cfg 的正式來源是 T01**：`golden/gen_testdata.py` 寫好後會連同其他站一起產生（含 coins_inv）。上文的 `tb/gen_ip_data.py` 只是 **T01 還沒好時的暫代**：可以照抄來用，但**不要 commit**；T01 完成後以 gen_testdata 產的為準（兩者內容逐位元組相同）。run.sh 不會呼叫 gen_ip_data.py。
2. **檔案不存在就新建**；`build/` 用 `mkdir -p build`。
3. **結果行格式（統一）**：`PASS tb_x <圖名>`；失敗 `FAIL tb_x <圖名> (<原因>)`，原因＝`N mismatches`／`read error`／`timeout`。vvp 在 `$finish` 後自己多印一行是正常的。
4. **commit**：只 commit 自己卡的 rtl 與 tb（stubs 可以一起 commit，放 `tb/stubs/`），不要 commit `build/`、`tb/data/`。訊息「H?: 做了什麼」。repo 照組長公布的，沒特別說就在 main 上 commit 後 push。
