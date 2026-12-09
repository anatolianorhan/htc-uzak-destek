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

Write-Host "==> Programlar ($SURUM)"
New-Item -ItemType Directory -Force -Path $Klasor | Out-Null
$hbbs = Join-Path $Klasor 'hbbs.exe'
$hbbr = Join-Path $Klasor 'hbbr.exe'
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
