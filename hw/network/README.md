# hw/network: mobile data at first boot

Goal: make mobile data work **from the first successful boot**, with no manual setting. The rest of the radio topic is in [`../ims/`](../ims/README.md).

Everything here comes from a public APN file (LineageOS) and AOSP code. `selftest.sh` checks both scripts without a phone, with a fake `adb`; the order of checks on the device is in `FIRST-BOOT.md`.

Read first: [`docs/NETWORK.md`](../../docs/NETWORK.md) (the background) and [`FIRST-BOOT.md`](FIRST-BOOT.md) (the order of checks on the phone).

## Contents

| Path | Purpose | Ready |
|---|---|---|
| `apns/apns-fr.xml` | 20 French APNs, data and MMS, one source per block | yes |
| `apns/OPERATORS.md` | table of exact values, sources, derived values | yes |
| `apns/build-apns-conf.sh` | merges the fragment into the tree's `apns-conf.xml`, checks, backs up | yes |
| `check-data.sh` | six checks in one command, cause and action on each failure | yes |
| `FIRST-BOOT.md` | short document: check order, symptom by symptom | yes |
| `selftest.sh` | checks both scripts without a phone (fake `adb`) | yes |

## Three commands

```sh
# 1. put the APNs in the extracted tree, before building the image
bash hw/network/apns/build-apns-conf.sh \
  --base out/product/etc/apns-conf.xml --apply
bash hw/network/apns/build-apns-conf.sh --check out/product/etc/apns-conf.xml

# 2. after first boot, check data state
bash hw/network/check-data.sh --wifi-off

# 3. prove the scripts do what they say (without a phone)
bash hw/network/selftest.sh
```

`build-apns-conf.sh` without `--apply` modifies nothing. It removes blocks whose name begins with `FR-`, inserts the 20 blocks from the fragment and leaves the rest intact: the vivo file contains roaming APNs that a blind replacement would delete. It refuses to write if a foreign block changes.

## What `ci/` must wire

This folder does not touch `ci/`. For APNs to be in the image, the build must run the merge on the extracted `apns-conf.xml` before rebuilding `product`:

```sh
bash hw/network/apns/build-apns-conf.sh \
  --base "$TREE/product/etc/apns-conf.xml" --apply
```

If the package has no `product/etc/apns-conf.xml`, look for `system/etc/apns-conf.xml`. The path read at first boot is decided by `TelephonyProvider` when the image is built: a file present in both places is safe; a file present in neither is useless.

Nothing else needs wiring. `check-data.sh` is used after flashing, not in the build.

## Proven without a phone

| Proof | Method |
|---|---|
| The 20 APN blocks are valid XML with no duplicate | `build-apns-conf.sh` parses the fragment and checks the keys (mcc, mnc, apn, type) |
| The merge keeps foreign blocks | `selftest.sh` starts from a file with a roaming block and checks that it remains |
| The merge is idempotent | `FR-` blocks are removed before adding; `--check` finds 20 of 20 blocks |
| Each `check-data.sh` failure names a cause and an action | `selftest.sh` simulates six failures and checks the text |
| Exit codes are correct | 0 all pass, 1 one check fails, 2 usage error |

Not proven: that the vivo framework reads this file, that the Samsung modem accepts the session, or that the network answers. Those require the phone.

## Missing items outside this folder

| Missing item | Where described |
|---|---|
| Binding of `ImsService` to the vivo framework (`config_ims_mmtel_package`) | `docs/NETWORK.md` section 0.1, `hw/boot/04-radio-ims.sh` |
| Usable IMS stack: VoLTE, VoWiFi | `docs/NETWORK.md` sections 4.2 and 4.3 |
| Compiled `sehradiomanager` (5G/LTE+ icons, IMS state) | `hw/ims/compat/README.md` |
| Proof that the vivo framework keeps the HIDL radio client | `hw/ims/test-plan.md` step 0 |

## Rules

- Do not write "data works" before `check-data.sh` passes 6/6 **and** an SMS is sent and received, and a call has sound both ways.
- Do not replace vivo `apns-conf.xml` with the fragment alone: roaming disappears.
- Do not add an MMS APN whose proxy is not sourced. A dead proxy fails without a message.
