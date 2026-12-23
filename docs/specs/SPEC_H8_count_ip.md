# H8 交接規格：rtl/count_ip.v ＋ tb/tb_ip.v（IP 頂層：AXI-Lite 暫存器＋BRAM 埠，和整顆 IP 的 testbench）

> 給接手的同學（和你的 AI）。看完這份應該不用再問就能寫完、自己驗收。卡住就在 H8 的 issue 底下留言。
> 難度 ★★（2–3 天）。要會 Verilog 的 always／case、會寫 testbench 的 task。不需要懂影像演算法。

---

## 0. 這張卡在專題裡做什麼（一句話）

count_ip.v 是 **Vivado 要打包成 IP 的那一層**：外面是 PS（ARM 上的 Python）透過 AXI-Lite 讀寫 4 個暫存器、兩塊 BRAM 透過原生埠接進來；裡面包著 core.v。tb_ip.v 則是**假裝自己是 PS＋兩塊 BRAM**，把一張照片從頭跑到尾、比對 BRAM_OUT 每一格，是整個硬體最後的總驗收。

**系統全貌**：照片 128×128（PS 用 CDMA 搬進 BRAM_IN）→ 灰階 → 高斯 → 直方圖 → Otsu 門檻 → 第二趟重算 → 二值化 → CCL 連通標記 → 寫回 BRAM_OUT → PS 合併等價對＋面積過濾 → 數量＋框。

```
PS (Python, notebook)                        PL（FPGA）
  mmio.write(0x08, invert)  ──AXI-Lite──┐   ┌──────────── count_ip ─────────────┐
  mmio.write(0x00, 1)                   └──→│ 暫存器 CTRL/STATUS/CONFIG/CYCLES  │
  while mmio.read(0x04)&1 == 0: pass        │   start 0→1 → 1 拍脈衝 ─→ core    │
  mmio.write(0x00, 0)                       │   core done 脈衝 → STATUS.done 位準 │
  mmio.read(0x0C)                           │                                   │
  CDMA ⇄ BRAM_IN / BRAM_OUT ⇄ bram_in_* / bram_out_*（原生埠，byte 位址）       │
                                            └───────────────────────────────────┘
```

---

## 1. 你能動什麼、不能動什麼

| 檔案 | 你要不要動 |
|---|---|
| `rtl/count_ip.v` | ✅ **你寫**（目前是空檔） |
| `tb/tb_ip.v` | ✅ **你寫**（目前是空檔） |
| `tb/gen_ip_data.py` | ✅ 你新增：產生 tb_ip 的測資（§2-3，程式已給好，照抄） |
| `tb/stubs/fake_core.v` | ✅ 你新增：假的 core（§6-3），讓你不用等 H7 |
| `golden/` 裡的所有檔 | ⛔ 不要改 |
| `rtl/core.v` 和各站 `rtl/*_stage.v` | ⛔ 不要改（別人的卡）。只照 §3-2 的 port 實例化 core |
| `tb/data/` | ⛔ 不要手改，它是程式產生的 |

---

## 2. 我們已經有什麼（你的材料）

### 2-1 暫存器表（PS 用 MMIO 讀寫，偏移是 byte）

| 偏移 | 名字 | 類型 | 內容 | PS 寫時 | PS 讀時 |
|---|---|---|---|---|---|
| 0x00 | CTRL | RW | bit0＝start | 存進暫存器 | 讀回存的值 |
| 0x04 | STATUS | RO | `{30'b0, ovf, done}`：bit0＝done（位準）、bit1＝ovf | **忽略** | 接 IP 內部的線 |
| 0x08 | CONFIG | RW | bit0＝invert（0 亮物體／1 暗物體） | 存進暫存器 | 讀回存的值 |
| 0x0C | CYCLES | RO | core 的 cycles（start 到 done 的拍數） | **忽略** | 接 core 的 cycles |

- RW＝寫了會存、讀回寫進去的值；RO＝寫了沒效果、讀出來是硬體內部的值。
- CONFIG 不會自己歸零；PS 在 start 前寫。
- ovf＝1 代表「等價對超過 4096 筆，這張結果不可信」，只回報；PS 不會退回軟體跑。

### 2-2 四步握手（PS 和 IP 的約定）

| 步 | 誰 | 做什麼 | 硬體狀態 |
|---|---|---|---|
| 1 | PS | 寫 CTRL＝1 | CTRL.bit0 從 0 變 1 → count_ip 發**一拍** start 給 core |
| 2 | IP | core 跑完發一拍 done | count_ip 把 STATUS.done 設 1，**一直維持** |
| 3 | PS | 一直讀 STATUS，看到 bit0＝1 → 讀 STATUS.ovf、讀 CYCLES、從 BRAM_OUT 搬結果；然後寫 CTRL＝0 | |
| 4 | IP | 看到 CTRL.bit0＝0 且 done＝1 → 自己把 STATUS.done 清 0 | 回到可以再跑的狀態 |

STATUS 只有 IP 會改。為什麼 done 要轉成位準：PS 是軟體 polling，一拍的脈衝（10 ns）它一定看不到。

### 2-3 測資：`tb/gen_ip_data.py`（照抄這支程式）

各站的測資由 `golden/gen_testdata.py`（T01 卡）產生，**它不產整顆 IP 的檔**，所以 tb_ip 的測資由你這支程式產生。照抄到 `tb/gen_ip_data.py`：

```python
# tb/gen_ip_data.py：產生整顆 IP 測試（tb_ip）要的 ip_in／ip_out／ip_cfg.hex
import os, sys
Here = os.path.dirname(os.path.abspath(__file__))
Root = os.path.join(Here, "..")
sys.path.insert(0, os.path.join(Root, "golden"))
from golden import pack_rgb, gray, gauss, hist, otsu, binarize, ccl
from gen_testdata import make_images

def w(path, vals, digits):
    with open(path, "w") as f:
        for v in vals:
            f.write(f"{int(v):0{digits}X}\n")

def gen_ip(name, rgb, invert):
    d = os.path.join(Root, "tb", "data", name)
    os.makedirs(d, exist_ok=True)
    px = pack_rgb(rgb)
    gs = gauss(gray(px))
    h, S = hist(gs)
    t = otsu(h, S)
    stats, pairs, labels, ovf = ccl(binarize(gs, t, invert))
    out = [len(stats), len(pairs), int(t), 0]
    for a, x0, x1, y0, y1 in stats:
        out.append(int(a))
        out.append((int(x0) << 24) | (int(x1) << 16) | (int(y0) << 8) | int(y1))
    for s, b in pairs:
        out.append((int(s) << 16) | int(b))
    w(os.path.join(d, "ip_in.hex"),  px.flatten(), 8)
    w(os.path.join(d, "ip_out.hex"), out, 8)
    w(os.path.join(d, "ip_cfg.hex"), [invert, len(out), ovf], 8)
    print(name, "n_lab=%d n_pair=%d t=%d words=%d ovf=%d" % (len(stats), len(pairs), t, len(out), ovf))

if __name__ == "__main__":
    imgs = make_images()
    todo = {k: (v, 0) for k, v in imgs.items()}
    todo["coins_inv"] = (255 - imgs["coins"], 1)
    names = sys.argv[1:] or list(todo)
    for n in names:
        if n not in todo:
            print("沒有這張圖：", n, "可用：", list(todo)); sys.exit(1)
        gen_ip(n, *todo[n])
```

執行 `python tb/gen_ip_data.py`（全部 6 張，約幾十秒）或 `python tb/gen_ip_data.py coins`（只一張）。跑完應該印出（**這就是驗收錨點**）：

```
black n_lab=0 n_pair=0 t=0 words=4 ovf=0
edge n_lab=2 n_pair=0 t=63 words=8 ovf=0
ushape n_lab=2 n_pair=1 t=111 words=9 ovf=0
dots n_lab=1024 n_pair=0 t=47 words=2052 ovf=0
coins n_lab=23 n_pair=66 t=81 words=116 ovf=0
coins_inv n_lab=23 n_pair=66 t=171 words=116 ovf=0
```

產生的三個檔（都在 `tb/data/<圖名>/`，一行一個值、8 位大寫十六進位、沒有 `0x`）：

| 檔 | 行數 | 內容 |
|---|---|---|
| `ip_in.hex` | 16384 | BRAM_IN 的內容：第 k 行＝第 k 格像素 `[空8｜R8｜G8｜B8]` |
| `ip_out.hex` | words（4～12292） | BRAM_OUT 前 words 格的標準答案（版面見 §2-4） |
| `ip_cfg.hex` | 3 | 第 1 行 invert、第 2 行 words（要比幾格）、第 3 行 ovf |

### 2-4 BRAM_OUT 版面（core 寫的，你只是比對；寫錯了是 core 的問題，但你要能看懂）

| 格 | 內容 |
|---|---|
| 0 | n_lab |
| 1 | n_pair |
| 2 | Otsu 門檻 t |
| 3 | 0 |
| 4＋2(L−1) | 第 L 號面積（L＝1…n_lab） |
| 4＋2(L−1)＋1 | 第 L 號 bbox `{0,xmin7, 0,xmax7, 0,ymin7, 0,ymax7}`（每 byte 一個座標） |
| 4＋2·n_lab＋i | 第 i 筆等價對 `{0,小號13, 0,大號13}`（高 16／低 16） |

### 2-5 參考：組上已有的 Canny 範例

組上分享過的公開範例 `18_範例專題_Canny/rtl/canny_ip.v` 是一個已上板驗過的 AXI-Lite＋兩個 BRAM 埠的 IP，**寫法可以參考**（AXI 通道的寫法、X_INTERFACE_INFO 屬性）。差別：它的 0x08 是門檻、沒有 ovf、core 的 start 直接接 CTRL 位準（我們不行，見 §9 第 4 點）。本規格已把你需要的全部寫在下面，沒有那份也能做。

---

## 3. 介面

### 3-1 count_ip 的 module 宣告（照抄，port 名、方向、位寬、屬性一字不差）

`X_INTERFACE_INFO` 屬性讓 Vivado 打包時把 7 根線認成一個「BRAM 介面」，block design 裡才會出現可以直接拉線接到 Block Memory Generator port B 的 `BRAM_IN`／`BRAM_OUT`。**少一個或拼錯，打包後就只會看到一堆散線**（模擬看不出來，S1／S2 卡才會發現）。

```verilog
module count_ip (
    // ---------------- AXI4-Lite slave ----------------
    input             s_axi_aclk,
    input             s_axi_aresetn,      // 低態 reset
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

`s_axi_*` 的名字要照這樣（`s_axi_` 開頭、Xilinx 慣用的後綴），Vivado 打包時才會自動認成 AXI-Lite 介面。

### 3-2 你要實例化的 core（H7 寫；實例名必須是 `u_core`，I1 的除錯程式會用 `tb_ip.dut.u_core` 這個名字）

```verilog
module core (
    input             clk,
    input             rst,          // 同步、高態
    input             start,        // 1 拍脈衝
    input             invert,
    output            done,         // 1 拍脈衝
    output            ovf,
    output     [31:0] cycles,
    output     [13:0] in_addr,      // BRAM_IN word 位址；同步讀，資料下一拍到 in_data
    input      [31:0] in_data,
    output     [13:0] out_addr,     // BRAM_OUT word 位址
    output     [31:0] out_din,
    output            out_we
);
```

（H7 那邊輸出可能宣告成 `output reg`，對你沒差，照名字接。）

### 3-3 count_ip 裡每根線接什麼

| 線 | 接法 |
|---|---|
| core 的 `clk` | `s_axi_aclk`（全 IP 只有這一個時脈） |
| core 的 `rst` | `~s_axi_aresetn`（AXI 是低態 reset，core 是高態） |
| core 的 `start` | §4-3 的 start 脈衝 |
| core 的 `invert` | CONFIG 暫存器 bit0 |
| core 的 `in_data` | `bram_in_dout` |
| `bram_in_clk`／`bram_out_clk` | `s_axi_aclk` |
| `bram_in_rst`／`bram_out_rst` | `~s_axi_aresetn` |
| `bram_in_addr` | `{16'd0, in_addr, 2'b00}`（**byte 位址＝word×4**） |
| `bram_in_en` | `1'b1`（一直開著讀） |
| `bram_in_we`／`bram_in_din` | `4'h0`／`32'd0`（不寫 BRAM_IN） |
| `bram_out_addr` | `{16'd0, out_addr, 2'b00}` |
| `bram_out_en` | `out_we` |
| `bram_out_we` | `{4{out_we}}`（4 個 byte 一起寫） |
| `bram_out_din` | `out_din` |
| `bram_out_dout` | 不用（BRAM_OUT 只寫不讀） |
| `s_axi_bresp`／`s_axi_rresp` | `2'b00`（永遠 OKAY） |

---

## 4. 時序規則

### 4-1 AXI-Lite 寫通道（照 Canny 範例的做法）

| 規則 | 內容 |
|---|---|
| 收的條件 | `awvalid && wvalid && !awready && !bvalid`（位址和資料**同時**都到了才收；tb 和 Canny 上板經驗都是同時送） |
| 收的那拍 | `awready<=1`、`wready<=1`（只亮 1 拍）、`bvalid<=1`；依 `awaddr[3:2]` 寫暫存器：0→CTRL、2→CONFIG、1 和 3（RO）忽略 |
| 其他拍 | `awready<=0`、`wready<=0` |
| 回應 | `bvalid` 維持到看到 `bready` 那拍才清 |
| `wstrb` | 忽略（PS 一律寫 32 bit 整格） |
| `awaddr[1:0]` | 忽略 |

逐拍例子（tb 在第 0 拍把 awvalid、wvalid、bready 拉高）：

| 拍 | awvalid/wvalid（master） | awready/wready（slave） | bvalid | 暫存器 |
|---|---|---|---|---|
| 0 | 1 | 0 | 0 | 舊值 |
| 1 | 1 | 1（收了） | 1 | **新值** |
| 2 | 0（master 看到 ready 後放掉） | 0 | 1 | 新值 |
| 3 | 0 | 0 | 0（看到 bready） | 新值 |

`!awready && !bvalid` 這兩個條件是防止同一筆寫被收兩次（master 放掉 valid 之前還有一拍）。

### 4-2 AXI-Lite 讀通道

| 規則 | 內容 |
|---|---|
| 收的條件 | `arvalid && !arready && !rvalid` |
| 收的那拍 | `arready<=1`（1 拍）、`rvalid<=1`、`rdata<=` 讀出 mux（下表） |
| 回應 | `rvalid` 維持到看到 `rready` 那拍才清 |

讀出 mux（依 `araddr[3:2]`）：

| araddr[3:2] | rdata |
|---|---|
| 0 | CTRL 暫存器（存的值） |
| 1 | `{30'd0, ovf, done_lvl}`（ovf 接 core 的 ovf；done_lvl 是 §4-3 的位準） |
| 2 | CONFIG 暫存器（存的值） |
| 3 | core 的 cycles |

建議把「寫的 case」和「讀出 mux」兩段放在一起，每一格註明 RW／RO，改暫存器時兩邊一起改。

### 4-3 start 脈衝與 done 位準（四步握手的硬體）

需要三個 1 bit 暫存器：`start_d`（CTRL.bit0 延遲一拍）、`busy`（core 正在跑）、`done_lvl`（STATUS.done）。

```verilog
wire start_pulse = reg_ctrl[0] & ~start_d & ~busy & ~done_lvl;   // 0→1 且閒著才發
// 每拍：start_d <= reg_ctrl[0];
//       start_pulse → busy <= 1
//       core_done   → busy <= 0, done_lvl <= 1
//       否則若 done_lvl && !reg_ctrl[0] → done_lvl <= 0           // PS 寫 start=0 → 清 done
```

逐拍例子（PS 寫的 CTRL＝1 在第 0 拍生效）：

| 拍 | CTRL.bit0 | start_d | busy | start_pulse（給 core） | core_done | done_lvl（STATUS.bit0） |
|---|---|---|---|---|---|---|
| 0 | 1 | 0 | 0 | **1** | 0 | 0 |
| 1 | 1 | 1 | 1 | 0 | 0 | 0 |
| …（core 跑約 33,400＋otsu 拍數） | 1 | 1 | 1 | 0 | 0 | 0 |
| d | 1 | 1 | 1 | 0 | **1** | 0 |
| d＋1 | 1 | 1 | 0 | 0 | 0 | **1** |
| …（PS polling 看到 done，讀結果） | 1 | 1 | 0 | 0 | 0 | 1 |
| w（PS 寫 CTRL＝0 生效） | 0 | 1 | 0 | 0 | 0 | 1 |
| w＋1 | 0 | 0 | 0 | 0 | 0 | **0** |

### 4-4 reset

`s_axi_aresetn`＝0 時：CTRL＝0、CONFIG＝0、done_lvl＝0、busy＝0、start_d＝0、所有 AXI 的 ready／valid＝0、rdata＝0。AXI 部分可以照 Canny 範例寫成 `always @(posedge clk or negedge rst_n)`（非同步低態），也可以寫同步的；模擬結果一樣，自由決定。core 收到的一律是 `~s_axi_aresetn`。

---

## 5. 遇到 X 就做 Y

| 情況 | 決定 |
|---|---|
| PS 寫 CTRL＝1，但它本來就是 1（中間沒寫 0） | 不發 start（沒有 0→1） |
| core 跑的時候 PS 又寫 CTRL＝1 | 不發（`busy` 擋住） |
| done＝1 時 PS 沒寫 0 就寫 1 | 不發（`done_lvl` 擋住），要先寫 0 |
| core 跑的時候 PS 寫 CTRL＝0 | 不用特別處理（notebook 不會這樣做）。照上面的邏輯，done 會在 core_done 後只亮 1 拍就清掉 |
| PS 寫 STATUS 或 CYCLES | 忽略，暫存器不動，照常回 bvalid |
| PS 讀 CYCLES 時 core 還在跑 | 回 core 當下的 cycles（會一直變），可以 |
| core 跑的時候 PS 改 CONFIG | 不用處理（PS 保證 start 前寫好）；要不要在 start 時鎖存 invert 自由決定 |
| wstrb 不是 4'hF | 忽略 wstrb，整格寫 |
| 讀寫位址 0x10 以上 | 不會發生（位址只有 4 bit） |
| STATUS.ovf 什麼時候有效 | done 之後。跑的過程中是上一張的值，沒關係 |
| BRAM_IN 的 en 要不要只在讀的時候開 | 不用，一直 1（core 沒有輸出 en） |
| core 需要幾拍才 done | 不知道、也不用知道（各站延遲是各卡自己決定的）；count_ip 只等 core_done，tb 只 polling |

---

## 6. testbench：tb/tb_ip.v

### 6-1 它要做什麼（照順序）

| 步 | 內容 |
|---|---|
| 1 | `timescale 1ns/1ps`；時脈 10 ns（`always #5 clk = ~clk`）；`s_axi_aresetn` 先 0，過 2–3 拍再拉 1 |
| 2 | 兩塊 BRAM 模型（模擬 Block Memory Generator，**讀晚 1 拍**）：`always @(posedge clk) if (in_en) in_dout <= mem_in[in_addr >> 2];`、`always @(posedge clk) if (out_en && out_we == 4'hF) mem_out[out_addr >> 2] <= out_din;`；兩塊都 16384 格 × 32 bit |
| 3 | AXI master 的兩個 task：`axi_write(addr, data)`、`axi_read(addr, data)`（§6-2）；DUT 實例名 `dut` |
| 4 | 讀 `+IMG=`（沒給就用 `coins`），用 **SystemVerilog `string`**：`string img; $value$plusargs("IMG=%s", img)`。路徑用 `$sformat(path, "tb/data/%0s/ip_in.hex", img)` 組 |
| 5 | `$readmemh` 讀 `ip_in.hex`→mem_in、`ip_out.hex`→gold（16384 格的陣列）、`ip_cfg.hex`→cfg[0:2] |
| 6 | **讀檔檢查**：`mem_in[0]`、`gold[0]`、`cfg[1]`、`gold[cfg[1]-1]` 任何一個含 X（`^x === 1'bx`）→ 印 `FAIL tb_ip <img> (測資沒讀到，先跑 python tb/gen_ip_data.py)` 並 `$finish` |
| 7 | mem_out 16384 格全部填哨兵 `32'hDEADBEEF` |
| 8 | **只在第一張、剛 reset 完時**：讀 STATUS 要＝0；寫 CYCLES（0x0C）＝`32'hFFFFFFFF` 再讀回，要＝0（RO 寫要被忽略） |
| 9 | 寫 CONFIG＝cfg[0]，讀回要＝cfg[0]（RW 寫再讀） |
| 10 | 寫 CTRL＝1；讀回 CTRL 要＝1 |
| 11 | polling：一直讀 STATUS 直到 bit0＝1；超過 200,000 次 → `FAIL tb_ip <img> (timeout)` 並 `$finish` |
| 12 | 記下這次讀到的 STATUS（看 ovf）；讀 CYCLES |
| 13 | 寫 CTRL＝0；再讀 STATUS，bit0 要＝0（done 被清掉） |
| 14 | 比對：第 0～cfg[1]−1 格 `mem_out[k] !== gold[k]` 算錯；第 cfg[1]～16383 格**必須全部還是 `DEADBEEF`**（core 沒有寫超過）；STATUS.ovf 要＝cfg[2] |
| 15 | 印一行資訊：`n_lab`、`n_pair`、`t`（就是 gold[0..2]）、比了幾格、CYCLES、polling 次數 |
| 16 | 結果一行：`PASS tb_ip <img>` 或 `FAIL tb_ip <img> (N mismatches)`；失敗時前面先印前 5 筆不符（格號、期望、實際）。每一項檢查（第 8、9、10、13、14 步）錯都算 mismatch |
| 17 | 若有 `+IMG2=<另一張>`（同樣用 string 讀）：**不 reset**，對第二張從第 5 步（跳過第 8 步）再做一遍，再印一行 PASS/FAIL |
| 18 | `$finish` |

另外加一個總 watchdog：`initial begin #20_000_000; $display("FAIL tb_ip %0s (timeout)", img); $finish; end`（20 ms 模擬時間，兩張圖各約 0.4 ms，綽綽有餘）。

tb_ip **沒有** `+GAPS=` 模式（整顆 IP 沒有外部串流輸入，空拍由內部決定）。

### 6-2 AXI master task 的寫法（和 §4-1／4-2 的 slave 配合）

```verilog
task axi_write(input [3:0] a, input [31:0] d);
  begin
    @(posedge clk); awaddr <= a; wdata <= d; awvalid <= 1; wvalid <= 1; bready <= 1;
    @(posedge clk); while (!awready) @(posedge clk);
    awvalid <= 0; wvalid <= 0;
    while (!bvalid) @(posedge clk);
    @(posedge clk); bready <= 0;
  end
endtask
```

`axi_read` 同樣的結構：拉 `arvalid`、`rready` → 等 `arready` → 放 `arvalid` → 等 `rvalid` → 取 `rdata` → 放 `rready`。`s_axi_wstrb` 接 `4'hF`。

### 6-3 不用等 H7：假的 core（`tb/stubs/fake_core.v`）

module 名就叫 `core`，port 照 §3-2。行為：

| 時候 | 做什麼 |
|---|---|
| reset | done＝0、out_we＝0、cycles＝0 |
| 收到 start | cycles 重新數（每拍＋1，done 後停）；之後等 100 拍 |
| 接下來連續 4 拍 | `out_we=1`，`out_addr`＝0,1,2,3，`out_din`＝0 |
| 再下一拍 | done 1 拍 |
| 其他 | `ovf`＝0；`in_addr`＝0 |

black 圖的標準答案剛好是 4 格全 0、ovf＝0 → **用假 core 跑 `+IMG=black` 要 PASS**；跑 `+IMG=edge` 要 FAIL（第 0 格期望 2，實際 0；第 4～7 格是哨兵）。這證明你的 count_ip 握手、BRAM 埠、tb 比對都是活的。

---

## 7. 指令（從 repo 根目錄照抄）

```bash
mkdir -p build
python tb/gen_ip_data.py                      # 產 6 張圖的 ip_*.hex（golden 沒變就不用重跑）

# 用假 core（不用等任何人）
iverilog -g2012 -o build/tb_ip_fake tb/stubs/fake_core.v rtl/count_ip.v tb/tb_ip.v
vvp -n build/tb_ip_fake +IMG=black             # 要 PASS
vvp -n build/tb_ip_fake +IMG=edge              # 要 FAIL

# 真的整顆 IP（所有 rtl 都好了以後；I1 卡）
iverilog -g2012 -o build/tb_ip rtl/gray_stage.v rtl/win3x3.v rtl/gauss_stage.v rtl/hist_stage.v \
    rtl/otsu_stage.v rtl/binarize_stage.v rtl/ccl_stage.v rtl/core.v rtl/count_ip.v tb/tb_ip.v
for i in black edge ushape dots coins coins_inv; do vvp -n build/tb_ip +IMG=$i | grep -E "^(PASS|FAIL)"; done
vvp -n build/tb_ip +IMG=coins +IMG2=edge       # 不 reset 連跑兩張
```

`tb/run.sh ip`（T02 卡）也會跑 tb_ip；在 run.sh 也呼叫 `gen_ip_data.py` 之前，記得先手動跑上面第 2 行。

---

## 8. 驗收（全部做到就完成，截圖貼在 issue）

| # | 測試 | 期望 |
|---|---|---|
| 1 | `python tb/gen_ip_data.py` | 印出的 6 行和 §2-3 的錨點一模一樣 |
| 2 | 假 core `+IMG=black` | `PASS tb_ip black` |
| 3 | 假 core `+IMG=edge` | `FAIL tb_ip edge (...)`，並印出前 5 筆不符 |
| 4 | 假 core `+IMG=black +IMG2=black` | 兩行都 PASS（握手能重複、第二次不用 reset） |
| 5 | 把 `tb/data/black/ip_in.hex` 暫時改名再跑 | `FAIL tb_ip black (測資沒讀到…)`，不是 PASS。改回來 |
| 6 | 故意把讀出 mux 的 STATUS 接成 `{30'd0, ovf, 1'b1}`（done 永遠 1）再跑 black | FAIL（剛 reset 的 STATUS 不是 0、握手後 done 沒清）。改回來 |
| 7 | 故意讓 CONFIG 寫不進去（寫 case 拿掉 2→CONFIG）再用假 core 跑 coins_inv | FAIL（CONFIG 寫再讀不一致）。改回來 |
| 8 | 故意讓假 core 多寫一格（out_addr＝4）再跑 black | FAIL（寫超過範圍）。改回來 |
| 9 | 所有真 rtl 好了以後（I1） | 6 張圖都 `PASS tb_ip <圖>`；`+IMG=coins +IMG2=edge` 兩行 PASS；coins 的 CYCLES 約 33,400＋otsu 的拍數（otsu 拍數看 H4 的 tb_otsu 印的 `start→done`；不知道時 33,500～44,000 都算量級對；CYCLES 因各站實作而異） |

完成後 commit `rtl/count_ip.v`、`tb/tb_ip.v`、`tb/gen_ip_data.py`、`tb/stubs/fake_core.v`。

---

## 9. 常見坑

1. **`+IMG=` 用 `reg [8*32-1:0]` 讀** → 字串前面補空白，`$readmemh` 開不到檔，陣列全是 X；X 和 X 比用 `!==` 不會報錯 → **假 PASS**。一定用 `string`，而且要做 §6-1 第 6 步的 X 檢查。
2. **`$readmemh` 讀 ip_out.hex 會印 `WARNING: Not enough words in the file`**：正常（檔案只有 words 行，陣列開 16384 格）。不用理它。
3. **byte 位址和 word 位址搞混**：BRAM 埠是 byte 位址（word×4），core 給的是 word 位址。count_ip 補 `2'b00`、tb 的 BRAM 模型 `>> 2`。少一邊就全錯。
4. **start 直接接 CTRL.bit0 的位準**（Canny 範例就是這樣）→ 我們的 core 要的是 1 拍脈衝，位準會讓 core 跑完又立刻重跑。
5. **done 沒轉成位準**，PS polling 永遠看不到。
6. **寫通道沒擋 `!bvalid`** → 同一筆寫收兩次（暫存器沒差，但會多送一次 bvalid，tb 可能卡住）。
7. **RO 暫存器寫進了 slv_reg**，讀回卻是 slv_reg → STATUS 被 PS 寫壞。RO 的讀出一定接內部的線。
8. **core 的 rst 接 `s_axi_aresetn`（沒取反）** → core 永遠在 reset，永遠不 done → timeout。
9. **哨兵只檢查第 words 格** → 寫到更後面的錯抓不到。要檢查到 16383。
10. **上板**（S1／S2 的事，但你要知道）：Block Memory Generator 的 port B 不要勾「Primitives Output Register」，勾了讀延遲變 2 拍，core 的對齊全錯；BRAM_OUT 在 Address Editor 要給 64K。

---

## 10. Q&A 可能被問

- 4 個暫存器各是什麼？哪些是 RW、哪些是 RO？PS 寫 RO 會怎樣？
- 四步握手為什麼要 PS 寫 start＝0 才清 done？為什麼不讓 done 只亮一拍？
- CTRL.start 的 0→1 怎麼變成 1 拍脈衝？PS 在跑的過程中又寫一次 1 會怎樣？
- BRAM 埠的位址為什麼要乘 4？`X_INTERFACE_INFO` 是做什麼的？
- tb_ip 怎麼確定 core 沒有多寫 BRAM_OUT？怎麼確定測資有讀到？
- CYCLES 怎麼來的？coins 大概多少拍、多少微秒？（約 33,400＋otsu 拍數；你們的實測值是多少？100 MHz 下換算幾 µs？）

---

## 冷測試前補充（12-23，和上文衝突時以這節為準）

1. **ip_in／ip_out／ip_cfg 的正式來源是 T01**：`golden/gen_testdata.py` 寫好後會連同其他站一起產生（含 coins_inv）。上文的 `tb/gen_ip_data.py` 只是 **T01 還沒好時的暫代**：可以照抄來用，但**不要 commit**；T01 完成後以 gen_testdata 產的為準（兩者內容逐位元組相同）。run.sh 不會呼叫 gen_ip_data.py。
2. **檔案不存在就新建**；`build/` 用 `mkdir -p build`。
3. **結果行格式（統一）**：`PASS tb_x <圖名>`；失敗 `FAIL tb_x <圖名> (<原因>)`，原因＝`N mismatches`／`read error`／`timeout`。vvp 在 `$finish` 後自己多印一行是正常的。
4. **commit**：只 commit 自己卡的 rtl 與 tb（stubs 可以一起 commit，放 `tb/stubs/`），不要 commit `build/`、`tb/data/`。訊息「H?: 做了什麼」。repo 照組長公布的，沒特別說就在 main 上 commit 後 push。

---

## 冷測試後補充（12-23，和上文衝突時以這節為準）

1. **讀檔失敗的結果行**：`FAIL tb_ip <圖名> (read error)`，前面另印一行提示「測資沒讀到，先跑 python tb/gen_ip_data.py」。
2. **每張圖讀檔前先把 mem_in／gold／cfg 填成 X**，否則第二張圖（+IMG2）讀檔失敗時會沿用第一張的資料而誤判 PASS。
3. **假 core 在 edge 上的不符數＝6**（第 0、2、4、5、6、7 格附近；t=63 那格也會錯），上文寫 5 或 8 以本條為準：只要是 FAIL 就算驗收 #3 通過。
4. 假 core 的確切拍數不重要（CYCLES 約 100 上下即可），重點是：寫 4 格 0 → 再發 done。
5. reset 放開時錯開 clock 邊緣 1 ns；bvalid 早一拍清掉也對（tb 不會晚取樣）。
6. zsh 不會把未加引號的變數拆成多個參數；跑多張圖時用 bash，或把 `+IMG=…` 分開寫。
