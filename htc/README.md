# HTC Uzak Destek

HTC'nin müşteri ve şubelere uzaktan destek vermek için kullandığı program. [RustDesk](https://github.com/rustdesk/rustdesk)
tabanlıdır ve onun AGPL-3.0 lisansıyla dağıtılır; değiştirilmiş kaynak kodun tamamı bu depodadır.

RustDesk'ten farkları:

| Ne | Nerede |
|---|---|
| Uygulama adı `HTC-Destek` (arayüzde "RustDesk" geçen yerler bu adla değişir) | `libs/hbb_common/src/config.rs` (alt modül: `anatolianorhan/htc-uzak-destek-ortak`) |
| Bağlantı sunucusu ve açık anahtar derlemede verilir (`HTC_SUNUCU`, `HTC_ANAHTAR`) | aynı dosya |
| HTC simgesi ve logosu | `htc/ikon_uret.py` üretir (`res/`, `flutter/assets/`, `flutter/windows/runner/resources/`) |
| exe bilgileri (ürün adı, açıklama) | `Cargo.toml`, `flutter/windows/runner/Runner.rc`, `main.cpp` |
| Windows x64 derleme iş akışı | `.github/workflows/htc-windows.yml` |
| Android: paket adı, uygulama adı, simgeler, APK iş akışı | `flutter/android/`, `.github/workflows/htc-android.yml` |
| Sunucu kurulumu | `htc/sunucu/` |

Uygulama adı RustDesk olmadığı için program kendini "özel istemci" sayar: RustDesk'in kendi güncelleme denetimi
çalışmaz, sunucu ayarı değiştirilemez.

## 1. Sunucu

İki yol var; ikisi de aynı RustDesk Server OSS'yi çalıştırır.

### 1a. Kendi Windows bilgisayarımız (ev / iş yeri)

Gerekenler: sürekli açık bir Windows bilgisayar; sabit dış IP ya da dinamik DNS adı (ör. `destek.htcyazilim.com`);
modemde **TCP 21115, 21116, 21117** ve **UDP 21116** bu bilgisayara yönlendirilmiş olmalı.

Yönetici PowerShell'de:
```powershell
gh repo clone anatolianorhan/htc-uzak-destek
cd htc-uzak-destek
powershell -ExecutionPolicy Bypass -File htc\sunucu\kur.ps1 -Sunucu destek.htcyazilim.com
```
Betik `hbbs` / `hbbr`'yi indirip SHA-256 ile doğrular, `C:\HTCDestekSunucu` altına koyar, Windows açılışında SYSTEM
hesabıyla başlayan iki zamanlanmış görev ("HTC Destek hbbs/hbbr") kurar, güvenlik duvarında portları açar ve en sonda
`HTC_SUNUCU` / `HTC_ANAHTAR` değerlerini yazar. Durum: `-Durum`, kaldırma: `-Kaldir` (anahtar korunur).
Programlar SYSTEM yetkisiyle çalıştığı için betik önce klasörü kilitler (yalnız SYSTEM ve Yöneticiler erişir);
kilitleyemezse kurulum durur. Eski bir kurulumda klasör açıksa `-Durum` bunu "Klasör izinleri: AÇIK" diye gösterir;
betiği yeniden çalıştırmak klasörü kilitler ve programları yeniden indirir (anahtar korunur).
`C:\HTCDestekSunucu\id_ed25519` gizli anahtardır: yedekleyin.

Bant genişliği: iki taraf doğrudan bağlanamazsa görüntü bu bilgisayarın internetinden geçer (yükleme hızı).

### 1b. VPS (Linux)

Gereken: Ubuntu 22.04 / 24.04, 1 vCPU, 1 GB RAM, 20 GB disk, sabit IPv4. Trafik görüntü aktarımına göre artar;
aylık 1 TB üstü pakette sorun olmaz.

1. Alan adı: `destek.htcyazilim.com` için VPS'in IP'sine bir **A kaydı** açın.
2. VPS'te:
   ```bash
   git clone --depth 1 https://github.com/anatolianorhan/htc-uzak-destek.git
   sudo bash htc-uzak-destek/htc/sunucu/kur.sh destek.htcyazilim.com
   ```
   Betik Docker'ı ve güvenlik duvarını kurar (TCP 21115–21117, UDP 21116), sunucuyu başlatır ve en sonda
   `HTC_SUNUCU` / `HTC_ANAHTAR` değerlerini yazar. Güvenlik duvarını açmadan önce SSH'ın çalıştığı porta
   (22 dışında olsa da) izin verir.
3. VPS sağlayıcısının kendi güvenlik duvarı varsa aynı portları orada da açın.
4. `/opt/htc-destek/data/id_ed25519` gizli anahtardır: yedekleyin. Kaybolursa tüm istemcilerin yeni anahtarla
   yeniden derlenip dağıtılması gerekir.

Durum / günlük: `cd /opt/htc-destek && docker compose ps` · `docker compose logs -f`

## 2. İstemci derleme

1. GitHub → bu depo → Settings → Secrets and variables → Actions → **Variables**:
   `HTC_SUNUCU`, `HTC_ANAHTAR` (kur.sh'nin yazdığı değerler).
2. Actions → **HTC Windows** → Run workflow (etiket ör. `htc-1.0.0`). Derleme yaklaşık 1 saat sürer.
3. Sonuç Releases altında:
   - `HTC-Uzak-Destek.exe` — tam sürüm: teknisyen bununla bağlanır; müşteri bilgisayarına kurulup gözetimsiz
     erişim (sabit şifre) için de kullanılır.
   - `HTC-Destek-Musteri-qs.exe` — hızlı destek: kurulum istemez, yalnız gelen bağlantı kabul eder. Müşteri açar,
     ekrandaki ID ve şifreyi size okur.

exe'ler imzasız; Windows SmartScreen ilk açılışta uyarı verebilir ("Ek bilgi → Yine de çalıştır"). Kod imzalama
sertifikası alınırsa iş akışına imza adımı eklenir.

### Android (APK)

1. İmza anahtarı bir kez üretilir ve **hiç değişmez** (başka anahtarla imzalanan sürüm telefondaki kurulumun
   üstüne kurulamaz). Anahtar deposu (`.jks`, takma ad `htc`) ve parolası yedeklenir; depo sırlarına girilir:
   `HTC_APK_ANAHTAR` (`.jks` dosyasının base64'ü), `HTC_APK_PAROLA`.
2. Actions → **HTC Android** → Run workflow (aynı etiket, ör. `htc-1.0.0`).
3. Sonuç aynı sürüme eklenir: `HTC-Uzak-Destek.apk` (arm64 + armv7, tek dosya) — hem telefondan bilgisayara
   bağlanır hem telefonun ekranını paylaşır. Paket adı `com.htcyazilim.uzakdestek`; simgeler
   `python htc/ikon_uret.py android` ile üretilir.

Google Play'de değildir: telefonda "bilinmeyen kaynaklardan yükleme" izni istenir.

## 3. RustDesk güncellemelerini alma

```bash
git remote add ust https://github.com/rustdesk/rustdesk.git
git fetch ust master && git merge ust/master
# alt modül: htc-uzak-destek-ortak deposunda da rustdesk/hbb_common birleştirilir, sonra burada alt modül güncellenir
python htc/ikon_uret.py   # simge dosyaları birleşmede ezildiyse
```

## Lisans

AGPL-3.0 (`LICENCE`). RustDesk © Purslane Tech Pte. Ltd. Programı dağıttığımız herkes bu depodaki kaynak koda
erişebilmelidir; depo açık kalmalıdır.
