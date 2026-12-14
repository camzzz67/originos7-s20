# analyze.ps1 - read a pc-test folder and print the French verdict (Windows).
#
# Usage:
#   powershell -NoProfile -ExecutionPolicy Bypass -File analyze.ps1 -Folder runs\run-20261212-2100
#   powershell -NoProfile -ExecutionPolicy Bypass -File analyze.ps1
#
# Reads meta.txt and every *.txt of the folder, applies verdict.rules, and
# writes VERDICT-fr.txt in the folder. analyze.sh reads the same rules file, so
# Windows and Linux give the same verdict.

param(
  [string]$Folder = ''
)

$ErrorActionPreference = 'Continue'
$VERSION = '1.0'
$here = $PSScriptRoot
$rulesPath = if ($env:PC_TEST_RULES) { $env:PC_TEST_RULES } else { Join-Path $here 'verdict.rules' }
$utf8 = New-Object System.Text.UTF8Encoding($false)

function Write-Say {
  param([string]$Text = '')
  Write-Host $Text
}

function Resolve-RunFolder {
  param([string]$Dir)
  if (-not $Dir) { return '' }
  if (-not (Test-Path $Dir -PathType Container)) { return '' }
  $full = (Resolve-Path $Dir).Path
  $latest = Join-Path $full 'latest.txt'
  if ((Test-Path $latest) -and -not (Test-Path (Join-Path $full 'meta.txt'))) {
    $cand = (Get-Content $latest -TotalCount 1)
    if ($cand) {
      $cand = $cand.Trim()
      if ($cand -and (Test-Path $cand)) { return $cand }
    }
  }
  return $full
}

# --- locate the run folder -------------------------------------------------

$dir = Resolve-RunFolder $Folder
if (-not $dir) {
  foreach ($base in @((Join-Path $here 'runs'), (Join-Path (Get-Location) 'runs'))) {
    if (-not (Test-Path $base)) { continue }
    $latest = Join-Path $base 'latest.txt'
    if (Test-Path $latest) {
      $cand = (Get-Content $latest -TotalCount 1)
      if ($cand) {
        $cand = $cand.Trim()
        if ($cand -and (Test-Path $cand)) { $dir = $cand; break }
      }
    }
  }
}
if (-not $dir) {
  Write-Say 'Aucun dossier de collecte trouve.'
  Write-Say 'Lance d''abord le test : test-boot.bat'
  exit 2
}
if (-not (Test-Path $rulesPath)) {
  Write-Say "Fichier de regles absent : $rulesPath"
  Write-Say 'Les scripts doivent rester dans le meme dossier.'
  exit 2
}

# --- meta ------------------------------------------------------------------

$meta = @{}
$metaFile = Join-Path $dir 'meta.txt'
if (Test-Path $metaFile) {
  foreach ($line in [IO.File]::ReadAllLines($metaFile)) {
    if ($line -match '^([^:]+):\s*(.*)$') { $meta[$Matches[1].Trim()] = $Matches[2].Trim() }
  }
}
function Get-MetaValue {
  param([string]$Key)
  if ($meta.ContainsKey($Key)) { return [string]$meta[$Key] }
  return ''
}

$mode = Get-MetaValue 'mode'
if (-not $mode) { $mode = 'inconnu' }
$boot = Get-MetaValue 'sys.boot_completed'
$restart = Get-MetaValue 'restart'
$interrupt = Get-MetaValue 'interruption'
$selinux = Get-MetaValue 'est_selinux'
if (-not $selinux) { $selinux = Get-MetaValue 'selinux' }
$serial = Get-MetaValue 'serial'
$model = Get-MetaValue 'ro.product.model'

if ($boot -eq '1') { $bootTxt = 'oui' } else { $bootTxt = "non (sys.boot_completed=$(if ($boot) { $boot } else { 'vide' }))" }

# --- gather the text -------------------------------------------------------

$files = @(Get-ChildItem -Path $dir -Filter '*.txt' -File -ErrorAction SilentlyContinue |
  Where-Object { $_.Name -notlike 'VERDICT*' })
$lines = New-Object System.Collections.Generic.List[string]
foreach ($file in $files) {
  foreach ($l in [IO.File]::ReadAllLines($file.FullName)) {
    if ($l.StartsWith('#')) { continue }
    $lines.Add($l)
  }
}
$text = $lines -join "`n"
$textBytes = $text.Length
$nfiles = $files.Count

# --- rule engine (shared with analyze.sh) ---------------------------------

$rules = New-Object System.Collections.Generic.List[object]
foreach ($line in [IO.File]::ReadAllLines($rulesPath)) {
  if (-not $line -or $line.StartsWith('#')) { continue }
  $p = $line -split '@@'
  if ($p.Count -lt 6) { continue }
  $rules.Add([pscustomobject]@{
      Level   = $p[0]
      Min     = [int]$p[1]
      Title   = $p[2]
      Cause   = $p[3]
      Action  = $p[4]
      Pattern = $p[5]
    })
}

$findings = New-Object System.Collections.Generic.List[object]

# --- service loop ----------------------------------------------------------

$svcCounts = @{}
foreach ($m in [regex]::Matches($text, "Service '([^']+)'")) {
  $name = $m.Groups[1].Value
  if ($svcCounts.ContainsKey($name)) { $svcCounts[$name]++ } else { $svcCounts[$name] = 1 }
}
$loopName = ''
$loopCount = 0
if ($svcCounts.Count -gt 0) {
  $top = $svcCounts.GetEnumerator() | Sort-Object -Property Value -Descending | Select-Object -First 1
  if ($top.Value -ge 3) {
    $loopName = $top.Key
    $loopCount = $top.Value
  }
}
if ($loopName) {
  $findings.Add([pscustomobject]@{
      Level   = 'BLOQUANT'
      Count   = $loopCount
      Title   = "Boucle sur le service $loopName"
      Cause   = "init relance ce service et il meurt a chaque demarrage : le systeme n atteint jamais sys.boot_completed=1."
      Action  = "Ouvre logcat.txt aux lignes de $loopName. Cherche juste avant un CANNOT LINK EXECUTABLE, une .so manquante ou un refus avc: denied. Corrige cette dependance, pas le service."
      Pattern = [regex]::Escape($loopName)
      Evidence = @()
    })
}

# --- SELinux ---------------------------------------------------------------

$avc = 0
foreach ($l in $lines) {
  if ($l -match 'avc: *denied|type=1400') { $avc++ }
}
if ($avc -ge 5) {
  $findings.Add([pscustomobject]@{
      Level   = 'BLOQUANT'
      Count   = $avc
      Title   = "Refus SELinux bloquants ($avc lignes)"
      Cause   = "Un service du framework demande un fichier, un service ou une propriete que la policy Samsung n autorise pas. Plusieurs refus bloquent le demarrage."
      Action  = "Pour ce port, le noyau doit demarrer avec androidboot.selinux=permissive (docs/FEASIBILITY.md). Si le telephone reste en enforcing, ajoute les regles listees dans selinux.txt a hw/core/sepolicy/core_vendor.te et recompile la policy."
      Pattern = 'avc: *denied'
    })
} elseif ($avc -gt 0) {
  $findings.Add([pscustomobject]@{
      Level   = 'A VERIFIER'
      Count   = $avc
      Title   = "Refus SELinux isoles ($avc lignes)"
      Cause   = "Des refus existent mais ils sont peu nombreux : ils peuvent bloquer un service precis, pas le demarrage entier."
      Action  = "Lis les lignes avc: denied dans selinux.txt. Si un domaine correspond au service qui boucle, ajoute la regle dans hw/core/sepolicy/core_vendor.te."
      Pattern = 'avc: *denied'
    })
}

# --- rules -----------------------------------------------------------------

foreach ($rule in $rules) {
  $c = 0
  foreach ($l in $lines) {
    if ($l -match $rule.Pattern) { $c++ }
  }
  if ($c -gt 0 -and $c -ge $rule.Min) {
    $findings.Add([pscustomobject]@{
        Level   = $rule.Level
        Count   = $c
        Title   = $rule.Title
        Cause   = $rule.Cause
        Action  = $rule.Action
        Pattern = $rule.Pattern
      })
  }
}

if ($loopName) {
  $findings = @($findings | Where-Object { $_.Title -ne 'Un service ne demarre pas' })
}
$findn = $findings.Count

# --- headline --------------------------------------------------------------

$head = ''
$action = ''
$note = ''

switch ($mode) {
  'download' {
    $head = "MODE DOWNLOAD : le telephone n'a pas demarre."
    $action = "1. Maintenir Volume Bas + Power pendant 7 secondes pour quitter le mode download. 2. Attendre 60 secondes. 3. Rebrancher le cable et relancer test-boot. Si l'ecran revient au mode download, le bootloader s'arrete avant le noyau : reflashe boot et dtbo du pack ArtisanROM x1s avec Odin."
  }
  'aucun' {
    $head = 'AUCUN APPAREIL DETECTE : le telephone ne repond pas a adb.'
    $action = "1. Verifier le cable et le port USB, puis 'adb kill-server' et relancer. 2. Sur le telephone : Options pour les developpeurs > Debogage USB. 3. Si l'ecran montre l'avertissement download, suis la section download de docs/PC-TEST.md."
  }
  'unauthorized' {
    $head = 'DEBOGAGE USB NON AUTORISE.'
    $action = "Debrancher, rebrancher, puis accepter la fenetre 'Autoriser le debogage USB ?' sur l'ecran du telephone. Cocher 'Toujours autoriser'. Relancer test-boot."
  }
  'offline' {
    $head = 'APPAREIL HORS LIGNE.'
    $action = "Debrancher, rebrancher, 'adb kill-server', puis relancer test-boot. Si le telephone redemarre en boucle, attends 60 secondes avant de relancer."
  }
  'sideload' {
    $head = "MODE SIDELOAD (TWRP) : Android n'a pas demarre."
    $action = "Dans TWRP : Reboot > System. Attendre 60 secondes, puis relancer test-boot. Si le telephone revient sur TWRP, lance la collecte TWRP de docs/BOOT-DIAG.md."
  }
  'recovery' {
    if ($textBytes -lt 120) {
      $head = 'AUCUNE TRACE : le telephone est en recovery mais les journaux sont vides.'
      $action = 'Dans TWRP : Advanced > Copy Log, puis relancer test-boot. Si le dossier reste vide, reflashe boot et dtbo depuis le pack ArtisanROM x1s.'
    } else {
      $head = "RECOVERY : Android n'a pas demarre, le telephone est dans TWRP."
      $action = 'Pour revenir a un etat qui demarre : Restore de la sauvegarde Boot + Dtbo, Wipe > Format Data, puis Reboot > System. La cause probable est nommee ci-dessous.'
    }
  }
  'systeme' {
    if ($boot -eq '1') {
      $head = 'DEMARRE CORRECTEMENT : sys.boot_completed=1.'
      $action = 'Fais les 14 controles de docs/TESTING.md et note les resultats. Si un defaut est liste ci-dessous, corrige-le avant de conclure.'
    } elseif ($textBytes -lt 120) {
      $head = "AUCUNE TRACE : Android n'a pas fini de demarrer et les fichiers sont vides."
      $action = 'Redemarrer normalement, attendre 60 secondes, puis relancer test-boot. Si le telephone redemarre en boucle, entre dans TWRP et lance la collecte de docs/BOOT-DIAG.md.'
    } else {
      $head = "PLANTAGE AU DEMARRAGE : Android n'a pas fini de demarrer (sys.boot_completed vide ou 0)."
      $action = 'La cause probable est nommee ci-dessous, avec la prochaine action.'
    }
  }
  default {
    $head = 'MODE INCONNU.'
    $action = 'Rebrancher le telephone, le redemarrer, puis relancer test-boot.'
  }
}

$topTitle = ''
$topAction = ''
$blocking = @($findings | Where-Object { $_.Level -eq 'BLOQUANT' })
if ($blocking.Count -gt 0) {
  $topTitle = $blocking[0].Title
  $topAction = $blocking[0].Action
} else {
  $other = @($findings | Where-Object { $_.Level -eq 'PROBABLE' -or $_.Level -eq 'A VERIFIER' })
  if ($other.Count -gt 0) {
    $topTitle = $other[0].Title
    $topAction = $other[0].Action
  }
}

if ($topTitle) {
  switch ($mode) {
    'recovery' { $action = $topAction }
    'systeme' {
      if ($boot -ne '1') { $action = $topAction }
      else { $note = 'Des defauts ont ete detectes malgre le demarrage : lis le detail ci-dessous.' }
    }
  }
}

# --- write the report ------------------------------------------------------

$report = New-Object System.Collections.Generic.List[string]
$report.Add('ORIGINOS7 - VERDICT DE TEST USB')
$report.Add('===============================')
$report.Add("Dossier           : $dir")
$report.Add("Mode detecte      : $mode")
$report.Add("Android demarre   : $bootTxt")
$report.Add("Modele            : $(if ($model) { $model } else { 'inconnu' })")
$report.Add("Numero de serie   : $(if ($serial) { $serial } else { 'inconnu' })")
$report.Add("SELinux           : $(if ($selinux) { $selinux } else { 'inconnu' })")
$report.Add("Redemarrage       : $(if ($restart) { $restart } else { 'inconnu' })")
$report.Add("Interruption      : $(if ($interrupt) { $interrupt } else { 'non' })")
$report.Add("Fichiers lus      : $nfiles fichiers, $textBytes octets de texte")
$report.Add("Date de l analyse : $(Get-Date -Format 'yyyy-MM-dd HH:mm:ss')")
$report.Add('')
$report.Add('VERDICT')
$report.Add('-------')
$report.Add($head)
if ($note) { $report.Add($note) }
if ($topTitle) {
  $report.Add("Cause la plus probable : $topTitle")
} elseif ($mode -eq 'systeme' -and $boot -ne '1') {
  $report.Add('Cause la plus probable : aucun motif connu dans ces fichiers.')
}
$report.Add("Prochaine action      : $action")
$report.Add("Constats              : $findn")
$report.Add('')
$report.Add('DETAIL')
$report.Add('------')
if ($findn -eq 0) {
  $report.Add('   Aucun motif connu dans ces fichiers.')
} else {
  $num = 0
  foreach ($item in $findings) {
    $num++
    $report.Add('')
    $report.Add(("{0}. [{1}] {2} ({3} ligne(s))" -f $num, $item.Level, $item.Title, $item.Count))
    $report.Add("   Cause probable : $($item.Cause)")
    $report.Add('   Preuves :')
    $shown = 0
    foreach ($file in $files) {
      if ($shown -ge 4) { break }
      $fl = @([IO.File]::ReadAllLines($file.FullName))
      $hits = @($fl | Where-Object { -not $_.StartsWith('#') -and $_ -match $item.Pattern } | Select-Object -First (4 - $shown))
      foreach ($h in $hits) {
        $cut = if ($h.Length -gt 160) { $h.Substring(0, 160) } else { $h }
        $report.Add("     $($file.Name) : $cut")
        $shown++
      }
    }
    if ($shown -eq 0) { $report.Add('     (motif lu dans le texte, lignes non conservees)') }
    $report.Add("   Prochaine action : $($item.Action)")
  }
}
$report.Add('')
$report.Add('CE QUE J ENVOIE')
$report.Add('---------------')
foreach ($file in $files) {
  $report.Add(('   {0,-24} {1} octets' -f $file.Name, $file.Length))
}
$pulled = Join-Path $dir 'pulled'
if (Test-Path $pulled) {
  $n = @(Get-ChildItem -Path $pulled -Recurse -File -ErrorAction SilentlyContinue).Count
  $report.Add(('   {0,-24} {1} fichiers' -f 'pulled/', $n))
}
$report.Add('')
$report.Add('Envoie le dossier complet, pas une capture d ecran.')

$reportPath = Join-Path $dir 'VERDICT-fr.txt'
[IO.File]::WriteAllText($reportPath, ($report -join "`n") + "`n", $utf8)

$report | ForEach-Object { Write-Say $_ }
Write-Say ''
Write-Say "Verdict ecrit : $reportPath"
