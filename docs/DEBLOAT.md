# Bloat removal rules

> **To fix in the build:** `ci/debloat.txt` removes `VivoEasyShare` and
> `BBKCloud`, while this document says to keep them. Fix the list before the
> next build. Do not change `ci/` without running a build afterwards.

Bloat removal is there to make the vivo `system` fit the `super` budget of the
S20 (8 660 MiB of partitions out of 9 000 MiB). It must not break a service the
phone needs to start or to work.

Basic rule: **disable, test, then remove from the image** at the next build.
Never remove straight away.

## Keep, without exception

| Item | Package or role | Why |
|---|---|---|
| vivo share | `com.vivo.easyshare` | File transfer between phones. Used by the port |
| BBK accounts | BBK account packages (BBK cloud included) | System account login and the services linked to it |
| Power management | Power saving services | Without them, the phone shuts down or does not wake up |
| Notifications | Notification service and `SystemUI` | Without them, no usable interface |
| Bluetooth | `com.android.bluetooth` and its HAL | Without it, no Bluetooth and sometimes no complete boot |
| Package installer | `com.android.packageinstaller` or `com.google.android.packageinstaller` | Without it, no app installs |
| Play Store and Google services | `com.android.vending`, `com.google.android.gms`, `com.google.android.gsf` | Required by Google apps and by many third-party apps |

These packages are not options. A removal happens only after a test on the
device, with a log that shows nothing is missing.

## Remove

| Item | Example in the build list | Note |
|---|---|---|
| vivo browser | `VivoBrowser` | Can be replaced by a third-party browser |
| CarLife | `CarLife` | Useful only with a compatible car |
| China-only services | `VivoShop`, `VivoWallet`, `VivoCommunity`, `VivoGuide`, `VivoAIGC` | Account, payment and local services. Useless outside China |

Every removal is measured: the size of `system` must go down, and the phone must
start and work without the package.

## Grey area: do not delete without a test

| Package | Role | Recommendation |
|---|---|---|
| `com.vivo.pushservice` | vivo push, used by third-party apps | Keep the APK, block its network access |
| `com.vivo.vms` | vivo messaging service | Keep the APK, block its network access |

Blocking the network stops the traffic and the telemetry without breaking the
apps that wait for a push service. Removal, on the other hand, breaks those apps
without warning. Block by firewall or by network restriction, then test the
notifications.

## Hardware packages

The hardware packages of the X500 are not deleted: they are **replaced** by the
ones of the S20.

| Area | Expected source |
|---|---|
| Camera | Samsung HAL of the ArtisanROM `vendor` |
| Sensors | Samsung HAL of the `vendor` |
| Fingerprint | Samsung chain (not portable, see `docs/FEASIBILITY.md`) |
| Audio | Samsung HAL of the `vendor` |
| Radio and IMS | Samsung stack, with a matching `ImsService` |

A vivo hardware package left in place fails at boot or blocks a Samsung service.
A package removed with no replacement leaves a hole in the framework.

## Gap to fix

`ci/debloat.txt` today removes `VivoEasyShare` and `BBKCloud`. That goes against
the rules above. The build list must be fixed before the next build, then
checked on the device. Do not change `ci/` without running a build afterwards.

## Check a removal

1. Disable: `pm disable-user --user 0 <package>`.
2. Reboot and use the phone: notifications, Bluetooth, sharing, app install.
3. Read `adb logcat` and look for the package name.
4. If nothing is missing, remove the folder from `system` at the next build.
5. Note the size before and after in the report.

A missing package must not be replaced by a guess: if the role is not known,
keep it.

## Measured cut of 2026-12-14

One pass only, on **2026-12-14**, on the tree `work/vivo/root/system/system`
extracted from the `system` image of the vivo OTA of 2026-09-19.

Every size is read with `du -sb` on the path **before** deleting it. That is a
measured size, not an estimate. The total at the bottom is the sum of the lines,
and it equals the drop of the tree.

| | bytes |
|---|---|
| Tree before the cut | 13761051806 |
| Tree after the cut | 7903370463 |
| Measured drop of the tree | 5857681343 |
| Sum of the 92 lines below | 5857681343 |

The sum of the lines equals the drop of the tree, to the byte: `du -sb` counts
the apparent size of a directory with its content. No file is counted twice,
and no path of the list is the parent of another.

### Demo apps and tutorials

| Path | Bytes |
|---|---|
| `custom/app/BehaviorSkyLight` | 41839984 |
| `custom/app/VivoTips` | 28459200 |
| `custom/app/BehaviorMountain` | 23447211 |
| `custom/app/Feedback` | 22085357 |
| `etc/vivolegal` | 19102773 |
| `custom/app/MoodCube` | 16493960 |
| `custom/app/BehaviorCity` | 15918337 |
| `app/vivoDemoVideo` | 7077632 |
| `app/VHomeGuide` | 1798071 |
| `app/BaseCopilot` | 1393704 |
| `etc/vivolegal_os6` | 1264261 |

### CarLife and PC link

| Path | Bytes |
|---|---|
| `app/UpnpServer` | 47662263 |
| `custom/app/RemoteControl` | 42562063 |
| `app/PcLauncher` | 38094666 |
| `custom/app/CarNetworking` | 29861138 |
| `custom/app/CarLauncher` | 26817385 |
| `custom/app/RemoteAssistant` | 26257380 |

### Duplicate resources

| Path | Bytes |
|---|---|
| `app/LiveWallpaperBoxRes` | 145874542 |
| `etc/shaders_cache` | 109882529 |
| `etc/custom` | 93638309 |
| `etc/gamekit` | 79319648 |
| `etc/gamecube` | 48150217 |
| `res/game` | 30194384 |
| `custom/priv-app/DesktopStickers` | 26841988 |
| `app/LiveWallpaperBox` | 13421280 |
| `app/LiveWallpaperBoxConfig` | 25218 |

### vivo browser

| Path | Bytes |
|---|---|
| `priv-app/VivoBrowser` | 367323618 |

### Unused China services

| Path | Bytes |
|---|---|
| `app/AIService` | 283149395 |
| `custom/app/SmartOffice` | 257247706 |
| `custom/app/JoviCopilot` | 247777560 |
| `custom/app/ihealth` | 247042925 |
| `app/HybridPlatform` | 214434382 |
| `app/VivoGptAgent` | 206901606 |
| `custom/app/VideoPlayer` | 175282399 |
| `app/VisionAid` | 153422082 |
| `app/VivoUnionApk` | 149431198 |
| `custom/priv-app/Baidu` | 143686454 |
| `app/VivoAssistant` | 126226558 |
| `app/Favorite` | 121583059 |
| `app/GameCube` | 114462295 |
| `custom/app/vivogame` | 108938818 |
| `custom/app/vivospace-v2` | 102986405 |
| `app/VoiceWakeup` | 94058696 |
| `custom/app/VTouch` | 90099024 |
| `custom/app/VideoEditor` | 87290780 |
| `app/GlobalSearch` | 81867075 |
| `custom/app/vivoWallet` | 79513064 |
| `custom/app/BBKWeather` | 76953911 |
| `app/BBKFileManager` | 73816882 |
| `app/NightPearlUI` | 64336953 |
| `app/vibrator4d` | 63696076 |
| `app/Vivo3rdAlgoService` | 53591477 |
| `app/ImageEcoKit` | 53444575 |
| `app/VivoTws` | 51733931 |
| `app/vivogamespace` | 48620685 |
| `custom/app/VivoCalendar` | 47788454 |
| `custom/app/VivoDeformer` | 46024593 |
| `app/SuperCard` | 41815338 |
| `custom/app/FamilyCare` | 41164933 |
| `custom/priv-app/Email` | 39219135 |
| `app/VoiceRecognition` | 38573286 |
| `app/GameLib` | 38327693 |
| `custom/app/BBKSoundRecorder` | 37103974 |
| `custom/app/iRoaming` | 36543135 |
| `app/FindPhone` | 36288263 |
| `app/SmartShot` | 35889723 |
| `app/SmartService` | 33868925 |
| `app/MagazineService` | 33659354 |
| `app/FamilyCareLocal` | 32056223 |
| `app/FuelSummary` | 29690286 |
| `app/VTouchBase` | 29362657 |
| `app/VivoMusicWidgetMix` | 29055739 |
| `app/AlphaCamera` | 27751626 |
| `app/AgentScreen` | 27710301 |
| `custom/app/AiTranslate` | 27612376 |
| `app/AiTranslateBase` | 24952388 |
| `app/XSpace` | 24165591 |
| `app/AppBehaviorEngine` | 23477023 |
| `app/AiWidgetGenerate` | 23386362 |
| `app/vivoPay` | 22432326 |
| `app/GameKit` | 22305459 |
| `custom/app/healthwidget` | 22011307 |
| `app/asvit` | 20314671 |
| `custom/app/BBKTimer` | 14668654 |
| `custom/app/PureSearch` | 13944604 |
| `custom/app/BBKWidgetWeather` | 13395675 |
| `custom/app/DoubleTimezoneClock` | 11519458 |
| `custom/app/SuggestionComponent` | 10992286 |
| `custom/app/iRoamingService` | 10716566 |
| `custom/app/SmartRemote` | 10676852 |
| `custom/priv-app/LifeService` | 2765785 |
| `custom/priv-app/AppRecommendation` | 47233 |

### Total per category

| Category | Bytes |
|---|---|
| Duplicate resources | 547348115 |
| vivo browser | 367323618 |
| CarLife and PC link | 211254895 |
| Demo apps and tutorials | 178880490 |
| Unused China services | 4552874225 |

### Total

**92 paths, 5857681343 bytes removed.**

### What was not touched, and why

| Path | Bytes | Reason |
|---|---|---|
| `priv-app/JoviIme` | 179078633 | not allowed |
| `custom/priv-app/EasyShare` | 79404079 | not allowed |
| `app/VivoThemeRes` | 165719789 | themes, not allowed |
| `custom/app/BBKTheme` | 89841748 | themes, not allowed |
| `app/BBKThemeLite` | 64992471 | themes, not allowed |
| `app/BBKAppStore` | 96171610 | vivo store, not allowed |
| `app/BBKCloud` | 66707164 | cloud, not allowed |
| `custom/app/BBKMusic` | 142700705 | VivMusic, not allowed |
| `priv-app/VivoShare` | 46860225 | sharing, kept |
| `fonts/*` | 311456880 | languages and fonts: **nothing removed**, see below |

### Languages and fonts: nothing removed

The category was open. Nothing was cut, for a measured reason: the base is
Chinese, and the large files of `fonts/` are the CJK fonts (three
`DroidSansFallback` at 42 234 356 bytes, `NotoSansCJK-Regular.ttc` 32 355 424,
`NotoSerifCJK-Regular.ttc` 26 273 008). Without them, Chinese text shows as
empty squares. The other fonts weigh less than 10 MiB each, and removing them
does not change the budget.

### Play Store and Play Services

They are not in `system`: `priv-app/Phonesky` and `priv-app/GmsCore` live in the
`product` image, which was not cut.
