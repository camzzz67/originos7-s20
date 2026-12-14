# flash-pc.ps1 - flash the ROM zip from the PC, through adb, in TWRP (Windows).
# Started by flash-pc.bat.
#
# The phone must be in TWRP and visible by adb. The script checks the zip and
# its SHA256, shows a summary, asks for an explicit yes, pushes the zip to
# /sdcard/, runs "twrp install" with the full output on screen and in a file,
# reads the result, and offers to reboot.
#
#   flash-pc.bat
#   flash-pc.bat --check-only
#   flash-pc.bat -Zip D:\OriginOS7-S20.zip
#   flash-pc.bat -Sha256 <hex>
#
# Needs adb only. Nothing is done without a typed "oui".

param(
  [string]$Zip = '',
  [string]$Sha256 = '',
  [string]$Serial = '',
  [string]$Adb = 'adb',
  [int]$Wait = 120,
  [string]$Out = '',
  [int]$Margin = 268435456,
  [switch]$CheckOnly,
  [Parameter(ValueFromRemainingArguments = $true)][string[]]$Rest
)

$ErrorActionPreference = 'Continue'
$VERSION = '1.0'
$ExpectedSha = '48314c2209ccaf2589ed8e84330846f6ce283d58bb801a00eeafe5eab5f7a569'
$RemoteDir = '/sdcard'
$script:Adb = $Adb
$script:Serial = $Serial
$script:Utf8 = New-Object System.Text.UTF8Encoding($false)

function Write-Say { param([string]$Text = '') Write-Host $Text }
function Write-Ok { param([string]$Text) Write-Host "OK   $Text" }
function Write-Warn { param([string]$Text) Write-Host "ATTENTION : $Text" }

foreach ($arg in @($Rest)) {
  if ($arg -match '^--?check-only$') { $CheckOnly = $true }
}
if ($Sha256) { $ExpectedSha = $Sha256 }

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

function Get-PhoneProp {
  param([string]$Name)
  return (Invoke-Adb @('shell', "getprop $Name")).Trim()
}

# Long command (push, install): show the output and keep it in a file.
function Invoke-AdbTee {
  param([string[]]$AdbArgs, [string]$LogPath)
  $all = @()
  if ($script:Serial) { $all += '-s'; $all += $script:Serial }
  $all += $AdbArgs
  & $script:Adb @all 2>&1 | Tee-Object -FilePath $LogPath
}

function Format-Gio {
  param([double]$Bytes)
  return ('{0:N2} Gio' -f ($Bytes / 1GB))
}

$here = $PSScriptRoot
$Run = ''
$Result = 'echec'

Write-Say "OriginOS7 - flash depuis le PC (v$VERSION)"
Write-Say ''

# --- 1. wait for TWRP ------------------------------------------------------

Write-Say "Attente de TWRP ($Wait s max)..."
$state = ''
$elapsed = 0
while ($elapsed -lt $Wait) {
  if ($script:Serial) {
    $s = (Invoke-Adb @('get-state')).Trim()
    if ($s -match '^(device|recovery)$') { $state = $s; break }
  } else {
    $rows = @()
    foreach ($line in ((Invoke-Adb @('devices')) -split "`r?`n")) {
      if ($line -match '^(\S+)\s+(\S+)$') {
        $rows += [pscustomobject]@{ Serial = $Matches[1]; State = $Matches[2] }
      }
    }
    if ($rows.Count -eq 1) {
      $script:Serial = $rows[0].Serial
      $state = $rows[0].State
      break
    }
    if ($rows.Count -gt 1) {
      Write-Say 'Plusieurs appareils sont branches :'
      $rows | ForEach-Object { Write-Say ("  {0}`t{1}" -f $_.Serial, $_.State) }
      Write-Say 'Relance avec : flash-pc.bat -Serial <numero>'
      exit 2
    }
  }
  Start-Sleep -Seconds 2
  $elapsed += 2
  if (($elapsed % 10) -eq 0) { Write-Host '.' -NoNewline }
}
Write-Say ''

if (-not $state) {
  Write-Say "Aucun appareil adb. Le telephone n'est pas dans TWRP, ou le cable est debranche."
  Write-Say 'Demarre en recovery : Volume Haut + Power, puis relance flash-pc.'
  exit 2
}

$twrpBoot = Get-PhoneProp 'ro.twrp.boot'
$bootMode = Get-PhoneProp 'ro.boot.mode'
if ($twrpBoot -ne '1' -and $bootMode -ne 'recovery') {
  Write-Say "Le telephone repond a adb mais il n'est pas dans TWRP (mode: $(if ($bootMode) { $bootMode } else { 'inconnu' }))."
  Write-Say 'Tu peux flasher seulement depuis TWRP : Volume Haut + Power, puis relance.'
  Write-Say 'Pour tester un demarrage depuis Android, utilise test-boot.'
  exit 2
}

# --- 2. what the phone shows ----------------------------------------------

$modelDevice = Get-PhoneProp 'ro.product.device'
$modelName = Get-PhoneProp 'ro.product.model'
$twrpVer = Get-PhoneProp 'ro.twrp.version'
$twrpCmd = (Invoke-Adb @('shell', 'command -v twrp')).Trim()
$partList = @((Invoke-Adb @('shell', 'ls /dev/block/by-name')) -split "`r?`n" | Where-Object { $_.Trim() })
$partCount = $partList.Count
$freeKb = 0
$df = (Invoke-Adb @('shell', 'df -k /sdcard')) -split "`r?`n"
if ($df.Count -ge 2) {
  $fields = $df[1] -split '\s+'
  if ($fields.Count -ge 4) { [int]::TryParse($fields[3], [ref]$freeKb) | Out-Null }
}
$freeBytes = [double]$freeKb * 1024

function Test-Part {
  param([string]$Name)
  if (@($partList | Where-Object { $_.Trim() -eq $Name }).Count -gt 0) { return 'present' }
  return 'absent'
}
$haveBoot = Test-Part 'boot'
$haveDtbo = Test-Part 'dtbo'
$haveVbmeta = Test-Part 'vbmeta'
$haveSuper = Test-Part 'super'
$haveData = Test-Part 'userdata'

# --- 3. the zip on the PC --------------------------------------------------

function Find-Zip {
  $cands = @(
    (Join-Path $here 'OriginOS7-S20.zip'),
    (Join-Path (Get-Location) 'OriginOS7-S20.zip'),
    (Join-Path (Split-Path $here -Parent) 'OriginOS7-S20.zip'),
    (Join-Path $HOME 'Downloads\OriginOS7-S20.zip'),
    (Join-Path $HOME 'Desktop\OriginOS7-S20.zip')
  )
  foreach ($c in $cands) { if (Test-Path $c -PathType Leaf) { return $c } }
  foreach ($d in @((Join-Path $HOME 'Downloads'), (Join-Path $HOME 'Desktop'), (Get-Location).Path)) {
    if (-not (Test-Path $d)) { continue }
    $f = @(Get-ChildItem -Path $d -Filter 'OriginOS*.zip' -File -ErrorAction SilentlyContinue | Select-Object -First 1)
    if ($f.Count -gt 0) { return $f[0].FullName }
  }
  return ''
}

if (-not $Zip) { $Zip = Find-Zip }
if (-not $Zip -or -not (Test-Path $Zip -PathType Leaf)) {
  Write-Say 'ERREUR : zip introuvable.'
  Write-Say 'Place OriginOS7-S20.zip a cote du script, ou passe -Zip <chemin>.'
  exit 3
}
$zipItem = Get-Item $Zip
$zipBytes = $zipItem.Length
$zipName = $zipItem.Name

Write-Say 'Calcul du SHA256 (quelques secondes)...'
$localSha = ''
try {
  $localSha = (Get-FileHash -Path $Zip -Algorithm SHA256 -ErrorAction Stop).Hash.ToLower()
} catch {
  Write-Say "ERREUR : calcul du SHA256 impossible : $($_.Exception.Message)"
  exit 3
}
$expectedLow = $ExpectedSha.ToLower()

# --- 4. run folder and summary --------------------------------------------

if (-not $Out) { $Out = Join-Path $here 'runs' }
try {
  New-Item -ItemType Directory -Force -Path $Out | Out-Null
} catch {
  Write-Say "ERREUR : impossible d'ecrire dans $Out"
  exit 1
}
$stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
$Run = Join-Path $Out ("flash-" + $stamp)
try {
  New-Item -ItemType Directory -Force -Path $Run | Out-Null
} catch {
  Write-Say "ERREUR : impossible de creer $Run"
  exit 1
}
[IO.File]::WriteAllText((Join-Path $Out 'latest-flash.txt'), $Run + "`n", $script:Utf8)

$resume = @(
  "zip: $Zip"
  "zip_octets: $zipBytes"
  "sha256_calcule: $localSha"
  "sha256_annonce: $expectedLow"
  "modele: $(if ($modelName) { $modelName } else { 'inconnu' })"
  "device: $(if ($modelDevice) { $modelDevice } else { 'inconnu' })"
  "twrp: $(if ($twrpVer) { $twrpVer } else { 'inconnu' })"
  "commande_twrp: $(if ($twrpCmd) { $twrpCmd } else { 'absente' })"
  "partitions: $partCount"
  "espace_libre_ko: $freeKb"
  "date: $(Get-Date -Format 'yyyy-MM-dd HH:mm:ss')"
  "check_only: $(if ($CheckOnly) { 'oui' } else { 'non' })"
)
[IO.File]::WriteAllText((Join-Path $Run 'resume.txt'), ($resume -join "`n") + "`n", $script:Utf8)

Write-Say ''
Write-Say 'FLASH DEPUIS LE PC - RESUME'
Write-Say '----------------------------------------'
Write-Say "Zip            : $zipName"
Write-Say "Taille         : $zipBytes octets ($(Format-Gio $zipBytes))"
Write-Say "SHA256 calcule : $localSha"
Write-Say "SHA256 annonce : $expectedLow"
Write-Say "Modele         : $(if ($modelName) { $modelName } else { 'inconnu' }) (device $(if ($modelDevice) { $modelDevice } else { 'inconnu' }))"
Write-Say "TWRP           : $(if ($twrpVer) { $twrpVer } else { 'inconnu' })"
Write-Say "Partitions     : $partCount trouvees"
Write-Say "                 boot:$haveBoot dtbo:$haveDtbo vbmeta:$haveVbmeta super:$haveSuper userdata:$haveData"
Write-Say "Espace /sdcard : $freeKb Ko libres ($(Format-Gio $freeBytes))"
Write-Say "Cible          : $RemoteDir/$zipName"
Write-Say ''

$failed = $false

if ($localSha -ne $expectedLow) {
  Write-Warn 'le SHA256 ne correspond pas a la valeur annoncee.'
  Write-Say "  attendu : $expectedLow"
  Write-Say "  calcule : $localSha"
  Write-Say "Un zip incomplet s'installe a moitie et laisse le telephone sans systeme."
  Write-Say 'Telecharge-le a nouveau. Si la version a change, passe la nouvelle valeur :'
  Write-Say '  flash-pc.bat -Sha256 <empreinte>'
  $failed = $true
}

if ($modelDevice -ne 'x1s') {
  Write-Warn "le modele detecte n'est pas x1s (device $(if ($modelDevice) { $modelDevice } else { 'inconnu' }))."
  Write-Say 'Ce port est prevu pour le Galaxy S20 SM-G980F. Un autre modele peut etre abime.'
}

if ($haveBoot -ne 'present' -or $haveDtbo -ne 'present' -or $haveVbmeta -ne 'present' -or $haveSuper -ne 'present') {
  Write-Warn 'une partition attendue manque (boot, dtbo, vbmeta ou super).'
  Write-Say 'Le flash de ce zip ne peut pas reussir dans cet etat.'
  $failed = $true
}

if ($freeBytes -lt ($zipBytes + $Margin)) {
  Write-Warn "pas assez d'espace sur /sdcard."
  Write-Say "  libre      : $freeBytes octets"
  Write-Say "  necessaire : $zipBytes octets pour le zip, plus $Margin octets de marge"
  Write-Say 'Libere de la place, ou utilise une carte SD.'
  $failed = $true
}

if (-not $twrpCmd) {
  Write-Warn "la commande 'twrp' est absente de ce recovery."
  Write-Say "Le flash automatique ne peut pas demarrer. Fais Install dans TWRP,"
  Write-Say 'choisis le zip, puis lance test-boot apres le redemarrage.'
  $failed = $true
}

if ($failed) {
  Write-Say ''
  Write-Say "Verifications en echec : rien n'a ete copie, rien n'a ete installe."
  Write-Say "Detail : $Run\resume.txt"
  exit 3
}

Write-Ok 'zip present et conforme'
Write-Ok 'empreinte SHA256 identique a celle annoncee'
Write-Ok 'espace suffisant sur /sdcard'
Write-Ok 'partitions attendues presentes'
Write-Ok 'commande twrp disponible'
Write-Say ''

if ($CheckOnly) {
  Write-Say "Mode --check-only : tout est pret. Rien n'a ete installe."
  Write-Say "Pour flasher : flash-pc.bat -Zip `"$Zip`" -Sha256 $expectedLow"
  exit 0
}

# --- 5. explicit confirmation ---------------------------------------------

Write-Say 'Cette operation ecrit boot, dtbo et les partitions dynamiques.'
Write-Say 'Ne debranche pas le cable et ne verrouille pas l''ecran.'
$answer = Read-Host 'Installer ce zip maintenant ? Taper oui pour continuer'
if ($answer -notmatch '^(oui|o|yes|y)$') {
  Write-Say ''
  Write-Say "Reponse differente de oui : rien n'a ete fait."
  exit 1
}

Write-Say ''
Write-Say "Copie de $zipName vers $RemoteDir (plusieurs minutes)..."
$pushLog = Join-Path $Run 'push.log'
$pushStart = Get-Date
Invoke-AdbTee -AdbArgs @('push', '-p', $Zip, "$RemoteDir/") -LogPath $pushLog
$pushSecs = [int]((Get-Date) - $pushStart).TotalSeconds

$remoteBytes = 0
$remoteText = (Invoke-Adb @('shell', "wc -c < $RemoteDir/$zipName")).Trim()
[long]::TryParse($remoteText, [ref]$remoteBytes) | Out-Null
Write-Say "Taille sur le telephone : $remoteBytes octets"
if ($remoteBytes -ne $zipBytes) {
  Write-Say ''
  Write-Say "ECHEC DE LA COPIE : $remoteBytes octets au lieu de $zipBytes."
  Write-Say "Le zip sur le telephone est incomplet. Rien n'a ete installe."
  Write-Say "Rebranche le cable et relance. Journal : $pushLog"
  exit 4
}
Write-Ok "copie terminee et verifiee ($remoteBytes octets en ${pushSecs}s)"
Write-Say ''

# --- 6. install ------------------------------------------------------------

$installLog = Join-Path $Run 'install.log'
Write-Say "Installation par twrp install. La sortie complete s'affiche et va dans :"
Write-Say "  $installLog"
Write-Say ''
$installCmd = "twrp install $RemoteDir/$zipName; echo INSTALL_EXIT=`$?"
Invoke-AdbTee -AdbArgs @('shell', $installCmd) -LogPath $installLog
Write-Say ''

# --- 7. result -------------------------------------------------------------

$installText = ''
if (Test-Path $installLog) { $installText = [IO.File]::ReadAllText($installLog) }
$code = ''
$m = [regex]::Match($installText, 'INSTALL_EXIT=(\d+)')
if ($m.Success) { $code = $m.Groups[1].Value }
$errorPattern = 'e3004|error installing|assert failed|failed to (mount|verify|install)|not enough space|no space left|zip (file )?is corrupt|sha256.*(mismatch|fail)|unable to (mount|open)'
$errors = @($installText -split "`r?`n" | Where-Object { $_ -match $errorPattern } | Select-Object -First 5)
$recoveryTail = Invoke-Adb @('shell', 'tail -n 50 /tmp/recovery.log')
[IO.File]::WriteAllText((Join-Path $Run 'recovery-tail.txt'), $recoveryTail, $script:Utf8)

$resumePath = Join-Path $Run 'resume.txt'
$tail = "code_installation: $(if ($code) { $code } else { 'absent' })" + "`n" + "date_fin: $(Get-Date -Format 'yyyy-MM-dd HH:mm:ss')" + "`n"
[IO.File]::AppendAllText($resumePath, $tail, $script:Utf8)

if ($code -eq '0' -and $errors.Count -eq 0) {
  $Result = 'reussi'
} elseif (-not $code -and $errors.Count -eq 0) {
  $Result = 'incertain'
}

if ($Result -eq 'reussi') {
  Write-Ok 'INSTALLATION REUSSIE (twrp install code 0, aucune erreur dans la sortie)'
  Write-Say "Sortie complete : $installLog"
} else {
  Write-Say "RESULTAT : ECHEC DE L'INSTALLATION"
  if ($code) { Write-Say "  code twrp install : $code" } else { Write-Say '  code twrp install : absent de la sortie' }
  if ($errors.Count -gt 0) {
    Write-Say "  lignes d'erreur :"
    $errors | ForEach-Object { $cut = if ($_.Length -gt 160) { $_.Substring(0, 160) } else { $_ }; Write-Say "    $cut" }
  }
  Write-Say "  sortie complete : $installLog"
  Write-Say "  fin de recovery.log : $Run\recovery-tail.txt"
}

# --- 8. failure: collect the evidence automatically -----------------------

if ($Result -ne 'reussi') {
  Write-Say ''
  Write-Say 'Collecte du diagnostic (le telephone est encore dans TWRP)...'
  $collector = Join-Path $here 'pc-test.ps1'
  if (Test-Path $collector) {
    & $collector -Wait 20 -Out $Out -Adb $script:Adb -Serial $script:Serial
  } else {
    Write-Say 'pc-test.ps1 absent a cote de ce script : lance-le a la main.'
  }
  Write-Say ''
  Write-Say 'Le verdict ci-dessus vient du dossier de collecte. Envoie ce dossier complet.'
}

# --- 9. reboot -------------------------------------------------------------

Write-Say ''
$reboot = Read-Host 'Redemarrer maintenant sur le systeme ? (oui/non)'
if ($reboot -match '^(oui|o|yes|y)$') {
  Invoke-Adb @('reboot') | Out-Null
  Write-Say 'Redemarrage demande.'
  Write-Say 'Attends 60 secondes, puis lance test-boot (test-boot.bat).'
} else {
  Write-Say 'Pas de redemarrage. Dans TWRP : Reboot > System.'
}

Write-Say ''
Write-Say "Dossier du flash : $Run"
if ($Result -eq 'reussi') { exit 0 }
exit 1
