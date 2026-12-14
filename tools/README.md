# Tools

Inventory of the programs the build uses. The build scripts download and call
them. `tools/bin/` is ignored by Git. The one vendored file is
`sdat2img.py`, under [`../third_party/`](../third_party/); the full list,
with licences, provenance and hashes, is in
[`../THIRD-PARTY.md`](../THIRD-PARTY.md).

| Tool | Version or source | Used by | Use |
|---|---|---|---|
| `payload-dumper-go` | `github.com/ssut/payload-dumper-go`, Go 1.22+ | `ci/build2.sh`, `ci/build12.sh` | extract `system`, `product`, `system_ext` from the vivo `payload.bin` |
| `fsck.erofs` | `erofs-utils` | `ci/build2.sh`, `ci/build12.sh`, `ci/build13.sh` | extract and check erofs images |
| `mkfs.erofs` | `erofs-utils` | `ci/build7.sh`, `ci/build9.sh`, `ci/build12.sh` | rebuild images with `-zlz4hc` and `--file-contexts` |
| `lpmake` | `Rprop/aosp15_partition_tools`, static x86_64 | `ci/build12.sh` | build `super.img` and the empty `super` metadata |
| `lpunpack` | `Rprop/aosp15_partition_tools` | manual use | split a `super.img` |
| `getfattr` | `attr` | `ci/build13.sh` | read `security.selinux` |
| `zip`, `unzip` | distribution packages | `ci/build12.sh` | build and check the TWRP zip |
| `curl` | distribution package | build scripts | download and upload |

## Install on Ubuntu 22.04 or 24.04

```sh
sudo apt-get install -y unzip zip erofs-utils attr \
  android-sdk-libsparse-utils policycoreutils curl
sudo curl -fsSL -o /usr/local/bin/lpmake \
  https://raw.githubusercontent.com/Rprop/aosp15_partition_tools/main/linux_glibc_x86_64/lpmake
sudo chmod +x /usr/local/bin/lpmake
go install github.com/ssut/payload-dumper-go@latest
```


## Check an image label

```sh
sudo mkdir -p /mnt/ero
sudo mount -t erofs -o loop,ro out/system.img /mnt/ero
sudo getfattr -n security.selinux --only-values /mnt/ero/bin/app_process64
sudo umount /mnt/ero
```

`fsck.erofs --extract` drops xattrs, so an extraction cannot prove a label.
Mount the image.

Sources of each input and the partition budget: [docs/SOURCES.md](../docs/SOURCES.md).
