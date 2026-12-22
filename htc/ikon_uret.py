"""HTC Uzak Destek simge ve logolarını üretir (htc_icon.svg'deki geometriyle).

Çalıştırma (depo kökünde):  python htc/ikon_uret.py   (yalnız Android simgeleri: ... android)
Gerekenler: Pillow, numpy. Yazı tipi olarak Windows'taki Segoe UI kullanılır.
Üretilen dosyalar RustDesk'in ikon / logo dosyalarının yerine yazılır.
"""
import math
import os
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFont

KOK = Path(__file__).resolve().parent.parent
S = 2048  # çizim çözünürlüğü (512'lik SVG'nin 4 katı)
K = S / 512


def renk(h):
    h = h.lstrip("#")
    return np.array([int(h[i:i + 2], 16) for i in (0, 2, 4)], dtype=np.float64)


def gradyan(t, c1, c2):
    t = np.clip(t, 0, 1)[..., None]
    return c1 * (1 - t) + c2 * t


def katman(rgb, maske):
    """rgb: HxWx3, maske: HxW (0..1) → RGBA görüntü."""
    a = np.clip(maske, 0, 1) * 255
    dizi = np.dstack([rgb, a]).astype(np.uint8)
    return Image.fromarray(dizi, "RGBA")


def poligon_maskesi(noktalar):
    m = Image.new("L", (S, S), 0)
    ImageDraw.Draw(m).polygon([(x, y) for x, y in noktalar], fill=255)
    return np.asarray(m, dtype=np.float64) / 255


def _isaret_kutusu():
    # İşaretin grup koordinatlarındaki sınırları (şeritler -40 derece dönük)
    xs, ys = [0, 52], [0, 36]
    ca, sa = math.cos(math.radians(-40)), math.sin(math.radians(-40))
    for x, cx in [(16, 22), (34, 40), (52, 58)]:
        for px in (x, x + 12):
            for py in (7, 69):
                xs.append(cx + (px - cx) * ca - (py - 38) * sa)
                ys.append(38 + (px - cx) * sa + (py - 38) * ca)
    return min(xs), min(ys), max(xs), max(ys)


# SVG'de işaret sol üste yakın; simgede ortalanır ve büyütülür (genişliğin ~%62'si).
_KX0, _KY0, _KX1, _KY1 = _isaret_kutusu()
_OLCEK = 512 * 0.62 / max(_KX1 - _KX0, _KY1 - _KY0)
_DX = 256 - _OLCEK * (_KX0 + _KX1) / 2
_DY = 256 - _OLCEK * (_KY0 + _KY1) / 2


def grup(x, y):
    return ((_DX + _OLCEK * x) * K, (_DY + _OLCEK * y) * K)


def grup_ters(px, py):
    return ((px / K - _DX) / _OLCEK, (py / K - _DY) / _OLCEK)


def yuvarlak_dikdortgen(x, y, w, h, r, aci, cx, cy, adim=24):
    pts = []
    merkezler = [(x + w - r, y + r, -90), (x + w - r, y + h - r, 0), (x + r, y + h - r, 90), (x + r, y + r, 180)]
    for mx, my, bas in merkezler:
        for i in range(adim + 1):
            a = math.radians(bas + 90 * i / adim)
            pts.append((mx + r * math.cos(a), my + r * math.sin(a)))
    ca, sa = math.cos(math.radians(aci)), math.sin(math.radians(aci))
    don = [(cx + (px - cx) * ca - (py - cy) * sa, cy + (px - cx) * sa + (py - cy) * ca) for px, py in pts]
    return [grup(px, py) for px, py in don]


def isaret(arka_plan=True):
    yy, xx = np.mgrid[0:S, 0:S].astype(np.float64)
    tuval = Image.new("RGBA", (S, S), (0, 0, 0, 0))

    if arka_plan:
        m = Image.new("L", (S, S), 0)
        ImageDraw.Draw(m).rounded_rectangle([0, 0, S - 1, S - 1], radius=100 * K, fill=255)
        t = (xx + yy) / (2 * S)
        tuval.alpha_composite(katman(gradyan(t, renk("#1a1a3e"), renk("#12122e")),
                                     np.asarray(m, dtype=np.float64) / 255))

    # Yeşil-mavi kanat: M0,28 Q0,0 28,0 L52,0 L26,36 Z
    egri = []
    for i in range(33):
        t = i / 32
        bx = (1 - t) ** 2 * 0 + 2 * (1 - t) * t * 0 + t * t * 28
        by = (1 - t) ** 2 * 28 + 2 * (1 - t) * t * 0 + t * t * 0
        egri.append((bx, by))
    egri += [(52, 0), (26, 36)]
    maske = poligon_maskesi([grup(x, y) for x, y in egri])
    x0, y0 = grup(0, 0)
    x1, y1 = grup(52, 36)
    t = ((xx - x0) / (x1 - x0) + (yy - y0) / (y1 - y0)) / 2
    tuval.alpha_composite(katman(gradyan(t, renk("#3de8c0"), renk("#3da8ff")), maske))

    # Üç şerit (rect 12x62, rx 6, -40 derece)
    for x, cx, c1, c2 in [(16, 22, "#ff4d6d", "#c940e0"), (34, 40, "#ff7a3d", "#ff4d6d"),
                          (52, 58, "#ff4d6d", "#c940e0")]:
        maske = poligon_maskesi(yuvarlak_dikdortgen(x, 7, 12, 62, 6, -40, cx, 38))
        # Gradyan şeridin kendi (dönmemiş) kutusunda köşeden köşeye: yerel koordinata geri döndür
        ca, sa = math.cos(math.radians(40)), math.sin(math.radians(40))
        gx, gy = grup_ters(xx, yy)
        lx = cx + (gx - cx) * ca - (gy - 38) * sa
        ly = 38 + (gx - cx) * sa + (gy - 38) * ca
        t = ((lx - x) / 12 + (ly - 7) / 62) / 2
        tuval.alpha_composite(katman(gradyan(t, renk(c1), renk(c2)), maske))
    return tuval


def kucult(im, boyut):
    return im.resize((boyut, boyut), Image.LANCZOS)


def logo(ikon, yazi_rengi, dosya):
    # Ana sayfa logosu: en fazla 300x60 gösterilir; 2 kat çözünürlükte üretilir.
    W, H = 600, 120
    im = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    im.alpha_composite(kucult(ikon, 104), (4, 8))
    kalin = ImageFont.truetype("C:/Windows/Fonts/segoeuib.ttf", 54)
    ince = ImageFont.truetype("C:/Windows/Fonts/segoeuisl.ttf", 54)
    d = ImageDraw.Draw(im)
    d.text((128, 58), "HTC", font=kalin, fill=yazi_rengi, anchor="lm")
    gen = d.textlength("HTC ", font=kalin)
    d.text((128 + gen, 58), "Uzak Destek", font=ince, fill=yazi_rengi, anchor="lm")
    im.save(dosya)


ANDROID_YOGUNLUK = [("mdpi", 1), ("hdpi", 1.5), ("xhdpi", 2), ("xxhdpi", 3), ("xxxhdpi", 4)]


def android():
    """Android başlatıcı simgeleri (flutter/android/app/src/main/res/mipmap-*)."""
    ikon = isaret(arka_plan=True)
    isaret_yalniz = isaret(arka_plan=False)
    for ad, k in ANDROID_YOGUNLUK:
        klasor = f"flutter/android/app/src/main/res/mipmap-{ad}"
        b = int(48 * k)
        kucult(ikon, b).save(f"{klasor}/ic_launcher.png")
        kucult(ikon, b).save(f"{klasor}/ic_launcher_round.png")
        # Uyarlanabilir simge ön yüzü (108 dp): işaret güvenli bölgede (66 dp) kalsın diye küçültülür;
        # zemin rengi values/ic_launcher_background.xml'de.
        on = int(108 * k)
        tuval = Image.new("RGBA", (on, on), (0, 0, 0, 0))
        ic = kucult(isaret_yalniz, int(on * 0.88))
        tuval.alpha_composite(ic, ((on - ic.width) // 2, (on - ic.height) // 2))
        tuval.save(f"{klasor}/ic_launcher_foreground.png")
        # Bildirim simgesi: yalnız beyaz siluet (Android rengi kendisi verir).
        d = int(24 * k)
        alfa = kucult(isaret_yalniz, d).getchannel("A")
        Image.merge("LA", (Image.new("L", (d, d), 255), alfa)).save(f"{klasor}/ic_stat_logo.png")
    print("Android simgeleri yazıldı.")


def main():
    os.chdir(KOK)
    ikon = isaret(arka_plan=True)
    ikon_1024 = kucult(ikon, 1024)

    ikon_1024.save("res/icon.png")
    ikon_1024.save("res/mac-icon.png")
    for boyut, ad in [(32, "res/32x32.png"), (64, "res/64x64.png"), (128, "res/128x128.png"),
                      (256, "res/128x128@2x.png")]:
        kucult(ikon, boyut).save(ad)
    ico_boyutlari = [(16, 16), (20, 20), (24, 24), (32, 32), (40, 40), (48, 48), (64, 64), (96, 96),
                     (128, 128), (256, 256)]
    kucult(ikon, 256).save("res/icon.ico", sizes=ico_boyutlari)
    kucult(ikon, 256).save("flutter/windows/runner/resources/app_icon.ico", sizes=ico_boyutlari)
    kucult(ikon, 64).save("res/tray-icon.ico", sizes=[(32, 32)])

    # Flutter arayüzü: assets/icon.png varsa icon.svg yerine onu kullanır.
    kucult(ikon, 256).save("flutter/assets/icon.png")
    logo(ikon, (26, 26, 62, 255), "flutter/assets/logo.png")
    logo(ikon, (26, 26, 62, 255), "flutter/assets/logo_light.png")
    logo(ikon, (255, 255, 255, 255), "flutter/assets/logo_dark.png")
    android()
    print("Simgeler ve logolar yazıldı.")


if __name__ == "__main__":
    import sys
    if sys.argv[1:] == ["android"]:
        os.chdir(KOK)
        android()
    else:
        main()
