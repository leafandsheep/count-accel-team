# 02 合約：最終 port 與共同規則（12-23 凍結）

> 所有 RTL／tb 照這份寫。改這份＝改所有人的介面，要先講。
> 決策來源：01_port表_草稿.md（K1=A 不停、K2=A valid 跟著走、K3 同步讀、K4 脈衝）。

## 共同規則

- Verilog-2001（iverilog -g2012 可編）。可合成寫法；記憶體用 `reg [W-1:0] mem [0:N-1]` 推 BRAM，**同步讀**（位址這拍給、下一拍出）。
- `clk` 單一時脈；`rst` **同步、高態**。
- `start`／`done`／`clr`／`clr_done` ＝ **1 拍脈衝**。
- 串流只有 `valid`，**沒有 ready、不會停**。每個模組的延遲自己決定，下游只看 valid。
- 像素順序：逐列，第 k 格 ＝ (y＝k>>7, x＝k&127)。
- **補推**：3×3 窗要看到下一列，輸出第 p 格需要第 p+129 格已輸入 → 上游（core）每趟餵 **16384＋129＝16513** 筆（後 129 筆內容任意）。win3x3／gauss 收到第 k 筆（k≥129）時輸出第 k−129 格，**剛好輸出 16384 筆**，多的不輸出。

## 模組 port

### gray_stage
`clk, rst, in_valid, in_rgb[31:0]` → `out_valid, out_g[7:0]`
in_rgb＝`[空8｜R8｜G8｜B8]`；out_g＝(77R+150G+29B)>>8。不需要 start。

### win3x3
`clk, rst, start, in_valid, in_g[7:0]` → `out_valid, out_win[71:0], out_border`
start：清內部計數。out_win 第 0 值（左上）在 [71:64]，順序 左上、上、右上、左、中、右、左下、下、右下。border＝1 時只保證中心值 [39:32]。

### gauss_stage（內含 win3x3）
`clk, rst, start, in_valid, in_g[7:0]` → `out_valid, out_g[7:0]`
內圈：[1 2 1;2 4 2;1 2 1]>>4；border 格輸出中心值。

### hist_stage
`clk, rst, clr, in_valid, in_g[7:0], rd_addr[7:0]` → `clr_done, done, S_total[21:0], rd_data[14:0]`
clr：清 256 格＋S_total＋內部計數（做法自訂，clr_done 脈衝表示清完）。收滿 16384 筆且最後一筆已寫入後，done 脈衝一次；此後 S_total、表內容有效。rd_addr→rd_data 下一拍。只在 done 後被讀。

### otsu_stage（H4）
`clk, rst, start, h_data[14:0], S_total[21:0]` → `h_addr[7:0], t[7:0], done`

### binarize_stage
`clk, rst, start, t[7:0], invert, in_valid, in_g[7:0]` → `out_valid, out_b, out_y[6:0], out_x[6:0]`
start：座標計數歸零。out_b＝(g>t)^invert；out_y/out_x＝這筆的座標（自己數 valid）。

### ccl_stage
`clk, rst, start, in_valid, in_b, in_y[6:0], in_x[6:0], st_addr[11:0], pr_addr[11:0]`
→ `done, n_lab[12:0], n_pair[12:0], ovf, st_data[42:0], pr_data[25:0], dbg_valid, dbg_label[12:0]`
- start：清編號、n_pair、ovf、內部狀態。
- 第 16384 筆處理完且內部等價對佇列清空 → done 脈衝。
- st_addr＝L−1 → 下一拍 st_data＝`{面積15, xmin7, xmax7, ymin7, ymax7}`。
- pr_addr＝i → 下一拍 pr_data＝`{小號13, 大號13}`。
- dbg_valid/dbg_label：每筆輸入對應一筆，該格暫時編號（0＝背景），順序同輸入。
- 等價對上限 4096：第 4097 筆起不寫、ovf＝1 維持。去重＝和**上一筆記錄的**等價對比（golden：`pairs[-1]`）。

### core
`clk, rst, start, invert, in_data[31:0], ...` → `done, ovf, cycles[31:0], in_addr[13:0], out_addr[13:0], out_din[31:0], out_we`
流程：hist clr → 第一趟讀 BRAM_IN 16513 筆（gray→gauss→hist）→ otsu → 第二趟重讀（gray→gauss→binarize→ccl）→ 寫回 BRAM_OUT（27_ §二：0 n_lab、1 n_pair、2 t、3 保留 0、4+2(L−1) 面積、4+2(L−1)+1 `{xmin,xmax,ymin,ymax}` 各 8 bit、4+2·n_lab+i 等價對 `{小號16,大號16}`）→ done。

### count_ip（頂層）
AXI-Lite slave（4 暫存器：0x00 CTRL bit0 start［RW］、0x04 STATUS {ovf,done}［RO］、0x08 CONFIG bit0 invert［RW］、0x0C CYCLES［RO］）＋兩個 BRAM 原生埠（byte 位址＝word×4）。四步握手：CTRL.start 0→1 觸發一次；done 位準維持到 PS 把 start 寫回 0。

## tb 規則

- 從 repo 根目錄跑：`iverilog -g2012 -o build/tb_x rtl/... tb/tb_x.v && vvp build/tb_x +IMG=coins`
- 讀 `tb/data/<IMG>/站名_*.hex`（`$value$plusargs("IMG=%s", img)`）。
- 結尾印一行 `PASS tb_x <img>` 或 `FAIL tb_x <img> (N mismatches)`，然後 `$finish`。失敗時印前 5 筆不符（index、期望、實際）。
- 加 timeout 防卡死。
