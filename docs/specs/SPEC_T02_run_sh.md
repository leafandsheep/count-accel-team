# T02 交接規格：tb/run.sh（一鍵跑全部 testbench）

> 給接手的同學。看完這份應該不用再問就能寫完、自己驗收。卡住就在 T02 的 issue 底下留言。
> 難度 ★（半天內）。不用懂 Verilog 的內容，只要會在終端機打指令、會寫一點 bash。

---

## 0. 這支程式在專題裡做什麼（一句話）

每個人寫完自己的模組，都要確認「6 張測試圖跑出來都和標準答案一樣」。手動一張一張跑很煩，**run.sh 打一行就全部跑完，最後印一張 PASS／FAIL 總表**。全組每天都會用它，助教 demo 時也可能叫我們當場跑。

---

## 1. 你能動什麼、不能動什麼

| 檔案 | 你要不要動 |
|---|---|
| `tb/run.sh` | ✅ **你寫**（目前是空檔） |
| `tb/tb_dummy.v` | ✅ 你可以自己新增，用來測你的 run.sh（見 §5）。**為什麼要用 .v 測 shell**：run.sh 的工作就是編譯、執行各站的 tb（.v），再數 PASS／FAIL；別人的 tb 還沒寫好時沒東西給它跑，所以先用一份「結果事先知道」的假 tb（edge 印 FAIL、其他 5 張印 PASS）。run.sh 數出 `PASS 5 / FAIL 1` 就證明它會編譯、會逐張跑、會數對——像拿一份已知 5 對 1 錯的考卷測改卷機。 |
| `golden/` 裡的所有檔 | ⛔ 不要改（演算法的標準答案） |
| `rtl/*.v`、其他 `tb/tb_*.v` | ⛔ 不要改（別人的模組） |
| `tb/data/` | ⛔ 不要手改，它是程式產生的 |

---

## 2. 我們已經有什麼（你的材料）

**資料夾長這樣**（從 repo 根目錄看）：

```
golden/gen_testdata.py   ← 執行它會產生 tb/data/ 底下所有測試資料
rtl/xxx.v                ← 硬體模組（別人寫）
tb/tb_xxx.v              ← 每個模組的 testbench（別人寫）
tb/data/<圖名>/*.hex     ← 6 張測試圖，每張一個子資料夾
```

**6 張測試圖的名字**：`black edge ushape dots coins coins_inv`

**每支 testbench 的約定（大家都照這個寫，你可以依賴它）**：

- 要用圖名當參數執行：`vvp build/tb_hist +IMG=coins`
- 跑完會印**一行**開頭是 `PASS` 或 `FAIL` 的結果，例如：
  ```
  PASS tb_hist coins
  FAIL tb_hist coins (3 mismatches)
  ```
  前面可能還有別的輸出（除錯訊息、警告），**你只看開頭是 PASS／FAIL 的那一行**。

**每支 tb 要和哪些 rtl 檔一起編譯**（這張表就是你要寫進程式的對照）：

| 站名 | tb 檔 | 要一起編的 rtl |
|---|---|---|
| gray | tb/tb_gray.v | rtl/gray_stage.v |
| win3x3 | tb/tb_win3x3.v | rtl/win3x3.v |
| gauss | tb/tb_gauss.v | rtl/win3x3.v rtl/gauss_stage.v |
| hist | tb/tb_hist.v | rtl/hist_stage.v |
| otsu | tb/tb_otsu.v | rtl/otsu_stage.v |
| binarize | tb/tb_binarize.v | rtl/binarize_stage.v |
| ccl | tb/tb_ccl.v | rtl/ccl_stage.v |
| ip | tb/tb_ip.v | 上面全部 7 個 rtl ＋ rtl/core.v rtl/count_ip.v |

---

## 3. 你會用到的工具（照抄就能用）

| 要做的事 | 指令 | 說明 |
|---|---|---|
| 產生測試資料 | `python golden/gen_testdata.py` | 會寫出 `tb/data/` |
| 編譯一支 tb | `iverilog -g2012 -o build/tb_hist rtl/hist_stage.v tb/tb_hist.v` | `-o` 後面是輸出檔名；成功時什麼都不印、失敗會印 error 並回傳非 0 |
| 執行一張圖 | `vvp -n build/tb_hist +IMG=coins` | `-n` 讓它跑完自己結束 |
| 只留 PASS／FAIL 那行 | `... \| grep -E "^(PASS\|FAIL)"` | |

安裝：Mac `brew install icarus-verilog`；Windows 用 WSL（Ubuntu）`sudo apt install iverilog`。Python 要有 numpy、Pillow。

---

## 4. run.sh 要做到的行為

| 執行方式 | 要做什麼 |
|---|---|
| `tb/run.sh` | 先產測資 → 8 支 tb × 6 張圖全部跑 |
| `tb/run.sh hist` | 只跑 tb_hist，6 張圖 |
| `tb/run.sh hist coins` | 只跑 tb_hist × coins |
| `NOGEN=1 tb/run.sh` | **只跳過第 1 步「產測資」**，各站 tb 照樣全部編譯、執行、數 PASS／FAIL。用在只改了自己的 .v、golden 和測試圖沒變的時候（標準答案不會變，不必每次重產，省幾秒到十幾秒）。`NOGEN=1` 寫在指令前面＝這次執行時把環境變數 NOGEN 設成 1，run.sh 看到它是 1 就跳過產測資。 |

**每一項印一行結果**，最後印總表，例如：

```
PASS tb_gray black
PASS tb_gray edge
...
FAIL tb_hist coins (3 mismatches)
...
==== PASS 47 / FAIL 1 ====
```

**細節規定**

1. 從任何資料夾執行都要能跑（提示：程式開頭先 `cd` 到 repo 根目錄；`$(dirname "$0")` 是 run.sh 自己所在的資料夾）。
2. 編譯失敗：印 `COMPILE FAIL tb_xxx`，算 1 個 FAIL，**繼續跑下一支**，不要整個停掉。
3. 某張圖跑完沒有印出 PASS／FAIL 行（例如 tb 卡住或當掉）：要算 FAIL，印 `FAIL tb_xxx <圖名> (no result)`。**這條很重要**：不能因為沒看到 FAIL 就當成過。
4. 有任何 FAIL，程式結束碼（exit code）要是非 0；全過是 0。
5. 編譯產物放 `build/`（不存在就建立），不要丟在 tb/ 裡。
6. ⚠️ Mac 內建的 bash 是 3.2 版，**不支援 `declare -A`（關聯陣列）**。「站名 → rtl 清單」請用函式＋`case` 寫，兩邊（Mac、WSL）都能跑。

---

## 5. 還沒有 tb 也能先寫：用假的 tb 測你的程式

別人的 tb 可能還沒寫好，不用等。自己新增 `tb/tb_dummy.v`——它不做任何硬體運算，只照圖名印出事先決定好的結果（edge＝FAIL、其他＝PASS），讓你知道 run.sh「應該」數出什麼，拿來比對 run.sh 實際數出什麼：

```verilog
// tb_dummy.v：只用來測 run.sh。IMG=edge 時故意 FAIL，其他 PASS
module tb_dummy;
    reg [8*32-1:0] img;
    initial begin
        if (!$value$plusargs("IMG=%s", img)) img = "none";
        if (img == "edge") $display("FAIL tb_dummy edge (1 mismatches)");
        else               $display("PASS tb_dummy %0s", img);
        $finish;
    end
endmodule
```

在你的對照表裡暫時加一列 `dummy → （不用 rtl）`，然後：

```
tb/run.sh dummy
```

---

## 6. 驗收（全部做到就完成，截圖貼在 issue）

| # | 測試 | 期望 |
|---|---|---|
| 1 | `tb/run.sh dummy` | 5 個 PASS、1 個 FAIL（edge），總表 `PASS 5 / FAIL 1`，exit code 非 0（`echo $?` 看） |
| 2 | `tb/run.sh dummy coins` | 只跑 1 項，PASS，exit code 0 |
| 3 | 故意在 tb_dummy.v 打錯一個字再跑 | 印 `COMPILE FAIL tb_dummy`，不會整個當掉 |
| 4 | 把 tb_dummy.v 的 `$display` 那兩行刪掉再跑 | 每張圖都印 `FAIL ... (no result)` |
| 5 | 換到別的資料夾執行 `../某路徑/tb/run.sh dummy` | 照樣能跑 |
| 6 | 等任何一支真的 tb 寫好後 `tb/run.sh 那個站名` | 6 張圖都有結果 |

完成後：把 dummy 那列從對照表拿掉（tb_dummy.v 可以留著），commit `tb/run.sh`。

---

## 7. Q&A 可能被問

- run.sh 怎麼判斷一支 tb 是 PASS 還是 FAIL？為什麼「沒看到 FAIL」不能當成 PASS？
- 為什麼要能只跑單站、單張圖？

---

## 冷測試後補充（12-23，和上文衝突時以這節為準）

1. **`tb/run.sh` 已經有組長給的框架**（結構、參數處理、總表都寫好了），你只要把裡面標 `TODO` 的地方填完：站名對照表、產測資、編譯、執行＋找 PASS／FAIL 行、120 秒卡死保護。框架本身可以直接跑（會印 `TODO …`），改一個 TODO 跑一次。
2. **產測資那步**：T01（gen_testdata 的 gen_one／main）可能還沒寫好，此時執行它不會報錯、但什麼都不產。規則：python 結束碼非 0 → 印錯誤、整支 run.sh 以 exit 1 結束；結束碼 0 → 繼續（就算沒產出新檔，也用 tb/data 裡現有的）。Mac 常沒有 `python` 指令：用環境變數 `PYTHON`，沒設就先試 `python3` 再試 `python`。
3. **卡死保護（必做）**：一張圖跑超過 120 秒就殺掉、算 `FAIL tb_x <圖名> (no result)`。Mac 沒有 `timeout` 指令，用背景執行＋`sleep`＋`kill` 自己做；秒數可用環境變數 `TB_TIMEOUT` 改。
4. **同一支 tb 印了好幾行結果**：有任何一行開頭是 FAIL 就算 FAIL（印那行），否則有 PASS 就算 PASS，都沒有就是 `(no result)`。
5. **站名或圖名打錯**（不在清單裡）：印「沒有這個站／圖，可用的有：…」，exit 2，什麼都不跑。
6. **編譯失敗算 1 個 FAIL**（不是 6 個），總表照實際項數算。
7. **dummy 不進預設清單**：`tb/run.sh`（不給參數）只跑 8 個真的站；dummy 只有明確打 `tb/run.sh dummy` 才跑。驗收完把 dummy 那列刪掉或保留皆可，保留的話加註解。
8. 驗收 #3 的「打錯一個字」請用**語法錯誤**（例如把 `endmodule` 刪掉）：iverilog 對打錯的系統任務名（例如 `$finishh`）不會編譯失敗，只會跑出 `(no result)`——這也是對的行為。
9. 預設清單就是這 8 個站（原本的 hist_otsu 整合測試 1-1 已拿掉）。
10. **commit**：只 commit `tb/run.sh`（和 tb_dummy.v，若保留）。訊息「T02: run.sh」。repo 照組長公布的，沒特別說就在 main 上 commit 後 push。
