# Services of the first boot

What the first boot must serve, keep or remove. Three files:

| File | Role |
|---|---|
| [`hw/vendor/gaps/boot-services.tsv`](../hw/vendor/gaps/boot-services.tsv) | the list: one line per entry of the matrix, the action, the reason |
| [`hw/vendor/gaps/apply-gaps.sh`](../hw/vendor/gaps/apply-gaps.sh) | writes the list into a tree, or reads the image and writes the matrix elsewhere |
| [`hw/vendor/gaps/serve-required.py`](../hw/vendor/gaps/serve-required.py) | measures the pair and produces the list |

The list is not an opinion: each line comes from the output of
`serve-required.py` on the real pair, LineageOS 24.0 `x1s` `vendor` and vivo system
`PD2609` (OriginOS 7, Android 17) read from its OTA. The detail of the evidence
is in [`VENDOR-GAPS.md`](VENDOR-GAPS.md) §2bis.

## The nine entries

| Entry | Action | Reason |
|---|---|---|
| `android.frameworks.sensorservice@1.0::ISensorManager/default` | serve | declared by vivo, `system/etc/vintf/manifest.xml`, `max-level="8"` |
| `android.hidl.memory@1.0::IMapper/ashmem` | serve | declared by vivo, `max-level="7"` |
| `android.system.wifi.keystore@1.0::IKeystore/default` | serve | declared by vivo |
| `android.hidl.allocator@1.0::IAllocator/ashmem` | serve | declared by vivo, fragment `allocator@1.0-service.xml` |
| `android.hidl.manager@1.0::IServiceManager/default` | replace with `1.2` | vivo serves 1.2; the matrix asks for 1.0, an offer of 1.2 covers 1.0 |
| `android.frameworks.displayservice@1.0::IDisplayService/default` | remove | absent from the 19 vivo manifests, no library; the `vendor` does not link it |
| `android.frameworks.schedulerservice@1.0::ISchedulingPolicyService/default` | remove | same finding |
| `android.hardware.graphics.composer@2.1::IComposer/vr` | remove | no vivo manifest declares `composer`, nor the `vr` instance; the `vendor` has `2.4/default` |
| `android.hidl.token@1.0::ITokenManager/default` | remove | declared by vivo, but its `hwservicemanager` refuses to register it |

## What the system already does on its own

Four of the nine entries need no write: vivo declares them and serves them. The
`vendor` will therefore require HALs that the system provides:

- the sensors (`sensorservice`), the HIDL memory (`hidl.memory`), the Wi-Fi key
  store (`wifi.keystore`) and the ashmem share (`hidl.allocator`).

Two remarks, because they change the reading of the old document:

- `hidl.allocator` was announced as "not served". That was true of the
  LineageOS system, false of vivo. The announced risk falls: the only client of
  the `vendor` (`android.hardware.neuralnetworks@1.3-service.eden-drv`) finds a
  service.
- the vivo `hwservicemanager` is the only binary that speaks of `hidl.token`, and
  it speaks of it to refuse it: "Not registering android.hidl.token service
  because it is no longer supported". The vivo declaration is out of date.

## The two removals that surprise

- **`composer@2.1::IComposer/vr`**: `/vr` is the headset instance. This phone has
  none. The display goes through AIDL `hwc3` on the `vendor` side, and vivo
  declares no `composer` at all. The entry comes from the common tree
  `universal9830`.
- **`hidl.token`**: the `vendor` links it (`lib64/libmedia_omx.so`). The removal
  does not create the failure, it makes it visible in the matrix: the failure
  already exists at run time, since Android 17 refuses to register the service.
  The `remove` line writes that situation instead of hiding it.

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

`--system-img` is optional. Given, it checks each `serve` line against the
manifests of the image: an entry marked `serve` that the system does not offer
makes the command fail.

Exit codes: 0 nothing to do or done, 1 usage or file error, 2 failed check,
3 a change is needed (`--check`).

## Guarantees of the script

- the script writes what the list says only: no decision, no guessed name;
- `--check` changes nothing, not even a temporary file in the tree;
- it is idempotent: a second `--apply` writes `RIEN A CHANGER` and exits 0;
- `--apply` keeps `<matrix>.orig`, writes `<matrix>.boot-services.json` (hashes
  before and after, entries removed, replaced, served, reasons);
- `--revert` puts the original back and compares its sha256 with the one of the
  state;
- a `serve` or `replace` line that does not find its entry stops everything: the
  list and the matrix have diverged, nothing is written;
- a `remove` line whose entry is already gone is normal, not an error.

Measurement of 2026-12-13 on the real tree: 9 entries become 5, 34 lines changed,
sha256 `eefdf0657bcbfd19` → `95d30bcb4aabf4a8`, then back to `eefdf0657bcbfd19…`
by `--revert`, identical to the original at `cmp`.

## The honest limit

This configuration says what the files require; it does not say what the device
will do. What stays outside:

1. **SELinux.** The precompiled policy of the `vendor` carries the hash of its
   original system. The one of vivo will be different; `init` will have to
   rebuild the policy. It is the first likely cause of failure, and nothing here
   fixes it.
2. **The compatibility matrices of vivo cannot be read**: its manifests only
   can. An entry can therefore be required by the system without this document
   knowing it, in the other direction.
3. **213 files of the `vendor`** and part of `/system/bin` do not decode
   (shifted LZ4 blocks). "Absent" means "absent from the files read".
4. **The binaries.** `hidl.manager` 1.2, `hidl.token` refused, `allocator`
   served: the three rest on strings read in binaries, not on a trial.
5. **The rest of the system.** The vivo framework calls its own `vendor.vivo.*`
   services and its original Samsung extensions. This `vendor` does not have
   them.
