# Bridge: serve the vivo fingerprint HAL from the Samsung HAL

**Read this first: this is plan C.** Two cheaper paths come before it.

| Plan | What it is | Cost | When |
|---|---|---|---|
| A | Static RRO that adds `0:2:15` to `config_biometric_sensors` | one APK, no code | the framework still has the HIDL path |
| B | VINTF entry + SELinux rules | two files | the framework has the HIDL path but cannot reach the HAL |
| C | This bridge | Java, a jar replacement | the framework has no HIDL path at all |

Check which one you need with the two commands in
[`../framework/README.md`](../framework/README.md#what-to-check-first-on-the-rom-without-the-phone).

## What the bridge does

```
vivo framework
   |  vendor.vivo.hardware.biometrics.fingerprint.V2_0.IVivoFingerprint
   v
IVivoFingerprint.java   (generated, one method per vivo operation)
   |  BridgeCallback
   v
VivoBridge.java         (hand written, the mapping)
   |
SamsungHal.java         (hand written, HIDL 2.3 client)
   |
/vendor/bin/hw/android.hardware.biometrics.fingerprint@2.3-service.samsung
   |
libbauthserver -> TEEgris trustlet FINGER
```

The bridge holds no key and no template. The trust chain stays Samsung's.

## Why the vivo side is generated

The vivo `.hal` is not public. The class names and method signatures must come
from the ROM, not from a guess. Two steps:

```sh
./extract-vivo-hal.sh --tree <extracted tree>     # writes out/contract.txt
python3 gen-vivo-stub.py out/contract.txt         # writes out/vivo/.../IVivoFingerprint.java
```

The generator maps the AOSP 2.1 operation names onto `VivoBridge`. If the vivo
contract uses the same names, the mapping is direct. If a name differs, the
generator prints it and leaves a `TODO` in the output.

**Status**: the generator used to write `bridge.` calls on a field named
`mBridge`, so its output never compiled. That is fixed, and CI now compiles the
generated delegate from the vivo jar of a real image.

**Honest limit**: the generated class is a **delegate**, not the vivo client.
Its name ends in `Delegate` on purpose. To use it you must still read the
contract and confirm the package, the client class name and every signature. It
is not a drop-in replacement on its own.

## Why the vivo jar is replaced, not added

The vivo framework already loads
`/system/framework/vendor.vivo.hardware.biometrics.fingerprint-V2.0-java.jar`
from the boot classpath. Adding a second jar does not change the class loading
order. Replacing the jar in place does, and it needs no classpath edit, no
`privapp-permissions` entry and no new SELinux domain.

`build.sh` merges: it copies the original jar, drops only the classes we provide,
and adds ours. The vivo data classes stay untouched.

## What to patch, if this plan is the one

Replace the vivo **client class**, not the interface and not the framework. The
full procedure is in [`docs/FINGERPRINT.md` section 7.1](../../../docs/FINGERPRINT.md):
find the class in the vivo jar, keep its name and signatures, route every call to
`VivoBridge`, and merge it into that jar with `build.sh`. Do not patch
`FingerprintService` in `services.jar`: it is a signed vivo jar, and the
enrollment path may call vivo methods that AOSP does not have.

## Build

```sh
# the CI path: compile the core and the generated delegate, then dex them
../verify/check-bridge.sh --android-jar <android.jar> --tree <extracted tree>

# the packaging path: merge the classes into a copy of the vivo jar
./build.sh --tree <extracted tree> --android-jar <android.jar>
```

`check-bridge.sh` prints which HIDL classes it compiled against: the real jars
from the image, or `stubs/`. A wrong guess shows up as a javac error, not as a
runtime crash on the phone.

## What is certain, and what is not

**Certain**, read in AOSP source:

- The Samsung HAL is HIDL 2.3, instance `default`.
- The 2.1 Java surface is: `setNotify`, `preEnroll`, `enroll`, `postEnroll`,
  `getAuthenticatorId`, `cancel`, `enumerate`, `remove`, `setActiveGroup`,
  `authenticate`.
- HIDL enums are `int` in Java, and `onAuthenticated` delivers
  `ArrayList<Byte>`, not `byte[]`. Verified in
  `HidlToAidlCallbackConverter.java` (Android 16).
- The auth token is 69 bytes (`uint8_t[69]` in the `.hal`).

**Probable**:

- The vivo HAL mirrors the AOSP 2.1 operations, because vivo's framework must
  support `BiometricPrompt` and CTS.
- The vivo HAL is HIDL, not AIDL, because the jar is named `-V2.0-`.

**To test**:

- The vivo interface name, package and exact signatures.
- Whether the vivo framework calls `preEnroll` itself or expects the HAL to.
- Whether the framework checks `getAuthenticatorId` against a stored value.

## Open questions

1. Is the vivo HAL HIDL or AIDL on X500? If AIDL, this bridge does not apply and
   the answer is a native AIDL service instead.
2. Does the vivo framework pass its own callback object, or does it poll? The
   contract shows the callback interface.
3. Does the vivo framework verify the HAL's `getAuthenticatorId`? If yes, pass
   the Samsung value through unchanged. Never invent one.

## Cost

About 600 lines: 300 hand written, 300 generated. The risk is not the size, it is
that the vivo contract may not match the AOSP shape. Run the extractor before you
write more code.
