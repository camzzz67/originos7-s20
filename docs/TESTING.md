# Test the first boot

- Chiffres du build : voir [DOWNLOAD.md](DOWNLOAD.md), écrits par le build.

The procedure is not on this page any more: there is one, and it is
[`FIRST-BOOT-RUNBOOK.md`](FIRST-BOOT-RUNBOOK.md). It gives the prerequisites,
the three controls before the first write, the writes with the result of each,
the collection after the reboot, the decision tree and the commands never to
run. Every command it quotes exists in the repository or is an `adb`/TWRP
command, and every step gives its exit code.

Two other routes stay, for the states the runbook does not cover:

| When | Page |
|---|---|
| no computer at hand, the phone alone | [`INSTALL-FR.md`](INSTALL-FR.md) (French) |
| the phone does not boot at all | [`QUE-FAIRE-SI-CA-NE-DEMARRE-PAS.md`](QUE-FAIRE-SI-CA-NE-DEMARRE-PAS.md) |

The table of section 6 is the list to fill, feature by feature, after a boot
that reaches the home screen.

## 6. Results of the first boot

To fill after the checks. `État`: OK, KO, partial, or to do.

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

No result is filled in yet: no boot on a real S20 is recorded in this
repository.

## See also

- Installation and rollback: [docs/INSTALL.md](INSTALL.md)
- Limits of the port: [docs/ETAT-DES-FONCTIONS.md](ETAT-DES-FONCTIONS.md)
- Root, GApps and Play Integrity: [docs/ROOT-GMS.md](ROOT-GMS.md)
- State of the features: [docs/STATUS.md](STATUS.md)
