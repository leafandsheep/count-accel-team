# count-accel-team：PYNQ-Z2 物體計數加速器

128×128 照片 → FPGA 算出「有幾個物體＋每個的框」。每個人認領一張卡（[Issues](https://github.com/leafandsheep/count-accel-team/issues)），照 `docs/specs/` 裡那張卡的規格做。
說明書網頁、共同規則：先讀 [`docs/specs/_共同資訊.md`](docs/specs/_共同資訊.md)。

## 第零步：拿到 repo（私人 repo，只要做一次）

1. **先接受邀請**：打開 email 或 GitHub 右上角的通知，按 **Accept invitation**。沒接受之前，clone 會顯示「找不到 repo」。
2. **登入 GitHub**（GitHub 已經不收密碼，用 `gh` 最簡單）：
   ```bash
   gh auth login        # 照畫面選：GitHub.com → HTTPS → Login with a web browser，複製代碼到瀏覽器
   ```
   沒有 `gh`：Mac `brew install gh`｜Windows（WSL）`sudo apt install gh`
3. **下載 repo**：
   ```bash
   gh repo clone leafandsheep/count-accel-team
   cd count-accel-team
   ```
之後要拿別人的新進度：`git pull`；交自己的：`git add` → `git commit` → `git push`（登入過就不會再問密碼）。

## 第一次：工具與環境（開工前 10 分鐘裝好）

| 工具 | 誰需要 | 怎麼確認裝好了 | 怎麼裝 |
|---|---|---|---|
| git | 全部 | `git --version` | Mac：`xcode-select --install`｜Windows：裝 WSL 後 `sudo apt install git` |
| Python 3＋numpy＋Pillow | 全部 | `python3 -c "import numpy, PIL; print('ok')"` | `pip install numpy pillow`（或 conda） |
| matplotlib | P2、P4、P5 | `python3 -c "import matplotlib"` | `pip install matplotlib` |
| iverilog（含 vvp） | T02、全部 H 卡、I1 | `iverilog -V` | Mac：`brew install icarus-verilog`｜Windows（WSL）：`sudo apt install iverilog` |
| gh（GitHub CLI） | 全部（登入、clone 用） | `gh --version` | Mac：`brew install gh`｜Windows（WSL）：`sudo apt install gh` |
| bash | T02 和所有跑 `tb/run.sh` 的人 | `bash --version` | Mac、Linux 內建；Windows 用 WSL |
| Vivado 2023.2 | 只有 S1、S2 | — | 只能裝在 x86 的 Windows／Linux（Mac 不行），約 50 GB；沒有就看 `_共同資訊.md` |
| PYNQ-Z2 板子 | 標 `需要板子` 的卡 | — | 組長保管，在 issue 約時間 |

**Windows 的人**：請一律在 **WSL（Ubuntu）** 裡做（`wsl --install`，重開機後打開 Ubuntu）。原生 Windows 的 Python 會把換行寫成 CRLF、也沒有 bash，測資和腳本會壞。
**不會裝**：把上面這張表貼給你的 AI，說「幫我裝好並確認」。

一行全部檢查（在 repo 根目錄）：
```bash
git --version && python3 -c "import numpy, PIL; print('python ok')" && iverilog -V 2>&1 | head -1
```

## 硬體卡工作量一覽（大部分只要寫 1 個 module）

| 卡 | 要寫的 module | 大約行數 | 要接別人的模組嗎 | tb |
|---|---|:-:|---|---|
| H1 灰階 | 1（gray_stage） | 20–40 | 不用 | 1 支 |
| H5 二值化 | 1（binarize_stage） | 20–40 | 不用 | 1 支 |
| H3 直方圖 | 1（hist_stage） | ~100 | 不用 | 1 支 |
| H2 窗＋高斯 | 2（win3x3、gauss_stage） | ~150 | gauss 放一顆自己的 win3x3 | 2 支 |
| H4 Otsu | 1（otsu_stage） | 100–200 | 不用 | 2 支 |
| H7 總控 | 1（core） | ~200 | 接 6 個站（照 port 表接線） | 1 支＋6 個假站（tb/stubs/stubs.v） |
| H8 外殼 | 1（count_ip） | ~150 | 放 1 顆 core | 1 支＋1 個假 core |
| H6 連通標記 | 1（ccl_stage） | 最多 | 不用 | 組長 |

**每個模組接誰、輸出什麼**：看接線圖 https://claude.ai/artifact/1UCbhfYwp3VwZsTJVAB8J9 （同一份在 `docs/wiring.html`，下載後用瀏覽器開也可以）。點自己的方塊，只亮出和你相連的線。

每個 module 只要照規格的 port 表把**名字、位寬**寫對，誰寫的都插得進去——你不用知道 top 長怎樣。

## 先懂這幾個字（每張卡都會碰到）

| 名詞 | 意思 | 例子 |
|---|---|---|
| **RTL／`.v`（在 `rtl/`）** | 硬體本身，Vivado 會把它變成 FPGA 上的電路 | `rtl/gray_stage.v` |
| **DUT** | 受測物（Device Under Test），就是被測的那個 RTL 模組 | gray_stage |
| **testbench／tb（在 `tb/`）** | 檢驗台，只在電腦上模擬、**永遠不上 FPGA**：讀測試輸入 → 餵給 DUT → 收輸出 → 和標準答案比 → 印 PASS／FAIL | `tb/tb_gray.v` |
| **實例化** | tb 裡寫 `gray_stage dut (...)`＝「放一顆 gray_stage 進來、把線接上」。所以編譯要兩個檔一起給：`iverilog ... rtl/gray_stage.v tb/tb_gray.v` | |
| **golden** | 軟體寫的標準答案（`golden/golden.py`），硬體的每一筆輸出都要和它一樣 | |
| **hex 測資（在 `tb/data/<圖名>/`）** | golden 算出來、存成文字檔的「每站輸入＋正確輸出」，由 T01 產生 | `tb/data/coins/gray_out.hex` |
| **`+IMG=coins`** | 執行 tb 時告訴它測哪張圖；tb 自己去讀那張圖的 hex | `vvp -n build/tb_gray +IMG=coins` |
| **run.sh 和 tb 的分工** | run.sh 決定「跑哪站、哪張圖」並數總分；tb 決定「讀哪幾個檔、怎麼比」，最後印一行 PASS／FAIL | |
| **valid** | 和資料一起傳的 1 bit：「這拍的資料是真的」。下游只在 valid＝1 時收 | `in_valid`、`out_valid` |
| **一拍** | 時脈的一個週期（100 MHz＝10 ns）。「延遲 2 拍」＝輸入後第 2 個週期才出結果 | |

## 資料夾
- `golden/`：軟體標準答案（不要改）
- `rtl/`：各站硬體，一張卡一個檔（目前全部是空殼）
- `tb/`：testbench；`tb/data/` 是產生出來的測資，不進 git
- `pynq/`：板子上 CPU 端的程式與 notebook
- `docs/specs/`：每張卡的規格；`docs/02_合約_最終port.md`：各站 port（已凍結）
