# The vital minimum of the first boot

State on 2026-12-13. Goal: know **which pieces of the vivo system must be there
for the boot chain to pass**, and which ones can be missing. Every line here
comes from a file, not from a phone: this document separates what is **read** in
a file from what is **deduced** from the behaviour of `init`.

Tools and lists: [`hw/vivo/boot-min/`](../hw/vivo/boot-min/). The cuts already
applied are in
[`hw/vivo/targets/services-off.tsv`](../hw/vivo/targets/services-off.tsv) and
[`packages-off.tsv`](../hw/vivo/targets/packages-off.tsv). The reasoning service
by service is in [VIVO-SERVICES.md](VIVO-SERVICES.md).

## 0. What was read, and the limit

| Source | What it gives |
|---|---|
| `docs/VIVO-SERVICES.md` | the service name, its class, its start condition, taken from the 22 `.rc` of the OTA |
| `docs/BOOT-PATCHES.md` §4.8 | Android 11 `vendor` under Android 17 `system`, `checkvintf` refused |
| `docs/SEPOLICY.md` | `init` in `enforcing`, two policy failure modes |
| `hw/vivo/targets/*.tsv` | the 22 `.rc` and 11 packages already cut |
| `hw/boot/targets/vivo-services.tsv` | one package only, `Vivo3rdAlgoService` |
| `ci/build4.sh`, `ci/debloat.txt`, `ci/build6.sh` | the cuts the build makes itself |
| `hw/vivo/neutralize-boot-services.sh` | how a cut applies: rename `.rc` → `.rc.off` |

**The limit, said up front:** the 22 `.rc` files are not in this repository. What
follows about their content comes from `docs/VIVO-SERVICES.md`, written after
reading the OTA of 2026-09-19. A `.rc` line cited by this document is marked
**proven**; everything else is marked **assumed**. The day the extracted tree is
at hand, `hw/vivo/boot-min/audit.sh --tree …` reads the real lines again.

## 1. Who starts each service, who calls it, and does it block

What decides the boot, in `init`:

| Mechanism | What it does | Blocks the chain? |
|---|---|---|
| `class core` / `class main` / `class hal` | `init` starts all services of the class at `on boot` | no, the call does not wait |
| `disabled` + `on property:… start X` | the service starts only when the property arrives | no |
| no `class` line | no `class_start` takes it | no |
| `onrestart class_restart <class>` | when that service dies, `init` restarts **the whole** class | yes, indirectly: the class loops |
| `oneshot` | `init` does not restart it | no |
| `critical` | `init` reboots the phone when the service dies | yes, fully |
| `exec` / `exec_start` in an `on` | `init` runs it and **waits for the end** | yes, the action queue stops |

The `critical` or `exec` content of the 22 `.rc` is **not** known: it is not in
the documents. It is the only unknown that can turn a talkative service into a
hard block.

| # | `.rc` | Service | Starter (read) | Known caller | Evidence | Verdict |
|---|---|---|---|---|---|---|
| 1 | `aisealhostservice.rc` | `aisealhostservice` | `on property:sys.boot_completed=1`, with `service.aiseal.enable=1` | none: it **registers** in AIDL `aiseal_host` | proven | safe |
| 2 | `customcenter.rc` | `customcenter` | `disabled` | `ctl.start` of the vivo framework, never seen | proven | safe |
| 3 | `hidservice.rc` | `hidservice` | `disabled` | same | proven | safe |
| 4 | `virtual_camera.hal.rc` | `virtual_camera` | `disabled` | same | proven | safe |
| 5 | `roundphone.rc` | `roundphone` | `disabled` | same | proven | safe |
| 6 | `anywherecontrol.rc` | `anywherecontrol` | `disabled`, `class main` | same | proven | safe |
| 7 | `blank_screen.rc` | `blank_screen` | no `class` line | `ctl.start blank_screen` | proven | safe |
| 8 | `vivonrtservice.rc` | `vivo_nrt_service` | `class core`, gate `persist.vivo.nrtservice=true` | nobody | assumed | safe |
| 9 | `misctrl.rc` | `misctrl` | `class core`, `oneshot`, `root` | nobody | assumed | safe |
| 10 | `dcdiming.rc` | `dcdiming` | `on property:init.svc.surfaceflinger=running` | waits for `surfaceflinger` | proven | safe |
| 11 | `vspflinger.rc` | `vspflinger` | `class main`, without a property | unknown; can serve a vivo display HAL | assumed | risky |
| 12 | `vspr.rc` | `vsp_service` | `class main`, gate `persist.vivo.vspservice=1` | unknown, same question | assumed | risky |
| 13 | `vivosymphonyservice.rc` | `vendor.vivosymphonyservice` | `class main`, `u:r:artd:s0` | nobody | assumed | safe |
| 14 | `vivoperfservice.rc` | `vendor.vivoperfservice` | `class main` | framework through `IVPerf`, a call that fails cleanly | assumed | safe |
| 15 | `vivocameraserver.rc` | `vivocameraserver` | `class main`, `onrestart class_restart cameraWatchdog` | framework through `android.frameworks.vivocameraservice` (declared in VINTF) | proven + assumed | risky |
| 16 | `mediavivocodec.rc` | `media.vivocodec` | `class main` | framework through the codec list | assumed | risky |
| 17 | `vendor.vivo.hardware.camera.cameralog@1.0-service.rc` | `hal_cameralog_default` | `class main` | nobody, HAL declared in VINTF | proven | safe |
| 18 | `vendor.vivo.hardware.nativecamera.provider@1.0-service.rc` | `hal_nativecamera_default` | gate `persist.sys.nativecamera=1` | nobody | proven | safe |
| 19 | `vendor.factory.hardware.vivoatcmd-service.rc` | `vivoatcmd-hal-1` | `class hal` | nobody, production HAL | assumed | safe |
| 20 | `bbk_atrace.rc` | `bbk_atrace` | `class main` | nobody | proven | safe |
| 21 | `netboosterd.rc` | `netboosterd` | `class main` | `netd` is another AOSP service: no | assumed | safe |
| 22 | `catselog.rc` | `catselog` | gate `persist.vendor.vivo.catselog=start` | nobody | assumed | safe |

Two lines of that table carry the whole reasoning:

- **#10 `dcdiming`: the direction of the dependency is measured.** Its `.rc`
  triggers on `init.svc.surfaceflinger=running`. It is `dcdiming` that waits for
  `surfaceflinger`, never the other way. Cutting it therefore does not delay the
  display, and keeping it does not help it.
- **#1 `aisealhostservice`: it starts after `sys.boot_completed=1`.** It cannot
  block the chain: at the instant it starts, the chain has passed already. Its
  danger is elsewhere, and it is real (see §3).

## 2. The three lists

### 2.1 Safe cut — 18 services, 9 packages

| Item | Evidence | Why it is safe |
|---|---|---|
| `aisealhostservice`, `customcenter`, `hidservice`, `virtual_camera` | proven | started `disabled` or after `boot_completed`. The four register in AIDL a name that the VINTF manifest does not declare: leaving them active is the real danger. |
| `roundphone`, `anywherecontrol`, `blank_screen` | proven | `disabled` or without `class`: no `class_start` takes them. |
| `vivo_nrt_service`, `misctrl` | assumed | `class core`, vivo kernel absent. Even in a loop, `class_start` does not wait. |
| `dcdiming` | proven | waits for `surfaceflinger`, is awaited by nothing. |
| `vivosymphonyservice`, `vivoperfservice`, `catselog`, `netboosterd`, `bbk_atrace` | assumed | read vivo nodes, HAL or logs that are absent. A process that does no `exec` serves no HAL. |
| `hal_cameralog_default`, `hal_nativecamera_default`, `vivoatcmd-hal-1` | proven | HAL declared in VINTF, without a library on that `vendor`: the `exec` fails, `init` goes on. `init` never waits for a declared HAL. |
| `VivoBrowser`, `Vivo3rdAlgoService`, `VivoUnionApk`, `VivoGptAgent`, `vivogamespace`, `vivoPay`, `vivoDemoVideo`, `Goodix9916_thp_RawCheck`, `Goodix9916_thp_SensorCheck` | proven (3) / assumed (6) | no `.rc`, no call at boot. `Vivo3rdAlgoService` is even proven harmful: it loops and freezes the gallery (published port). |

### 2.2 Risky cut — 4 services, 2 packages

| Item | Evidence | Precise risk | What is needed to settle it |
|---|---|---|---|
| `vspflinger` | assumed | The `services.jar` of the image calls vivo display HAL, including `IVivoDispColorAdapter`. Who implements them is not established. If `vspflinger` is one of them, its absence is a Binder wait never satisfied: **black screen without a clear error**. | `adb shell lshal \| grep -i disp` and `grep -a IVivoDispColorAdapter` in the binaries of `system/bin` |
| `vsp_service` (`vspr.rc`) | assumed | Same question, on the render side. | same |
| `vivocameraserver` | proven + assumed | Its `onrestart` restarts the `cameraWatchdog` class: it is harmful **present**. Absent, if the framework waits for `android.frameworks.vivocameraservice`, the camera enumeration fails — the chain is not blocked for all that. | `dumpsys media.camera` after boot |
| `media.vivocodec` | assumed | The first `MediaCodec` created can wait for a service that no longer exists. | `logcat -b media` |
| `IqooPowerSaving` | assumed | 8.9 MiB. If the vivo `PowerManagerService` binds its power saving service, the failure moves to power management. | `pm list packages -d`, power saving mode |
| `com.vivo.quickpay` | assumed | 643 KiB: the gain is nil. `vivoPay` and the BBK account cite it. | `logcat \| grep quickpay` |

None of those six lines asks for a new cut. They ask for a test, or a rollback if
the first boot fails.

### 2.3 Cut not to make — 1 service, 8 packages

| Item | Evidence | Why |
|---|---|---|
| `vdfs.rc` (`vdfs`) | proven | vivo distributed file system: it is the transport of the share that is kept. |
| `VivoShare` (`com.vivo.easyshare`), `VivoEasyShare` | proven / assumed | The share the owner keeps. |
| `JoviIme` | proven | System keyboard. Without it, **no password can be typed at the first boot**. |
| `BBKAppStore` | proven | The store that is kept. |
| `BBKCloud` | proven | The cloud that is kept. |
| `VivoThemeRes`, `VivoThemes` | proven / assumed | The themes that are kept. |
| `VivoMusic` | proven | The music that is kept. |

`audit.sh` exits in **error** if one of those nine items is missing, or if it
appears in a cut list.

## 3. `system_server` and the display: the answer

**Question:** is one of the 22 cut services awaited by `system_server` or by the
graphics layer at boot?

**Answer in three parts, in order of certainty.**

1. **None of the 22 is in the critical path of `init`, from what is read.** None
   is `servicemanager`, `vold`, `keystore2`, `surfaceflinger`, `zygote`,
   `apexd`, `installd`, `netd`, `lmkd`, `logd` or `hwservicemanager`
   (`docs/VIVO-SERVICES.md` §5). `init` starts a class and moves on: it does not
   wait for the `core`, `main` or `hal` services.
2. **The only proven cross dependency goes the right way.** `dcdiming` waits
   for `surfaceflinger` (`init.svc.surfaceflinger=running`). Nothing read shows
   `surfaceflinger` or `system_server` waiting for `dcdiming`.
3. **A Binder wait stays possible, and it is not in the `.rc`.** The
   `services.jar` of the image calls nine vivo HAL (`IVPerf`, `IVcode`,
   `IBSPService`, `IVlight`, `IBbktsAidl`, `IPogoKeyboard`, `IVMediaMetrics`,
   `IVivoDispColorAdapter`, `IOmnipotentService`, `docs/VIVO-SERVICES.md` §4). A
   `getService` call that finds nothing returns `null`: the framework logs and
   goes on. **That is not the case that gives the black screen.** The case that
   kills is the opposite: a service **present** that registers under an
   undeclared name. `addService` then answers `LOG(FATAL)`, `servicemanager`
   dies, and everything that talks to it dies with it — `system_server`, and the
   display. The four services in that case (`aisealhostservice`, `customcenter`,
   `hidservice`, `virtual_camera`) are all cut already.

**So:** the list of 22 cuts **removes** the risk of black screen due to
`addService`; it does not create one by a Binder wait, except for `vspflinger` /
`vsp_service` if one of the two carries a vivo display HAL. That last point
cannot be settled without the binaries or the phone.

What stays **unproven**: nobody saw `servicemanager` die on that device, and
`framework.jar` was not read (the list of HAL called can be incomplete).

## 4. The main risk for the first boot

Two risks, and the most probable one is not the `.rc` list.

1. **The build cuts packages that the owner keeps, and it does it before the
   list that protects them.** `ci/build.yml` runs `ci/build4.sh` then
   `ci/build6.sh`. `build4.sh` reads `ci/debloat.txt` (26 names, without a KEEP
   list) and removes `VivoMusic`, `VivoThemes`, `VivoEasyShare`, `BBKCloud`,
   `VivoAppStore`. `build6.sh` has a KEEP list that protects exactly those
   names, but it runs **after**: the harm is done. `docs/DEBLOAT.md` points out
   the gap already; this document adds the exact line. Consequence for the first
   boot: no music, no share transport, no cloud. No black screen, but an image
   that is not the one requested. `JoviIme` escapes `debloat.txt` and is
   protected only by the KEEP of `build6.sh`.
2. **`vspflinger` / `vsp_service` cut, and the vivo display waiting for them.**
   That is the only path that gives a black screen without a message. It asks
   for a measurement (`lshal`, `logcat -b all`), not a guess.

**The risk of a hard block would stay `init` itself**: `checkvintf` refuses a
level 4 `vendor` under level 7 matrices, and the SELinux policy must compile
(`docs/BOOT-PATCHES.md` §4.8, `docs/SEPOLICY.md` §3). No cut `.rc` changes those
two points.

## 5. The tool: `hw/vivo/boot-min/audit.sh`

On an extracted tree, it says, for each service and each package of
`targets/boot-min.tsv`: is the item there, cut or absent; does its name appear
in a `.rc`, in a binary, in a VINTF manifest; is the cut allowed by its verdict.

```sh
# the full tree, as the build leaves it
bash hw/vivo/boot-min/audit.sh --tree work/x

# errors, warnings and counters only
bash hw/vivo/boot-min/audit.sh --tree work/x --summary

# without the binary scan: faster, fewer references
bash hw/vivo/boot-min/audit.sh --tree work/x --no-binaries

# the system partition alone, the one dump.erofs gives
bash hw/vivo/boot-min/audit.sh --tree work/x/system
```

| Code | Meaning |
|---|---|
| 0 | no error: the nine "do not cut" are in place, no forbidden cut |
| 1 | a forbidden cut is applied, an item "do not cut" is missing, or it is in a cut list |
| 2 | bad option, list missing, empty or without a `never` entry |
| 3 | no readable `etc/init`: the tree is not a system, nothing is audited |

What it does, in order: one `grep -laF` pass on the `.rc`, **a single** pass on
the binaries with all patterns at once (then attribution), one read of the VINTF
manifest. It does not scan `framework/`: a `.jar` is compressed, a string is not
visible in it without decompressing it. It writes nothing in the tree and asks
for neither `root` nor network.

**No false green:** a tree without `etc/init`, an `etc/init` without `.rc`, an
empty list and a list without a `never` entry all answer in error. An absence is
an error for a "do not cut" item, not a success.

## 6. The test: `hw/vivo/boot-min/check-audit.sh`

The test builds its own trees in a temporary folder, from the list itself, so it
cannot drift from it. It checks **34 points**:

| Test tree | What is checked |
|---|---|
| complete tree | code 0, green verdict, 42 entries read, 9 `never`, warning on `vspflinger` |
| same files | reference read in `system/bin/vspflinger`; `vspflinger` not declared in VINTF |
| complete tree | the audit **writes nothing**: tree hash identical before and after |
| test manifest | the "declared in VINTF" branch is read (code path, not a statement about vivo) |
| `--no-binaries` | code 0, the scan is said not made, no binary cited |
| `vdfs.rc` renamed `.rc.off` | code 1, the error names `vdfs.rc`, the calling `.rc` is cited |
| `JoviIme` removed | code 1, the absence is an error, not a green |
| list that wants to cut `VivoBrowser` | code 1, the faulty list is named |
| without `etc/init`, `etc/init` without `.rc` | code 3, and the tool says that no green is given |
| unknown option, without `--tree`, list missing, empty list, list without `never` | code 2 |
| `--tree` on the `system` partition alone | code 0 |
| package moved to `system_ext/app` | the tool finds it still |

```sh
bash hw/vivo/boot-min/check-audit.sh
# 34 point(s) ok, 0 echec(s)
# VERDICT: PASS - ces arbres sont des arbres de test, pas l image vivo
```

The test is called `check-audit.sh` and not `*test*` or `selftest.sh`: that way
`tools/verify/all.sh` does not take it, and the build running on `main` is not
touched.

**A test that counts.** On a test tree where `VivoMusic`, `BBKCloud` and
`VivoEasyShare` are removed — what `ci/build4.sh` does today —, the tool answers
**code 1** and names the three:

```
ERREUR  system/app/BBKCloud -> BBKCloud
        raison : coupure interdite appliquee (absent)
ERREUR  system/app/VivoMusic -> VivoMusic
ERREUR  system/app/VivoEasyShare -> VivoEasyShare
VERDICT: ERREUR - une coupure interdite est presente dans cet arbre.
```

It is the tool that is right, and the build that is wrong. It fixes nothing:
`ci/` is not modified here, and `docs/DEBLOAT.md` already says what to change.

## 7. What stays undecidable without a phone

| Point | Why | How to settle it |
|---|---|---|
| Do `vspflinger` / `vsp_service` carry a vivo display HAL? | it needs the binaries, or `lshal` on the device | `adb shell lshal \| grep -i -E 'vsp\|disp'` |
| Does a cut `.rc` have `critical` or `exec`? | those lines are not in the documents | `grep -E 'critical\|exec' /system/etc/init/*.rc` |
| Does `servicemanager` die on `addService` here? | seen on another port, not on this one | `logcat -b all \| grep -E 'addService\|not declared'` |
| Does the chain reach `sys.boot_completed=1`? | no zip has booted | `adb shell getprop sys.boot_completed` |
| Is the keyboard there at the first boot? | depends on the build, not on the `.rc` list | `pm list packages \| grep -i ime` |
| Is the list of HAL called complete? | `framework.jar` was not read | extract the jar and search again |
| The real time gain of the 22 cuts | not measured: no comparison of two boots | two boots, `logcat -b events \| grep boot_progress` |

The most important point of that table is the last one: **cutting 22 services,
six of which never start by themselves** (`disabled`, no `class`, or
`boot_completed`), does not gain much on its own. What protects the first boot
is not letting a service register under an undeclared name, and not making the
display wait for an absent HAL. The rest is noise in the log.
