# P5 交接規格：demo 用照片（拍攝、縮成 128×128、手數答案、驗證）

> 給接手的同學（和你的 AI）。看完這份應該不用再問就能做完、自己驗收。卡住就在 P5 的 issue 底下留言。
> 難度 ★。要會用手機拍照、跑 Python。**完全不需要板子**（用 golden 在電腦上驗）。

---

## 0. 這張卡在專題裡做什麼（一句話）

demo 時要現場數「真實照片裡有幾個東西」。演算法很單純（一個全圖門檻），**照片拍得不對就會數錯**。你負責拍出、整理出**至少 3 張「golden 數出來的數量＝人手數的數量」的照片**，並記錄哪些拍法會失敗、為什麼（報告「遇到的問題與解法」會用到）。

**系統全貌**（演算法每一步都會影響照片要怎麼拍）：

```
照片 128×128 → 灰階 (77R+150G+29B)>>8 → 高斯模糊 3×3 → 直方圖 → Otsu 全圖單一門檻 t
  → 二值化（亮度 > t 算物體；invert=1 時反過來）→ CCL 8-連通標記（碰在一起＝同一個）
  → 合併 → 面積 < 20 像素丟掉 → 數量＋框
```

由此推出的拍攝原則：
- **全圖只有一個門檻**：背景必須「整片都比物體暗」（或整片都比物體亮，用 invert=1）。背景有亮有暗、物體有亮有暗 → 一定錯。
- **8-連通**：兩個物體在 128×128 裡只要斜角碰到一格就算一個 → 物體之間要留空隙。
- **面積 ≥ 20**：縮到 128×128 後太小的物體會被當雜點丟掉。

---

## 1. 你能動什麼、不能動什麼

| 檔案 | 你要不要動 |
|---|---|
| `pynq/make_photo.py` | ✅ **你寫**：原始照片 → 128×128 PNG |
| `pynq/check_photos.py` | ✅ **你寫**：用 golden 驗每張照片 |
| `pynq/photos/<名字>.png` | ✅ 128×128 成品，要 commit |
| `pynq/photos/answers.csv` | ✅ 每張的手數答案，要 commit |
| `pynq/photos/rejected/` | ✅ 失敗的照片（128×128）＋原因，要 commit（報告素材） |
| `pynq/photos/raw/` | 原始大圖，**不 commit**（加進 `.gitignore`），放組員共用雲端 |
| `golden/`（含 `golden/images/coins.png`） | ⛔ 永遠不改 |

---

## 2. 已有的材料

| 材料 | 在哪 |
|---|---|
| golden | `golden/golden.py`：`run_all(rgb, invert)` → `(count, objects, times)`；溢位時 count＝−1；另有 `gray`、`gauss`、`hist`、`otsu`、`binarize` 可單獨呼叫看中間結果 |
| 範例照片 | `golden/images/coins.png`（4284×4284，黑底 10 枚硬幣；縮成 128×128 後 golden 數到 **10**，t＝81） |
| 載入規則 | 和 golden 測資相同：`Image.open(path).resize((128,128)).convert('RGB')`（P1 的 `count_driver.load_rgb`） |

**目前學到的拍攝經驗**：

| 試過的 | 結果 | 原因 |
|---|---|---|
| 黑色霧面背景＋硬幣 | ✅ coins.png 就是這樣，10 枚數對 | 背景整片暗、硬幣亮，Otsu 一刀切得乾淨 |
| 淺色木頭桌面＋混合硬幣（金色、銀色、新舊） | ❌ | 木頭本身就中等亮度，有些硬幣比木頭暗、有些比木頭亮 → 全圖單一門檻分不開 |
| 亮面（會反光）的黑色墊子 | ❌ | 反光區亮度高過 t → 背景被當成物體（多出一大塊或很多碎塊） |
| coins 照片換一種取景（上方露出較亮的背景） | ❌ 某些取景下數成 22 個（實際 10） | 上方亮的背景被當成物體 |

---

## 3. 拍攝規範（照這個拍）

| 項目 | 規定 | 理由 |
|---|---|---|
| 背景 | **黑色霧面**：黑色絨布、黑色不反光卡紙、黑色 T 恤平鋪。⛔ 亮面墊子、⛔ 有紋路的桌面 | 背景整片暗且均勻 |
| 物體 | 亮色、表面不要有大片暗色圖案：硬幣、白色鈕扣、白色樂高、白色藥丸、瓶蓋（淺色） | 物體整個比背景亮 |
| 物體數量 | 每張 **3–15 個** | 太少不像 demo；太多容易碰在一起 |
| 物體大小 | 每個物體在畫面中**寬度 ≥ 畫面寬度的 8%**（縮成 128 後約 ≥ 10 像素寬） | 面積遠大於 20，不會被濾掉 |
| 間距 | 物體之間 **≥ 畫面寬度的 3%**（例如畫面拍 20 cm 寬 → 至少 6 mm） | 128×128 裡至少隔 3–4 像素，模糊後也不會黏在一起 |
| 取景 | **1:1 正方形**（手機相機選 1:1，或拍完裁成正方形）；**畫面四邊都是背景**，不要露出桌緣、牆、手 | 縮圖不會變形；邊緣不會有亮的雜物 |
| 曝光 | **調低曝光**：手機點一下物體鎖定對焦後，把亮度滑桿往下拉，直到背景接近全黑、硬幣仍清楚 | 背景越黑越穩；硬幣過曝會發光暈開、黏在一起 |
| 光線 | 均勻、柔和（白天室內窗光，或檯燈打在天花板反射）；⛔ 正上方強光直射（會有反光點和硬陰影） | 陰影不會被誤判；反光不會讓背景變亮 |
| 角度 | 手機**正上方往下拍**、和桌面平行 | 物體形狀不變形、大小一致 |
| invert=1（選做） | 白色紙＋深色物體（黑色鈕扣、深色積木），規則同上、亮暗對調 | 展示 CONFIG.invert 功能 |

---

## 4. 你要寫的東西

### 4-1 `pynq/make_photo.py`

```
python pynq/make_photo.py <原始照片路徑> <名字> [--crop X0 Y0 SIZE]
```

| 步驟 | 規定 |
|---|---|
| 1 | `Image.open(路徑)`；若有 EXIF 旋轉資訊，用 `PIL.ImageOps.exif_transpose` 轉正（手機照片常見） |
| 2 | 裁成正方形：有 `--crop` 就裁 `(X0, Y0, X0+SIZE, Y0+SIZE)`（原圖像素座標）；沒有就取**置中最大正方形** |
| 3 | `.resize((128, 128)).convert('RGB')`（和 golden 測資同順序、同預設參數） |
| 4 | 存 `pynq/photos/<名字>.png`（PNG 無損） |
| 5 | 印出：原圖尺寸、裁切框、輸出路徑 |

### 4-2 `pynq/photos/answers.csv`

```
name,hand_count,invert,crop,note
coins,10,0,none,golden/images/coins.png 縮圖
desk01,7,0,"1200 300 2400",白色鈕扣 7 顆、黑絨布
```

| 欄 | 規定 |
|---|---|
| `name` | 和 PNG 檔名相同（不含 .png） |
| `hand_count` | **兩個人各自數一次**，一致才填（數「實體上分開的物體」個數） |
| `invert` | 0＝亮物體暗背景；1＝暗物體亮背景 |
| `crop` | `none` 或 `X0 Y0 SIZE` |
| `note` | 物體是什麼、背景是什麼、光線 |

第一列一定放 `coins`：先用 `make_photo.py golden/images/coins.png coins` 產生（只讀 golden 的圖、不改它），當作流程自我檢查（必須數到 10）。

### 4-3 `pynq/check_photos.py`

```
python pynq/check_photos.py            # 檢查 answers.csv 每一張
python pynq/check_photos.py desk01     # 只檢查一張
```

| 項目 | 規定 |
|---|---|
| 讀圖 | `Image.open('pynq/photos/<name>.png').resize((128,128)).convert('RGB')`（已是 128 → 不變） |
| 計算 | `count, objects, _ = golden.run_all(rgb, invert)`；另外算中間結果：`g = gray(pack_rgb(rgb))`、`gs = gauss(g)`、`h, S = hist(gs)`、`t = otsu(h, S)`、`b = binarize(gs, t, invert)` |
| 判定 | `count == hand_count` → `PASS`；否則 `FAIL` |
| 輸出一行 | `PASS desk01 golden=7 hand=7 t=63` 或 `FAIL desk01 golden=9 hand=7 t=63` |
| 除錯圖 | 每張存 `out/photos/<name>_debug.png`：一列四格——①原圖＋golden 的框（框畫法：`Rectangle((xmin-0.5, ymin-0.5), xmax-xmin+1, ymax-ymin+1)`）②高斯後灰階 `gs`（灰階色表）③**直方圖 h，並畫一條垂直線在 t** ④二值圖 b（物體白、背景黑） |
| 結尾 | `==== PASS x / FAIL y ====`；PASS 張數 < 3 時 exit code 1 |
| matplotlib | 開頭 `matplotlib.use('Agg')` |

---

## 5. 遇到 X 就做 Y（失敗照片怎麼診斷）

先看除錯圖的第 ④ 格（二值圖），再對照下表：

| 二值圖看起來 | 數量 | 原因 | 怎麼辦 |
|---|---|---|---|
| 背景有一大片白 | 多 | 背景某區太亮（反光、露出桌緣、光線不均） | 重拍：換霧面背景、調低曝光、移開光源；或裁掉那一區（見下） |
| 背景有很多白色小點，但都很小 | 通常不影響（<20 會濾掉） | 背景紋路／雜訊 | 不用管；若數量多了，看是否有幾個點剛好 ≥20 → 換更均勻的背景 |
| 兩個物體連成一塊 | 少 | 間距太小，或過曝光暈 | 拉開間距、降低曝光 |
| 一個物體斷成兩半、中間一條黑 | 多 | 物體上有暗色圖案／陰影 | 換物體，或調光線讓物體表面均勻 |
| 物體不見了 | 少 | 物體太小（<20 像素）或太暗（比 t 暗） | 拍近一點；換更亮的物體 |
| 整張幾乎全白或全黑 | 亂 | 直方圖沒有兩個峰（第 ③ 格），Otsu 找不到好門檻 | 背景和物體亮度差要大 → 黑背景＋亮物體 |

**coins 換取景後上方亮背景被當物體（已知問題）**的兩個解法：

| 解法 | 規則 | 優先 |
|---|---|---|
| A. 重拍 | 照 §3 讓四邊都是黑背景 | ✅ 優先 |
| B. 裁切 | 用 `--crop` 把亮的那一區裁掉；裁切寫在 answers.csv 的 `crop` 欄 | 可以。因為裁切發生在「縮成 128×128 之前」，硬體和軟體吃的是**同一張 128 PNG**，公平；報告「遇到的問題與解法」要寫這件事 |
| ⛔ 修圖 | 用小畫家把背景塗黑、把雜點擦掉 | **不行**（等於改答案） |

其他：

| 狀況 | 決定 |
|---|---|
| 兩個人手數不一致 | 再數一次；物體太難數（重疊、半個在畫面外）→ 這張不要 |
| 物體一半在畫面外 | 不要這種取景（框會碰邊，手數也有爭議） |
| golden 數對了但只是剛好（例如多一塊雜點、又少一個物體） | 看除錯圖確認每個框各包住一個物體；不是一一對應 → 算 FAIL，手動把 answers.csv 的 note 寫明，移到 rejected |
| 失敗的照片 | 不要刪：128 PNG 移到 `pynq/photos/rejected/`，在 `pynq/photos/rejected/README.md` 寫一行「檔名｜golden／手數｜原因（照上表）」 |
| count＝−1（溢位） | 背景雜訊太多造成等價對超過 4096 → 背景太亂，換背景重拍 |
| 想拍彩色、深色物體在黑背景 | 不行（暗物體會比 t 暗）→ 改用白背景＋invert=1 |
| 物體要用什麼、拍幾張 | 自由決定，只要 ≥3 張 PASS |

---

## 6. 指令

```
python pynq/make_photo.py golden/images/coins.png coins
python pynq/make_photo.py ~/Downloads/IMG_1234.jpg desk01
python pynq/make_photo.py ~/Downloads/IMG_1234.jpg desk01 --crop 1200 300 2400
python pynq/check_photos.py
```

環境：Python 3＋numpy、Pillow、matplotlib。

---

## 7. 驗收（全部做到就完成，截圖貼在 issue）

| # | 測試 | 期望 |
|---|---|---|
| 1 | `python pynq/check_photos.py coins` | `PASS coins golden=10 hand=10 t=81` |
| 2 | `python pynq/check_photos.py` | **除了 coins 以外至少 3 張 PASS**，exit code 0 |
| 3 | 每張 PASS 的 `out/photos/<name>_debug.png` | 每個框各包住一個物體（一一對應） |
| 4 | 故意把某張的 hand_count 改錯 1 | 那張 FAIL；改回 |
| 5 | `pynq/photos/rejected/README.md` | 至少記錄 1 張失敗照片和原因（報告素材） |
| 6 | 板上（P1／S2 完成後） | 把 PASS 的 PNG 上傳到板子 `count/photos/`，硬體數量也相同 |

---

## 8. 常見坑

- 手機照片直的、橫的轉錯 → `exif_transpose`。
- 用 HEIC 格式 → 手機設定改「最相容」（JPG），或先轉成 JPG。
- 相機自動曝光把黑背景拉亮成灰色 → 一定要手動壓低曝光。
- 一次拍很多張再挑：同一個擺放拍 3–4 張不同曝光，挑最好的。
- 物體擺太靠邊：框碰到邊沒關係，但邊緣常有亮的雜物 → 留一圈背景。

---

## 9. Q&A 可能被問

- 為什麼要黑色霧面背景？亮面的為什麼不行？（Otsu 全圖單一門檻＋反光）
- 為什麼淺色木頭桌＋混合硬幣數不對？要怎麼改演算法才能處理？（例如局部門檻——但這不在我們的核心功能裡）
- 物體碰在一起會怎樣？為什麼？（8-連通）
- MIN_AREA 20 對拍照有什麼限制？
- 裁切算不算作弊？為什麼可以？修圖為什麼不行？

---

## 冷測試後補充（12-23，和上文衝突時以這節為準）

先讀 `docs/specs/_共同資訊.md`（組長、repo、Vivado 機器、板子、notebook 節號、27_ 檔已被 02 合約取代）。

1. `import golden`：在 `pynq/` 底下的腳本開頭加 `sys.path.insert(0, <repo根>/golden)`（用 `__file__` 推 repo 根）。板上 golden.py 和腳本同一層，不用加。
2. **exit code**：只指定一張照片時，PASS 就 exit 0；不給參數跑全部時，「除了 coins 之外 PASS 不到 3 張」才 exit 1。
3. 驗收要求＝**除了 coins 之外**至少 3 張 PASS。
4. 原始照片放自己電腦的 `pynq/photos/raw/`（不 commit，已加進 `.gitignore`）；只 commit 裁好、縮成 128 的 png 和 `answers.csv`。
5. 第二位數數的人：任何一位**不是拍照的**組員；在 issue 貼照片請他留言數量。
6. iPhone 照片是 HEIC：手機設定「相機→格式→最相容」改拍 JPG，或 `pip install pillow-heif` 後在腳本開頭 `from pillow_heif import register_heif_opener; register_heif_opener()`。
7. 「golden 數對是不是碰巧」：看 debug 圖，**每個物體剛好一個框、沒有框住兩個或框到背景**才算真的對。
