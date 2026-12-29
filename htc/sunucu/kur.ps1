# HTC Uzak Destek sunucusunu bir Windows bilgisayara kurar (RustDesk Server OSS 1.1.16: hbbs + hbbr).
#
# Yönetici PowerShell'de (depo kökünde):
#   powershell -ExecutionPolicy Bypass -File htc\sunucu\kur.ps1 -Sunucu destek.htcyazilim.com
#   powershell -ExecutionPolicy Bypass -File htc\sunucu\kur.ps1 -Durum
#   powershell -ExecutionPolicy Bypass -File htc\sunucu\kur.ps1 -Kaldir      (anahtar ve klasör korunur)
#
# -Sunucu: istemcilerin internetten ulaştığı ad ya da sabit dış IP (görüntü aktarıcısı hbbr bu adla duyurulur).
# Tekrar çalıştırılabilir; var olan anahtarı (id_ed25519) korur. Sunucular Windows açılışında SYSTEM hesabıyla
# zamanlanmış görev olarak başlar, kapanırlarsa dakikada bir yeniden denenir.
# Programlar SYSTEM yetkisiyle çalıştığı için klasör önce kilitlenir: yalnız SYSTEM ve Yöneticiler erişir.
# Klasör kilitlenemezse kurulum durur (görev kaydedilmez).
# Modemde şu portlar bu bilgisayara yönlendirilmelidir: TCP 21115, 21116, 21117 ve UDP 21116.
[CmdletBinding(DefaultParameterSetName = 'Kur')]
param(
  [Parameter(ParameterSetName = 'Kur', Mandatory = $true)][string]$Sunucu,
  [string]$Klasor = 'C:\HTCDestekSunucu',
  [Parameter(ParameterSetName = 'Durum')][switch]$Durum,
  [Parameter(ParameterSetName = 'Kaldir')][switch]$Kaldir
)
$ErrorActionPreference = 'Stop'

$SURUM = '1.1.16'
$ADRES = "https://github.com/rustdesk/rustdesk-server/releases/download/$SURUM/rustdesk-server-windows-x86_64-unsigned.zip"
$SHA256 = 'B865A3A62FC8755B45480C508F1C4871C3338590408DDA8C58C7E9C373B7ADB0'
$GOREVLER = @('HTC Destek hbbs', 'HTC Destek hbbr')

function Yonetici-Mi {
  $p = New-Object Security.Principal.WindowsPrincipal([Security.Principal.WindowsIdentity]::GetCurrent())
  return $p.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
}

# hbbs / hbbr bu klasörden SYSTEM yetkisiyle çalışır. Klasöre sıradan bir kullanıcı yazabilirse hbbs.exe'yi
# değiştirerek (ya da yanına DLL koyarak) SYSTEM yetkisi alır. C:\ altında açılan klasör varsayılan olarak
# "Authenticated Users: değiştir" iznini miras alır; bu yüzden klasör yalnız SYSTEM ve Yöneticiler'e bırakılır.
# Hesap adı yerine SID kullanılır: grup adları Windows'un diline göre değişir.
$SID_SYSTEM = 'S-1-5-18'
$SID_YONETICILER = 'S-1-5-32-544'

function Kilit-Sorunlari([string]$Yol) {
  # $Yol ve altındaki her şeyde, sahibi ya da izin verilen hesabı SYSTEM / Yöneticiler OLMAYAN kayıtları döner.
  $sidTipi = [Security.Principal.SecurityIdentifier]
  $guvenilir = @($SID_SYSTEM, $SID_YONETICILER)
  $sorunlar = @()
  $ogeler = @(Get-Item -LiteralPath $Yol -Force) + @(Get-ChildItem -LiteralPath $Yol -Recurse -Force)
  foreach ($o in $ogeler) {
    $acl = Get-Acl -LiteralPath $o.FullName
    $sahip = $acl.GetOwner($sidTipi).Value
    if ($guvenilir -notcontains $sahip) { $sorunlar += "$($o.FullName): sahibi $sahip" }
    foreach ($k in $acl.GetAccessRules($true, $true, $sidTipi)) {
      if ($k.AccessControlType -eq 'Allow' -and $guvenilir -notcontains $k.IdentityReference.Value) {
        $sorunlar += "$($o.FullName): $($k.IdentityReference.Value) erişebiliyor"
      }
    }
  }
  return $sorunlar
}

function Icacls-Calistir {
  & icacls @args | Out-Null
  if ($LASTEXITCODE -ne 0) { throw "icacls başarısız oldu (kod $LASTEXITCODE): icacls $($args -join ' ')" }
}

function Klasoru-Kilitle {
  # Sahiplik: klasörü ya da içindeki bir dosyayı sıradan bir kullanıcı açmışsa, sahibi olarak izinleri geri alabilir.
  Icacls-Calistir $Klasor /setowner "*$SID_YONETICILER" /T /Q
  # Miras kapatılır; klasöre yalnız SYSTEM ve Yöneticiler tam yetkiyle yazılır (alt klasör ve dosyalara geçer).
  Icacls-Calistir $Klasor /inheritance:r /grant:r "*${SID_SYSTEM}:(OI)(CI)F" "*${SID_YONETICILER}:(OI)(CI)F" /Q
  # Klasörün üzerinde başka hesaplara elle verilmiş izin kaldıysa kaldırılır.
  $sidTipi = [Security.Principal.SecurityIdentifier]
  $digerleri = @((Get-Acl -LiteralPath $Klasor).GetAccessRules($true, $false, $sidTipi) |
    ForEach-Object { $_.IdentityReference.Value } |
    Where-Object { @($SID_SYSTEM, $SID_YONETICILER) -notcontains $_ } | Select-Object -Unique)
  foreach ($sid in $digerleri) { Icacls-Calistir $Klasor /remove "*$sid" /Q }
  # İçindekiler kendi özel izinlerini bırakır, klasörün izinlerini miras alır.
  if (Get-ChildItem -LiteralPath $Klasor -Force) { Icacls-Calistir (Join-Path $Klasor '*') /reset /T /Q }

  $sorunlar = @(Kilit-Sorunlari $Klasor)
  if ($sorunlar.Count -gt 0) {
    throw ("Klasör kilitlenemedi: $Klasor yalnız SYSTEM ve Yöneticiler'e bırakılamadı. Kurulum durduruldu; " +
      "programlar bu klasörden SYSTEM yetkisiyle çalıştırılmaz.`n  " + (($sorunlar | Select-Object -First 10) -join "`n  "))
  }
}

function Durum-Yaz {
  foreach ($g in $GOREVLER) {
    $t = Get-ScheduledTask -TaskName $g -ErrorAction SilentlyContinue
    if ($t) { "{0,-18} {1}" -f $g, $t.State } else { "{0,-18} kurulu değil" -f $g }
  }
  $tcp = Get-NetTCPConnection -State Listen -LocalPort 21115, 21116, 21117 -ErrorAction SilentlyContinue |
    Select-Object -ExpandProperty LocalPort -Unique
  $udp = Get-NetUDPEndpoint -LocalPort 21116 -ErrorAction SilentlyContinue
  "Dinlenen TCP portları: " + (($tcp | Sort-Object) -join ', ')
  "UDP 21116: " + $(if ($udp) { 'dinleniyor' } else { 'YOK' })
  if (Test-Path -LiteralPath $Klasor -PathType Container) {
    $kilit = @(Kilit-Sorunlari $Klasor)
    "Klasör izinleri: " + $(if ($kilit.Count -eq 0) { 'yalnız SYSTEM ve Yöneticiler (tamam)' }
      else { "AÇIK - başkaları da erişebiliyor ($($kilit.Count) kayıt). kur.ps1 -Sunucu ... ile yeniden kurun." })
  }
  $pub = Join-Path $Klasor 'id_ed25519.pub'
  if (Test-Path $pub) { "HTC_ANAHTAR = " + (Get-Content $pub -Raw).Trim() }
}

if (-not (Yonetici-Mi)) { throw 'Yönetici olarak çalıştırın (PowerShell → Yönetici olarak çalıştır).' }

if ($Durum) { Durum-Yaz; return }

if ($Kaldir) {
  foreach ($g in $GOREVLER) {
    Stop-ScheduledTask -TaskName $g -ErrorAction SilentlyContinue
    Unregister-ScheduledTask -TaskName $g -Confirm:$false -ErrorAction SilentlyContinue
  }
  Get-Process hbbs, hbbr -ErrorAction SilentlyContinue | Stop-Process -Force
  Get-NetFirewallRule -DisplayName 'HTC Destek *' -ErrorAction SilentlyContinue | Remove-NetFirewallRule
  "Kaldırıldı. Anahtar ve programlar $Klasor içinde duruyor (yedekleyip elle silebilirsiniz)."
  return
}

Write-Host "==> Klasör izinleri ($Klasor)"
$hbbs = Join-Path $Klasor 'hbbs.exe'
$hbbr = Join-Path $Klasor 'hbbr.exe'
# Klasör bu çalıştırmadan önce de kilitli miydi? Değilse içindeki programlara güvenilmez.
$guvenliydi = (Test-Path -LiteralPath $Klasor -PathType Container) -and (@(Kilit-Sorunlari $Klasor).Count -eq 0)
New-Item -ItemType Directory -Force -Path $Klasor | Out-Null
Klasoru-Kilitle
if (-not $guvenliydi) {
  # Klasör şimdiye dek başkalarının yazabildiği bir yerdi: içindeki hbbs.exe / hbbr.exe değiştirilmiş olabilir.
  # Silinir; aşağıda yeniden indirilip SHA-256 ile doğrulanır. (Anahtar ve veritabanına dokunulmaz.)
  foreach ($g in $GOREVLER) { Stop-ScheduledTask -TaskName $g -ErrorAction SilentlyContinue }
  for ($i = 0; $i -lt 10 -and ((Test-Path $hbbs) -or (Test-Path $hbbr)); $i++) {
    Get-Process hbbs, hbbr -ErrorAction SilentlyContinue | Stop-Process -Force
    Remove-Item -LiteralPath $hbbs, $hbbr -Force -ErrorAction SilentlyContinue
    if ((Test-Path $hbbs) -or (Test-Path $hbbr)) { Start-Sleep -Seconds 1 }
  }
  if ((Test-Path $hbbs) -or (Test-Path $hbbr)) {
    throw "Eski hbbs.exe / hbbr.exe silinemedi. Bu dosyalara güvenilmez; elle silip betiği yeniden çalıştırın: $hbbs, $hbbr"
  }
}
# hbbs.exe / hbbr.exe'nin yanına bırakılmış başka bir program ya da DLL'i SYSTEM yükleyebilir; elle bakılmadan devam edilmez.
$kok = (Get-Item -LiteralPath $Klasor -Force).FullName.TrimEnd('\')
$beklenmeyen = @(Get-ChildItem -LiteralPath $Klasor -Recurse -Force -File | Where-Object {
    @('.exe', '.dll') -contains $_.Extension.ToLower() -and
    -not ($_.DirectoryName.TrimEnd('\') -eq $kok -and @('hbbs.exe', 'hbbr.exe') -contains $_.Name) })
if ($beklenmeyen.Count -gt 0) {
  throw ("$Klasor içinde beklenmeyen program dosyaları var. İnceleyip silin, sonra betiği yeniden çalıştırın:`n  " +
    (($beklenmeyen | ForEach-Object { $_.FullName }) -join "`n  "))
}

Write-Host "==> Programlar ($SURUM)"
if (-not (Test-Path $hbbs) -or -not (Test-Path $hbbr)) {
  $zip = Join-Path $env:TEMP "rustdesk-server-$SURUM.zip"
  [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
  Invoke-WebRequest -Uri $ADRES -OutFile $zip -UseBasicParsing
  if ((Get-FileHash $zip -Algorithm SHA256).Hash -ne $SHA256) { Remove-Item $zip; throw 'İndirilen dosyanın SHA-256 özeti tutmuyor.' }
  $acik = Join-Path $env:TEMP "rustdesk-server-$SURUM"
  if (Test-Path $acik) { Remove-Item $acik -Recurse -Force }
  Expand-Archive -Path $zip -DestinationPath $acik
  Get-Process hbbs, hbbr -ErrorAction SilentlyContinue | Stop-Process -Force
  Copy-Item (Join-Path $acik 'x86_64\hbbs.exe'), (Join-Path $acik 'x86_64\hbbr.exe') -Destination $Klasor -Force
  Remove-Item $zip, $acik -Recurse -Force
}

Write-Host '==> Güvenlik duvarı'
Get-NetFirewallRule -DisplayName 'HTC Destek *' -ErrorAction SilentlyContinue | Remove-NetFirewallRule
New-NetFirewallRule -DisplayName 'HTC Destek TCP' -Direction Inbound -Action Allow -Protocol TCP -LocalPort 21115-21117 | Out-Null
New-NetFirewallRule -DisplayName 'HTC Destek UDP' -Direction Inbound -Action Allow -Protocol UDP -LocalPort 21116 | Out-Null

Write-Host '==> Açılışta başlayan görevler'
$ayar = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -StartWhenAvailable `
  -RestartCount 9999 -RestartInterval (New-TimeSpan -Minutes 1) -ExecutionTimeLimit ([TimeSpan]::Zero)
$kim = New-ScheduledTaskPrincipal -UserId 'SYSTEM' -LogonType ServiceAccount -RunLevel Highest
$tetik = New-ScheduledTaskTrigger -AtStartup
$tanimlar = @(
  @{ Ad = 'HTC Destek hbbr'; Exe = $hbbr; Arg = '' },
  @{ Ad = 'HTC Destek hbbs'; Exe = $hbbs; Arg = "-r ${Sunucu}:21117" }
)
foreach ($t in $tanimlar) {
  Stop-ScheduledTask -TaskName $t.Ad -ErrorAction SilentlyContinue
  $eylem = if ($t.Arg) { New-ScheduledTaskAction -Execute $t.Exe -Argument $t.Arg -WorkingDirectory $Klasor }
           else { New-ScheduledTaskAction -Execute $t.Exe -WorkingDirectory $Klasor }
  Register-ScheduledTask -TaskName $t.Ad -Action $eylem -Trigger $tetik -Principal $kim -Settings $ayar -Force | Out-Null
}
Get-Process hbbs, hbbr -ErrorAction SilentlyContinue | Stop-Process -Force
# Anahtarı hbbs üretir; hbbr aynı klasördeki anahtarı okur. Bu yüzden önce hbbs.
Start-ScheduledTask -TaskName 'HTC Destek hbbs'
$pub = Join-Path $Klasor 'id_ed25519.pub'
for ($i = 0; $i -lt 30 -and -not (Test-Path $pub); $i++) { Start-Sleep -Seconds 1 }
if (-not (Test-Path $pub)) { throw "Anahtar üretilmedi ($pub). Görev Zamanlayıcı'da 'HTC Destek hbbs' görevine bakın." }
Start-ScheduledTask -TaskName 'HTC Destek hbbr'

# Gizli anahtarı yalnız SYSTEM ve Yöneticiler okuyabilsin
icacls (Join-Path $Klasor 'id_ed25519') /inheritance:r /grant:r 'SYSTEM:F' 'Administrators:F' | Out-Null

Start-Sleep -Seconds 3
Write-Host ''
Durum-Yaz
Write-Host ''
Write-Host 'GitHub → anatolianorhan/htc-uzak-destek → Settings → Secrets and variables → Actions → Variables:'
Write-Host "  HTC_SUNUCU  = $Sunucu"
Write-Host ("  HTC_ANAHTAR = " + (Get-Content $pub -Raw).Trim())
Write-Host ''
Write-Host "ÖNEMLİ: $Klasor\id_ed25519 gizli anahtardır; yedekleyin (kaybolursa bütün istemciler yeniden derlenir)."
Write-Host 'Modemde TCP 21115-21117 ve UDP 21116 bu bilgisayara yönlendirilmiş olmalı.'
