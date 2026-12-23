# golden.py：物體計數的整數版演算法（標準答案＋板上 baseline）
# 規格見 期末專題/27_介面約定_草案.md

import numpy as np

W, H = 128, 128
N = W * H
W_total = 128*128

def pack_rgb(rgb):
    """照片 → BRAM_IN 格式
    輸入 rgb：128×128×3，每格 (R, G, B)，0–255
    輸出 px ：128×128，每格 32 bit = [空｜R｜G｜B]（byte 順序待定，本人決定）
    """
    a = np.zeros((128,128),dtype=np.uint32)
    for i in range(128):
        for j in range(128):
            a[i][j]= (int(rgb[i][j][0])<<16|int(rgb[i][j][1])<<8|int(rgb[i][j][2]))
    return a

def gray(px):
    """① 灰階
    輸入 px：128×128，每格 32 bit = [空｜R｜G｜B]，拆成 4 格 byte，只用 R、G、B
    輸出 g ：128×128，(77R + 150G + 29B) >> 8，0–255
    """
    a= np.zeros((128,128),dtype=np.uint32)

    for i in range(128):
        for j in range(128):
            b=px[i][j]
            a[i][j]=((b>>16)*77+((b>>8)&0xFF)*150+(b&0xFF)*29)>>8
    return a


def window3x3(g):
    """②-0 3×3 視窗（對應 win3x3.v；給 tb_win3x3 當答案，gauss 也呼叫它）
    輸入 g：128×128，每格 0–255（gray 的輸出）
    輸出 w：128×128，每格 9 個值 = g[y−1..y+1][x−1..x+1]（直接查表，不模擬 line buffer）
    另輸出 border：128×128，最外一圈（x=0、x=127、y=0、y=127）為 1，其餘 0
    邊界位置：只保證中心格 = g[y][x] 與 border = 1；其餘 8 格填 0 佔位（硬體是殘值，tb 不比）
    內圈位置：9 格全保證，tb 全比
    回傳 (w, border)
    """
    border = np.zeros((128,128),dtype=np.uint32)
    a=np.zeros((128,128,9),dtype=np.uint32)
    for i in range(128):
        for j in range(128):
            if not (i==0 or j==0 or i==127 or j ==127):
                for x in range(3):
                    for y in range(3):
                        a[i][j][3*x+y]=g[i+x-1][j+y-1]
            else:
                a[i][j][4]=g[i][j]
                border[i][j]=1

    return a,border


def gauss(g):
    """② 高斯
    輸入 g ：128×128，每格 0–255（gray 的輸出）
    輸出 gs：128×128，每格 0–255
    9 格由 window3x3(g) 取得
    內圈：3×3 權重 [1 2 1; 2 4 2; 1 2 1]，九格加權和 >> 4（無條件捨去）
    邊界：最外一圈（x=0、x=127、y=0、y=127）不做加權，直接輸出原灰階值
    """
    a = np.zeros((128,128),dtype=np.uint32)
    w,border =window3x3(g)
    for i in range(128):
        for j in range(128):
            if border[i][j]==1 :
                a[i][j]=w[i][j][4] 
            else:
                a[i][j] = (w[i][j][0]+w[i][j][1]*2+w[i][j][2]*1+w[i][j][3]*2+w[i][j][4]*4+w[i][j][5]*2+w[i][j][6]*1+w[i][j][7]*2+w[i][j][8])>>4

    return a

def hist(gs):
    """③ 直方圖（第一趟）
    輸入 gs     ：128×128，每格 0–255（gauss 的輸出）
    輸出 h      ：256 格，h[v] = 亮度等於 v 的格數，每格最大 16384（15 bit）
         S_total：所有格的亮度總和，最大 255×16384（22 bit），邊建直方圖邊累加
    回傳 (h, S_total)
    """
    S_total=0
    h = np.zeros(256,dtype=np.uint32)
    for i in range(128):
        for j in range(128):
            h[gs[i][j]]+=1
            S_total+=gs[i][j]

    return h,S_total

def otsu(h, S_total):
    """④ Otsu
    輸入 h      ：256 格直方圖
         S_total：亮度總和
    輸出 t      ：門檻 0–255（亮度 ≤ t 算一群，> t 算另一群）
    規則：
      t 從 0 掃到 255，ω₀ += h[t]，S₀ += t × h[t]
      ω₁ = N − ω₀，S₁ = S_total − S₀
      D = ω₀S₁ − ω₁S₀；新分子 = D²，新分母 = ω₀ω₁
      新分子 × 舊分母 > 舊分子 × 新分母 才換（平手留舊的）
      ω₀ 或 ω₁ 為 0 也照常算（此時分子分母都是 0，比較結果必為 false，自然不換）
    初始值：舊分子 = 0，舊分母 = 1，t = 0
    """
    max_up = int(0)
    max_down = int(1)
    t = 0
    S0=int(0)
    W0=int(0)
    
    for i in range(256):
        S0+=i*int(h[i])
        W0+=int(h[i])
        S1 = int(S_total)-S0
        W1 = W_total - W0

        D = (W0*S1-W1*S0)
        if(D*D*max_down>max_up*W1*W0):
            max_up = D*D
            max_down = W1*W0
            t = i
        
        
    return t



def binarize(gs, t, invert=0):
    """⑤ 二值化（第二趟）
    輸入 gs    ：128×128，每格 0–255（第二趟重算的高斯值）
         t     ：門檻 0–255（otsu 的輸出）
         invert：0 = 亮物體（預設），1 = 暗物體；對應 CONFIG 暫存器 bit0
    輸出 b     ：128×128，每格 0／1
         invert=0：gs > t 為 1
         invert=1：gs ≤ t 為 1（硬體：(gs > t) XOR invert）
    """
    a = np.zeros((128,128),dtype = np.uint32)
    for i in range (128):
        for j in range(128):
            if(invert == 0):
                if(gs[i][j]>t):
                    a[i][j]=1
                else:
                    a[i][j]=0
            else:
                if(gs[i][j]<=t):
                    a[i][j]=1
                else:
                    a[i][j]=0
    return a

                

def ccl(b):
    """⑥ 連通標記（第二趟，和二值化同一趟）
    輸入 b     ：128×128，每格 0／1（binarize 的輸出）
    規則：8-連通；逐列由左到右掃，只看已掃過的 左上、上、右上、左
          自己是 0 → 編號 0
          鄰居全 0 → 開新號（從 1 起）
          否則抄鄰居裡最小的號；鄰居裡其他每個不同的號 → 由小到大各記一筆 (最小, 它)
          （一格最多 3 筆；每要記一筆都只跟 pairs 上一筆比，相同就不記）
    輸出 stats ：每個暫時編號一列 [面積, xmin, xmax, ymin, ymax]（編號 1 起）
         pairs ：等價對清單 [(小, 大), ...]，照記錄順序
         labels：128×128 暫時編號圖（除錯用，硬體不存；給 tb 逐格比對）
         ovf   ：0／1，等價對溢位旗標（對應 STATUS bit1）
    回傳 (stats, pairs, labels, ovf)
    上限：編號 4096（13 bit，數學上不會超過）、等價對 4096
    溢位：要寫第 4097 筆時不寫、ovf＝1 且維持；照樣掃完，stats／labels 照常（同硬體）
          重複的那筆本來就不寫，不算溢位
    """

    a = np.zeros((128,128),dtype=np.uint32) 
    pairs = []
    stats = []
    ovf = 0
    count = 0

    for i in range(128):
        for j in range(128):
            s = set()
            if(b[i][j]!=0):
                if(i==0):
                    if(j==0):
                        pizza = 1+1

                    else:
                        for (di,dj) in [(-1,-1),(-1,0),(0,-1)]:
                            if(a[i+di][j+dj]>0):
                                s.add(a[i+di][j+dj])   
                
                elif(i==127):
                    if(j==0):
                        for (di,dj) in [(-1,1),(-1,0)]:
                            if(a[i+di][j+dj]>0):
                                s.add(a[i+di][j+dj])                       

                    elif(j==127):
                        for (di,dj) in [(-1,-1),(-1,0),(0,-1)]:
                            if(a[i+di][j+dj]>0):
                                s.add(a[i+di][j+dj])   
                    else:
                        for (di,dj) in [(-1,-1),(-1,0),(-1,1),(0,-1)]:
                            if(a[i+di][j+dj]>0):
                                s.add(a[i+di][j+dj])                           
                else:
                    if(j==0):
                        for (di,dj) in [(-1,1),(-1,0)]:
                            if(a[i+di][j+dj]>0):
                                s.add(a[i+di][j+dj])  
                    elif(j==127):
                        for (di,dj) in [(-1,-1),(-1,0),(0,-1)]:
                            if(a[i+di][j+dj]>0):
                                s.add(a[i+di][j+dj])                       
                    
                
                    else:
                        for (di,dj) in [(-1,-1),(-1,0),(-1,1),(0,-1)]:
                            if(a[i+di][j+dj]>0):
                                s.add(a[i+di][j+dj])

                                
                if(not s):
                    count+=1
                    a[i][j]=count
                    stats.append([1,j,j,i,i])
                    
                else :
                    a[i][j] = min(s)
                    stats[min(s)-1][0] +=1
                    if(stats[min(s)-1][1]>j):
                        stats[min(s)-1][1]=j
                    if(stats[min(s)-1][2]<j):
                        stats[min(s)-1][2]=j
                    if(stats[min(s)-1][3]>i):
                        stats[min(s)-1][3]=i
                    if(stats[min(s)-1][4]<i):
                        stats[min(s)-1][4]=i                      


                    L = sorted(s)
                    for pp in range(1,len(L)):
                        if(len(pairs)==0 or pairs[-1]!=(min(s),L[pp])):
                            if(len(pairs)>=4096):
                                ovf = 1
                            else: pairs.append((min(s),L[pp]))

    return stats,pairs,a,ovf
    pass

MIN_AREA = 20

def postprocess(stats, pairs):
    """⑦ PS 後處理（板上 PS 跑這份，軟硬體共用）
    輸入 stats：每個暫時編號一列 [面積, xmin, xmax, ymin, ymax]
         pairs：等價對 [(小, 大), ...]
    步驟：
      1. 合併：並查集，小號當代表；同一組的面積相加，bbox 取 min(xmin)、max(xmax)、min(ymin)、max(ymax)
      2. 過濾：合併「之後」面積 < MIN_AREA 的丟掉
    輸出 count  ：物體數量
         objects：count 列，每列 [面積, xmin, xmax, ymin, ymax]
    回傳 (count, objects)
    """
    
    a = [row[:] for row in stats]
    
    
    p = np.zeros((len(a)+1),dtype=np.int32)
    for i in range(1,len(a)+1):
        p[i] =-1
    def find(x):
        q =x
        while(p[q]>0):
            q= p[q]
        while(p[x]>0):
            qq = p[x]
            p[x] = q
            x =qq
        return q
    def uni(aa,bb):
        if(find(aa)==find(bb)):
            return
        a=find(aa)
        b = find(bb)
        if(a<b):
            temp = p[b]
            p[b] = a
            p[a] +=temp
        else:
            temp = p[a]
            p[a] = b
            p[b] +=temp

    new_pairs=[]

    for (x,y  ) in pairs:
        if(find(x)!=find(y)):
            aaa = find(x)
            bbb = find(y)
            uni(aaa,bbb)
            if(aaa<bbb):

                a[aaa-1][0]+=a[bbb-1][0]
                if(a[aaa-1][1]>a[bbb-1][1]):
                    a[aaa-1][1]=a[bbb-1][1]
                if(a[aaa-1][2]<a[bbb-1][2]):
                    a[aaa-1][2]=a[bbb-1][2]
                if(a[aaa-1][3]>a[bbb-1][3]):
                    a[aaa-1][3]=a[bbb-1][3]
                if(a[aaa-1][4]<a[bbb-1][4]):
                    a[aaa-1][4]=a[bbb-1][4]

            else:
                a[bbb-1][0]+=a[aaa-1][0]
                if(a[bbb-1][1]>a[aaa-1][1]):
                    a[bbb-1][1]=a[aaa-1][1]
                if(a[bbb-1][2]<a[aaa-1][2]):
                    a[bbb-1][2]=a[aaa-1][2]
                if(a[bbb-1][3]>a[aaa-1][3]):
                    a[bbb-1][3]=a[aaa-1][3]
                if(a[bbb-1][4]<a[aaa-1][4]):
                    a[bbb-1][4]=a[aaa-1][4]

    for k in range(1,len(p)):
        if(p[k]<0 and a[k-1][0]>=MIN_AREA):
            new_pairs.append([a[k-1][0],a[k-1][1],a[k-1][2],a[k-1][3],a[k-1][4]])


    return len(new_pairs),new_pairs


import time
def run_all(rgb, invert=0):
    """全流程（板上 baseline 就是跑這個）
    輸入 rgb   ：128×128×3 照片
         invert：同 binarize
    流程：pack_rgb → gray → gauss → hist → otsu → binarize → ccl → postprocess
    輸出 count、objects：同 postprocess
         溢位（ccl 的 ovf＝1）：不呼叫 postprocess，回傳 count＝−1、objects＝[]（不 raise）；
         times 照樣回傳，post＝0、total＝six
         times：每站花的秒數 dict
                {'pack'（只記錄，不算進 six／total；硬體端是 PS 寫 BRAM 前做的事）,
                 'gray', 'gauss', 'hist', 'otsu', 'binarize', 'ccl', 'post',
                 'six'  （gray～ccl 前六站合計，對照 IP 運算時間）,
                 'total'（全部合計，對照硬體端到端）}
    回傳 (count, objects, times)
    """
    t0 = time.perf_counter()
    px = pack_rgb(rgb)
    t1= time.perf_counter()
    gr = gray(px)
    t2= time.perf_counter()
    gs = gauss(gr)
    t3= time.perf_counter()
    hi,S_total = hist(gs)
    t4= time.perf_counter()
    t = otsu (hi,S_total)
    t5= time.perf_counter()
    bi = binarize(gs,t,invert)
    t6= time.perf_counter()
    stats,pairs,labeled,ovf = ccl(bi)
    t7= time.perf_counter()
    if(ovf==1):
        times= {}
        times['pack'] = t1-t0
        times['gray'] = t2-t1
        times['gauss'] = t3-t2
        times['hist'] = t4-t3
        times['otsu'] = t5-t4
        times['binarize'] = t6-t5
        times['ccl'] = t7-t6
        times['post'] = 0
        times['six'] = t7-t1
        times['total'] = t7-t1

        return -1,[],times
    totalcount,obj = postprocess(stats,pairs)
    t8= time.perf_counter()


    times= {}
    times['pack'] = t1-t0
    times['gray'] = t2-t1
    times['gauss'] = t3-t2
    times['hist'] = t4-t3
    times['otsu'] = t5-t4
    times['binarize'] = t6-t5
    times['ccl'] = t7-t6
    times['post'] = t8-t7
    times['six'] = t7-t1
    times['total'] = t8-t1

    return totalcount,obj,times


