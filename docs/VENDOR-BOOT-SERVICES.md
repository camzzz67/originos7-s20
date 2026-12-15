# First-boot services

The first boot uses three files:

| File | Role |
|---|---|
| [`hw/vendor/gaps/boot-services.tsv`](../hw/vendor/gaps/boot-services.tsv) | One line per matrix entry: action and reason. |
| [`hw/vendor/gaps/apply-gaps.sh`](../hw/vendor/gaps/apply-gaps.sh) | Writes the list into a tree, or reads an image and writes the matrix elsewhere. |
| [`hw/vendor/gaps/serve-required.py`](../hw/vendor/gaps/serve-required.py) | Measures the pair and produces the list. |

Each line comes from `serve-required.py` on the real pair: LineageOS 24.0 `x1s` `vendor` and vivo system `PD2609` (OriginOS 7, Android 17) read from its OTA. The evidence is in [`VENDOR-GAPS.md`](VENDOR-GAPS.md) §2bis.

## The nine entries

| Entry | Action | Reason |
|---|---|---|
| `android.frameworks.sensorservice@1.0::ISensorManager/default` | serve | Declared by vivo in `system/etc/vintf/manifest.xml`, `max-level="8"`. |
| `android.hidl.memory@1.0::IMapper/ashmem` | serve | Declared by vivo, `max-level="7"`. |
| `android.system.wifi.keystore@1.0::IKeystore/default` | serve | Declared by vivo. |
| `android.hidl.allocator@1.0::IAllocator/ashmem` | serve | Declared by vivo, fragment `allocator@1.0-service.xml`. |
| `android.hidl.manager@1.0::IServiceManager/default` | replace with `1.2` | vivo serves 1.2; the matrix asks for 1.0, and 1.2 covers 1.0. |
| `android.frameworks.displayservice@1.0::IDisplayService/default` | remove | Absent from the 19 vivo manifests and from the libraries; the `vendor` does not link it. |
| `android.frameworks.schedulerservice@1.0::ISchedulingPolicyService/default` | remove | Same finding. |
| `android.hardware.graphics.composer@2.1::IComposer/vr` | remove | No vivo manifest declares `composer` or the `vr` instance; the `vendor` has `2.4/default`. |
| `android.hidl.token@1.0::ITokenManager/default` | remove | Declared by vivo, but its `hwservicemanager` refuses to register it. |

## Services the system already provides

Four of the nine entries need no write. vivo declares and serves them, so the `vendor` requires HALs that the system provides:

- sensors (`sensorservice`), HIDL memory (`hidl.memory`), Wi-Fi key store (`wifi.keystore`) and ashmem share (`hidl.allocator`).

Two findings correct the older document:

- `hidl.allocator` was reported as "not served". That was true of the LineageOS system, not of vivo. The only `vendor` client (`android.hardware.neuralnetworks@1.3-service.eden-drv`) finds a service.
- The vivo `hwservicemanager` refuses `hidl.token`: "Not registering android.hidl.token service because it is no longer supported". The vivo declaration is out of date.

## Two removals explained

- **`composer@2.1::IComposer/vr`**: `/vr` is the headset instance. This phone has none. The display uses AIDL `hwc3` on the `vendor` side, and vivo declares no `composer`. The entry comes from the common tree `universal9830`.
- **`hidl.token`**: the `vendor` links it (`lib64/libmedia_omx.so`). The removal does not create the failure; it records a failure that already exists at run time, since Android 17 refuses to register the service.

## How to apply

```sh
# 1. read only: would the matrix ask for a change?
bash hw/vendor/gaps/apply-gaps.sh --check  --tree work/vendor/root

# 2. write the tree (keeps <matrix>.orig and a JSON state)
bash hw/vendor/gaps/apply-gaps.sh --apply  --tree work/vendor/root

# 3. come back, with sha256 checking
bash hw/vendor/gaps/apply-gaps.sh --revert --tree work/vendor/root

# 4. on the image, without extracting it: the matrix is read inside
bash hw/vendor/gaps/apply-gaps.sh --check --vendor-img work/vendor/vendor.img \
    --system-img work/system.img --system-img work/system_ext.img

# 5. the image is not writable in place: the fixed matrix comes out in a folder
bash hw/vendor/gaps/apply-gaps.sh --apply --vendor-img work/vendor/vendor.img --out out/vendor
```

`--system-img` is optional. When given, it checks each `serve` line against the image manifests. A `serve` entry that the system does not offer makes the command fail.

Exit codes: `0` nothing to do or done; `1` usage or file error; `2` failed check; `3` a change is needed (`--check`).

## Script guarantees

- The script writes only what the list says. It makes no decision and guesses no name.
- `--check` changes nothing, including temporary files in the tree.
- It is idempotent: a second `--apply` prints `RIEN A CHANGER` and exits 0.
- `--apply` keeps `<matrix>.orig` and writes `<matrix>.boot-services.json` with hashes before and after, entries removed, replaced and served, and reasons.
- `--revert` restores the original and compares its sha256 with the state.
- A `serve` or `replace` line that does not find its entry stops everything. The list and the matrix have diverged, and nothing is written.
- A `remove` line whose entry is already gone is normal, not an error.

Measurement of 2026-12-13 on the real tree: 9 entries become 5, 34 lines changed, sha256 `eefdf0657bcbfd19` → `95d30bcb4aabf4a8`, then back to `eefdf0657bcbfd19…` by `--revert`, identical to the original with `cmp`.

## Limits

This configuration states what the files require, not what the device will do:

1. **SELinux.** The precompiled policy of the `vendor` carries the hash of its original system. The vivo system has a different hash, so `init` must rebuild the policy. This is the first likely failure, and nothing here fixes it.
2. **The vivo compatibility matrices cannot be read**, only its manifests. The system can therefore require an entry that this document does not know about.
3. **213 files of the `vendor`** and part of `/system/bin` do not decode (shifted LZ4 blocks). "Absent" means absent from the files read.
4. **Binaries.** `hidl.manager` 1.2, refused `hidl.token` and served `allocator` rest on strings read in binaries, not on a trial.
5. **The rest of the system.** The vivo framework calls its own `vendor.vivo.*` services and its original Samsung extensions. This `vendor` does not have them.
