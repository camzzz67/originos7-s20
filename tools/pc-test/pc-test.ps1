# pc-test.ps1 - PC-side boot test with adb (Windows). Started by test-boot.bat.
#
# Waits for the phone, detects system, recovery or download mode, collects the
# evidence of the boot into runs\run-<date>\, then runs analyze.ps1 and prints
# the French verdict.
#
#   test-boot.bat
#   test-boot.bat -Wait 180
#   test-boot.bat -Serial R58M1234
#
# Needs adb only. Nothing is flashed, formatted or rebooted. The phone may
# restart during the collection: the script reconnects and keeps what it has.

param(
  [int]$Wait = 120,
  [string]$Out = '',
  [string]$Serial = '',
  [string]$Adb = 'adb',
  [switch]$Help
)

$ErrorActionPreference = 'Continue'
$VERSION = '1.0'
$script:Adb = $Adb
$script:Serial = $Serial
$script:Utf8 = New-Object System.Text.UTF8Encoding($false)

function Write-Say {
  param([string]$Text = '')
  Write-Host $Text
}

if ($Help) {
  Get-Content $PSCommandPath | Select-Object -First 14 | ForEach-Object { $_ -replace '^# ?', '' }
  exit 0
}

$here = $PSScriptRoot
$metaPath = ''
$Run = ''
$Mode = 'inconnu'
$Restart = 'non'
$Interrupt = 'non'
$Samsung = 'non'

# --- adb helpers -----------------------------------------------------------

function Invoke-Adb {
  param([string[]]$AdbArgs)
  $all = @()
  if ($script:Serial) { $all += '-s'; $all += $script:Serial }
  $all += $AdbArgs
  try {
    $out = & $script:Adb @all 2>&1 | Out-String
  } catch {
    $out = "adb: $($_.Exception.Message)"
  }
  return $out
}

function Get-DeviceRows {
  $rows = @()
  foreach ($line in ((Invoke-Adb @('devices')) -split "`r?`n")) {
    if ($line -match '^(\S+)\s+(\S+)$') {
      $rows += [pscustomobject]@{ Serial = $Matches[1]; State = $Matches[2] }
    }
  }
  return $rows
}

function Get-State {
  return (Invoke-Adb @('get-state')).Trim()
}

function Add-Meta {
  param([string]$Text)
  if ($metaPath) { [IO.File]::AppendAllText($metaPath, $Text + "`n", $script:Utf8) }
}

# --- start -----------------------------------------------------------------

Write-Say "OriginOS7 - test de demarrage par USB (v$VERSION)"

$adbVersion = (Invoke-Adb @('version')).Trim()
if (-not $adbVersion) {
  Write-Say "ERREUR : adb est introuvable."
  Write-Say "Installe les Platform-Tools Android, puis ouvre un nouveau terminal."
  exit 2
}
Write-Say ("adb   : " + ($adbVersion -split "`r?`n")[0])
Write-Say ''

# --- wait for the phone ----------------------------------------------------

Write-Say "Attente de l'appareil ($Wait s max)..."
$state = ''
$elapsed = 0
while ($elapsed -lt $Wait) {
  if ($script:Serial) {
    $s = Get-State
    if ($s -match '^(device|recovery)$') { $state = $s; break }
  } else {
    $rows = @(Get-DeviceRows)
    if ($rows.Count -eq 1) {
      $script:Serial = $rows[0].Serial
      $state = $rows[0].State
      break
    }
    if ($rows.Count -gt 1) {
      Write-Say ''
      Write-Say 'Plusieurs appareils sont branches :'
      $rows | ForEach-Object { Write-Say ("  {0}`t{1}" -f $_.Serial, $_.State) }
      Write-Say "Relance avec : test-boot.bat -Serial <numero>"
      exit 2
    }
  }
  Start-Sleep -Seconds 2
  $elapsed += 2
  if (($elapsed % 10) -eq 0) { Write-Host '.' -NoNewline }
}
Write-Say ''

# --- mode ------------------------------------------------------------------

if (-not $state) {
  try {
    $usb = Get-CimInstance -ClassName Win32_PnPEntity -ErrorAction Stop |
      Where-Object { $_.Name -match 'SAMSUNG|Android' }
    if ($usb) { $Samsung = 'oui' }
  } catch {
    $Samsung = 'inconnu'
  }
  if ($Samsung -eq 'oui') { $Mode = 'download' } else { $Mode = 'aucun' }
} else {
  switch -Regex ($state) {
    '^unauthorized$' { $Mode = 'unauthorized' }
    '^offline$' { $Mode = 'offline' }
    '^sideload$' { $Mode = 'sideload' }
    '^(bootloader|fastboot)$' { $Mode = 'download' }
    '^recovery$' { $Mode = 'recovery' }
    '^device$' {
      $twrp = (Invoke-Adb @('shell', 'getprop ro.twrp.boot')).Trim()
      $bmode = (Invoke-Adb @('shell', 'getprop ro.boot.mode')).Trim()
      if ($twrp -eq '1' -or $bmode -eq 'recovery') { $Mode = 'recovery' } else { $Mode = 'systeme' }
    }
    default { $Mode = 'inconnu' }
  }
}

# --- run folder ------------------------------------------------------------

if (-not $Out) { $Out = Join-Path $here 'runs' }
$OutDir = $Out
try {
  New-Item -ItemType Directory -Force -Path $OutDir | Out-Null
} catch {
  Write-Say "ERREUR : impossible d'ecrire dans $OutDir"
  exit 1
}
$stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
$Run = Join-Path $OutDir ("run-" + $stamp)
try {
  New-Item -ItemType Directory -Force -Path $Run | Out-Null
} catch {
  Write-Say "ERREUR : impossible de creer $Run"
  exit 1
}
[IO.File]::WriteAllText((Join-Path $OutDir 'latest.txt'), $Run + "`n", $script:Utf8)

$metaPath = Join-Path $Run 'meta.txt'
$meta = @(
  "mode: $Mode"
  "detection: $(if ($state) { $state } else { 'aucun appareil adb' })"
  "version_outil: $VERSION"
  "date_debut: $(Get-Date -Format 'yyyy-MM-dd HH:mm:ss')"
  "hote: Windows $([Environment]::OSVersion.Version)"
  "adb: $adbVersion"
  "serial: $(if ($script:Serial) { $script:Serial } else { 'aucun' })"
  "samsung_usb_sans_adb: $Samsung"
)
[IO.File]::WriteAllText($metaPath, ($meta -join "`n") + "`n", $script:Utf8)

Write-Say "Mode detecte : $Mode"
Write-Say "Dossier      : $Run"
Write-Say ''

# --- reconnect after a restart --------------------------------------------

function Wait-Device {
  $st = Get-State
  if ($st -match '^(device|recovery)$') { return $true }
  Write-Say '  appareil perdu, attente de reconnexion (60 s)...'
  for ($j = 0; $j -lt 60; $j += 3) {
    Start-Sleep -Seconds 3
    $st = Get-State
    if ($st -match '^(device|recovery)$') {
      $script:Restart = 'oui'
      Write-Say '  appareil revenu : la collecte continue'
      return $true
    }
  }
  $script:Interrupt = 'oui'
  Add-Meta 'interruption: appareil perdu pendant la collecte'
  Write-Say '  appareil perdu definitivement'
  return $false
}

# Save-Shell <fichier> <max octets> <commande> <description>
function Save-Shell {
  param([string]$Name, [int]$Max, [string]$Command, [string]$Desc)
  if ($script:Interrupt -eq 'oui') { return }
  if (-not (Wait-Device)) { return }
  $body = "# $Desc`n# commande : adb shell $Command`n`n" + (Invoke-Adb @('shell', $Command)) + "`n# fin`n"
  if ($body.Length -gt $Max) {
    $body = $body.Substring(0, $Max) + "`n# tronque a $Max octets`n"
  }
  [IO.File]::WriteAllText((Join-Path $Run $Name), $body, $script:Utf8)
  Write-Say ("  {0} ({1} octets)" -f $Name, $body.Length)
}

function Save-Pull {
  param([string]$Remote)
  $exists = (Invoke-Adb @('shell', "test -e $Remote && echo oui")).Trim()
  if ($exists -ne 'oui') { Add-Meta "pull_absent: $Remote"; return }
  $pulled = Join-Path $Run 'pulled'
  New-Item -ItemType Directory -Force -Path $pulled | Out-Null
  $res = (Invoke-Adb @('pull', $Remote, $pulled)).Trim()
  Write-Say ("  " + $res)
}

# --- collection ------------------------------------------------------------

if ($Mode -eq 'systeme') {
  Write-Say 'Android a repondu. Collecte du systeme...'
  $upStart = (Invoke-Adb @('shell', 'cut -d" " -f1 /proc/uptime')).Trim()
  $propsCmd = 'for p in sys.boot_completed ro.product.model ro.product.device ro.build.fingerprint ro.vendor.build.fingerprint ro.boot.verifiedbootstate ro.boot.mode ro.hardware; do echo "$p: $(getprop $p)"; done; echo "est_selinux: $(getenforce 2>/dev/null)"; echo "uptime: $(cut -d" " -f1 /proc/uptime)"'
  Add-Meta ((Invoke-Adb @('shell', $propsCmd)).Trim())

  Save-Shell 'getprop.txt' 4194304 'getprop' 'getprop complet'
  Save-Shell 'services.txt' 1048576 'service list; echo ---; dumpsys -l' 'services actifs et liste des dumpsys'
  Save-Shell 'dumpsys.txt' 2097152 'for s in activity package window display power mount media.camera media.audio_flinger; do echo "=== $s"; dumpsys $s 2>&1 | head -c 120000; done' 'dumpsys des services essentiels'
  Save-Shell 'kernel.txt' 4194304 'dmesg 2>/dev/null | tail -c 1048576; echo ---; logcat -b kernel -d 2>&1 | tail -c 1048576; echo ---; cat /proc/last_kmsg 2>/dev/null | tail -c 1048576' 'tampon kernel et last_kmsg'
  Save-Shell 'selinux.txt' 1048576 'getenforce; echo ---; cat /sys/fs/selinux/enforce; echo ---; logcat -b kernel -d 2>&1 | grep -E "avc: *denied|type=1400" | tail -n 300; echo ---; logcat -b all -d 2>&1 | grep -E "avc: *denied|type=1400" | tail -n 300' 'mode SELinux et refus du tampon kernel'
  Save-Shell 'logcat.txt' 4194304 'logcat -d -b all -v threadtime 2>&1 | tail -c 4194304' 'logcat complet, tous les tampons'
  Save-Shell 'logcat-crash.txt' 1048576 'logcat -d -b crash -v threadtime 2>&1 | tail -c 1048576' 'tampon crash'
  Save-Shell 'logcat-events.txt' 1048576 'logcat -d -b events -v threadtime 2>&1 | grep -iE "boot|am_proc|am_crash|watchdog|init|servicemanager" | tail -c 1048576' 'evenements de demarrage'
  Save-Shell 'packages.txt' 1048576 'pm list packages -f 2>&1 | head -c 900000; echo ---; pm list packages 2>&1 | wc -l' 'paquets installes'
  Save-Shell 'fingerprint.txt' 262144 'dumpsys fingerprint 2>&1 | head -c 100000; echo ---; dumpsys biometric 2>&1 | head -c 100000; echo ---; getprop | grep -iE "fingerprint|biometric"' 'etat de l empreinte'
  Save-Shell 'camera.txt' 262144 'dumpsys media.camera 2>&1 | head -c 150000; echo ---; getprop | grep -i camera; echo ---; ls -l /dev/video* 2>&1' 'etat des cameras'
  Save-Shell 'display.txt' 262144 'dumpsys display 2>&1 | head -c 120000; echo ---; wm size 2>&1; wm density 2>&1; echo ---; getprop | grep -iE "lcd|display|refresh|surface"' 'proprietes de l ecran'

  $upEnd = (Invoke-Adb @('shell', 'cut -d" " -f1 /proc/uptime')).Trim()
  if ($upStart -match '^\d+(\.\d+)?$' -and $upEnd -match '^\d+(\.\d+)?$') {
    if ([double]$upEnd -lt ([double]$upStart - 0.5)) {
      $Restart = 'oui'
      Add-Meta "redemarrage: oui (uptime de $upStart s a $upEnd s)"
    }
  }
} elseif ($Mode -eq 'recovery') {
  Write-Say 'Recovery detecte (TWRP). Collecte des journaux...'
  $propsCmd = 'for p in ro.twrp.version ro.product.model ro.product.device ro.boot.verifiedbootstate ro.boot.mode; do echo "$p: $(getprop $p)"; done; echo "est_selinux: $(getenforce 2>/dev/null)"; echo "uptime: $(cut -d" " -f1 /proc/uptime)"'
  Add-Meta ((Invoke-Adb @('shell', $propsCmd)).Trim())

  Save-Shell 'recovery.txt' 2097152 'for f in /tmp/recovery.log /cache/recovery/last_log /cache/recovery/last_install /sdcard/recovery.log; do echo "### source : $f"; cat "$f" 2>&1; done' 'journaux du recovery'
  Save-Shell 'kernel.txt' 4194304 'for f in /proc/last_kmsg /proc/cmdline /proc/version /sys/fs/pstore/console-ramoops /sys/fs/pstore/console-ramoops-0 /sys/fs/pstore/dmesg-ramoops-0; do echo "### source : $f"; cat "$f" 2>&1; done' 'last_kmsg, cmdline et pstore'
  Save-Shell 'partitions.txt' 1048576 'for d in /dev/block/by-name /dev/block/bootdevice/by-name; do echo "### $d"; ls -l "$d" 2>&1; done; echo ---; cat /proc/partitions 2>&1; echo ---; cat /proc/mounts 2>&1; echo ---; df -h 2>&1' 'arborescence des partitions, montages et espace'
  Save-Shell 'getprop.txt' 1048576 'getprop' 'getprop du recovery'
  Save-Shell 'dmesg-twrp.txt' 1048576 'dmesg 2>&1 | tail -c 1048576' 'dmesg du recovery'
  Save-Shell 'etat.txt' 1048576 'ls -l /sdcard/Download 2>&1 | head -20; echo ---; ls -l /sdcard/OriginOS7-backup 2>&1; echo ---; ls -d /sdcard/OriginOS7-diag 2>&1' 'zip, sauvegarde et dossier de diagnostic presents'

  Save-Pull '/sdcard/recovery.log'
  Save-Pull '/cache/recovery/last_log'
  if ((Invoke-Adb @('shell', 'test -d /sdcard/OriginOS7-diag && echo oui')).Trim() -eq 'oui') {
    Write-Say '  copie de /sdcard/OriginOS7-diag...'
    Save-Pull '/sdcard/OriginOS7-diag'
  }
} else {
  Write-Say 'Aucune collecte possible dans ce mode.'
  $lines = @("# mode : $Mode", "# detection : $(if ($state) { $state } else { 'aucun appareil adb' })", '')
  switch ($Mode) {
    'download' { $lines += 'Le telephone est en mode download (Odin) : carte Samsung vue sur USB, adb ne repond pas.' }
    'aucun' { $lines += 'Aucun appareil adb et aucune carte Samsung sur USB.' }
    'unauthorized' { $lines += 'Le telephone repond mais le debogage USB n est pas autorise sur cet ordinateur.' }
    'offline' { $lines += 'Le telephone est vu mais adb le dit hors ligne.' }
    'sideload' { $lines += 'Le telephone est en mode sideload (TWRP).' }
    default { $lines += 'Mode inconnu.' }
  }
  $lines += ''
  $lines += '# adb devices'
  $lines += (Invoke-Adb @('devices'))
  [IO.File]::WriteAllText((Join-Path $Run 'etat.txt'), ($lines -join "`n") + "`n", $script:Utf8)
}

# --- meta finish -----------------------------------------------------------

Add-Meta "restart: $Restart"
Add-Meta "interruption: $Interrupt"
Add-Meta "date_fin: $(Get-Date -Format 'yyyy-MM-dd HH:mm:ss')"

# --- verdict ---------------------------------------------------------------

Write-Say ''
$analyze = Join-Path $here 'analyze.ps1'
if (Test-Path $analyze) {
  & $analyze -Folder $Run
} else {
  Write-Say "Analyseur absent a cote du script : relance l analyse avec"
  Write-Say "  powershell -NoProfile -ExecutionPolicy Bypass -File analyze.ps1 -Folder `"$Run`""
}

switch ($Mode) {
  'download' {
    Write-Say ''
    Write-Say "MODE DOWNLOAD : le telephone n'a pas demarre."
    Write-Say 'Pour en sortir : maintenir Volume Bas + Power pendant 7 secondes.'
    Write-Say 'Attendre 60 secondes, rebrancher, relancer test-boot.bat.'
  }
  'aucun' {
    Write-Say ''
    Write-Say 'Aucun appareil detecte.'
    Write-Say "Verifier le cable USB, le port, puis 'adb kill-server' et relancer."
    Write-Say 'Sur le telephone : Options pour les developpeurs > Debogage USB.'
  }
  'unauthorized' {
    Write-Say ''
    Write-Say "Debogage USB non autorise : accepter la fenetre sur l'ecran du telephone."
  }
  'offline' {
    Write-Say ''
    Write-Say "Appareil hors ligne : debrancher, rebrancher, puis 'adb kill-server'."
  }
}

exit 0
