# gen_testdata.py：用 golden 產生每一站 tb 的 in／out .hex（run.sh 第一步）
#
# 角色：只「呼叫」golden.py 的各站函式，不重寫演算法；完全不碰 Icarus
# 每一站：存 站名_in.hex → 呼叫該站 golden → 存 站名_out.hex → 結果（Python 陣列）直接交給下一站
# hex 只是寫給 Verilog 的副本；Python 這條鏈在記憶體裡串，不讀 hex

import numpy as np
from PIL import Image
import sys

def write_hex(path, arr, digits):
    """寫 hex
    輸入 path  ：要寫出的檔案路徑
         arr   ：要寫的值（例如 128×128 → 攤平成 16384 個）
         digits：每個值固定幾位 hex（給 $readmemh；各站位數待定）
    輸出 一個 .hex 檔，一行一個值
    """

    flaaat = np.asarray(arr).flatten()
    if(flaaat.dtype != object and not(np.issubdtype(flaaat.dtype, np.integer))):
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


    
from golden import pack_rgb,gray,window3x3,gauss,hist,otsu,binarize,ccl

def gen_one(name, rgb,invert=0):
    """一張圖跑完全部站
    輸入 name：圖名（決定子資料夾）
         rgb ：128×128×3
    輸出 tb/data/<name>/ 下每一站的 站名_in.hex、站名_out.hex
    順序：pack_rgb → gray → window3x3 → gauss → hist → otsu → binarize → ccl
    待定：多輸出站的檔名（hist 的 h／S_total、ccl 的 stats／pairs／labels）、win3x3 的檔案格式
    """
    d = os.path.join(Here,'..','tb','data',name)
    os.makedirs(d,exist_ok= True)


    px = pack_rgb(rgb)
    write_hex(os.path.join(d,"gray_in.hex"),px,8)
    gr = gray(px)
    write_hex(os.path.join(d,'gray_out.hex'),gr,2)

    write_hex(os.path.join(d,'gauss_in.hex'),gr,2)
    write_hex(os.path.join(d,'win3x3_in.hex'),gr,2)
    win33, border = window3x3(gr)

    w_pack = np.zeros((128,128), dtype=object)
    for y in range(128):
        for x in range(128):
            v = 0
            for k in range(9):
                v = (v << 8) | int(win33[y][x][k])
            w_pack[y][x] = v
    write_hex(os.path.join(d,'win3x3_out.hex'), w_pack, 18)
    write_hex(os.path.join(d,'win3x3_out_border.hex'),border,1)

    
    gau = gauss(gr)
    write_hex(os.path.join(d,'gauss_out.hex'),gau,2)
    write_hex(os.path.join(d,'hist_in.hex'),gau,2)

    h,Stotal = hist(gau)
    write_hex(os.path.join(d,'hist_out.hex'),h,4)
    write_hex(os.path.join(d,'hist_out_S.hex'),Stotal,6)

    write_hex(os.path.join(d,'otsu_in.hex'),h,4)
    write_hex(os.path.join(d,'otsu_in_S.hex'),Stotal,6)
    t =  otsu(h,Stotal)
    write_hex(os.path.join(d,'otsu_out.hex'),t,2)

    write_hex(os.path.join(d,'binarize_in.hex'),gau,2)
    write_hex(os.path.join(d,'binarize_in_t.hex'),t,2)
    write_hex(os.path.join(d,'binarize_in_inv.hex'),invert,1)
    bi = binarize(gau,t,invert )
    write_hex(os.path.join(d,'binarize_out.hex'),bi,1)
    write_hex(os.path.join(d,'ccl_in.hex'),bi,1)
    stats,pairs,labeled,ovf  = ccl(bi)


    st_pack = [(int(a)<<28) | (int(xmn)<<21) | (int(xmx)<<14) | (int(ymn)<<7) | int(ymx)
        for a, xmn, xmx, ymn, ymx in stats]
    write_hex(os.path.join(d,'ccl_out_stats.hex'), np.array(st_pack, dtype=object), 11)

    pr_pack = [(int(s)<<13) | int(b) for s, b in pairs]
    write_hex(os.path.join(d,'ccl_out_pairs.hex'), np.array(pr_pack, dtype=object), 7)

    write_hex(os.path.join(d,'ccl_out_labels.hex'),labeled,4)
    write_hex(os.path.join(d,'ccl_out_ovf.hex'),ovf,1)
    write_hex(os.path.join(d,'ccl_out_cnt.hex'),[len(stats),len(pairs)],4)

    write_hex(os.path.join(d,'ip_in.hex'), px, 8)
    ip_out = [len(stats), len(pairs), int(t), 0]
    for a, xmn, xmx, ymn, ymx in stats:
        ip_out.append(int(a))
        ip_out.append((int(xmn)<<24) | (int(xmx)<<16) | (int(ymn)<<8) | int(ymx))
    for s, b in pairs:
        ip_out.append((int(s)<<16) | int(b))
    write_hex(os.path.join(d,'ip_out.hex'), np.array(ip_out, dtype=object), 8)

    write_hex(os.path.join(d,'ip_cfg.hex'), [invert, len(ip_out), ovf], 8)
    
    
def main():
    imgs = make_images()
    imgs['coins_inv'] = 255 - imgs['coins']
    inv = {'coins_inv': 1}              # 只有 coins_inv 用 invert=1，其他都是 0

    if len(sys.argv) == 1:
        names = list(imgs.keys())       # 沒給參數 → 6 張全做
    else:
        names = sys.argv[1:]            # 有給 → 只做給的那幾張

    bad = [n for n in names if n not in imgs]
    if bad:
        print("不存在的圖名:", bad)
        print("可用的圖名:", list(imgs.keys()))
        sys.exit(1)

    for n in names:
        gen_one(n, imgs[n], inv.get(n, 0))
        print(n, "done")



if __name__ == "__main__":
    main()
