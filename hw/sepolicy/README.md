# `hw/sepolicy/` — the vendor policy, without guessing

The vendor of this port is the LineageOS 24.0 `x1s` image. It carries a
precompiled SELinux policy made for its own system, and the vivo system has a
different one. What happens at the first boot, what to do about it, and how to
collect the proof: that is this folder.

The analysis, with every measured value, is in
[docs/SEPOLICY.md](../../docs/SEPOLICY.md).

**No tool here has been run against a phone.** `01` and `02` were tested on a
fixture tree, `03` and `04` on synthetic logs: `sh hw/sepolicy/selftest.sh`
runs 48 checks. The image itself was read, so the sizes and digests below are
real; no policy was compiled, so the behaviour of a real boot is not measured.

## Contents

| File | What it does | Writes |
|---|---|---|
| `01-state.sh` | reads a vendor image or tree: policy files, version, digests, expected mode, and whether a domain is inside the CIL | nothing |
| `02-vendor-permissive.sh` | marks vendor domains permissive in `vendor_sepolicy.cil`, and puts it back | the CIL, or the image |
| `03-collect-denials.sh` | first boot: props, `dmesg`, `logcat`, `audit`, then one line per refusal sorted by frequency | a report folder |
| `04-gen-allow.py` | turns those refusals into candidate `allow` rules, with a warning on each doubtful one | `candidate.te`, `REPORT.md` |
| `selftest.sh` | proves all four on fixtures, no phone | temp files |
| `fixtures/` | a small vendor tree and a synthetic `dmesg` | — |

## The four commands

```sh
sh hw/sepolicy/01-state.sh --vendor work/vendor/vendor.img --odm work/x/odm
sh hw/sepolicy/02-vendor-permissive.sh --tree work/x/lvend        # read only
sh hw/sepolicy/02-vendor-permissive.sh --img work/vendor/vendor.img --apply
sh hw/sepolicy/03-collect-denials.sh --wait 240 --out reports/selinux-1
python3 hw/sepolicy/04-gen-allow.py --input reports/selinux-1/denials.raw \
    --out reports/selinux-1/rules
```

`01` and `02 --img` need `fsck.erofs`; `02 --img --apply` also needs
`mkfs.erofs` (package `erofs-utils`). Without them, pass an already extracted
directory with `--tree` and rebuild the image yourself.

## The risk, in one sentence

While a domain runs permissive, every refusal becomes an allowed access with no
blocking trace, so a service can read or write what it should not, and a fault
can simply move further down the boot.

## What this folder does not do

- It does not compile a `.te` file. The vendor policy is a prebuilt image: a
  `.te` in this repository changes nothing until the vendor policy is rebuilt
  with it. See [docs/SEPOLICY.md](../../docs/SEPOLICY.md) section 7.
- It does not touch `hw/vendor/`, `hw/boot/` or `ci/`.
- It does not prove that the phone boots.
