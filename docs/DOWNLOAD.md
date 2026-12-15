# Download OriginOS 7 for the S20

## 0. Single link

Repository: <https://github.com/camzzz67/originos7-s20>. No repository release carries the ROM zip, and GitHub Pages is not enabled: no single link is ready to send to the owner yet. Repository releases carry the base (`base-v1.0.0`), the `super` table (`restore-v1.0.0`), the kernel (`kernel-boot`) and CI reports (`ci-report`), not the ROM. The old address `florojidfj.github.io` and the old `florojidfj` repository return 404 (checked 2026-12-14). The published zip is on gofile; see section 0b.

In *Settings* > *Pages* > *Source*, choosing **GitHub Actions** activates the repository `site/` once.

## 0b. Numbers of the last built zip

`tools/release/update-docs.sh` rewrites these four lines at each build. They describe the zip the build produced, not a promise.

- Link : <https://gofile.io/d/L7BmcX4S>
- Taille totale : 7 459 471 036 octets (6.95 GiB)
- SHA256 : `68f08e2df380d9497f41a894a533e65007edb96a5277f3c16a9e56ae2021eee5`
- MD5 : `a5e5a0dfaa785c3603971845c696a817`

The contents, checks and unchecked points of this zip are in [RELEASE-V5.md](RELEASE-V5.md). The release v4 zip does not install: see [DEFECT-V4-INSTALLER.md](DEFECT-V4-INSTALLER.md).

## 0c. Odin archive of `boot`

`kernel/odin-tar.sh` writes a single-member tar, `boot.img`, for the **AP** slot of Odin. It refuses an image larger than the `boot` partition and checks the Android header before writing the archive.

- File: `boot-x1s-fit.tar`
- Size: 45 004 800 bytes
- Tar SHA256: `36cc44c7cec0e161738eb99d241e151848e6b31e24b4b07b0b47fc281c87a191`
- Member: `boot.img`, 44 994 560 bytes, `3521f615…`

The complete pack `out/odin-pack.tar` (three images in one tar) was not rebuilt. It needs 9 436 041 216 bytes and 3 520 360 448 bytes remained, short by 5 915 680 768 bytes. It is a plain tar of `super.img`, `boot.img` and `dtbo.img`; all three files are in the zip above.

## 1. Files to download

| File | Role | Where |
|---|---|---|
| `OriginOS7-S20.zip` | The ROM, one file | Direct link on the release page |
| `sha256.txt` | Hash of the zip and of each release file | Release |
| `boot-x1s-fit.tar` | Pinned `boot` image for Odin AP | See 0c |
| `OriginOS7-look-<version>.zip` | Look pack, optional Magisk module | Release |
| `boot-magisk-*.img` | `boot` image rooted by Magisk | Release |
| `boot-apatch.img` | `boot` image rooted by APatch, if the build has the key | Release |
| `Magisk-*.apk`, `KernelSU_Next_*.apk`, `ReSukiSU_*.apk`, `APatch_*.apk` | Manager applications for the four root methods | Release |
| Odin pack (ArtisanROM Aether) | Unlocked `vbmeta`, TWRP | See `odin/README.md` |
| `OriginOS7-super-restore.zip` | Restores an empty `super` table | Release |

No file is split. There is no `.part00`, no `cat` command, and no assembly step. A zip larger than 2 GiB is not a GitHub release file; it is served by a direct link, and `publish-release.sh` refuses to split it.

## 2. Verify the zip

The zip is larger than 2 GiB; a SHA256 hash is the only complete check.

On Linux or macOS, in the file's folder:

```sh
sha256sum OriginOS7-S20.zip
```

Windows PowerShell:

```powershell
Get-FileHash .\OriginOS7-S20.zip -Algorithm SHA256 | Format-List
```

Compare the result with the `OriginOS7-S20.zip` line in `sha256.txt` and with the `- SHA256 :` line above. Both must match.

In TWRP's terminal:

```sh
sha256sum /sdcard/OriginOS7-S20.zip
```

## 3. Other files

`sha256.txt` uses the `sha256sum` format. To verify one file:

```sh
sha256sum -c sha256.txt --ignore-missing
```

The Odin pack does not come from this repository; it comes from the ArtisanROM release. Its hash is in `odin/sha256.txt`. See `odin/README.md` and `docs/INSTALL.md`.

## 4. Root

The ROM includes no root. Four methods are described in [ROOT.md](ROOT.md), with the exact file to flash and the rollback. Install one at a time.
