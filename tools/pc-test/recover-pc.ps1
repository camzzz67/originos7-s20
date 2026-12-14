# recover-pc.ps1 - put the phone back into a configuration that boots (Windows).
# Started by recover-pc.bat.
#
# The phone must be in TWRP and visible by adb. The script checks the model, the
# partitions, the free space and the hashes, shows a plan, asks for an explicit
# yes, writes each image with dd and reads it back, then offers to reboot and
# runs the diagnostic.
#
# Three inputs, one at a time:
#   -RestoreZip FILE [-Sha256 HEX]      a TWRP zip made for this port (best)
#   -RomZip FILE [-RomSha256 HEX] [-Images DIR]
#                                       the previous ROM zip, with its images
#   -Backup DIR                         a TWRP backup folder (boot, dtbo)
#
#   recover-pc.bat -RestoreZip D:\restore-x1s.zip -Sha256 <hex>
#   recover-pc.bat -RomZip D:\EvolutionX.zip -Images D:\images -RomSha256 <hex>
#   recover-pc.bat -Backup D:\TWRP\BACKUPS\R58M1234\2026-12-01--10-00-00
#
# Needs adb only. Nothing is written without a typed "oui".

param(
  [string]$RestoreZip = '',
  [string]$Sha256 = '',
  [string]$RomZip = '',
  [string]$RomSha256 = '',
  [string]$Images = '',
  [string]$Backup = '',
  [string]$Serial = '',
  [string]$Adb = 'adb',
  [int]$Wait = 120,
  [string]$Out = '',
  [int]$Margin = 268435456,
  [Parameter(ValueFromRemainingArguments = $true)][string[]]$Rest = @()
)

$ErrorActionPreference = 'Continue'
$VERSION = '1.0'
$RemoteDir = '/sdcard/recover-pc'
$script:Adb = $Adb
$script:Serial = $Serial
$script:Utf8 = New-Object System.Text.UTF8Encoding($false)
$script:Failed = $false

function Write-Say { param([string]$Text = '') Write-Host $Text }
function Write-Ok { param([string]$Text) Write-Host "OK   $Text" }
function Write-Warn { param([string]$Text) Write-Host "ATTENTION : $Text" }

# Accept the same flags as recover-pc.sh, after the PowerShell ones.
$i = 0
while ($i -lt $Rest.Count) {
  $a = $Rest[$i]
  $v = if ($i + 1 -lt $Rest.Count) { $Rest[$i + 1] } else { '' }
  switch -Regex ($a) {
    '^--?restore-zip$' { $RestoreZip = $v; $i += 2; continue }
    '^--?sha256$' { $Sha256 = $v; $i += 2; continue }
    '^--?rom-zip$' { $RomZip = $v; $i += 2; continue }
    '^--?rom-sha256$' { $RomSha256 = $v; $i += 2; continue }
    '^--?images$' { $Images = $v; $i += 2; continue }
    '^--?backup$' { $Backup = $v; $i += 2; continue }
    '^--?serial$' { $Serial = $v; $script:Serial = $v; $i += 2; continue }
    '^--?wait$' { [int]::TryParse($v, [ref]$Wait) | Out-Null; $i += 2; continue }
    '^--?out$' { $Out = $v; $i += 2; continue }
  }
  $i += 1
}

$Mode = ''
if ($RestoreZip) { $Mode = 'zip' }
elseif ($RomZip) { $Mode = 'rom' }
elseif ($Backup) { $Mode = 'backup' }
else {
  Write-Say "Il faut choisir une entree : -RestoreZip, -RomZip ou -Backup."
  Write-Say 'Voir : recover-pc.bat -Help'
  exit 2
}

function Invoke-Adb {
  param([string[]]$AdbArgs)
  $all = @()
  if ($script:Serial) { $all += '-s'; $all += $script:Serial }
  $all += $AdbArgs
  try { $out = & $script:Adb @all 2>&1 | Out-String } catch { $out = "adb: $($_.Exception.Message)" }
  return $out
}

function Invoke-AdbTee {
  param([string[]]$AdbArgs, [string]$LogPath)
  $all = @()
  if ($script:Serial) { $all += '-s'; $all += $script:Serial }
  $all += $AdbArgs
  $text = & $script:Adb @all 2>&1 | Tee-Object -FilePath $LogPath | Out-String
  return $text
}

function Get-PhoneProp {
  param([string]$Name)
  return (Invoke-Adb @('shell', "getprop $Name")).Trim()
}

function Get-Sha256 {
  param([string]$Path)
  try { return (Get-FileHash -Path $Path -Algorithm SHA256 -ErrorAction Stop).Hash.ToLower() }
  catch { return '' }
}

function Get-Sidecar {
  param([string]$Path)
  foreach ($s in @("$Path.sha256", "$Path.sha256sum", "$Path.sha256.txt")) {
    if (Test-Path $s -PathType Leaf) {
      $line = (Get-Content $s -TotalCount 1 -ErrorAction SilentlyContinue)
      if ($line) { return ($line.Trim() -split '\s+')[0].ToLower() }
    }
  }
  return ''
}

function Format-Gio {
  param([double]$Bytes)
  return ('{0:N2} Gio' -f ($Bytes / 1GB))
}

function Get-PartBytes {
  param([string]$Name)
  $tgt = (Invoke-Adb @('shell', "readlink /dev/block/by-name/$Name")).Trim()
  if (-not $tgt) { $tgt = "/dev/block/by-name/$Name" }
  $blk = Split-Path $tgt -Leaf
  $sectors = 0
  [long]::TryParse((Invoke-Adb @('shell', "cat /sys/class/block/$blk/size")).Trim(), [ref]$sectors) | Out-Null
  return [long]($sectors * 512)
}

$here = $PSScriptRoot
$Run = ''

Write-Say "OriginOS7 - retour en arriere depuis le PC (v$VERSION)"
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
    if ($rows.Count -eq 1) { $script:Serial = $rows[0].Serial; $state = $rows[0].State; break }
    if ($rows.Count -gt 1) {
      Write-Say 'Plusieurs appareils sont branches :'
      $rows | ForEach-Object { Write-Say ("  {0}`t{1}" -f $_.Serial, $_.State) }
      Write-Say 'Relance avec : recover-pc.bat -Serial <numero>'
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
  Write-Say 'Demarre en recovery : Volume Haut + Power, puis relance recover-pc.'
  exit 2
}

$twrpBoot = Get-PhoneProp 'ro.twrp.boot'
$bootMode = Get-PhoneProp 'ro.boot.mode'
if ($twrpBoot -ne '1' -and $bootMode -ne 'recovery') {
  Write-Say "Le telephone repond a adb mais il n'est pas dans TWRP (mode: $(if ($bootMode) { $bootMode } else { 'inconnu' }))."
  Write-Say 'Le retour en arriere se fait depuis TWRP : Volume Haut + Power, puis relance.'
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
  if (@($partList | Where-Object { $_.Trim() -eq $Name }).Count -gt 0) { return $true }
  return $false
}

# --- 3. run folder and plan ------------------------------------------------

if (-not $Out) { $Out = Join-Path $here 'runs' }
try { New-Item -ItemType Directory -Force -Path $Out | Out-Null }
catch { Write-Say "ERREUR : impossible d'ecrire dans $Out"; exit 1 }
$stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
$Run = Join-Path $Out ("recover-" + $stamp)
try { New-Item -ItemType Directory -Force -Path $Run | Out-Null }
catch { Write-Say "ERREUR : impossible de creer $Run"; exit 1 }
[IO.File]::WriteAllText((Join-Path $Out 'latest-recover.txt'), $Run + "`n", $script:Utf8)
$TmpDir = Join-Path $Run 'tmp'
New-Item -ItemType Directory -Force -Path $TmpDir | Out-Null

$Plan = @()
$PlanBytes = [long]0

function Add-Refusal {
  param([string]$Text)
  Write-Warn $Text
  $script:Failed = $true
}

function Add-Write {
  param([string]$Part, [string]$Src)
  if (-not (Test-Path $Src -PathType Leaf)) { Add-Refusal "fichier introuvable : $Src"; return }
  $bytes = (Get-Item $Src).Length
  if ($bytes -le 0) { Add-Refusal "image vide : $Src"; return }
  if (-not (Test-Part $Part)) { Add-Refusal "partition $Part absente : ce zip ne peut pas etre restaure ici."; return }
  $pbytes = Get-PartBytes $Part
  if ($pbytes -gt 0 -and $bytes -gt $pbytes) {
    Add-Refusal "image $Src ($bytes octets) plus grande que la partition $Part ($pbytes octets)."
    return
  }
  $hash = Get-Sha256 $Src
  if (-not $hash) { Add-Refusal "empreinte impossible pour $Src"; return }
  $side = Get-Sidecar $Src
  if ($side -and $side -ne $hash) {
    Add-Refusal "empreinte differente pour $Src : annoncee $side, calculee $hash."
    return
  }
  $script:Plan += [pscustomobject]@{ Kind = 'write'; Part = $Part; Src = $Src; Bytes = $bytes; Hash = $hash }
  $script:PlanBytes += $bytes
}

function Add-Install {
  param([string]$Zip)
  if (-not (Test-Path $Zip -PathType Leaf)) { Add-Refusal "zip introuvable : $Zip"; return }
  $bytes = (Get-Item $Zip).Length
  if ($bytes -le 0) { Add-Refusal "zip vide : $Zip"; return }
  if (-not $twrpCmd) { Add-Refusal "la commande 'twrp' est absente de ce recovery : installation impossible."; return }
  $hash = Get-Sha256 $Zip
  if (-not $hash) { Add-Refusal "empreinte impossible pour $Zip"; return }
  $script:Plan += [pscustomobject]@{ Kind = 'install'; Src = $Zip; Bytes = $bytes; Hash = $hash }
  $script:PlanBytes += $bytes
}

function Test-ZipHash {
  param([string]$Zip, [string]$Annonce)
  if (-not $Annonce) {
    $side = Get-Sidecar $Zip
    if ($side) { $Annonce = $side }
    else {
      Add-Refusal "aucune empreinte pour $(Split-Path $Zip -Leaf)."
      Write-Say "  Ajoute un fichier $(Split-Path $Zip -Leaf).sha256 a cote du zip, ou passe -Sha256 <hex>."
      Write-Say "  Sans empreinte, le script ne peut pas verifier le fichier : il refuse."
      return
    }
  }
  $Annonce = $Annonce.ToLower()
  $calc = Get-Sha256 $Zip
  if (-not $calc) { Add-Refusal "empreinte impossible pour $(Split-Path $Zip -Leaf)"; return }
  if ($calc -ne $Annonce) {
    Add-Refusal "empreinte differente pour $(Split-Path $Zip -Leaf)."
    Write-Say "  annoncee : $Annonce"
    Write-Say "  calculee : $calc"
    return
  }
  Write-Ok "empreinte de $(Split-Path $Zip -Leaf) identique a celle annoncee"
}

function Find-Image {
  param([string]$Dir, [string]$Name)
  foreach ($f in @((Join-Path $Dir "$Name.img"), (Join-Path $Dir "$Name.emmc.win"), (Join-Path $Dir "$Name.win"))) {
    if (Test-Path $f -PathType Leaf) { return $f }
  }
  $first = @(Get-ChildItem -Path $Dir -Filter "$Name.*win000" -File -ErrorAction SilentlyContinue | Select-Object -First 1)
  if ($first.Count -gt 0) {
    $out = Join-Path $TmpDir "$Name.img"
    $fs = New-Object System.IO.FileStream($out, [System.IO.FileMode]::Create)
    try {
      $base = $first[0].FullName.Substring(0, $first[0].FullName.Length - 3)
      foreach ($n in @('000', '001', '002', '003', '004', '005', '006', '007', '008', '009')) {
        $p = "$base$n"
        if (Test-Path $p -PathType Leaf) {
          $bytes = [IO.File]::ReadAllBytes($p)
          $fs.Write($bytes, 0, $bytes.Length)
        }
      }
    } finally { $fs.Close() }
    if ((Get-Item $out).Length -gt 0) { return $out }
  }
  return ''
}

Write-Say 'Preparation du plan...'
switch ($Mode) {
  'zip' {
    if (-not (Test-Path $RestoreZip -PathType Leaf)) { Write-Say "ERREUR : zip introuvable : $RestoreZip"; exit 3 }
    Test-ZipHash $RestoreZip $Sha256
    Add-Install $RestoreZip
  }
  'rom' {
    if (-not (Test-Path $RomZip -PathType Leaf)) { Write-Say "ERREUR : zip introuvable : $RomZip"; exit 3 }
    Test-ZipHash $RomZip $RomSha256
    if ($Images) {
      if (-not (Test-Path $Images -PathType Container)) { Write-Say "ERREUR : dossier d'images introuvable : $Images"; exit 3 }
      foreach ($p in @('boot', 'dtbo', 'vbmeta')) {
        $img = Find-Image $Images $p
        if ($img) { Add-Write $p $img }
        else { Write-Warn "image $p absente de $Images : cette partition ne sera pas reecrite." }
      }
    } else {
      Write-Warn "aucun dossier d'images : seul le zip de la ROM sera installe."
    }
    Add-Install $RomZip
  }
  'backup' {
    if (-not (Test-Path $Backup -PathType Container)) { Write-Say "ERREUR : dossier de sauvegarde introuvable : $Backup"; exit 3 }
    foreach ($p in @('boot', 'dtbo', 'vbmeta')) {
      $img = Find-Image $Backup $p
      if ($img) { Add-Write $p $img }
      elseif ($p -eq 'boot' -or $p -eq 'dtbo') {
        Add-Refusal "la sauvegarde ne contient pas $p : elle ne peut pas restaurer le demarrage."
      }
    }
  }
}

# --- 4. checks that stop everything ---------------------------------------

if ($modelDevice -eq 'x1s') {
  Write-Ok "modele x1s ($(if ($modelName) { $modelName } else { 'SM-G980F' }))"
} else {
  Add-Refusal "modele detecte : $(if ($modelDevice) { $modelDevice } else { 'inconnu' }). Ce script ne restaure que le x1s (SM-G980F)."
  Write-Say "  Ecrire une image d'un autre modele peut rendre le telephone inutilisable."
}

$missing = @()
foreach ($p in @('boot', 'dtbo', 'vbmeta', 'super')) {
  if (Test-Part $p) { Write-Ok "partition $p presente" }
  else { Add-Refusal "partition $p absente."; $missing += $p }
}
if ($missing.Count -gt 0) {
  Write-Say ''
  Write-Say 'La table des partitions ne correspond plus au S20. Aucun script TWRP ne peut'
  Write-Say 'la recreer : il faut Odin et le firmware stock du SM-G980F (AP + BL + CP + CSC).'
  Write-Say 'Ne pas cocher Repartition sans le fichier PIT du modele.'
}

if ($freeBytes -lt ($PlanBytes + $Margin)) {
  Add-Refusal "pas assez d'espace sur /sdcard."
  Write-Say "  libre      : $freeBytes octets"
  Write-Say "  necessaire : $PlanBytes octets, plus $Margin octets de marge"
}

if ($Plan.Count -eq 0) { Add-Refusal 'le plan est vide : rien a restaurer.' }

# --- 5. summary and confirmation ------------------------------------------

Write-Say ''
Write-Say 'RETOUR EN ARRIERE - PLAN'
Write-Say '----------------------------------------'
Write-Say "Entree         : $Mode"
Write-Say "Modele         : $(if ($modelName) { $modelName } else { 'inconnu' }) (device $(if ($modelDevice) { $modelDevice } else { 'inconnu' }))"
Write-Say "TWRP           : $(if ($twrpVer) { $twrpVer } else { 'inconnu' })"
Write-Say "Partitions     : $partCount trouvees"
Write-Say "Espace /sdcard : $freeKb Ko libres ($(Format-Gio $freeBytes))"
Write-Say "A copier       : $PlanBytes octets ($(Format-Gio $PlanBytes))"
Write-Say ''
$n = 0
foreach ($step in $Plan) {
  $n++
  if ($step.Kind -eq 'write') {
    Write-Say "$n. ecrire $($step.Part) <- $(Split-Path $step.Src -Leaf) ($($step.Bytes) octets)"
    Write-Say "   sha256 $($step.Hash)"
  } else {
    Write-Say "$n. installer $(Split-Path $step.Src -Leaf) ($($step.Bytes) octets) par twrp install"
    Write-Say "   sha256 $($step.Hash)"
  }
}
Write-Say ''

$resume = @(
  "entree: $Mode"
  "modele: $(if ($modelName) { $modelName } else { 'inconnu' })"
  "device: $(if ($modelDevice) { $modelDevice } else { 'inconnu' })"
  "twrp: $(if ($twrpVer) { $twrpVer } else { 'inconnu' })"
  "partitions: $partCount"
  "espace_libre_ko: $freeKb"
  "plan_octets: $PlanBytes"
  "date: $(Get-Date -Format 'yyyy-MM-dd HH:mm:ss')"
)
[IO.File]::WriteAllText((Join-Path $Run 'resume.txt'), ($resume -join "`n") + "`n", $script:Utf8)

if ($script:Failed) {
  Write-Say "Verifications en echec : rien n'a ete copie, rien n'a ete ecrit."
  Write-Say "Detail : $Run\resume.txt"
  exit 3
}

Write-Say "Chaque ecriture est verifiee : le script relit la partition et compare l'empreinte."
Write-Say 'Ne debranche pas le cable et ne verrouille pas l''ecran.'
$answer = Read-Host 'Restaurer cette configuration maintenant ? Taper oui pour continuer'
if ($answer -notmatch '^(oui|o|yes|y)$') {
  Write-Say ''
  Write-Say "Reponse differente de oui : rien n'a ete fait."
  exit 1
}

# --- 6. execute the plan ---------------------------------------------------

Write-Say ''
Write-Say 'Preparation du dossier sur le telephone...'
Invoke-Adb @('shell', "mkdir -p $RemoteDir") | Out-Null

$devSha = (Invoke-Adb @('shell', 'command -v sha256sum')).Trim()
$writesOk = 0
$writesTotal = 0
$installOk = 'non'
$installDone = 'non'

foreach ($step in $Plan) {
  if ($step.Kind -eq 'write') {
    $writesTotal++
    $part = $step.Part
    $src = $step.Src
    $bytes = $step.Bytes
    $hash = $step.Hash
    $base = Split-Path $src -Leaf
    $remote = "$RemoteDir/$base"
    Write-Say ''
    Write-Say "--- $part : copie de $base ($bytes octets)"
    Invoke-AdbTee -AdbArgs @('push', '-p', $src, "$RemoteDir/") -LogPath (Join-Path $Run "push-$part.log") | Out-Null
    $remoteBytes = [long]0
    [long]::TryParse((Invoke-Adb @('shell', "wc -c < $remote")).Trim(), [ref]$remoteBytes) | Out-Null
    if ($remoteBytes -ne $bytes) {
      Write-Say "ECHEC $part : copie incomplete ($remoteBytes octets au lieu de $bytes)."
      continue
    }
    Write-Say "--- $part : ecriture sur /dev/block/by-name/$part"
    $ddCmd = "dd if=$remote of=/dev/block/by-name/$part bs=4096; echo DD_EXIT=`$?; sync"
    $ddText = Invoke-AdbTee -AdbArgs @('shell', $ddCmd) -LogPath (Join-Path $Run "dd-$part.log")
    $m = [regex]::Match($ddText, 'DD_EXIT=(\d+)')
    $ddCode = if ($m.Success) { $m.Groups[1].Value } else { '1' }
    if ($ddCode -ne '0') {
      Write-Say "ECHEC $part : dd a rendu le code $ddCode."
      continue
    }
    if ($devSha) {
      $readHash = ((Invoke-Adb @('shell', "head -c $bytes /dev/block/by-name/$part | sha256sum")).Trim() -split '\s+')[0].ToLower()
      if ($readHash -eq $hash) {
        Write-Ok "$part ecrit et verifie (sha256 identique)"
        $writesOk++
      } else {
        Write-Say "ECHEC $part : la relecture ne donne pas la meme empreinte."
        Write-Say "  attendu : $hash"
        Write-Say "  relu    : $(if ($readHash) { $readHash } else { 'vide' })"
      }
    } else {
      Write-Ok "$part ecrit (relecture non verifiee : sha256sum absent du recovery)"
      $writesOk++
    }
  } else {
    $installDone = 'oui'
    $zip = $step.Src
    $base = Split-Path $zip -Leaf
    Write-Say ''
    Write-Say "--- installation de $base par twrp install"
    Invoke-AdbTee -AdbArgs @('push', '-p', $zip, "$RemoteDir/") -LogPath (Join-Path $Run 'push-install.log') | Out-Null
    $remoteBytes = [long]0
    [long]::TryParse((Invoke-Adb @('shell', "wc -c < $RemoteDir/$base")).Trim(), [ref]$remoteBytes) | Out-Null
    if ($remoteBytes -ne $step.Bytes) {
      Write-Say "ECHEC installation : copie incomplete ($remoteBytes octets au lieu de $($step.Bytes))."
      continue
    }
    $installLog = Join-Path $Run 'install.log'
    $installCmd = "twrp install $RemoteDir/$base; echo INSTALL_EXIT=`$?"
    Invoke-AdbTee -AdbArgs @('shell', $installCmd) -LogPath $installLog | Out-Null
    $installText = ''
    if (Test-Path $installLog) { $installText = [IO.File]::ReadAllText($installLog) }
    $m = [regex]::Match($installText, 'INSTALL_EXIT=(\d+)')
    $code = if ($m.Success) { $m.Groups[1].Value } else { '' }
    $errorPattern = 'e3004|error installing|assert failed|failed to (mount|verify|install)|not enough space|no space left|zip (file )?is corrupt|unable to (mount|open)'
    $errors = @($installText -split "`r?`n" | Where-Object { $_ -match $errorPattern } | Select-Object -First 5)
    if ($code -eq '0' -and $errors.Count -eq 0) {
      Write-Ok 'installation terminee (twrp install code 0)'
      $installOk = 'oui'
    } else {
      Write-Say "ECHEC installation : code $(if ($code) { $code } else { 'absent' })."
      $errors | ForEach-Object { $cut = if ($_.Length -gt 160) { $_.Substring(0, 160) } else { $_ }; Write-Say "    $cut" }
    }
  }
}

# --- 7. result -------------------------------------------------------------

Write-Say ''
$result = 'reussi'
if ($writesTotal -gt 0 -and $writesOk -ne $writesTotal) { $result = 'echec' }
elseif ($installDone -eq 'oui' -and $installOk -ne 'oui') { $result = 'echec' }
elseif ($writesTotal -eq 0 -and $installDone -eq 'non') { $result = 'echec' }

$tail = @(
  "ecritures: $writesOk/$writesTotal"
  "installation: $installOk"
  "resultat: $result"
  "date_fin: $(Get-Date -Format 'yyyy-MM-dd HH:mm:ss')"
)
[IO.File]::AppendAllText((Join-Path $Run 'resume.txt'), ($tail -join "`n") + "`n", $script:Utf8)

if ($result -eq 'reussi') {
  Write-Ok "RESTAURATION REUSSIE ($writesOk/$writesTotal ecritures verifiees)"
} else {
  Write-Say 'RESULTAT : RESTAURATION INCOMPLETE'
  Write-Say "  ecritures verifiees : $writesOk/$writesTotal"
  Write-Say "  installation : $installOk"
  Write-Say "  journaux : $Run"
}

# --- 8. reboot, then diagnostic -------------------------------------------

Write-Say ''
$reboot = Read-Host 'Redemarrer maintenant sur le systeme ? (oui/non)'
if ($reboot -match '^(oui|o|yes|y)$') {
  Invoke-Adb @('reboot') | Out-Null
  Write-Say "Redemarrage demande. Attente de l'appareil..."
} else {
  Write-Say 'Pas de redemarrage. Le telephone reste dans TWRP.'
}

Write-Say ''
Write-Say 'Diagnostic du demarrage...'
$collector = Join-Path $here 'pc-test.ps1'
if (Test-Path $collector) {
  & $collector -Wait 180 -Out $Out -Adb $script:Adb -Serial $script:Serial
} else {
  Write-Say 'pc-test.ps1 absent a cote de ce script : lance-le a la main.'
}

$verdict = ''
$latest = Join-Path $Out 'latest.txt'
if (Test-Path $latest) {
  $d = (Get-Content $latest -TotalCount 1).Trim()
  $v = Join-Path $d 'VERDICT-fr.txt'
  if (Test-Path $v) { $verdict = $v }
}

Write-Say ''
if ($verdict -and (Select-String -Path $verdict -Pattern 'DEMARRE CORRECTEMENT' -Quiet)) {
  Write-Say 'Le telephone est revenu : Android a demarre.'
  Write-Say 'Fais les controles de docs/TESTING.md avant de reflasher la ROM.'
  Write-Say "Verdict : $verdict"
  exit 0
}

Write-Say "Le telephone n'est pas revenu pour l'instant."
if ($result -ne 'reussi') { Write-Say 'La restauration etait incomplete : lis les lignes ECHEC ci-dessus.' }
Write-Say 'Si le telephone est encore dans TWRP, redemarre avec Reboot > System et relance'
Write-Say 'test-boot. Si la table des partitions est touchee, il faut Odin et le firmware'
Write-Say 'stock du SM-G980F : aucun script TWRP ne peut la recreer.'
if ($verdict) { Write-Say "Verdict : $verdict" }
Write-Say "Dossier : $Run"
exit 1
