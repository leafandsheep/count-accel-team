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
        out.append((int(x0) << 24) | (int(x1) << 16) |
                   (int(y0) << 8) | int(y1))

    for s, b in pairs:
        out.append((int(s) << 16) | int(b))

    w(os.path.join(d, "ip_in.hex"), px.flatten(), 8)
    w(os.path.join(d, "ip_out.hex"), out, 8)
    w(os.path.join(d, "ip_cfg.hex"), [invert, len(out), ovf], 8)

    print(name, "n_lab=%d n_pair=%d t=%d words=%d ovf=%d" %
          (len(stats), len(pairs), t, len(out), ovf))


if __name__ == "__main__":
    imgs = make_images()
    todo = {k: (v, 0) for k, v in imgs.items()}
    todo["coins_inv"] = (255 - imgs["coins"], 1)

    names = sys.argv[1:] or list(todo)

    for n in names:
        if n not in todo:
            print("沒有這張圖：", n, "可用：", list(todo))
            sys.exit(1)

        gen_ip(n, *todo[n])