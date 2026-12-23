# S1 交接規格：Vivado 全流程用「假 IP」先走通（dummy IP → bitstream → 上板）

> 給接手的同學（和你的 AI）。看完這份應該不用再問就能做完、自己驗收。卡住就在 S1 的 issue 底下留言。
> 難度 ★★（2–3 個晚上，大部分時間在等 Vivado 跑）。要會：開 Vivado、在終端機打指令、一點點 Verilog（照範例改）。

---

## 0. 這張卡在專題裡做什麼（一句話）

真正的加速器（count_ip）還沒寫完，但「Vivado 打包 IP → 接 block design → 產生 bitstream → 丟上 PYNQ 板子 → notebook 叫得動」這條路每一步都可能卡在跟演算法無關的地方。**你先用一顆「外觀和真 IP 一模一樣、裡面幾乎是空的」假 IP 把整條路走通**，並留下一支可重跑的 `vivado/build.tcl`。之後 S2 只要把假 IP 換成真 RTL、重跑同一支腳本。

**系統全貌**（你只負責最外面那圈「殼」）：

```
照片 128×128 →（PS）轉 [空|R|G|B] → CDMA 搬進 BRAM_IN
  → （PL：count_ip）灰階 → 高斯 → 直方圖 → Otsu 門檻 → 第二趟重算 → 二值化 → CCL 連通標記 → 寫回 BRAM_OUT
  → CDMA 搬回 DDR →（PS）合併等價對＋面積過濾 → 數量＋框
```

**硬體系統（block design）長這樣**：

```
PS(ARM) ─M_AXI_GP0─> AXI Interconnect ─┬─> count_ip_0  (AXI-Lite：4 個暫存器)
                                        └─> axi_cdma_0  (AXI-Lite：設定搬運)
axi_cdma_0 ─M_AXI─> SmartConnect ─┬─> axi_bram_ctrl_0 ─> blk_mem_0 port A
                                   ├─> axi_bram_ctrl_1 ─> blk_mem_1 port A
                                   └─> PS S_AXI_HP0（DDR）
count_ip_0 BRAM_IN  ─> blk_mem_0 port B（IP 讀照片）
count_ip_0 BRAM_OUT ─> blk_mem_1 port B（IP 寫結果）
```

這張圖和真 IP 完全一樣；假 IP 只是「裡面的 core 換成一個計數器」。

---

## 1. 你能動什麼、不能動什麼

| 檔案 | 你要不要動 |
|---|---|
| `vivado/build.tcl` | ✅ **你寫**（之後全組用它出 bitstream；S2 會用同一支） |
| `vivado/dummy/count_ip.v` | ✅ **你寫**：假 IP（module 名稱必須叫 `count_ip`） |
| `vivado/dummy/tb_dummy_ip.v` | ✅ **你寫**：假 IP 的 testbench（上 Vivado 前先在 Icarus 驗） |
| `pynq/s1_dummy_test.ipynb` | ✅ **你寫**：板上驗證用的小 notebook |
| `out/dummy/`（count.bit、count.hwh、rpt） | ✅ 腳本產生，**要 commit** |
| `.gitignore` | ✅ 加上 Vivado 暫存（見 §7） |
| `golden/` 所有檔 | ⛔ 永遠不改 |
| `rtl/*.v`（真 IP 的模組） | ⛔ 不改（別人的卡） |

---

## 2. 已有的材料

| 材料 | 在哪 | 用途 |
|---|---|---|
| Canny 範例專題 | `18_範例專題_Canny/`（組長給過全組） | **最接近的模板**：同一套 PS＋CDMA＋BRAM×2＋自訂 IP。`vivado/build.tcl` 看步驟、`rtl/canny_ip.v` 抄 AXI-Lite 寫法（已上板驗過）、`tb/tb_ip.v` 抄 `axi_write`／`axi_read` 兩個 task、`pynq/make_notebook.py` 看 notebook 怎麼叫 CDMA |
| 介面約定 | `27_介面約定_草案.md` §一（暫存器）、§二（BRAM 版面） | 本規格已經把要用的都抄在下面 |
| 助教模板 | https://github.com/ukp66482/NCKU-CSIE-Digital-System-Proj （`conv_system.tcl`）＋教學 https://github.com/ukp66482/Xilinx-FPGA-tutorial | 卡在 GUI 時對照 |

⚠️ **Canny 的 build.tcl 第 2 段（`ipx::infer_core` ＋ `set_property top ...`）在 Vivado 2023.2 會失敗**（報 `Unknown property 'top'`）。打包 IP 一律用本規格 §5-1 的 `ipx::package_project` 寫法。

**工具版本（全組統一）**：Vivado **2023.2**；板子 **PYNQ-Z2，PYNQ 3.0.x** 映像。
**板子連線**：電腦有線網路設**固定 IP 192.168.2.1**、遮罩 255.255.255.0（不填路由器）；板子是 192.168.2.99；瀏覽器開 `http://192.168.2.99:9090`，密碼 `xilinx`。

---

## 3. 介面：假 IP 的 module 宣告（一字不差照抄）

假 IP 必須和真 count_ip **port 一模一樣**（名字、方向、位寬、`X_INTERFACE_INFO` 標註），這樣 block design、位址、notebook 換真 IP 時都不用動。

```verilog
module count_ip (
    // ---------------- AXI4-Lite slave ----------------
    input             s_axi_aclk,
    input             s_axi_aresetn,
    input      [3:0]  s_axi_awaddr,
    input             s_axi_awvalid,
    output reg        s_axi_awready,
    input      [31:0] s_axi_wdata,
    input      [3:0]  s_axi_wstrb,
    input             s_axi_wvalid,
    output reg        s_axi_wready,
    output     [1:0]  s_axi_bresp,
    output reg        s_axi_bvalid,
    input             s_axi_bready,
    input      [3:0]  s_axi_araddr,
    input             s_axi_arvalid,
    output reg        s_axi_arready,
    output reg [31:0] s_axi_rdata,
    output     [1:0]  s_axi_rresp,
    output reg        s_axi_rvalid,
    input             s_axi_rready,

    // ---------------- BRAM_IN（讀照片） ----------------
    (* X_INTERFACE_INFO = "xilinx.com:interface:bram:1.0 BRAM_IN CLK", X_INTERFACE_PARAMETER = "MASTER_TYPE BRAM_CTRL" *)
    output            bram_in_clk,
    (* X_INTERFACE_INFO = "xilinx.com:interface:bram:1.0 BRAM_IN RST" *)
    output            bram_in_rst,
    (* X_INTERFACE_INFO = "xilinx.com:interface:bram:1.0 BRAM_IN ADDR" *)
    output     [31:0] bram_in_addr,
    (* X_INTERFACE_INFO = "xilinx.com:interface:bram:1.0 BRAM_IN EN" *)
    output            bram_in_en,
    (* X_INTERFACE_INFO = "xilinx.com:interface:bram:1.0 BRAM_IN WE" *)
    output     [3:0]  bram_in_we,
    (* X_INTERFACE_INFO = "xilinx.com:interface:bram:1.0 BRAM_IN DIN" *)
    output     [31:0] bram_in_din,
    (* X_INTERFACE_INFO = "xilinx.com:interface:bram:1.0 BRAM_IN DOUT" *)
    input      [31:0] bram_in_dout,

    // ---------------- BRAM_OUT（寫結果） ----------------
    (* X_INTERFACE_INFO = "xilinx.com:interface:bram:1.0 BRAM_OUT CLK", X_INTERFACE_PARAMETER = "MASTER_TYPE BRAM_CTRL" *)
    output            bram_out_clk,
    (* X_INTERFACE_INFO = "xilinx.com:interface:bram:1.0 BRAM_OUT RST" *)
    output            bram_out_rst,
    (* X_INTERFACE_INFO = "xilinx.com:interface:bram:1.0 BRAM_OUT ADDR" *)
    output     [31:0] bram_out_addr,
    (* X_INTERFACE_INFO = "xilinx.com:interface:bram:1.0 BRAM_OUT EN" *)
    output            bram_out_en,
    (* X_INTERFACE_INFO = "xilinx.com:interface:bram:1.0 BRAM_OUT WE" *)
    output     [3:0]  bram_out_we,
    (* X_INTERFACE_INFO = "xilinx.com:interface:bram:1.0 BRAM_OUT DIN" *)
    output     [31:0] bram_out_din,
    (* X_INTERFACE_INFO = "xilinx.com:interface:bram:1.0 BRAM_OUT DOUT" *)
    input      [31:0] bram_out_dout
);
```

| port 群 | 語意 |
|---|---|
| `s_axi_*` | AXI4-Lite slave，PS 透過它讀寫 4 個暫存器。時脈 `s_axi_aclk`（＝PS 的 FCLK_CLK0），reset `s_axi_aresetn`（**低態**有效）。Vivado 會因為名字是 `s_axi_*` 自動認成 AXI-Lite 介面。 |
| `bram_in_*` | 接 blk_mem_0 的 port B。**位址是 byte 位址**：第 k 格 ＝ `k*4`（＝`{16'd0, k[13:0], 2'b00}`）。同步讀：這拍給位址、**下一拍** `bram_in_dout` 才出資料。假 IP 只讀不寫：`we=0`、`din=0`。 |
| `bram_out_*` | 接 blk_mem_1 的 port B。寫：同一拍給 `addr`、`din`、`en=1`、`we=4'hF`。 |
| `*_clk`／`*_rst` | 直接接 `s_axi_aclk`／`~s_axi_aresetn`。 |
| `X_INTERFACE_PARAMETER = "MASTER_TYPE BRAM_CTRL"` | **不能刪**：少了它，Validate Design 會報 `[BD 41-237] MASTER_TYPE does not match`。 |

### 3-1 暫存器表（和真 IP 相同，27_ §一）

| 偏移 | 名字 | 類型 | 內容 |
|---|---|---|---|
| 0x00 | CTRL | RW | bit0＝start（PS 寫 1 開始，寫 0 結束握手） |
| 0x04 | STATUS | RO | bit0＝done；bit1＝ovf（假 IP 永遠 0） |
| 0x08 | CONFIG | RW | bit0＝invert（假 IP 只拿來回寫到 BRAM_OUT 證明寫得進去） |
| 0x0C | CYCLES | RO | start 到 done 的拍數 |

RW＝PS 寫什麼就存什麼、讀回存的值；RO＝PS 寫入忽略、讀出接 IP 內部的線。`s_axi_awaddr[3:2]`／`s_axi_araddr[3:2]` 選哪一格。

**四步握手**：PS 寫 CTRL=1 → IP 跑完把 STATUS.done 設 1 → PS 寫 CTRL=0 → IP 自己把 done 清 0。
- 只有 CTRL.start 的 **0→1 變化** 會觸發一次執行（PS 一直寫 1 不會重跑）。
- done 是**位準**，一直維持到 PS 把 start 寫回 0。

### 3-2 假 IP 要做的事（行為規格）

參數 `N_CYCLES = 1000`（寫成 `localparam` 或 `parameter`）。

| 時間點 | 假 IP 的動作 |
|---|---|
| reset 中 | 所有暫存器 0、done=0、run_cnt=0 |
| CTRL.start 由 0 變 1（且目前沒在跑、done=0） | 開始「執行」：計數器歸零、run_cnt 加 1 |
| 執行中（共 N_CYCLES 拍） | 依下表把 13 個字寫進 BRAM_OUT 第 0–12 格；讀 BRAM_IN 第 0 格與第 16383 格 |
| 第 N_CYCLES 拍結束 | done=1，**CYCLES 暫存器＝N_CYCLES（恰好 1000）** |
| PS 寫 CTRL=0 且 done=1 | done 清 0 |

**BRAM_OUT 要寫的內容**（前 9 格是 `ushape` 測試圖的真實答案，讓 P1 的解析程式可以直接在假 IP 上測）：

| 格 | 值（hex） | 意思 |
|---|---|---|
| 0 | `00000002` | n_lab＝2 |
| 1 | `00000001` | n_pair＝1 |
| 2 | `0000006F` | t＝111 |
| 3 | `00000000` | 保留 |
| 4 | `00001860` | 第 1 號面積 6240 |
| 5 | `0A7E0A77` | 第 1 號 bbox {xmin 10, xmax 126, ymin 10, ymax 119} |
| 6 | `0000073A` | 第 2 號面積 1850 |
| 7 | `5A7E1445` | 第 2 號 bbox {90, 126, 20, 69} |
| 8 | `00010002` | 等價對 (1, 2) |
| 9 | `D0D00000` OR CONFIG bit0，即 `D0D00000`（invert=0）或 `D0D00001`（invert=1） | 證明 CONFIG 寫得進 IP |
| 10 | BRAM_IN 第 0 格的值 | 證明 IP 讀得到 CDMA 搬進來的資料 |
| 11 | BRAM_IN 第 16383 格的值 | 證明 byte 位址換算正確（最後一格） |
| 12 | run_cnt（reset 後第幾次執行，第一次＝1） | 證明握手後能再跑一次 |

（`ushape` 經 PS 後處理會得到數量 1、物體 `[8090, 10, 126, 10, 119]`。）

---

## 4. 時序規則

- 單一時脈 `s_axi_aclk`。AXI-Lite 部分的 reset 用 `s_axi_aresetn` 低態（照 Canny 的 `canny_ip.v` 寫法，非同步或同步都可以，**自由決定**）。
- BRAM 同步讀：位址這拍給，資料下一拍出。

**逐拍小例子（讀 BRAM_IN 第 0 格）**：

| 拍 | bram_in_addr | bram_in_dout | 假 IP 動作 |
|---|---|---|---|
| t | `0x00000000` | （舊值） | 給位址 |
| t+1 | 任意 | BRAM_IN[0] | 這拍把 dout 存起來（或直接寫進 BRAM_OUT 第 10 格） |

**逐拍小例子（握手）**：

| 拍 | PS 動作 | CTRL.start | 內部 busy | STATUS.done | CYCLES |
|---|---|---|---|---|---|
| 0 | 寫 CTRL=1 | 1 | 0→1 | 0 | 舊值 |
| 1…1000 | 讀 STATUS（輪詢） | 1 | 1 | 0 | — |
| 約 1001 | — | 1 | 0 | 1 | 1000 |
| 之後 | 寫 CTRL=0 | 0 | 0 | 1→0 | 1000 |

**你可以自己決定的**：哪一拍寫哪一格（只要在 done 之前寫完 0–12 格）、讀 BRAM_IN 在哪一拍、AXI-Lite 寫法細節。

---

## 5. 步驟

### 5-0 環境準備（一次就好）

| 項目 | 做法 | 怎麼確認 |
|---|---|---|
| Vivado 2023.2 | 任一台 x86 Windows／Linux（組長的 GCP VM 也可）。Linux 每次開終端機先 `source /tools/Xilinx/Vivado/2023.2/settings64.sh`；Windows 用開始選單「Vivado 2023.2 Tcl Shell」 | `vivado -version` 印 2023.2 |
| PYNQ-Z2 board files | 從 https://github.com/Xilinx/XilinxBoardStore 的 **2023.2** 分支，把 `boards/TUL/pynq-z2` 整個資料夾複製到 `<Vivado 安裝>/2023.2/data/boards/board_files/`（Linux 例：`/tools/Xilinx/Vivado/2023.2/data/boards/board_files/pynq-z2`） | Vivado Tcl console 打 `get_board_parts *pynq*` 印出 `tul.com.tw:pynq-z2:part0:1.0` |
| Icarus Verilog | Mac `brew install icarus-verilog`；WSL `sudo apt install iverilog` | `iverilog -V` |
| repo 路徑 | **英文、無空白、無中文**（Vivado 遇到中文路徑會出怪錯） | — |

### 5-1 寫 build.tcl（批次模式，主要路線）

用法（從 repo 根目錄）：

```
vivado -mode batch -source vivado/build.tcl -tclargs dummy        # 假 IP → out/dummy/
vivado -mode batch -source vivado/build.tcl                       # 真 IP（S2 用）→ out/
vivado -mode batch -source vivado/build.tcl -tclargs real 50      # 真 IP、FCLK0 改 50 MHz 試算 → out/f50/
```

**參數規則（一定要照這個，S2 依賴它）**：

| 參數 | 預設 | 意思 |
|---|---|---|
| 第 1 個 `mode` | `real` | `dummy`＝打包 `vivado/dummy/count_ip.v`；`real`＝打包 `rtl/` 的 9 個檔：`gray_stage.v win3x3.v gauss_stage.v hist_stage.v otsu_stage.v binarize_stage.v ccl_stage.v core.v count_ip.v` |
| 第 2 個 `freq` | **100**（寫成腳本開頭一個變數 `set FCLK_MHZ 100`） | FCLK0 頻率（MHz） |
| 輸出資料夾 | — | `dummy` → `out/dummy/`；`real` 且 freq＝預設 → `out/`；`real` 且 freq≠預設 → `out/f<freq>/` |

讀參數的寫法（示意）：
```tcl
set mode [expr {$argc >= 1 ? [lindex $argv 0] : "real"}]
set freq [expr {$argc >= 2 ? [lindex $argv 1] : $FCLK_MHZ}]
```

**腳本要做的 6 段**（每段的關鍵設定都在表裡；可以對照 `18_範例專題_Canny/vivado/build.tcl` 的同名段落，但第 1 段用下面的寫法）：

| 段 | 做什麼 | 關鍵設定（照抄） |
|---|---|---|
| 1. 打包 IP | 另開暫時專案 `vivado/pkg_proj`，加 RTL，設 top＝`count_ip`，打包到 `vivado/ip_repo/count_ip`（先刪掉舊的） | part `xc7z020clg400-1`；見下方程式片段 |
| 2. 開正式專案 | `vivado/count_proj` | `-part xc7z020clg400-1`；`board_part tul.com.tw:pynq-z2:part0:1.0`；`ip_repo_paths` 指到 `vivado/ip_repo`；`update_ip_catalog` |
| 3. Block design `system` | PS7：`processing_system7:5.5`，名字 `ps7`，`apply_bd_automation -rule xilinx.com:bd_rule:processing_system7 -config {make_external "FIXED_IO, DDR" apply_board_preset "1"}`，再設 `CONFIG.PCW_USE_S_AXI_HP0 {1}`、`CONFIG.PCW_FPGA0_PERIPHERAL_FREQMHZ {$freq}` | |
| | 我們的 IP：`user.org:user:count_ip:1.0`，**instance 名必須是 `count_ip_0`** | notebook 靠這個名字找 IP |
| | CDMA：`axi_cdma:4.1`，**名字 `axi_cdma_0`**，`CONFIG.C_INCLUDE_SG {0}`（簡單模式）、`CONFIG.C_M_AXI_DATA_WIDTH {32}` | |
| | 兩組 BRAM（i＝0、1）：`axi_bram_ctrl:4.1` 名字 `axi_bram_ctrl_$i`，`CONFIG.SINGLE_PORT_BRAM {1}`、`CONFIG.DATA_WIDTH {32}`；`blk_mem_gen:8.4` 名字 `blk_mem_$i`，`CONFIG.Memory_Type {True_Dual_Port_RAM}`、`CONFIG.use_bram_block {BRAM_Controller}`、`CONFIG.Enable_B {Use_ENB_Pin}` | |
| | 接 BRAM 線（**先手接，再跑 AXI automation**）：`axi_bram_ctrl_$i/BRAM_PORTA` → `blk_mem_$i/BRAM_PORTA`；`count_ip_0/BRAM_IN` → `blk_mem_0/BRAM_PORTB`；`count_ip_0/BRAM_OUT` → `blk_mem_1/BRAM_PORTB` | |
| | AXI 線全部交給 `apply_bd_automation -rule xilinx.com:bd_rule:axi4`（它會自己補 Interconnect／SmartConnect、時脈、reset）：Master `/ps7/M_AXI_GP0` → `count_ip_0/s_axi`、`axi_cdma_0/S_AXI_LITE`；Master `/axi_cdma_0/M_AXI` → `axi_bram_ctrl_0/S_AXI`、`axi_bram_ctrl_1/S_AXI`、`ps7/S_AXI_HP0` | config 寫 `{Master <主> Clk_master Auto Clk_slave Auto Clk_xbar Auto}` |
| 4. 位址 | `assign_bd_address` 後，**CDMA 眼中**的兩塊 BRAM 改成固定值 | `axi_cdma_0/Data/SEG_axi_bram_ctrl_0_Mem0`：offset `0xC0000000`、range `64K`；`axi_cdma_0/Data/SEG_axi_bram_ctrl_1_Mem0`：offset `0xC2000000`、range `64K`；然後 `validate_bd_design`、`save_bd_design` |
| 5. 合成→實作→bitstream | `make_wrapper -files [get_files system.bd] -top`，加入 `count_proj.gen/sources_1/bd/system/hdl/system_wrapper.v`，top 設 `system_wrapper`，`launch_runs impl_1 -to_step write_bitstream -jobs 4`、`wait_on_run impl_1` | |
| 6. 報告＋產物 | `open_run impl_1`，寫報告、複製產物到輸出資料夾 | 見下表 |

第 1 段打包（2023.2 可用的寫法，示意）：
```tcl
set_property top count_ip [current_fileset]
update_compile_order -fileset sources_1
ipx::package_project -root_dir $ipdir -vendor user.org -library user -taxonomy /UserIP -import_files -set_current true
set core [ipx::current_core]
set_property version 1.0 $core
ipx::create_xgui_files $core; ipx::update_checksums $core; ipx::check_integrity $core; ipx::save_core $core
close_project
```

第 6 段要產生的檔（放進輸出資料夾 `$out`）：

| 檔 | 指令／來源 |
|---|---|
| `count.bit` | 複製 `vivado/count_proj/count_proj.runs/impl_1/system_wrapper.bit` |
| `count.hwh` | 複製 `vivado/count_proj/count_proj.gen/sources_1/bd/system/hw_handoff/system.hwh` |
| `utilization.rpt` | `report_utilization -file $out/utilization.rpt` |
| `utilization_hier.rpt` | `report_utilization -hierarchical -file $out/utilization_hier.rpt` |
| `timing.rpt` | `report_timing_summary -file $out/timing.rpt` |
| `timing_paths.rpt` | `report_timing -max_paths 30 -nworst 1 -unique_pins -sort_by slack -file $out/timing_paths.rpt` |

**兩個產物檔名必須一樣（count.bit／count.hwh）**：PYNQ 的 `Overlay('count.bit')` 會自動找同資料夾同名的 `.hwh`。

### 5-2 GUI 路線（批次卡住時用來找原因；或想先看懂每一步）

| 步 | 點哪裡 |
|---|---|
| 1 | 先開一個專案（Create and Package New IP 選單要有專案才會出現）：Create Project → RTL Project → Boards 分頁選 **PYNQ-Z2** |
| 2 | Add Sources 加 `vivado/dummy/count_ip.v` → Tools → **Create and Package New IP** → *Package your current project* → IP location 選 `vivado/ip_repo/count_ip` |
| 3 | Package IP 視窗 → Ports and Interfaces：要看到 `s_axi`（aximm slave）、`BRAM_IN`、`BRAM_OUT`（bram master）三個介面 → Review and Package → Package IP |
| 4 | 開正式專案（同樣選 PYNQ-Z2）→ Settings → IP → Repository → `+` 加 `vivado/ip_repo` |
| 5 | Create Block Design，名字 `system` → `+` 加 **ZYNQ7 Processing System** → 上方綠條 Run Block Automation（勾 Apply Board Preset） |
| 6 | 雙擊 PS → PS-PL Configuration → HP Slave AXI Interface → 勾 **S AXI HP0**；Clock Configuration → PL Fabric Clocks → FCLK_CLK0 設 **100** MHz |
| 7 | `+` 加 count_ip（改名 `count_ip_0`，預設就是）、AXI CDMA（雙擊：取消 Enable Scatter Gather；Data Width 32）、AXI BRAM Controller ×2（Number of BRAM Interfaces＝1；Data Width 32）、Block Memory Generator ×2（Mode＝BRAM Controller；Memory Type＝True Dual Port RAM；Port B Options → Enable Port Type＝Use ENB Pin） |
| 8 | **先手拉 BRAM 線**（同 §5-1 第 3 段），再點 Run Connection Automation：`count_ip_0/s_axi` 與 `axi_cdma_0/S_AXI_LITE` 的 Master 選 `processing_system7_0/M_AXI_GP0`；`axi_bram_ctrl_0/S_AXI`、`axi_bram_ctrl_1/S_AXI`、`processing_system7_0/S_AXI_HP0` 的 Master 選 `/axi_cdma_0/M_AXI` |
| 9 | Address Editor → 展開 `axi_cdma_0` → Data：`axi_bram_ctrl_0` Master Base Address **0xC000_0000**、Range **64K**；`axi_bram_ctrl_1` **0xC200_0000**、**64K**（DDR 那格自動 0x0000_0000 不用動；PS 那邊的位址自動即可，PYNQ 會從 .hwh 讀） |
| 10 | Validate Design（F6）沒有錯誤 → Sources 對 `system.bd` 右鍵 Create HDL Wrapper（Let Vivado manage）→ Generate Bitstream |
| 11 | 產物位置同 §5-1 第 6 段，**手動改名成 count.bit／count.hwh** |

GUI 裡 PS 的名字會是 `processing_system7_0`（tcl 裡是 `ps7`），不影響 notebook；但 **`count_ip_0`、`axi_cdma_0` 兩個名字不能改**。

### 5-3 先在 Icarus 驗假 IP（上 Vivado 之前）

`vivado/dummy/tb_dummy_ip.v` 要求：

| 項目 | 規定 |
|---|---|
| AXI-Lite | 用 `axi_write(addr, data)`／`axi_read(addr, data)` 兩個 task（照 `18_範例專題_Canny/tb/tb_ip.v` 第 25–44 行改） |
| BRAM_IN 模型 | 16384 格陣列，第 0 格＝`32'h11223344`、第 16383 格＝`32'h55667788`、其他 0；同步讀（位址這拍、資料下一拍；位址用 `bram_in_addr[15:2]`） |
| BRAM_OUT 模型 | 每拍 `bram_out_en && bram_out_we==4'hF` 時把 `bram_out_din` 存進 `mem[bram_out_addr[15:2]]` |
| 流程 | reset → 寫 CONFIG=1 → 寫 CTRL=1 → 輪詢 STATUS 直到 bit0=1（timeout 10000 拍）→ 讀 CYCLES → 寫 CTRL=0 → 讀 STATUS 確認 bit0=0 → **再跑一次**（CONFIG=0） |
| 比對 | 第一次：CYCLES==1000、BRAM_OUT[0..8]＝§3-2 表、[9]==`D0D00001`、[10]==`11223344`、[11]==`55667788`、[12]==1；第二次：[9]==`D0D00000`、[12]==2；STATUS bit1 永遠 0 |
| 結尾 | 一行 `PASS tb_dummy_ip` 或 `FAIL tb_dummy_ip (N mismatches)`，失敗印前 5 筆不符（格、期望、實際），`$finish` |

```
iverilog -g2012 -o build/tb_dummy_ip vivado/dummy/count_ip.v vivado/dummy/tb_dummy_ip.v && vvp -n build/tb_dummy_ip
```

### 5-4 上板驗證（`pynq/s1_dummy_test.ipynb`）

1. 板子：開機模式 jumper 在 **SD**，插 SD 卡、網路線直連電腦、上電，等約 1 分鐘。電腦設好 192.168.2.1 後 `ping 192.168.2.99` 要通。
2. 瀏覽器開 `http://192.168.2.99:9090`（密碼 `xilinx`）→ 新建資料夾 `s1_dummy` → Upload：`out/dummy/count.bit`、`out/dummy/count.hwh`、你的 notebook。
3. notebook 內容（每格做一件事）：

| 格 | 做什麼 | 預期 |
|---|---|---|
| 1 | `from pynq import Overlay, allocate`；`ol = Overlay('count.bit')`；`print(ol.ip_dict.keys())` | 看得到 `count_ip_0`、`axi_cdma_0` |
| 2 | `ip = ol.count_ip_0`；`cdma = ol.axi_cdma_0`；定義常數（CDMACR 0x00、CDMASR 0x04、SA 0x18、DA 0x20、BTT 0x28；CTRL 0x00、STATUS 0x04、CONFIG 0x08、CYCLES 0x0C；BRAM_IN 0xC0000000、BRAM_OUT 0xC2000000）| — |
| 3 | `cdma_copy(src, dst, nbytes)`：等 `CDMASR` bit1（Idle）＝1 → 寫 SA、DA → **寫 BTT＝開始搬** → 再等 Idle；兩個等待都加 1 秒 timeout，逾時印 CDMASR 並 raise | — |
| 4 | `inbuf = allocate(shape=(16384,), dtype='u4')`、`outbuf = allocate(shape=(16384,), dtype='u4')`；`inbuf[:] = 0`；`inbuf[0] = 0x11223344`；`inbuf[16383] = 0x55667788`；`inbuf.flush()`；`cdma_copy(inbuf.physical_address, 0xC0000000, 16384*4)` | 不報錯 |
| 5 | `ip.write(0x00, 0)`；`ip.write(0x08, 1)`；`ip.write(0x00, 1)`；輪詢 `ip.read(0x04) & 1`；讀 CYCLES；`ip.write(0x00, 0)`；再讀 STATUS | done 會變 1；CYCLES＝**1000**；最後 STATUS＝0 |
| 6 | `cdma_copy(0xC2000000, outbuf.physical_address, 13*4)`；`outbuf.invalidate()`；`print([hex(int(x)) for x in outbuf[:13]])` | 和 §3-2 表一致（[9]＝0xd0d00001、[10]＝0x11223344、[11]＝0x55667788、[12]＝1） |
| 7 | CONFIG 寫 0 再跑一次格 5、6 | [9]＝0xd0d00000、[12]＝2 |
| 8 | `from pynq import Clocks; print(Clocks.fclk0_mhz)` | 約 100.0 |

---

## 6. 遇到 X 就做 Y

| 狀況 | 決定 |
|---|---|
| 打包時 `Unknown property 'top'` | 你用了 `ipx::infer_core` 舊寫法 → 改 §5-1 的 `ipx::package_project` |
| `get_board_parts` 是空的／`apply_board_preset` 失敗 | board files 沒裝或裝錯版本 → §5-0 |
| Validate 報 `[BD 41-237] MASTER_TYPE does not match` | RTL 少了 `X_INTERFACE_PARAMETER = "MASTER_TYPE BRAM_CTRL"`（§3 宣告裡有） |
| IP 打包後只看到 s_axi，沒有 BRAM_IN／BRAM_OUT 介面 | `X_INTERFACE_INFO` 標註拼錯或被刪 → 照 §3 一字不差 |
| `get_bd_addr_segs {axi_cdma_0/Data/SEG_axi_bram_ctrl_0_Mem0}` 找不到 | 先印出實際名字：`get_bd_addr_segs -of_objects [get_bd_addr_spaces axi_cdma_0/Data]`，用印出來的名字設 offset／range |
| BRAM 線在 automation 之後才接，結果 automation 自己幫 BRAM 接了別的東西 | 照順序：先手接 BRAM 線，再跑 AXI automation |
| 板上 `ol.ip_dict` 沒有 `count_ip_0` | block design 裡 instance 名被改了 → 改回 `count_ip_0`、重出 bitstream |
| `Overlay` 報找不到 hwh | .bit 與 .hwh 不同名或不在同一個資料夾 |
| CDMA 等 Idle 逾時，或 CDMASR 有 bit4／5／6（0x10 內部錯、0x20 slave 錯、0x40 **位址解碼錯**） | 0x40＝CDMA 眼中沒有這個位址 → 對照 Address Editor 的 0xC000_0000／0xC200_0000、HP0 有沒有接；先寫 `cdma.write(0x00, 0x4)`（CDMACR bit2 reset）再重試 |
| STATUS 一直不變 1 | 先確認 CTRL 寫前是 0（start 要 0→1 才觸發）；再回 Icarus 跑 tb_dummy_ip |
| BRAM_OUT 讀回全 0 | 沒 `invalidate()`、或 IP 寫的 byte 位址沒乘 4、或 `we` 不是 `4'hF` |
| [10]／[11] 對不上 | 沒 `flush()`、或讀 BRAM_IN 沒等一拍（同步讀） |
| timing 報負的 WNS | 假 IP 很小，正常應該是正的；負的代表寫法有長組合邏輯，修掉（假 IP 不需要任何乘法） |
| Block Memory Generator 的 Port B 有「Primitives Output Register」選項 | **不要勾**（BRAM_Controller 模式預設就不勾）。勾了讀延遲變 2 拍，真 IP 的 core 對齊會全錯 |
| 想改 instance 名、位址、檔名 | ⛔ 不行，P1／S2 都寫死依賴它們 |
| 假 IP 內部寫法（計數器、FSM、AXI-Lite 細節） | 自由決定，不影響別人 |

---

## 7. git

`.gitignore` 加：
```
vivado/count_proj/
vivado/pkg_proj/
vivado/ip_repo/
.Xil/
*.jou
*.log
*.str
build/
```
要 commit：`vivado/build.tcl`、`vivado/dummy/count_ip.v`、`vivado/dummy/tb_dummy_ip.v`、`out/dummy/*`、`pynq/s1_dummy_test.ipynb`、`.gitignore`。分幾次 commit（tb 寫好一次、build.tcl 跑通一次、上板通一次），不要最後一次全丟。

---

## 8. 驗收（全部做到就完成，截圖貼在 issue）

| # | 測試 | 期望 |
|---|---|---|
| 1 | `vvp -n build/tb_dummy_ip` | 最後一行 `PASS tb_dummy_ip` |
| 2 | 把假 IP 的 N_CYCLES 改成 999 再跑 tb | `FAIL tb_dummy_ip (...)`（證明 tb 有在比），改回 1000 |
| 3 | `vivado -mode batch -source vivado/build.tcl -tclargs dummy` | 跑完無 ERROR；`out/dummy/` 有 count.bit、count.hwh、4 個 rpt |
| 4 | `grep -A3 "WNS(ns)" out/dummy/timing.rpt` | WNS ≥ 0 |
| 5 | 把 `vivado/` 底下暫存資料夾刪掉再跑一次第 3 項 | 照樣成功（腳本可從零重跑） |
| 6 | 板上 notebook 格 1 | `ip_dict` 有 `count_ip_0`、`axi_cdma_0` |
| 7 | 板上格 5 | CYCLES＝1000，握手後 STATUS＝0 |
| 8 | 板上格 6、7 | 13 格全對，第二次 [9]、[12] 改變 |
| 9 | 板上格 8 | fclk0 約 100 |

---

## 9. 常見坑

- 路徑有中文或空白 → Vivado 各種奇怪錯誤。repo clone 到英文路徑。
- 在 GUI 裡改過 block design 又跑 tcl：tcl 每次 `-force` 重建專案，GUI 的修改會被蓋掉。**以 build.tcl 為準**，GUI 只是用來看。
- 改了 RTL 不重新打包 IP → Vivado 用的還是舊 IP。批次路線整支重跑就好；GUI 路線要 Re-Package IP → 正式專案 Report IP Status → Upgrade Selected。
- Mac 不能直接跑 Vivado（Apple Silicon）→ 用 x86 電腦或 VM；Mac 只負責 Icarus 和瀏覽器上板。
- Mac 螢幕共享連 VM 時剪貼簿不通 → 指令放在 repo 檔案裡，VM 上 `git pull` 後直接執行。
- 板子上 Jupyter 的工作目錄＝notebook 所在資料夾；`Overlay('count.bit')` 用相對路徑。
- 同一個 Jupyter 裡 `allocate` 不要放在迴圈裡重複要（會吃光連續記憶體）；開一次重複用。

---

## 10. Q&A 可能被問

- 為什麼要先做假 IP？它和真 IP 哪些地方一模一樣、哪些不一樣？
- BRAM 位址為什麼是 `k*4`？CDMA 眼中的 0xC000_0000 和 IP 的 port B 位址是什麼關係？（byte vs word addressing）
- CDMA 為什麼要接 HP0？HP0 和 GP0 的方向差在哪？
- 為什麼 `flush()`／`invalidate()` 一定要做？不做會看到什麼？（cache 不一致）
- block design 裡為什麼一邊是 AXI Interconnect、一邊是 SmartConnect？（automation 的選擇，查一下兩者差異）
- build.tcl 的 6 段各在做什麼？FCLK0 要改頻率時改哪裡？

---

## 冷測試後補充（12-23，和上文衝突時以這節為準）

先讀 `docs/specs/_共同資訊.md`（組長、repo、Vivado 機器、板子、notebook 節號、27_ 檔已被 02 合約取代）。

1. **Tcl 大括號不代換變數**：`{... $freq}` 裡的 `$freq` 不會被換掉。要帶變數的屬性清單用 `[list CONFIG.PCW_FPGA0_PERIPHERAL_FREQMHZ $freq ...]`。
2. CDMA 位址段名稱若和文中不同：用 `get_bd_addr_segs` 依樣式 `*axi_bram_ctrl_<i>_Mem0` 找，找到不只一個或找不到就 `error` 停下（§6 也有備用指令）。
3. `wait_on_run` 之後檢查 `[get_property PROGRESS [get_runs impl_1]] == "100%"`，不是就印 log 路徑並停下。`vivado.log`／`vivado.jou` 會出現在你執行 vivado 的資料夾（repo 根目錄），已列入 `.gitignore`。
4. **假 IP 的 CYCLES 必須剛好 1000**（§4 表上「約 1001」以 1000 為準）：busy 期間計數，done 時鎖存。
5. 跑的過程中 PS 又寫 CTRL、或 done=1 時再寫 start：忽略即可（真 IP 也是）。
6. 不需要 XDC：時脈來自 PS 的 FCLK0，Vivado 依 block design 自動產生約束。
7. 假 IP 與真 IP **port 完全相同、沒有 W/H 參數**（Canny 範例的 W/H 不要帶進來）。
8. Mac 的 `sed -i` 要寫 `sed -i '' ...`（驗收 #2 改 N_CYCLES 時）。
9. `.gitignore` 由 T01 建，你只在最後加 `vivado.log`、`vivado.jou`、`*.str`、`count_proj/`、`pkg_proj/` 幾行；P5 會加 `pynq/photos/raw/`。各加各的行，不要整份覆蓋。
10. 沒有 x86 機器：見 `_共同資訊.md`。
