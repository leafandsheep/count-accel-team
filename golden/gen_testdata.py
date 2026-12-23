# gen_testdata.py：用 golden 產生每一站 tb 的 in／out .hex（run.sh 第一步）
# 規格見 期末專題/27_介面約定_草案.md 第七節
#
# 角色：只「呼叫」golden.py 的各站函式，不重寫演算法；完全不碰 Icarus
# 每一站：存 站名_in.hex → 呼叫該站 golden → 存 站名_out.hex → 結果（Python 陣列）直接交給下一站
# hex 只是寫給 Verilog 的副本；Python 這條鏈在記憶體裡串，不讀 hex

import numpy as np
from PIL import Image

def write_hex(path, arr, digits):
    """寫 hex
    輸入 path  ：要寫出的檔案路徑
         arr   ：要寫的值（例如 128×128 → 攤平成 16384 個）
         digits：每個值固定幾位 hex（給 $readmemh；各站位數待定）
    輸出 一個 .hex 檔，一行一個值
    """

    flaaat = np.asarray(arr).flatten()
    if(not(np.issubdtype(flaaat.dtype, np.integer))):
        raise TypeError("跑進小數啦")
    
    with open(path,"w") as f:   
        for v in flaaat:
            out_number = f"{v:0{digits}X}"
            f.write(out_number)
            f.write("\n")



def load_image(path):
    """讀圖（給 coins 用）
    輸入 path：照片檔路徑
    輸出 rgb ：128×128×3，每格 (R, G, B)，0–255（讀檔後縮成 128×128）
    """
    f = Image.open(path)
    f = f.resize((128,128))
    f=f.convert("RGB")
    f=np.asarray(f)
    return f

    

import os
Here = os.path.dirname(os.path.abspath(__file__))
def make_images():
    """畫圖＋讀圖，湊齊 5 張測試圖
    輸入 無
    輸出 dict：圖名 → rgb（128×128×3）
         black ：全黑（測 Otsu 單一亮度 → t=0，預期數量 0）
         edge  ：物體碰邊（測高斯邊界規則 A、CCL 在 x=0／x=127 的鄰居）；左右各一塊，預期數量 2
         ushape：U 形（測等價對與合併，預期數量 1）
         dots  ：2×2 小點、間距 4，共 1024 點（測 CCL 號碼位寬：開 1024 號、0 筆 pair）；模糊後面積太小全被濾掉，預期數量 0
         coins ：真實照片 images/coins.png，由 load_image 讀入（端到端；黑底 10 枚，invert=0，預期數量 10）
    """
    img1 = np.zeros((128,128,3),dtype=np.uint8)
    img2 = np.zeros((128,128,3),dtype=np.uint8)
    img3 = np.zeros((128,128,3),dtype=np.uint8)
    img4 = np.zeros((128,128,3),dtype=np.uint8)

    img2[10:21,121:128] = 255
    img2[11:22,0:18] = 255

    img3[10:80,10:50] = 255
    img3[70:120,40:100] = 255
    img3[20:90,90:127] = 255

    for i in range(0,128,4):
        for j in range(0,128,4):
            img4[i:i+2,j:j+2] = 255

    img5 = load_image(os.path.join(Here,"images","coins.png"))

    return {'black':img1,'edge':img2,'ushape': img3,'dots':img4, 'coins':img5}


    


def gen_one(name, rgb):
    """一張圖跑完全部站
    輸入 name：圖名（決定子資料夾）
         rgb ：128×128×3
    輸出 tb/data/<name>/ 下每一站的 站名_in.hex、站名_out.hex
    順序：pack_rgb → gray → window3x3 → gauss → hist → otsu → binarize → ccl
    待定：多輸出站的檔名（hist 的 h／S_total、ccl 的 stats／pairs／labels）、win3x3 的檔案格式
    """
    pass


def main():
    """迴圈：清單裡有幾張就跑幾張
    輸入 （命令列，可選）圖名
         不給 → 清單 = make_images() 的全部 5 張
         給   → 清單 = 只有那一張（其他子資料夾不動，舊 hex 保留）
    對清單裡每一張呼叫 gen_one
    """
    pass
