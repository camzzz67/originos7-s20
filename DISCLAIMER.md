# Avertissement

Ce projet est un port non officiel. Il n'est ni approuvé, ni soutenu, ni
affilié à vivo, à Samsung, à Google ou à ArtisanROM.

**Ce zip est une pré-release.** Il écrit les cinq partitions logiques et
`boot` / `dtbo` du `x1s`, et rien d'autre. Aucune fonction n'est garantie.

Flasher une image non signée annule la garantie, déclenche Knox et peut rendre
le téléphone inutilisable. Une erreur de manipulation peut effacer toutes les
données, y compris les photos. Tu flashes à tes risques, et tu es seul
responsable de ton appareil.

Ne coche jamais `Nand Erase` ni `Re-Partition` dans Odin sans le fichier `PIT`
exact de ton modèle. Ne flashe jamais un firmware ou une image destinés à un
autre modèle.

Le bootloader est déverrouillé et `vbmeta` est patché : Play Integrity refuse
l'appareil, et certaines applications bancaires ou Google ne fonctionneront
pas. Ce n'est pas un réglage à corriger.

Aucun fichier propriétaire vivo, Samsung ou Google n'est stocké dans ce dépôt.
Ces fichiers restent la propriété de leurs ayants droit et ne sont pas couverts
par la licence GPL-3.0 du code. Voir [`LICENSE`](LICENSE).

Aucune garantie n'est donnée, y compris celle que le téléphone redémarrera.
