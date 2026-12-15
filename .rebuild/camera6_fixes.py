import hashlib

path = 'docs/CAMERA.md'
text = open(path, encoding='utf-8').read()
pairs = []

pairs.append(('''**Short answer: unknown, and the standard path is the only one with a chance.**
The vivo `cameraserver` is modified: it is hard-linked to vivo libraries whose
service lives in the vivo vendor partition, which we do not have. That same
binary still knows both provider worlds, HIDL 2.4 to 2.7 and AIDL
`ICameraProvider`. The vendor the zip ships is Samsung's factory Android 11 one,
and it serves the **HIDL** one: measured in [`BOOT-DIAG.md`](BOOT-DIAG.md)
§19.2, it declares and registers
`android.hardware.camera.provider@2.6::ICameraProvider/legacy/0`, and no AIDL
camera provider exists in the image. Against the level-202604 matrix of the vivo
system, which asks for AIDL only, the pair does not match on paper; what it does
at run time is not measured.''', '''**Short answer: the system still accepts a HIDL camera provider; the libraries
are what is missing.** Measured on 2026-12-15 (section 6): the vivo
`hwservicemanager` accepts the Samsung interface chain, the vivo `cameraserver`
asks both HIDL 2.4 to 2.7 and AIDL `ICameraProvider`, and the level-202604 matrix
is not enforced at boot. The vendor the zip ships is Samsung's factory Android 11
one, which serves the HIDL provider only (section 2,
[`BOOT-DIAG.md`](BOOT-DIAG.md) §19.2). Of the ten camera HIDL libraries that
stack needs, seven are in `/system/lib64` of the vivo system and three
(`android.hardware.camera.provider@2.4.so`, `@2.5.so`, `@2.6.so`) are in none of
the images we hold. Section 6 gives the one recommended way.'''))

pairs.append(('''| `android.hardware.camera.device@3.7.so` | 301 608 |
| `android.hardware.camera.device@3.6.so` | 268 624 |''', '''| `android.hardware.camera.device@3.7.so` | 301 608 |
| `android.hardware.camera.device@1.0.so` | 301 416 |
| `android.hardware.camera.device@3.6.so` | 268 624 |'''))

pairs.append(('''2. **The camera HIDL interface libraries are in no partition of the zip, and the
   system side holds only part of them.** The binary needs eight of them:
   `android.hardware.camera.common@1.0.so`, `android.hardware.camera.device@1.0.so`,
   `@3.2`, `@3.3`, `@3.4`, `@3.5`, `@3.6`, and
   `android.hardware.camera.provider@2.4.so`. None exists in `lib64`,
   `lib64/hw`, `lib64/vndk`, `lib/vndk`, `odm` or the five APEX of the vendor
   (each APEX payload is an ext4 filesystem holding `apex_manifest.pb` and
   `lost+found` only). Of the eight, the table above finds `camera.device@3.2` to
   `3.7` and `camera.common@1.0` in `/system/lib64`, and no provider library;
   `camera.device@1.0.so` is not in that table either. The one library the
   provider cannot do without, `android.hardware.camera.provider@2.4.so`, is in
   neither image, and `lib64/vendor.samsung.hardware.camera.device@5.0-impl.so`
   needs `@2.5` and `@2.6` on top. Section 6 draws the consequence.''', '''2. **The camera HIDL interface libraries are in no partition of the zip, and the
   system side holds only part of them.** The Samsung camera files need ten HIDL
   camera sonames, read with `readelf -d`: `android.hardware.camera.common@1.0.so`,
   `device@1.0.so`, `device@3.2.so`, `device@3.3.so`, `device@3.4.so`,
   `device@3.5.so`, `device@3.6.so`, `provider@2.4.so`, `provider@2.5.so`,
   `provider@2.6.so`. None of the ten exists in `lib64`, `lib64/hw`, `lib64/vndk`,
   `lib/vndk`, `odm` or the five APEX of the vendor (each APEX payload is an ext4
   filesystem holding `apex_manifest.pb` and `lost+found` only). The table above
   finds seven of them in `/system/lib64` (now including `device@1.0.so`); the
   three provider libraries are in none of the sources held, and section 6
   measures what that leaves.'''))

pairs.append(('''**Unknown.** Reading files gave a HIDL 2.6 provider against an AIDL-only system
matrix; no run-time value exists yet. This is the verdict of
[`BOOT-DIAG.md`](BOOT-DIAG.md) §19.3, and this page follows it.

| Path | Forecast | Reason |
|---|---|---|
| vivo provider (`IVivoCameraProvider`) | will not work | service absent from the Samsung vendor, client hard-linked |
| HIDL provider 2.6, `legacy/0` | **possible, not proven** | the shipped vendor declares and registers it (§2, `BOOT-DIAG.md` §19.2); the system matrix asks AIDL 1 to 3, so there is no paper match |''', '''**Measured on the system side in §6: a HIDL provider is acceptable.** The matrix
asks AIDL only and is not enforced at boot; `hwservicemanager` accepts the
Samsung interface chain; `cameraserver` asks both. No run-time value exists yet;
the other rows stay forecasts, as in [`BOOT-DIAG.md`](BOOT-DIAG.md) §19.3.

| Path | Forecast | Reason |
|---|---|---|
| vivo provider (`IVivoCameraProvider`) | will not work | service absent from the Samsung vendor, client hard-linked |
| HIDL provider 2.6, `legacy/0` | **accepted by the system, not proven on a phone** | the vendor declares it (§2); the vivo `hwservicemanager` accepts the chain and `cameraserver` asks for it; the blocker is the three missing libraries (§6) |'''))

pairs.append(('''**There is no file to add for the provider itself.** It exists on the vendor
side (§2). What can still be missing is a policy rule and the HIDL interface
libraries of §2 on the system side, and neither is an XML dropped into an image.''', '''**There is no file to add for the provider itself.** It exists on the vendor
side (§2). What is missing is libraries, and they go into the vendor partition,
not into an XML dropped into an image; section 6 gives the list, the source and
the path.'''))

for old, new in pairs:
    n = text.count(old)
    if n != 1:
        raise SystemExit('pattern count %d: %r' % (n, old[:80]))
    text = text.replace(old, new)

a = text.index('## 6. What stops the camera today')
b = text.index('# Annex: GCam')
sec = open('.rebuild/camera6.md', encoding='utf-8').read()
text = text[:a] + sec + text[b:]
open(path, 'w', encoding='utf-8').write(text)
h = hashlib.sha256(text.encode('utf-8')).hexdigest()
print('CAMERA.md sha256', h)
if h != '8c36e062c3ba95e4072bc6c815256b0c2324158c82d1b2fa8b2a32e0925d0ae6':
    raise SystemExit('sha256 mismatch: ' + h)
