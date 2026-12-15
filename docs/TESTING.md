# Test the first boot

- Chiffres du build : voir [DOWNLOAD.md](DOWNLOAD.md), écrits par le build.

The full procedure is in [FIRST-BOOT-RUNBOOK.md](FIRST-BOOT-RUNBOOK.md): prerequisites, the three controls before the first write, each write with its result, post-reboot collection, the decision tree, and commands never to run. Every command exists in the repository or is an `adb` or TWRP command; every step gives its exit code.

Other routes:

| When | Page |
|---|---|
| No computer at hand, phone alone | [INSTALL-FR.md](INSTALL-FR.md) (French) |
| Phone does not boot at all | [QUE-FAIRE-SI-CA-NE-DEMARRE-PAS.md](QUE-FAIRE-SI-CA-NE-DEMARRE-PAS.md) |

## Results of the first boot

Record results after a boot that reaches the home screen. `État`: OK, KO, partial, or to do.

| Feature | État | Remark |
|---|---|---|
| Boot | | |
| Mobile network | | |
| Calls | | |
| SMS | | |
| VoLTE | | |
| Wi-Fi | | |
| Bluetooth | | |
| Camera | | |
| Fingerprint | | |
| Torch | | |
| Sound | | |
| Touch | | |
| 120 Hz | | |
| USB | | |
| Play Store | | |
| Other | | |

No result is filled in yet: no boot on a real S20 is recorded in this repository.

## See also

- Installation and rollback: [INSTALL.md](INSTALL.md)
- First-boot runbook: [FIRST-BOOT-RUNBOOK.md](FIRST-BOOT-RUNBOOK.md)
- Port limits: [ETAT-DES-FONCTIONS.md](ETAT-DES-FONCTIONS.md)
- Root methods: [ROOT.md](ROOT.md)
- State of the repository: [STATE.md](STATE.md)
