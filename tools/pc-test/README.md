# pc-test

Test du démarrage et flash depuis un ordinateur, avec `adb` et le câble USB.
Guide complet : [docs/PC-TEST.md](../../docs/PC-TEST.md).

| Fichier | Rôle |
|---|---|
| `test-boot.bat` | entrée Windows du test, appelle `pc-test.ps1` |
| `test-boot.sh` | entrée Linux et macOS du test, collecte puis analyse |
| `pc-test.ps1` | collecte Windows : attente, mode, fichiers, verdict |
| `flash-pc.bat` | entrée Windows du flash, appelle `flash-pc.ps1` |
| `flash-pc.sh` | flash Linux et macOS : contrôles, copie, `twrp install` |
| `flash-pc.ps1` | flash Windows : mêmes contrôles et même résultat |
| `recover-pc.bat` | entrée Windows du retour en arrière, appelle `recover-pc.ps1` |
| `recover-pc.sh` | retour en arrière Linux et macOS : contrôles, `dd`, relecture |
| `recover-pc.ps1` | retour en arrière Windows : mêmes contrôles et même résultat |
| `analyze.sh` | analyse d'un dossier, verdict en français |
| `analyze.ps1` | même analyse sous Windows |
| `verdict.rules` | règles communes aux deux analyseurs |
| `selftest.sh` | test sans téléphone, faux `adb` et scénarios de test, de flash et de retour en arrière |
| `selftest-dry-run.sh` | rejoue les étapes 1 à 4 du premier flash avec le faux `adb`, sans téléphone |
| `fixtures/adb` | faux `adb` de ce rejeu : un S20 en recovery, et rien d'autre |

Les scripts n'ont besoin que d'`adb`. Rien n'est flashé, formaté ni redémarré
sans une réponse `oui` tapée à la main.

## Commandes

```
cd tools\pc-test
test-boot.bat
flash-pc.bat
recover-pc.bat -RestoreZip D:\restore-x1s.zip -Sha256 <hex>
```

```
cd tools/pc-test
sh test-boot.sh
sh flash-pc.sh
sh recover-pc.sh --restore-zip ~/restore-x1s.zip --sha256 <hex>
```

Le dossier daté va dans `runs/run-<date>/` pour le test,
`runs/flash-<date>/` pour le flash et `runs/recover-<date>/` pour le retour en
arrière (ignorés par Git). Le verdict est écrit dans
`VERDICT-fr.txt`, dans le dossier de collecte. Sur Linux ou macOS, `sh` devant le
script évite de dépendre du droit d'exécution du fichier.

## Vérifier avant de flasher

```
flash-pc.bat --check-only
sh flash-pc.sh --check-only
```

## Revenir en arrière

Trois entrées, une seule à la fois :

```
recover-pc.bat -RestoreZip D:\restore-x1s.zip -Sha256 <hex>
recover-pc.bat -RomZip D:\EvolutionX.zip -Images D:\images -RomSha256 <hex>
recover-pc.bat -Backup D:\TWRP\BACKUPS\R58M1234\2026-12-01--10-00-00
```

```
sh recover-pc.sh --restore-zip ~/restore-x1s.zip --sha256 <hex>
sh recover-pc.sh --rom-zip ~/EvolutionX.zip --images ~/images --rom-sha256 <hex>
sh recover-pc.sh --backup ~/TWRP/BACKUPS/R58M1234/2026-12-01--10-00-00
```

## Analyse seule

```
sh analyze.sh runs/run-20261212-2100
powershell -NoProfile -ExecutionPolicy Bypass -File analyze.ps1 -Folder runs\run-20261212-2100
```

## Test sans téléphone

```
sh selftest.sh
```

Le test est en POSIX `sh`, sans `bash`. `analyze.sh` et `analyze.ps1` lisent le
même `verdict.rules`, donc les deux systèmes donnent le même verdict.
