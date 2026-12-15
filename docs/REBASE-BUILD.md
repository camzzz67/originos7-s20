# Rebase build: OriginOS 7 on the ColorOS 16.0.5 `x1s` base

Date: 2026-12-15. This document records the offline build of the OriginOS 7
system on the ColorOS 16.0.5 `x1s` hardware base for the Galaxy S20
(`SM-G981B`, Exynos 990, firmware `G981BXXSNHYB1`, SWREV 23, TWRP
ArtisanROM 3.7.1_12). No phone was used or flashed, and no release was
published. Device validation is the next step and is listed in section 7.

## 1. Inputs and disk budget

### 1.1 Inputs

| Input | Source | Bytes | SHA-256 |
|---|---|---:|---|
| vivo OriginOS 7 OTA (`PD2609`, build `17.0.14.9.W10.V000L1`) | `https://sysupdxdl.vivo.com.cn/upgrade/oem/files/20260919214152e4ba49adf9db36886a6d44311a581940.zip` | 13 180 678 179 | `payload.bin` (12 971 539 606 B) recorded as `f45eab6e4d5cde6cc899faa0f1febcc0b3d7e06c1296d0c36cdd8dc87c223ca1` in `docs/SOURCES.md`; the 13 GiB OTA and `payload.bin` intermediates are not kept on disk |
| ColorOS 16.0.5 `x1s` zip (`ColorOS-16.0.5-x1s-@miguelbarretoo.zip`) | XDA thread <https://xdaforums.com/t/rom-port-16-coloros-16-0-5-port-for-galaxy-s20-series.4805175>; Google Drive folder `1Zr0BQ1SWKsDrtxJR1eZh8JWvTAorm_Ri`, file `1jGcqsYH_vxp0Wv_YBqR7t9fyXmdXGz7B`; direct download endpoint `https://drive.usercontent.google.com/download?id=1jGcqsYH_vxp0Wv_YBqR7t9fyXmdXGz7B&export=download&confirm=t` | 5 897 736 122 | `e1658acf0902eda732a50a5c2bba67985c79a486d855aca2b5144f3a4b295a19` (recomputed and matched; the zip was removed after extraction) |
| ColorOS `boot.img` | extracted from the ColorOS zip | 44 861 440 | `84215db885b54efb412ae14f6c8e2520681f3c73ebfa30cd5a877f4cae7fd570` |
| ColorOS `dtbo.img` | extracted from the ColorOS zip | 1 115 448 | `7200573f6001679357dce0c96c23714826f84f354ef5f4cd00704db50eebceea` |
| ColorOS `vendor` raw image | `vendor.new.dat.br` (1 026 012 874 B) decompressed with brotli and mapped with `vendor.transfer.list` (301 015 blocks, all `new` commands, contiguous) | 1 232 957 440 | `8a9d390bc4550cab45fafe32d6710c6eca81240683da4a9394c59f2e5c5d7849` |
| ColorOS `odm` raw image | `odm.new.dat.br` (1 909 B) decompressed with brotli and mapped with `odm.transfer.list` (2 blocks) | 8 192 | `0ee8d003cba53cc6177aed6a8504f29bd58f1c9d6fa839bc401861e1eed7c81b` |

The vivo payload is the OriginOS 7 Android 17 source audited in
`docs/REBASE-AUDIT.md`: raw `system` 9 803 005 952 B, `product`
398 643 200 B, `system_ext` 357 175 296 B. The rebooted `system` tree, the
`product` image and the minimal `system_ext` image in this build come from
that payload.

### 1.2 Disk budget and cleanup

The previous attempt stopped with about 1 GiB free. The cleanup removed the
reconstructible intermediates and kept the audited trees, reports and final
images:

| Removed intermediate | Bytes |
|---|---:|
| ColorOS `x1s` zip after extracting and hashing its entries | 5 897 736 122 |
| ColorOS raw `system.img` after extracting the compatibility files | 4 365 832 192 |
| ColorOS `.new.dat.br` and raw vendor/odm copies after conversion | about 3.5 GB |
| `work/vivo/root` extracted source tree after rebuilding `system.img` | 8.3 GiB on disk |
| `/tmp/co_sys` extracted ColorOS system tree | 6.3 GiB on disk |
| chunk directory `work/dl/co/.chunks`, temporary proxy/Tor files and logs | small |

`df -BG .` reported **43 GB free** after cleanup and before the final
`super.img` and zip packaging, above the 20 GB objective. Before packaging,
`work/out` held the five images and `work/vivo/root` was removed. Final free
space after the zip build: **37 GiB (`df -BG .`; 39 643 459 584 bytes)**.

## 2. Debloat of `system`

The removal list was measured with `du -sb` on every path before deletion.
The total of the recorded lines equals the measured drop of the tree, to the
byte:

| Measurement | Bytes |
|---|---:|
| Source `system` tree before the cut | 13 761 051 806 |
| Tree after the cut (92 bloat paths + 3 media paths + 251 font files) | 7 501 165 975 |
| Measured drop | 6 259 885 831 |
| Sum of the 346 recorded removal lines | 6 259 885 831 |

| Category | Paths or files | Bytes |
|---|---:|---:|
| Bloat paths (browser, CarLife, China services, demos, duplicate resources) | 92 | 5 857 681 343 |
| Media paths (`media/wallpaper`, `media/audio/ringtones`, `media/audio/alarms`) | 3 | 140 699 232 |
| Font files not in Latin/symbol/emoji/vivo set | 251 | 261 505 256 |
| **Total** | **346** | **6 259 885 831** |

Kept in `system`: `com.vivo.easyshare` / Easy Share, `BBKAppStore` (vivo
store), `BBKCloud`, themes (`VivoThemeRes`, `BBKTheme`, `BBKThemeLite`),
`BBKMusic`, `VivoShare`, the core power/notification/Bluetooth/package
installer packages, and 92 Latin, symbol, emoji and vivo font files. Play
Store, Play services and GMS live in `product` and were not cut. The full
92-path table is also documented in `docs/DEBLOAT.md`; the complete per-path
list with sizes follows.

### Bloat removal (92 paths)

| Path | Bytes |
|---|---:|
| `priv-app/VivoBrowser` | 367323618 |
| `app/AIService` | 283149395 |
| `custom/app/SmartOffice` | 257247706 |
| `custom/app/JoviCopilot` | 247777560 |
| `custom/app/ihealth` | 247042925 |
| `app/HybridPlatform` | 214434382 |
| `app/VivoGptAgent` | 206901606 |
| `custom/app/VideoPlayer` | 175282399 |
| `app/VisionAid` | 153422082 |
| `app/VivoUnionApk` | 149431198 |
| `app/LiveWallpaperBoxRes` | 145874542 |
| `custom/priv-app/Baidu` | 143686454 |
| `app/VivoAssistant` | 126226558 |
| `app/Favorite` | 121583059 |
| `app/GameCube` | 114462295 |
| `etc/shaders_cache` | 109882529 |
| `custom/app/vivogame` | 108938818 |
| `custom/app/vivospace-v2` | 102986405 |
| `app/VoiceWakeup` | 94058696 |
| `etc/custom` | 93638309 |
| `custom/app/VTouch` | 90099024 |
| `custom/app/VideoEditor` | 87290780 |
| `app/GlobalSearch` | 81867075 |
| `custom/app/vivoWallet` | 79513064 |
| `etc/gamekit` | 79319648 |
| `custom/app/BBKWeather` | 76953911 |
| `app/BBKFileManager` | 73816882 |
| `app/NightPearlUI` | 64336953 |
| `app/vibrator4d` | 63696076 |
| `app/Vivo3rdAlgoService` | 53591477 |
| `app/ImageEcoKit` | 53444575 |
| `app/VivoTws` | 51733931 |
| `app/vivogamespace` | 48620685 |
| `etc/gamecube` | 48150217 |
| `custom/app/VivoCalendar` | 47788454 |
| `app/UpnpServer` | 47662263 |
| `custom/app/VivoDeformer` | 46024593 |
| `custom/app/RemoteControl` | 42562063 |
| `custom/app/BehaviorSkyLight` | 41839984 |
| `app/SuperCard` | 41815338 |
| `custom/app/FamilyCare` | 41164933 |
| `custom/priv-app/Email` | 39219135 |
| `app/VoiceRecognition` | 38573286 |
| `app/GameLib` | 38327693 |
| `app/PcLauncher` | 38094666 |
| `custom/app/BBKSoundRecorder` | 37103974 |
| `custom/app/iRoaming` | 36543135 |
| `app/FindPhone` | 36288263 |
| `app/SmartShot` | 35889723 |
| `app/SmartService` | 33868925 |
| `app/MagazineService` | 33659354 |
| `app/FamilyCareLocal` | 32056223 |
| `res/game` | 30194384 |
| `custom/app/CarNetworking` | 29861138 |
| `app/FuelSummary` | 29690286 |
| `app/VTouchBase` | 29362657 |
| `app/VivoMusicWidgetMix` | 29055739 |
| `custom/app/VivoTips` | 28459200 |
| `app/AlphaCamera` | 27751626 |
| `app/AgentScreen` | 27710301 |
| `custom/app/AiTranslate` | 27612376 |
| `custom/priv-app/DesktopStickers` | 26841988 |
| `custom/app/CarLauncher` | 26817385 |
| `custom/app/RemoteAssistant` | 26257380 |
| `app/AiTranslateBase` | 24952388 |
| `app/XSpace` | 24165591 |
| `app/AppBehaviorEngine` | 23477023 |
| `custom/app/BehaviorMountain` | 23447211 |
| `app/AiWidgetGenerate` | 23386362 |
| `app/vivoPay` | 22432326 |
| `app/GameKit` | 22305459 |
| `custom/app/Feedback` | 22085357 |
| `custom/app/healthwidget` | 22011307 |
| `app/asvit` | 20314671 |
| `etc/vivolegal` | 19102773 |
| `custom/app/MoodCube` | 16493960 |
| `custom/app/BehaviorCity` | 15918337 |
| `custom/app/BBKTimer` | 14668654 |
| `custom/app/PureSearch` | 13944604 |
| `app/LiveWallpaperBox` | 13421280 |
| `custom/app/BBKWidgetWeather` | 13395675 |
| `custom/app/DoubleTimezoneClock` | 11519458 |
| `custom/app/SuggestionComponent` | 10992286 |
| `custom/app/iRoamingService` | 10716566 |
| `custom/app/SmartRemote` | 10676852 |
| `app/vivoDemoVideo` | 7077632 |
| `custom/priv-app/LifeService` | 2765785 |
| `app/VHomeGuide` | 1798071 |
| `app/BaseCopilot` | 1393704 |
| `etc/vivolegal_os6` | 1264261 |
| `custom/priv-app/AppRecommendation` | 47233 |
| `app/LiveWallpaperBoxConfig` | 25218 |

Subtotal: **5857681343 bytes**.

### Media removal (3 paths)

| Path | Bytes |
|---|---:|
| `media/wallpaper` | 66037121 |
| `media/audio/ringtones` | 39104321 |
| `media/audio/alarms` | 35557790 |

Subtotal: **140699232 bytes**.

### Font removal (251 files)

| Path | Bytes |
|---|---:|
| `fonts/DroidSansFallbackBBK.ttf` | 42234356 |
| `fonts/DroidSansFallbackMonster.ttf` | 42234356 |
| `fonts/vivoSansSCVF.ttf` | 42234356 |
| `fonts/NotoSansCJK-Regular.ttc` | 32355424 |
| `fonts/NotoSerifCJK-Regular.ttc` | 26273008 |
| `fonts/vivoSansSCL3.ttf` | 17460336 |
| `fonts/vivoSansTCVF.ttf` | 9308400 |
| `fonts/HYQiHei-50.ttf` | 8185368 |
| `fonts/DroidSansBoldBBK.ttf` | 7790864 |
| `fonts/DroidSansMediumBBK.ttf` | 7790864 |
| `fonts/Jomolhari.ttf` | 2269108 |
| `fonts/Tibetan.ttf` | 2146236 |
| `fonts/HYLiLiangHeiJ.ttf` | 1502556 |
| `fonts/NotoSerifTibetan-VF.ttf` | 1100000 |
| `fonts/vivoSansArabic-VF.ttf` | 582596 |
| `fonts/NotoSansEthiopic-VF.ttf` | 514676 |
| `fonts/NotoSansEgyptianHieroglyphs-Regular.ttf` | 505436 |
| `fonts/NotoSansCuneiform-Regular.ttf` | 500380 |
| `fonts/NotoSerifHentaigana.ttf` | 454624 |
| `fonts/NotoSerifEthiopic-VF.ttf` | 428252 |
| `fonts/NotoSansGrantha-Regular.ttf` | 399684 |
| `fonts/vivoSansKHM-VF.ttf` | 372736 |
| `fonts/NotoSansSinhala-VF.ttf` | 361388 |
| `fonts/NotoSansKhmer-VF.ttf` | 359788 |
| `fonts/NotoSansSinhalaUI-VF.ttf` | 358268 |
| `fonts/NotoSerifSinhala-VF.ttf` | 348080 |
| `fonts/NotoSerifTelugu-VF.ttf` | 335164 |
| `fonts/Padauk.ttf` | 331308 |
| `fonts/vivoSansMYA-VF.ttf` | 312708 |
| `fonts/NotoSerifDevanagari-VF.ttf` | 295436 |
| `fonts/NotoSerifBengali-VF.ttf` | 292736 |
| `fonts/NotoSansDevanagari-VF.ttf` | 276816 |
| `fonts/NotoSansBengali-VF.ttf` | 249244 |
| `fonts/NotoSansDevanagariUI-VF.ttf` | 247460 |
| `fonts/NotoSansBengaliUI-VF.ttf` | 246772 |
| `fonts/NotoSerifKannada-VF.ttf` | 236176 |
| `fonts/NotoSansTelugu-VF.ttf` | 233352 |
| `fonts/NotoSansTeluguUI-VF.ttf` | 220752 |
| `fonts/NotoSansKannadaUI-VF.ttf` | 212632 |
| `fonts/vivoSansThaiLooped-VF.ttf` | 200448 |
| `fonts/NotoSansGujarati-Regular.ttf` | 200416 |
| `fonts/vivoSansThaiLps-VF.ttf` | 187436 |
| `fonts/NotoSansKannada-VF.ttf` | 183432 |
| `fonts/NotoSerifGujarati-VF.ttf` | 172640 |
| `fonts/NotoSerifKhmer-Regular.ttf` | 170344 |
| `fonts/NotoSansSinhala-Regular.ttf` | 160488 |
| `fonts/NotoSansSinhala-Bold.ttf` | 154104 |
| `fonts/HYQiHei-30.ttf` | 153656 |
| `fonts/HYQiHei-35.ttf` | 153472 |
| `fonts/HYQiHei-45.ttf` | 153044 |
| `fonts/vivoSansArabicUI0428VF.ttf` | 148900 |
| `fonts/HYQiHei-40_vivo-Design-02.ttf` | 148700 |
| `fonts/HYQiHei-40.ttf` | 148476 |
| `fonts/NotoSerifMyanmar-Regular.otf` | 137544 |
| `fonts/NotoSerifMyanmar-Bold.otf` | 136260 |
| `fonts/NotoSansAnatolianHieroglyphs-Regular.otf` | 134908 |
| `fonts/NotoSansBamum-Regular.ttf` | 133732 |
| `fonts/NotoSansTamilUI-VF.ttf` | 132512 |
| `fonts/NotoSansMalayalamUI-VF.ttf` | 131348 |
| `fonts/NotoSansMalayalam-VF.ttf` | 131216 |
| `fonts/NotoSansYi-Regular.ttf` | 122904 |
| `fonts/NotoNaskhArabicUI-Regular.ttf` | 120800 |
| `fonts/NotoNaskhArabicUI-Bold.ttf` | 119356 |
| `fonts/NotoSerifMalayalam-VF.ttf` | 117548 |
| `fonts/NotoSansGujaratiUI-Regular.ttf` | 117380 |
| `fonts/NotoSansMyanmarUI-Medium.otf` | 117084 |
| `fonts/NotoSansGujarati-Bold.ttf` | 117020 |
| `fonts/NotoNaskhArabic-Regular.ttf` | 116716 |
| `fonts/NotoNaskhArabic-Bold.ttf` | 115784 |
| `fonts/NotoSansMyanmar-Medium.otf` | 115600 |
| `fonts/NotoSansGujaratiUI-Bold.ttf` | 114312 |
| `fonts/NotoSansMongolian-Regular.ttf` | 113656 |
| `fonts/NotoSansMyanmarUI-Bold.otf` | 112636 |
| `fonts/NotoSansMyanmarUI-Regular.otf` | 112332 |
| `fonts/NotoSansMyanmar-Bold.otf` | 110508 |
| `fonts/NotoSansMyanmar-Regular.otf` | 110380 |
| `fonts/ZawgyiOne.ttf` | 102592 |
| `fonts/NotoSansLepcha-Regular.ttf` | 102060 |
| `fonts/NotoSansBhaiksuki-Regular.otf` | 100344 |
| `fonts/NotoSansAdlam-VF.ttf` | 99448 |
| `fonts/NotoSerifTamil-VF.ttf` | 88988 |
| `fonts/NotoSansJavanese-Regular.otf` | 86944 |
| `fonts/NotoSansOriya-Regular.ttf` | 85224 |
| `fonts/NotoSansOriya-Bold.ttf` | 84624 |
| `fonts/AWCustomized.ttf` | 81424 |
| `fonts/NotoSansOriyaUI-Regular.ttf` | 80728 |
| `fonts/NotoSansOriyaUI-Bold.ttf` | 80180 |
| `fonts/CutiveMono.ttf` | 78984 |
| `fonts/NotoSansTamil-VF.ttf` | 78424 |
| `fonts/NotoSerifGeorgian-VF.ttf` | 76856 |
| `fonts/NotoSansSoyombo-VF.ttf` | 72168 |
| `fonts/NotoSansHebrew-Bold.ttf` | 66608 |
| `fonts/NotoSansHebrew-Regular.ttf` | 66156 |
| `fonts/NotoSansNewa-Regular.otf` | 66132 |
| `fonts/AWChinatownGrotesque-Regular.ttf` | 65732 |
| `fonts/AWChinatownGrotesque-Medium.ttf` | 65172 |
| `fonts/NotoSansCherokee-Regular.ttf` | 65132 |
| `fonts/AWChinatownGrotesque-Bold.ttf` | 64816 |
| `fonts/NotoSansVai-Regular.ttf` | 64292 |
| `fonts/NotoSansGurmukhiUI-VF.ttf` | 64008 |
| `fonts/NotoSansMarchen-Regular.otf` | 63992 |
| `fonts/AWChinatownGrotesque-SemiBold.ttf` | 63948 |
| `fonts/AWChinatownGrotesque-Light.ttf` | 63868 |
| `fonts/NotoSansGeorgian-VF.ttf` | 63180 |
| `fonts/NotoSansCanadianAboriginal-Regular.ttf` | 62852 |
| `fonts/NotoSansKaithi-Regular.ttf` | 59452 |
| `fonts/NotoSansLinearB-Regular.ttf` | 57936 |
| `fonts/NotoSansMedefaidrin-VF.ttf` | 55888 |
| `fonts/NotoSerifGurmukhi-VF.ttf` | 53580 |
| `fonts/ComingSoon.ttf` | 53256 |
| `fonts/NotoSansSyriacWestern-Regular.ttf` | 52380 |
| `fonts/AWCustomized-Weather.ttf` | 51068 |
| `fonts/NotoSansSyriacEastern-Regular.ttf` | 50164 |
| `fonts/NotoSerifKhmer-Bold.otf` | 48076 |
| `fonts/NotoSansTaiTham-Regular.ttf` | 48064 |
| `fonts/NotoSansGurmukhi-VF.ttf` | 47780 |
| `fonts/NotoSansSyriacEstrangela-Regular.ttf` | 46396 |
| `fonts/NotoSerifLao-Regular.ttf` | 43960 |
| `fonts/NotoSansModi-Regular.ttf` | 42688 |
| `fonts/NotoSerifThai-Regular.ttf` | 41536 |
| `fonts/NotoSerifNyiakengPuachueHmong-VF.ttf` | 41084 |
| `fonts/Bebas-Regular.ttf` | 40592 |
| `fonts/NotoSansKhmerUI-Regular.ttf` | 37932 |
| `fonts/NotoSansKhmerUI-Bold.ttf` | 36216 |
| `fonts/NotoSansLao-Regular.ttf` | 33976 |
| `fonts/NotoSansLinearA-Regular.otf` | 33916 |
| `fonts/AWCustomized-Calendar.ttf` | 33424 |
| `fonts/NotoSerifArmenian-VF.ttf` | 32868 |
| `fonts/NotoSansArmenian-VF.ttf` | 32800 |
| `fonts/NotoSansGunjalaGondi-Regular.otf` | 32336 |
| `fonts/NotoSansBalinese-Regular.ttf` | 32084 |
| `fonts/NotoSerifHebrew-Regular.ttf` | 30760 |
| `fonts/NotoSansLaoUI-Regular.ttf` | 30568 |
| `fonts/NotoSansChakma-Regular.otf` | 29512 |
| `fonts/NotoSansLaoUI-Bold.ttf` | 29228 |
| `fonts/NotoSansPhagsPa-Regular.ttf` | 28404 |
| `fonts/NotoSansSharada-Regular.otf` | 27752 |
| `fonts/NotoSerifDogra-Regular.ttf` | 27480 |
| `fonts/NotoSansKhojki-Regular.otf` | 26928 |
| `fonts/NotoSerifThai-Bold.ttf` | 26856 |
| `fonts/NotoSansMiao-Regular.otf` | 26768 |
| `fonts/NotoSansTifinagh-Regular.otf` | 24924 |
| `fonts/NotoSerifYezidi-VF.ttf` | 23744 |
| `fonts/NotoSansBrahmi-Regular.ttf` | 23652 |
| `fonts/NotoSansWarangCiti-Regular.otf` | 23484 |
| `fonts/NotoSerifLao-Bold.ttf` | 23376 |
| `fonts/NotoSansMasaramGondi-Regular.otf` | 23016 |
| `fonts/NotoSansCham-Bold.ttf` | 22272 |
| `fonts/NotoSansCham-Regular.ttf` | 22264 |
| `fonts/NotoSansTakri-VF.ttf` | 22172 |
| `fonts/NotoSansThaiUI-Regular.ttf` | 22024 |
| `fonts/NotoSansCoptic-Regular.ttf` | 21984 |
| `fonts/NotoSansKharoshthi-Regular.ttf` | 21860 |
| `fonts/NotoSansThai-Regular.ttf` | 21380 |
| `fonts/NotoSerifHebrew-Bold.ttf` | 20232 |
| `fonts/NotoSansMeroitic-Regular.otf` | 20064 |
| `fonts/HHW.ttf` | 19560 |
| `fonts/NotoSansThaiUI-Bold.ttf` | 19000 |
| `fonts/NotoSansLao-Bold.ttf` | 18848 |
| `fonts/NotoSansSaurashtra-Regular.ttf` | 18720 |
| `fonts/NotoSansNKo-Regular.ttf` | 18716 |
| `fonts/NotoSansThai-Bold.ttf` | 18336 |
| `fonts/9.1-launcher-Bold-final.ttf` | 16816 |
| `fonts/NotoSansManichaean-Regular.otf` | 16608 |
| `fonts/NotoSansTaiViet-Regular.ttf` | 15852 |
| `fonts/NotoSansGlagolitic-Regular.ttf` | 15676 |
| `fonts/NotoSansMandaic-Regular.ttf` | 15328 |
| `fonts/NotoSansNewTaiLue-Regular.ttf` | 14908 |
| `fonts/NotoSansSylotiNagri-Regular.ttf` | 14904 |
| `fonts/NotoSansThaana-Bold.ttf` | 14504 |
| `fonts/NotoSansThaana-Regular.ttf` | 14412 |
| `fonts/NotoSansWancho-Regular.otf` | 14216 |
| `fonts/NotoSansMeeteiMayek-Regular.ttf` | 13940 |
| `fonts/NotoSansAhom-Regular.otf` | 13852 |
| `fonts/NotoSansHanifiRohingya-Regular.otf` | 13432 |
| `fonts/NotoSansPahawhHmong-Regular.otf` | 13228 |
| `fonts/NEX3-Medium.ttf` | 12860 |
| `fonts/NEX3-Light.ttf` | 12832 |
| `fonts/NotoSansBatak-Regular.ttf` | 12808 |
| `fonts/NEX3-Regular.ttf` | 12760 |
| `fonts/NotoSansOldPersian-Regular.ttf` | 12420 |
| `fonts/X-Regular.ttf` | 12292 |
| `fonts/X-Light.ttf` | 12200 |
| `fonts/X-Thin.ttf` | 12124 |
| `fonts/X-Medium.ttf` | 12032 |
| `fonts/NotoSansAvestan-Regular.ttf` | 11852 |
| `fonts/NotoSansLimbu-Regular.ttf` | 11100 |
| `fonts/NotoSansOsage-Regular.ttf` | 10556 |
| `fonts/NotoSansDeseret-Regular.ttf` | 10512 |
| `fonts/NotoSansSundanese-Regular.ttf` | 10356 |
| `fonts/NotoSansTaiLe-Regular.ttf` | 10012 |
| `fonts/NotoSansSamaritan-Regular.ttf` | 9772 |
| `fonts/Rom9-Medium.ttf` | 9544 |
| `fonts/NotoSansElbasan-Regular.otf` | 8788 |
| `fonts/NotoSansOldPermic-Regular.otf` | 8628 |
| `fonts/NotoSansPalmyrene-Regular.otf` | 8604 |
| `fonts/NotoSansRunic-Regular.ttf` | 8528 |
| `fonts/NotoSansPauCinHau-Regular.otf` | 8204 |
| `fonts/NotoSansKayahLi-Regular.ttf` | 8024 |
| `fonts/NotoSansCypriot-Regular.ttf` | 7980 |
| `fonts/NotoSansOldTurkic-Regular.ttf` | 7856 |
| `fonts/NotoSansBuginese-Regular.ttf` | 7844 |
| `fonts/NotoSansMultani-Regular.otf` | 7808 |
| `fonts/NotoSansOlChiki-Regular.ttf` | 7628 |
| `fonts/NotoSansInscriptionalParthian-Regular.ttf` | 7508 |
| `fonts/NotoSansOsmanya-Regular.ttf` | 7472 |
| `fonts/HYQiHei-60.ttf` | 7104 |
| `fonts/HYQiHei-65.ttf` | 7072 |
| `fonts/HYQiHei-70.ttf` | 7016 |
| `fonts/HYQiHei-75.ttf` | 7016 |
| `fonts/HYQiHei-80.ttf` | 6988 |
| `fonts/HYQiHei-95.ttf` | 6976 |
| `fonts/HYQiHei-85.ttf` | 6968 |
| `fonts/HYQiHei-90.ttf` | 6948 |
| `fonts/NotoSansUgaritic-Regular.ttf` | 6772 |
| `fonts/NotoSansHanunoo-Regular.ttf` | 6768 |
| `fonts/NotoSansNabataean-Regular.otf` | 6624 |
| `fonts/NotoSansRejang-Regular.ttf` | 6476 |
| `fonts/NotoSansSoraSompeng-Regular.otf` | 6388 |
| `fonts/NotoSansBassaVah-Regular.otf` | 6332 |
| `fonts/NotoSansOldNorthArabian-Regular.otf` | 6276 |
| `fonts/NotoSansCarian-Regular.ttf` | 6260 |
| `fonts/NotoSansGothic-Regular.ttf` | 6032 |
| `fonts/NotoSansShavian-Regular.ttf` | 6020 |
| `fonts/NotoSansMro-Regular.otf` | 5680 |
| `fonts/NotoSansLisu-Regular.ttf` | 5676 |
| `fonts/NotoSansInscriptionalPahlavi-Regular.ttf` | 5668 |
| `fonts/NotoSansTagalog-Regular.ttf` | 5640 |
| `fonts/NotoSansImperialAramaic-Regular.ttf` | 5632 |
| `fonts/NotoSansTagbanwa-Regular.ttf` | 5596 |
| `fonts/Glow1821-light.ttf` | 5568 |
| `fonts/Glow1821-regular.ttf` | 5560 |
| `fonts/Glow1821-bold.ttf` | 5548 |
| `fonts/NotoSansPhoenician-Regular.ttf` | 5404 |
| `fonts/Gyh-B60N.ttf` | 5244 |
| `fonts/NotoSansOldItalic-Regular.ttf` | 5000 |
| `fonts/NotoSansBuhid-Regular.ttf` | 4896 |
| `fonts/Gyh-Normal.ttf` | 4756 |
| `fonts/NotoSansOldSouthArabian-Regular.ttf` | 4724 |
| `fonts/BMW.ttf` | 4592 |
| `fonts/NotoSansOgham-Regular.ttf` | 4464 |
| `fonts/NotoSansHatran-Regular.otf` | 4388 |
| `fonts/NotoSansLycian-Regular.ttf` | 4308 |
| `fonts/NotoSansLydian-Regular.ttf` | 4268 |
| `fonts/HYM-narrow.otf` | 3636 |
| `fonts/Vivo-extract.otf` | 2512 |
| `fonts/NEX-Bold.ttf` | 176 |
| `fonts/NEX-Light.ttf` | 176 |
| `fonts/NEX-Medium.ttf` | 176 |
| `fonts/NEX-Regular.ttf` | 176 |
| `fonts/NEX-Thin.ttf` | 176 |

Subtotal: **261505256 bytes**.

## 3. System image and boot compatibility files

After the debloat, the following ColorOS 16.0.5 files were added to the
OriginOS `system` tree so the Samsung API-30 vendor has its compatibility
material:

| Path in `system` | Bytes | SHA-256 | Source |
|---|---:|---|---|
| `etc/selinux/mapping/30.0.cil` | 126 395 | `50dcffe218ab56ed6a4701a10d00d242bba373b35b263af68b7a2668f0cce2c2` | ColorOS 16.0.5 `system` |
| `etc/selinux/mapping/30.0.compat.cil` | 3 064 | copied from ColorOS | ColorOS 16.0.5 `system` |
| `etc/selinux/mapping/29.0.cil` | 113 147 | copied from ColorOS | ColorOS 16.0.5 `system` |
| `etc/selinux/mapping/29.0.compat.cil` | 2 470 | copied from ColorOS | ColorOS 16.0.5 `system` |
| `etc/vintf/compatibility_matrix.5.xml` | 35 786 | `487b4643b772420a17728faa180b4da00bc775e39770ca79284e5d95b967fad6` | ColorOS 16.0.5 `system` |
| `etc/vintf/compatibility_matrix.6.xml` | 130 158 | `4b98697119f18f1d5c1dbdda28e5914a28f2415880066769e74b54c6d6c101ce` | ColorOS 16.0.5 `system` |
| `apex/com.android.vndk.v30.apex` | 114 761 728 | `af0c5575e50d067e46bf40a732dc27abbed87c57728d761d08e0c8e9bc6eb97b` | ColorOS 16.0.5 `system`; matches the repository's VNDK 30 fingerprint |

`etc/vintf/compatibility_matrix.4.xml` is absent from the ColorOS 16.0.5
`system` image as well as from the vivo image, so it was not fabricated.

The HIDL runtime was kept outside the removed vivo `system_ext` tree:

- `system/bin/hwservicemanager` is a real ELF (136 760 B, SHA-256
  `ccab06c03a8fad963d727aefbaee5a57cee528c2719a45a3c38560e953ea0ab3`),
  replacing the vivo symlink that pointed into `/system/system_ext`.
- `system/etc/init/hwservicemanager.rc` starts `/system/bin/hwservicemanager`.
- `system/etc/vintf/manifest/manifest_hwservicemanager.xml` declares
  `hidl.manager@1.2` and `hidl.token@1.0`.
- `system/etc/selinux/plat_file_contexts` labels
  `/system/bin/hwservicemanager` as `u:object_r:hwservicemanager_exec:s0`
  in the build context file.

The final measured `system` tree is **7 616 476 441 bytes** after those
additions (the debloated tree plus 115 172 748 B of compatibility files, the
136 760 B HIDL binary and small manifest/rc edits).

### 3.1 EROFS build

`system.img` was built with erofs-utils 1.7.1:

```sh
LD_LIBRARY_PATH=$PWD/work/tools/libroot/usr/lib/x86_64-linux-gnu \
  work/bin/mkfs.erofs -zlz4hc,12 -E legacy-compress \
    --mount-point=/system --file-contexts=/tmp/system_contexts \
    work/out/system.img work/vivo/root/system/system
```

The context file contains 765 lines: the vivo `plat_file_contexts` plus the
`/system/bin/hwservicemanager` label. `fsck.erofs` return code: **0**.
`dump.erofs` reports magic `0xE0F5E1E2`, 1 280 145 blocks, 13 677 inodes,
features `sb_csum mtime xattr_filter`, layout 1 (legacy compress), and the
required paths are present inside the image (`/etc/selinux/mapping/30.0.cil`
126 395 B, `/etc/vintf/compatibility_matrix.5.xml` 35 786 B,
`/etc/vintf/compatibility_matrix.6.xml` 130 158 B,
`/apex/com.android.vndk.v30.apex` 114 761 728 B,
`/bin/hwservicemanager` 136 760 B). `dump.erofs` resolves paths inside the
image without the `/system` mount-point prefix.

| Measure | Bytes |
|---|---:|
| Raw vivo `system` image (target for the shrink requirement) | 9 803 005 952 |
| Required shrink at 24.77 % | at least 2 428 370 944 |
| Final `system.img` | 5 243 473 920 |
| Shrink against raw vivo `system` | 4 559 532 032 (46.51 %) |
| `system` partition capacity | 7 374 635 008 |
| Remaining margin in `system` partition | **2 131 161 088** |

`product.img` (392 814 592 B) and the minimal `system_ext.img` (69 632 B)
were built with the same LZ4HC legacy-compress EROFS settings; their source
trees and context files are the vivo `product` tree with
`/tmp/product_contexts` and the five-file minimal `system_ext` tree with
`/tmp/system_ext_contexts`. `fsck.erofs` returned 0 on both.

The minimal `system_ext` image (`work/system_ext-min`, 69 632 B) contains
`bin/hwservicemanager` (136 760 B, SHA-256
`ccab06c03a8fad963d727aefbaee5a57cee528c2719a45a3c38560e953ea0ab3`),
`etc/build.prop` (1 144 B), `etc/init/hwservicemanager.rc` (486 B),
`etc/selinux/system_ext_hwservice_contexts` (208 B) and
`etc/vintf/manifest.xml` (422 B). The active init service points to the
`system` copy of `hwservicemanager` because its shared libraries live in
`system`; the full vivo `system_ext` (357 175 296 B raw, 341 MiB partition)
was not carried.

## 4. Partition table, `super.img` and verification

### 4.1 Final table

| Partition | Group | Capacity (B) | Image (B) | Margin (B) | SHA-256 of image |
|---|---|---:|---:|---:|---|
| `system` | `group_basic` | 7 374 635 008 | 5 243 473 920 | 2 131 161 088 | `5d9fc10b50830d09b341b87b0fdc3ad1a28075416db4144dc9b951acc10e8df3` |
| `system_ext` | `group_basic` | 357 564 416 | 69 632 | 357 494 784 | `d573592cb077524e9da14c91f8b4ec4debce7dd510a3ad88f01f994a8de519f6` |
| `product` | `group_basic` | 399 507 456 | 392 814 592 | 6 692 864 | `92cdf96c4ded9a790eac8fb93b4a097734e12ec05629c5d7be75a0d8a06111fa` |
| `vendor` | `group_basic` | 1 233 125 376 | 1 232 957 440 | 167 936 | `8a9d390bc4550cab45fafe32d6710c6eca81240683da4a9394c59f2e5c5d7849` |
| `odm` | `group_basic` | 1 048 576 | 8 192 | 1 040 384 | `0ee8d003cba53cc6177aed6a8504f29bd58f1c9d6fa839bc401861e1eed7c81b` |
| **Total** | | **9 365 880 832** | | | |

Group `group_basic` maximum: **9 432 989 696 B** (8 996 MiB), leaving
**67 108 864 B (64 MiB)** of group margin. Device `super` size and
`super.img` size: **9 437 184 000 B** (9 000 MiB), 1 MiB aligned, no slots,
all partitions `readonly`, metadata version 10.0, metadata slots 2,
metadata maximum size 65 536 B. The unused tail after the last extent is
70 254 592 B of zero padding; the super margin against the partition sum is
**71 303 168 B (68 MiB = 4 MiB outside the group + 64 MiB group headroom)**.

`super.img`: **9 437 184 000 B**, SHA-256
**`3046e00aaf73d1b4b803fb79f9c3b393e2e71c0b032fb1f4922a55fc7e51a912`**.

### 4.2 Assembly and checks

`super.img` was assembled with `lpmake` from the five images above:

```sh
work/bin/lpmake --device super:9437184000 --metadata-size 65536 \
  --metadata-slots 2 --super-name super --group group_basic:9432989696 \
  --partition system:readonly:7374635008:group_basic \
  --partition system_ext:readonly:357564416:group_basic \
  --partition product:readonly:399507456:group_basic \
  --partition vendor:readonly:1233125376:group_basic \
  --partition odm:readonly:1048576:group_basic \
  --image system=work/out/system.img \
  --image system_ext=work/out/system_ext.img \
  --image product=work/out/product.img \
  --image vendor=work/out/vendor.img \
  --image odm=work/out/odm.img \
  --output work/out/super.img
```

`lpdumps` (slot 0) read the table and reported the expected extents:
`system` sectors 2048..14403584, `system_ext` 14405632..15104000, `product`
15104000..15884288, `vendor` 15884288..18292736, `odm` 18292736..18294784.
`tools/super/lp-read.py` reported:

```
image work/out/super.img: 9437184000 bytes
metadata 10.0, header 128 bytes, tables 540 bytes, max size 65536, slots 2
logical block size 4096, alignment 1048576
block device super: 9437184000 bytes, first logical sector 2048
group group_basic: flags 0, maximum 9432989696
partition system       7374635008 bytes  group group_basic attributes 0x1  extents 1  at sector 2048
partition system_ext    357564416 bytes  group group_basic attributes 0x1  extents 1  at sector 14405632
partition product       399507456 bytes  group group_basic attributes 0x1  extents 1  at sector 15104000
partition vendor       1233125376 bytes  group group_basic attributes 0x1  extents 1  at sector 15884288
partition odm             1048576 bytes  group group_basic attributes 0x1  extents 1  at sector 18292736
TABLE OK: 5 partition(s) at the expected sizes
```

`lpunpack` extracted all five partitions from `super.img` into temporary
files. Each extracted file had the full capacity of its partition
(`system` 7 374 635 008, `system_ext` 357 564 416, `product` 399 507 456,
`vendor` 1 233 125 376, `odm` 1 048 576 bytes), `fsck.erofs` returned 0 on
all five, and the SHA-256 of each extracted image over its source image
length matched the SHA-256 in the table above. The temporary extraction
directory was removed afterwards.

All five source images also pass `fsck.erofs` with return code 0:

| Image | Bytes | fsck | SHA-256 |
|---|---:|---:|---|
| `system.img` | 5 243 473 920 | 0 | `5d9fc10b50830d09b341b87b0fdc3ad1a28075416db4144dc9b951acc10e8df3` |
| `system_ext.img` | 69 632 | 0 | `d573592cb077524e9da14c91f8b4ec4debce7dd510a3ad88f01f994a8de519f6` |
| `product.img` | 392 814 592 | 0 | `92cdf96c4ded9a790eac8fb93b4a097734e12ec05629c5d7be75a0d8a06111fa` |
| `vendor.img` | 1 232 957 440 | 0 | `8a9d390bc4550cab45fafe32d6710c6eca81240683da4a9394c59f2e5c5d7849` |
| `odm.img` | 8 192 | 0 | `0ee8d003cba53cc6177aed6a8504f29bd58f1c9d6fa839bc401861e1eed7c81b` |

## 5. TWRP zip and audit

The zip is `out/OriginOS7-S20.zip`. It uses the repository shell installer
(`assets/update-binary`, with `assets/updater-script.shell` as the stub
`updater-script`, `assets/install-logical.sh` and `assets/check-super.sh`),
not the edify `assets/updater-script`. `check-super.sh` was filled with the
real `super.img` size (`EXPECTED=9437184000`). `images.sha256` lists
`super.img`, `boot.img` and `dtbo.img`; `FLASH-INFO.txt` records the five
logical partitions and the three written partitions.

| Entry | Bytes | SHA-256 |
|---|---:|---|
| `super.img` | 9 437 184 000 | `3046e00aaf73d1b4b803fb79f9c3b393e2e71c0b032fb1f4922a55fc7e51a912` |
| `boot.img` | 44 861 440 | `84215db885b54efb412ae14f6c8e2520681f3c73ebfa30cd5a877f4cae7fd570` |
| `dtbo.img` | 1 115 448 | `7200573f6001679357dce0c96c23714826f84f354ef5f4cd00704db50eebceea` |
| `META-INF/com/google/android/update-binary` | repository `assets/update-binary` | shell installer, `#!/sbin/sh` |
| `META-INF/com/google/android/updater-script` | repository `assets/updater-script.shell` | stub, no `package_extract_file` |
| `install-logical.sh` | repository `assets/install-logical.sh` | writes `super.img` in one pass and reads it back |
| `check-super.sh` | repository `assets/check-super.sh` | `EXPECTED=9437184000` |
| `images.sha256` | manifest | three image lines |
| `FLASH-INFO.txt` | readable summary | five partitions |

| Zip measure | Value |
|---|---|
| Path | `out/OriginOS7-S20.zip` |
| Size | 5 813 047 193 bytes |
| SHA-256 | `1faeead8eb5f2df2a8837912f24afe94f535f81230e9952e44be01c5001f8e0f` |

Audit command:

```sh
bash tools/audit/audit-zip.sh out/OriginOS7-S20.zip
```

Audit result: **PASS - 26 checks passed, 2 warnings, exit code 0 (deep scan: PASS - 28 checks passed, 2 warnings, exit code 0)**. The two warnings are: `super.img` fills the 9 437 184 000-byte super partition exactly, so the audit reports 0 bytes free against its 52 MiB build-margin policy (the table keeps 64 MiB of group margin and the image has 70 254 592 B of zero padding after the last extent; the deep scan reads the whole image, matches the `super.img` SHA-256 and reports 67 MiB of zero tail); and `check-super.sh` checks the super partition only, while `boot` and `dtbo` are backed up and read back by `update-binary` without a separate partition-size check. There is no REFUS.

The zip writes only `super`, `boot` and `dtbo`; `vbmeta`, `metadata`,
`userdata`, `bootloader`, `recovery`, `modem` and EFS are not written. Before
any write the shell installer checks the model (`SM-G980F` / `SM-G981B`,
`x1s`), backs up `boot` and `dtbo` to `/sdcard/OriginOS7-backup/`, and runs
`check-super.sh`.

## 6. What was checked, and what is not in this build

Checks completed offline:

- ColorOS zip SHA-256 matched the audit value; entry hashes for `boot.img`,
  `dtbo.img`, `vendor.img` and `odm.img` matched `docs/REBASE-AUDIT.md`.
- `system`, `system_ext`, `product`, `vendor` and `odm` images pass
  `fsck.erofs` with return code 0.
- `super.img` is raw, 9 437 184 000 bytes, passes `lpdumps` and
  `tools/super/lp-read.py` at the exact capacities, and all five partitions
  were extracted by `lpunpack`, checked with `fsck.erofs` (rc 0), and their
  content hashes matched the source images.
- The shell zip passed `tools/audit/audit-zip.sh` without a REFUS.

Not established by this build: no image was written to a phone, no boot was
attempted, and no hardware function was measured. The following items remain
before a phone trial.

## 7. Remaining work before a phone trial

1. **`docs/BOOT-PATH.md` is absent.** It does not exist on `main` (including
   the latest `cam/main` at `23b8e60`) or on `research/external-sources`; only
   `docs/INIT-PATCH.md` and `docs/EXTERNAL-RESEARCH.md` are present there.
   The minimal HIDL runtime in this build is derived from `docs/INIT-PATCH.md`
   (the ColorOS vendor exposes 47 HIDL HALs and requires
   `hwservicemanager`) and from the vivo minimal `system_ext` files.
2. **`system_ext` is not mounted by the base boot chain.** The ColorOS boot
   ramdisk `fstab.exynos990` and the vendor fstab mount only `system`,
   `product`, `vendor` and `odm`. The minimal `system_ext` partition is in the
   table and carries the HIDL runtime files, but the active
   `hwservicemanager` binary, init rc and VINTF fragment were also placed in
   `system` so the runtime does not depend on a `/system_ext` mount. Verify
   the service start order and SELinux policy for `hwservicemanager` and the
   vendor HIDL domains on the device.
3. **VINTF and VNDK levels.** The Samsung vendor manifest is VINTF level 4
   (`target-level="4"`, `ro.vndk.version=30`) while the OriginOS system ships
   matrices for levels 7, 8 and 2024/2025/2026. ColorOS `mapping/30.0.cil`,
   `mapping/29.0.cil`, `compatibility_matrix.5.xml`,
   `compatibility_matrix.6.xml` and `com.android.vndk.v30.apex` are now in
   `system.img`. `etc/vintf/compatibility_matrix.4.xml` is absent from both
   ColorOS and vivo sources and was not invented; `ci/build12.sh` has a
   legacy presence check for it. Decide whether to adapt the VINTF set or the
   boot chain deliberately before the first boot attempt.
4. **SELinux and the `init` permissive patch.** The ColorOS boot ramdisk
   `init` is the static Exynos first-stage binary; the booting
   `system/bin/init` is the vivo Android 17 binary. The MysticGSI Pattern B
   permissive patch was measured only on the ColorOS `init`; its match count
   in the vivo `init` was not measured and no patch was applied. The
   repository fallback `hw/sepolicy/02-vendor-permissive.sh` was not applied.
   The vendor has no `precompiled_sepolicy`; whether its `vendor_sepolicy.cil`
   compiles against the OriginOS platform policy is not proven.
5. **AVB and fstab mismatch.** The boot ramdisk fstab uses
   `wait,logical,first_stage_mount` without `avb`; the vendor fstab uses
   `wait,avb=vbmeta,logical,first_stage_mount` and `wait,avb` entries. The zip
   does not write `vbmeta`. Resolve which fstab/AVB path the bootloader and
   first-stage `init` use before writing to the phone.
6. **Hardware glue not ported.** The OriginOS `system` and `product` remain
   vivo builds. ColorOS-specific boot/hardware glue from the base system
   (Exynos IMS/VoLTE fixes, Samsung camera/fingerprint bridge, display 120 Hz
   flicker handling, carrier configs, overlays) was not merged into the vivo
   framework. The ColorOS vendor and kernel provide the Samsung HALs, but the
   framework-side glue and overlays still need a deliberate port and a
   first-boot log pass.
7. **Vendor API-level declaration.** `ro.vendor.api_level` is absent from the
   Samsung vendor/odm properties; Android 17 falls back to
   `ro.board.api_level` / `ro.product.first_api_level`. Record and decide the
   value when adapting VINTF.
8. **Device validation.** Use a TWRP backup of `boot` and `dtbo`, keep the
   ColorOS 16.0.5 zip and stock firmware for recovery, flash in TWRP with
   Format Data first, and collect `/tmp/update-binary.log`,
   `/tmp/install-logical.log` and the boot-log kit capture. This build does
   not claim a boot result.

## 8. Build outputs kept on disk

| Output | Path |
|---|---|
| Reproducible build record | `docs/REBASE-BUILD.md` |
| Partition images | `work/out/{system,system_ext,product,vendor,odm,boot,dtbo,super}.img` |
| TWRP zip | `out/OriginOS7-S20.zip` |
| Zip audit text | `work/out/audit.txt` |
| Debloat report (346 rows) | `work/debloat-report.tsv` |
| `super.img` table dumps | `work/out/lpdump.txt`, `work/out/lp-read.txt` |
