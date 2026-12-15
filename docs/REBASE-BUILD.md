# Rebase build: OriginOS 7 on the ColorOS 16.0.5 `x1s` base

Date: 2026-12-15. This page records the offline build of the OriginOS 7
system on the ColorOS 16.0.5 `x1s` hardware base for the Galaxy S20
(`SM-G981B`, Exynos 990, firmware `G981BXXSNHYB1`, SWREV 23, TWRP
ArtisanROM 3.7.1_12). No phone was used or flashed, and no release was
published. No boot result is established.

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

### 1.2 Research inputs, disk budget and cleanup

The previous attempt stopped with about 1 GiB free. The earlier cleanup
removed the ColorOS input zip, the ColorOS raw images, the vivo extracted
tree and temporary files, and kept only the audited trees, reports and final
images.

For the HIDL/AIDL merge, the external inputs were taken from the URLs in
`assets/hidl-libs.manifest.tsv`: the Samsung `G981BXXSNHYB1` firmware zip
(7 309 067 912 B), the LineageOS 24 `x1s` zip and the AOSP VNDK 30
prebuilts. The 48 accepted libraries total 11 044 792 B and remain as the
small `work/libs` staging source; the Samsung zip, the LineageOS zip, the
raw partition images and the extracted source trees were deleted after
verification. The research-branch documents, manifest and staging script
were copied from `origin/research-external-sources`; no download was needed
for them.

After the final images and zip were verified, the 8.8 GB
`work/rebuild/{system,vendor}` trees and the original ColorOS boot image
were removed. `df -BG .` reports **37G free** after cleanup
(**36.92 GiB**; 39639793664 bytes available).
The intermediates kept on disk are the small reports/logs and the 11 MB
library source directory; the final images in `work/out` and the zip in
`out` are build outputs.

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


## 3. System image, boot compatibility files and HIDL/AIDL libraries

### 3.1 Compatibility files and research integration

The compatibility material from the ColorOS 16.0.5 base and the
`research/external-sources` branch is in the rebuilt `system` tree:

| Path in `system` | Bytes | SHA-256 | Source / note |
|---|---:|---|---|
| `etc/selinux/mapping/30.0.cil` | 123 876 | `006abf977df336c7f53cce48d1a9fa076f8b73bb2e29334828132cc7732b58fd` | Pinned pair installed from `hw/sepolicy/mapping/unpack.sh` |
| `etc/selinux/mapping/30.0.compat.cil` | 2 759 | `b4801a3a99cfa52c22f557eb4ee5814d49eb1a1e0a568933ca9e6910f0960b77` | Pinned pair copied from `hw/sepolicy/mapping/` |
| `etc/vintf/compatibility_matrix.5.xml` | 35 786 | `487b4643b772420a17728faa180b4da00bc775e39770ca79284e5d95b967fad6` | ColorOS 16.0.5 `system` |
| `etc/vintf/compatibility_matrix.6.xml` | 130 158 | `4b98697119f18f1d5c1dbdda28e5914a28f2415880066769e74b54c6d6c101ce` | ColorOS 16.0.5 `system` |
| `apex/com.android.vndk.v30.apex` | 114 761 728 | `af0c5575e50d067e46bf40a732dc27abbed87c57728d761d08e0c8e9bc6eb97b` | Matches the repository VNDK 30 fingerprint |

`etc/vintf/compatibility_matrix.4.xml` is absent from both ColorOS and vivo
and was not fabricated. The minimal `system_ext` tree keeps the five measured
files: `bin/hwservicemanager` (136 760 B, SHA-256
`ccab06c03a8fad963d727aefbaee5a57cee528c2719a45a3c38560e953ea0ab3`),
`etc/build.prop` (1 144 B), `etc/init/hwservicemanager.rc` (486 B),
`etc/selinux/system_ext_hwservice_contexts` (208 B) and
`etc/vintf/manifest.xml` (422 B). The active init service uses
`/system/bin/hwservicemanager`.

The `research/external-sources` material was merged into this branch without
writing to the research branch:

- `docs/BOOT-PATH.md`, `docs/HIDL-LIBS.md`,
  `assets/hidl-libs.manifest.tsv` and `tools/device/stage-hidl-libs.sh` are
  copied byte for byte from `origin/research-external-sources`.
- `docs/REBASE-BUILD.md` from the research branch is retained as
  [`REBASE-BUILD-RECIPE.md`](REBASE-BUILD-RECIPE.md); this file is the build
  record of the present candidate.
- `tools/audit/originos-preflight.sh` does not exist on the research branch;
  the available preflight tools are under `tools/preflight/`.

### 3.2 HIDL/AIDL libraries staged in `system`

All 48 manifest libraries were downloaded/extracted and verified against the
manifest size and SHA-256, then staged with
`tools/device/stage-hidl-libs.sh --tree work/rebuild/system --source work/libs
--manifest assets/hidl-libs.manifest.tsv --report
work/rebuild/hidl-libs-stage.txt`:

```text
rows=48 ok=48 unchanged=0 failed=0 skipped=0 expected_rows=48 exit=0
```

The total is **11 044 792 bytes**: 45 arm64 files in `/system/lib64`
(10 690 608 B) and 3 arm files in `/system/lib` (354 184 B:
`android.hardware.cas@1.1.so`, `android.hardware.cas@1.2.so` and
`liboemcrypto.so`). The sources were 24 Samsung `G981BXXSNHYB1` `system`
libraries, `liboemcrypto.so` from Samsung `vendor`, 7 LineageOS 24 `x1s`
`vendor` libraries and 16 AOSP VNDK 30 prebuilts. The Samsung firmware zip
(7 309 067 912 B), the LineageOS 24 zip and the temporary partition images
were deleted after extraction. The staged files are root-owned, mode 0644,
and carry the platform SELinux label from `plat_file_contexts`.

### 3.3 NEEDED closure before and after staging

The direct `DT_NEEDED` scan was run on the 24 vendor executables listed in
`docs/HIDL-LIBS.md`, against the matching ABI directories
(`system/lib64`, `system/lib`, `system_ext/lib64`, `system_ext/lib`,
`vendor/lib64`, `vendor/lib`, plus the VNDK 30 APEX lists when stated).

| Check | Before staging | After staging |
|---|---:|---:|
| Executables listed in `docs/HIDL-LIBS.md` with all `DT_NEEDED` resolved, without APEX | 4 / 24 | 24 / 24 |
| Same with the VNDK 30 APEX | 23 / 24 | 24 / 24 |
| `DT_NEEDED` edges resolved / total (24 executables, 367 edges), without APEX | 320 / 367 | 367 / 367 |
| Same with the VNDK 30 APEX | 366 / 367 | 367 / 367 |
| Manifest-target `DT_NEEDED` edges resolved / total, without APEX | 0 / 47 | 47 / 47 |
| Manifest-target `DT_NEEDED` edges resolved / total, with VNDK 30 APEX | 46 / 47 | 47 / 47 |
| Distinct manifest names resolved / 48, without APEX | 0 / 48 | 48 / 48 |
| Distinct manifest names resolved / 48, with VNDK 30 APEX | 47 / 48 | 48 / 48 |
| Manifest libraries with unresolved `DT_NEEDED` | n/a | 0 / 48 |

On the real ColorOS `vendor.img`, 20 of the 24 listed rows have at least one
direct `DT_NEEDED` to the manifest names; the four remaining listed rows
(`android.hardware.biometrics.face-service.facehal`,
`android.hardware.health@2.1-service-samsung`, `mppserver`, `rild`) have no
direct edge to the 48 manifest names and were already satisfied by the
existing inventory. The 47 distinct manifest-target edges on the actual
vendor binaries are all unresolved before staging without the APEX and all
47 resolve after staging. `wvkprov` is the only executable still open when
the VNDK 30 APEX is counted before staging, because `liboemcrypto.so` is the
one name outside the VNDK 30 APEX.

### 3.4 SELinux policy and branding

`vendor_sepolicy.cil` in the rebuilt `vendor` tree received the 60 targeted
`(typepermissive ...)` statements with `hw/sepolicy/02-vendor-permissive.sh`
in tree mode (`--check` and `--apply` with the 60 explicit domains from
`docs/BOOT-PATH.md` Appendix A):

| Measure | Before | After |
|---|---:|---:|
| `vendor_sepolicy.cil` bytes | 1 470 557 | 1 473 020 |
| `vendor_sepolicy.cil` SHA-256 | `6e4715a9f18b4d7a7fe09d196bac15be79259b3ab08d58a835ac6ef3b49c9dae` | `1e7bfe0f251ec2021c91c9ec3a5285df0a0c5c8372361fb710e4887861d712f3` |
| `(typepermissive ...)` statements | 0 | 60 |

All 60 domains are declared by `(type NAME)` in the vendor CIL and none is
declared in the vivo `plat_sepolicy.cil`. The size matches the research
measurement (1 473 020 B); the SHA differs only in the `; Added <UTC
timestamp>` comment line written by the script. The `.orig` backup was moved
outside the vendor tree to `work/rebuild/vendor_sepolicy.cil.orig` so it is
not packed. `vendor/etc/selinux/genfs_labels_version.txt` is absent from the
tree and from the rebuilt vendor image.

`system/etc/selinux/plat_sepolicy.cil` had line 13
`(policycap functionfs_seclabel)` removed for host `secilc` compilation:
3 306 141 B / `6192f5c5d84fda7027b53d64db536d10ae1cee31c52ba38ed3d673b75c14dcbd`
before, 3 306 109 B /
`2241edb148a56526025dcfd0afbc576a6a3f431311ddf3c8b94a1ef8074698ee`
after; no `functionfs_seclabel` string remains.

The requested branding is present in the rebuilt system image:

- `build.prop`: `ro.build.display.id=Origin OS 7 for x1s by tt:@flobrg59`,
  `ro.camzzz.rom=Origin OS 7 for x1s by tt:@flobrg59`,
  `ro.camzzz.author=tt:@flobrg59`, `ro.camzzz.tiktok=flobrg59`;
- `/etc/camzzz-rom.txt` contains the line `Origin OS 7 for x1s by tt:@flobrg59`;
- `FLASH-INFO.txt` in the zip starts with the same branding line.

### 3.5 Boot ramdisk fstab

`hw/boot/lib/ramdisk_edit.py` was adapted for this five-partition target:
it no longer adds a `vendor_dlkm` row and no longer writes a `prop.default`
density value. It rewrites the logical partition rows of the ColorOS
`fstab.exynos990` and leaves every other ramdisk entry byte-identical:

| Mount point | File system | fs_mgr flags |
|---|---|---|
| `/system` | erofs | `wait,logical,first_stage_mount` |
| `/product` | erofs | `nofail,logical,first_stage_mount` |
| `/system_ext` | erofs | `nofail,logical,first_stage_mount` |
| `/vendor` | erofs | `wait,logical,first_stage_mount` |
| `/odm` | erofs | `wait,logical,first_stage_mount` |

The ColorOS duplicates (ext4/f2fs rows) were dropped and `system_ext` was
added. The patched `boot.img` is **44 861 440 bytes**, SHA-256
`d33f057d5b65a7847910540351011340e13c41c60ba2a28133777aaa62499c8d`;
header v2, page 2048, kernel/ramdisk second-stage/dtb unchanged, no
`vendor_dlkm` row. `tools/verify/boot-fstab.py` reads the five rows, and
`tools/preflight/check-boot-fstab.py` passed on the final zip (C16).

### 3.6 EROFS 1.8.1 `legacy-compress` build

`system.img`, `vendor.img` and `system_ext.img` were built with the extracted
erofs-utils **1.8.1** with the required options:

```sh
mkfs.erofs -zlz4hc,12 -E legacy-compress -T 0 --all-root \
  --mount-point=/system --file-contexts=work/rebuild/system/etc/selinux/plat_file_contexts \
  work/out/system.img work/rebuild/system
mkfs.erofs -zlz4hc,12 -E legacy-compress -T 0 --all-root \
  --mount-point=/vendor --file-contexts=work/rebuild/vendor/etc/selinux/vendor_file_contexts \
  work/out/vendor.img work/rebuild/vendor
mkfs.erofs -zlz4hc,12 -E legacy-compress -T 0 --all-root \
  --mount-point=/system_ext --file-contexts=work/rebuild/system/etc/selinux/plat_file_contexts \
  work/out/system_ext.img work/system_ext-min
```

All three images pass `fsck.erofs` (rc 0), carry magic `e2e1f5e0` and
`feature_incompat = 0`, and `dump.erofs` shows root ownership and the
SELinux xattr on the staged files. The measured images are:

| Image | Bytes | SHA-256 |
|---|---:|---|
| `system.img` | 5 224 718 336 | `df51bf4f1f4f1d06494d40fd5b0397ca7b5d767d8fa25de4aa23e9d286e10222` |
| `system_ext.img` | 65 536 | `18168b4c9a13ec6ec39d08289e43a48a49087a01faecd94f71e5658d86579afe` |
| `product.img` (unchanged) | 392 814 592 | `92cdf96c4ded9a790eac8fb93b4a097734e12ec05629c5d7be75a0d8a06111fa` |
| `vendor.img` | 1 234 190 336 | `099142911fdacd7959ee512f21e3f6341121e813a5edaa5a11e6e4682fe209a7` |
| `odm.img` (unchanged) | 8 192 | `0ee8d003cba53cc6177aed6a8504f29bd58f1c9d6fa839bc401861e1eed7c81b` |

The rebuilt vendor image is 1 234 190 336 B, so the vendor capacity in the
table was raised by 2 MiB from the research value (1 233 125 376 B) to
1 235 238 912 B, keeping 1 MiB alignment and the `group_basic` maximum
unchanged. The margin is 1 048 576 B. The refreshed 1.8.1 `legacy-compress`
system image is 5 224 718 336 B with 2 149 916 672 B of margin. `system_ext`
fits with 357 498 880 B margin.

## 4. Partition table, `super.img` and verification

### 4.1 Final table

| Partition | Group | Capacity (B) | Image (B) | Margin (B) | SHA-256 of image |
|---|---|---:|---:|---:|---|
| `system` | `group_basic` | 7 374 635 008 | 5 224 718 336 | 2 149 916 672 | `df51bf4f1f4f1d06494d40fd5b0397ca7b5d767d8fa25de4aa23e9d286e10222` |
| `system_ext` | `group_basic` | 357 564 416 | 65 536 | 357 498 880 | `18168b4c9a13ec6ec39d08289e43a48a49087a01faecd94f71e5658d86579afe` |
| `product` | `group_basic` | 399 507 456 | 392 814 592 | 6 692 864 | `92cdf96c4ded9a790eac8fb93b4a097734e12ec05629c5d7be75a0d8a06111fa` |
| `vendor` | `group_basic` | 1 235 238 912 | 1 234 190 336 | 1 048 576 | `099142911fdacd7959ee512f21e3f6341121e813a5edaa5a11e6e4682fe209a7` |
| `odm` | `group_basic` | 1 048 576 | 8 192 | 1 040 384 | `0ee8d003cba53cc6177aed6a8504f29bd58f1c9d6fa839bc401861e1eed7c81b` |
| **Total capacities** | | **9 367 994 368** | **five-image sum 6 851 796 992** | | |

`group_basic` maximum remains **9 432 989 696 B** (8 996 MiB), leaving
**64 995 328 B** of group margin. Device `super` and `super.img` size are
**9 437 184 000 B** (9 000 MiB), leaving **69 189 632 B** between the
capacity sum and the device size. All partitions are readonly, metadata is
version 10.0 with 2 slots and maximum size 65 536 B. The last extent ends at
sector 18 300 928, leaving **67 108 864 B (64 MiB)** of zero tail.

`super.img`: **9 437 184 000 bytes**, SHA-256
**`87ae12694f814a580f8e4bcf40bf3f4b571709224a2d6045deef8d31363a39da`**.

### 4.2 Assembly and checks

The image was assembled with `lpmake` from the five images above (`work/build-super.sh`):

```sh
work/bin/lpmake --device super:9437184000 --metadata-size 65536 \
  --metadata-slots 2 --super-name super --group group_basic:9432989696 \
  --partition system:readonly:7374635008:group_basic \
  --partition system_ext:readonly:357564416:group_basic \
  --partition product:readonly:399507456:group_basic \
  --partition vendor:readonly:1235238912:group_basic \
  --partition odm:readonly:1048576:group_basic \
  --image system=work/out/system.img \
  --image system_ext=work/out/system_ext.img \
  --image product=work/out/product.img \
  --image vendor=work/out/vendor.img \
  --image odm=work/out/odm.img \
  --output work/out/super.img
```

`lpdumps` reports extents: `system` sectors 2048..14405632, `system_ext`
14405632..15104000, `product` 15104000..15884288, `vendor`
15884288..18296864, `odm` 18298880..18300928. `tools/super/lp-read.py`
confirms the same five partitions at the capacities in the table above.
The SHA-256 of each partition slice in `super.img` was compared with the
source image and matched for all five partitions (the last refresh matched
the rebuilt `system` slice `df51bf4f...`). `lpmake` prints
"Invalid sparse file format at header magic" while probing raw (non-sparse)
images, then copies the raw bytes; the slice hash checks confirm the content.

Five-image sum: **6 851 796 992 B**, below the CI ceiling 9 382 658 048 B.
Every image is at most its partition capacity, and all five pass
`fsck.erofs`.

## 5. TWRP zip and audit

The zip is `out/OriginOS7-S20.zip`. It uses the repository shell installer
(`assets/update-binary`, `assets/updater-script.shell`, `assets/install-logical.sh`
and `assets/check-super.sh`). `check-super.sh` carries `EXPECTED=9437184000`;
`images.sha256` lists `super.img`, `boot.img` and `dtbo.img`; `FLASH-INFO.txt`
records the branding line `Origin OS 7 for x1s by tt:@flobrg59` and the five
logical partitions.

| Entry | Bytes | SHA-256 |
|---|---:|---|
| `super.img` | 9 437 184 000 | `87ae12694f814a580f8e4bcf40bf3f4b571709224a2d6045deef8d31363a39da` |
| `boot.img` | 44 861 440 | `d33f057d5b65a7847910540351011340e13c41c60ba2a28133777aaa62499c8d` |
| `dtbo.img` | 1 115 448 | `7200573f6001679357dce0c96c23714826f84f354ef5f4cd00704db50eebceea` |
| `META-INF/com/google/android/update-binary` | `assets/update-binary` | shell installer, `#!/sbin/sh` |
| `META-INF/com/google/android/updater-script` | `assets/updater-script.shell` | stub |
| `install-logical.sh` | `assets/install-logical.sh` | writes `super.img` in one pass and reads it back |
| `check-super.sh` | `assets/check-super.sh` | `EXPECTED=9437184000` |
| `images.sha256` | manifest | three image lines |
| `FLASH-INFO.txt` | readable summary | new branding and five partitions |

| Zip measure | Value |
|---|---|
| Path | `out/OriginOS7-S20.zip` |
| Size | **5 815 301 603** bytes |
| SHA-256 | **`0a987a446790a620abcaef3c5cd241dc1e0a342a85e491b919fd11c19a65295a`** |

Audit command:

```sh
bash tools/audit/audit-zip.sh out/OriginOS7-S20.zip --deep
```

```text
VERDICT: PASS - 28 check(s) passed, 2 warning(s)
[ OK ] deep: read 9437184000 bytes, sha256 87ae12694f814a580f8e4bcf40bf3f4b571709224a2d6045deef8d31363a39da
[ OK ] deep: last non-zero byte at 9369031518, 64 MiB of zero tail
```

The audit exited 0. Its two warnings are: (1) `super.img` is exactly the
super partition size (9 437 184 000 B), so the image-size heuristic reports
0 B free; the partition table still keeps 69 189 632 B between the capacity
sum and the device end, 64 995 328 B of `group_basic` margin and a 64 MiB
zero tail; (2) `check-super.sh` checks `super` only, while `boot` and `dtbo`
size checks are not in that script (both fit: 16 MiB and 6 MiB free). The
full audit output is in `work/out/audit.txt`.

`tools/audit/originos-preflight.sh` is absent from
`origin/research-external-sources`. The available existing check
`python3 tools/preflight/check-boot-fstab.py out/OriginOS7-S20.zip` returns
`PASS  C16  boot fstab mounts /system_ext and /product in nofail, first stage`
(exit 0).

## 6. What was checked, and what is not in this build

Checks completed offline:

- All 48 HIDL/AIDL libraries match the manifest size and SHA-256 and are
  present in the rebuilt `system.img`; the staging report is
  `work/rebuild/hidl-libs-stage.txt`.
- The 24 listed vendor executables and all 367 direct `NEEDED` edges are
  resolved after staging (24/24 executables, 48/48 manifest names, 0/48
  library closure failures).
- `vendor_sepolicy.cil` has 60 `(typepermissive ...)` statements, all 60
  domains are declared in it and absent from the platform CIL;
  `genfs_labels_version.txt` is absent from the vendor tree and vendor image.
- `plat_sepolicy.cil` has no `functionfs_seclabel` policycap.
- Branding `for x1s by tt:@flobrg59` is present in the packed system image
  and zip metadata.
- The boot ramdisk fstab has the five logical partitions, with `system_ext`
  and `product` in `nofail`; `tools/preflight/check-boot-fstab.py` passed on
  the zip.
- EROFS 1.8.1 `legacy-compress` images have `feature_incompat=0`, pass
  `fsck.erofs`, and fit their partition capacities; the super slice hashes
  match the source images; the liblp table passes `lpdumps` and
  `tools/super/lp-read.py`.
- `tools/audit/audit-zip.sh --deep` verdict: PASS (28 checks passed, 2 warnings; exit 0).
- `tools/audit/originos-preflight.sh` does not exist on the research branch.

Not established by this build: no image was written to a phone, no phone was
used or flashed, no boot was attempted, and no hardware function was
measured. The following items remain before a phone trial.

## 7. Remaining work before a phone trial

1. **VINTF levels.** The Samsung vendor manifest is VINTF level 4 while the
   OriginOS system ships matrices for newer levels. `mapping/30.0.cil` and
   `30.0.compat.cil` are the pinned repository pair (123 876 B and 2 759 B)
   and `compatibility_matrix.5.xml` / `6.xml` plus the VNDK 30 APEX are in
   `system.img`; `compatibility_matrix.4.xml` is absent from both sources.
   Decide whether to adapt the VINTF set or the boot chain before the first
   boot attempt.
2. **SELinux first-boot permissive block.** The 60 vendored HAL domains are
   permissive for the first boot. After collecting denials, generate narrow
   allow rules, restore `vendor_sepolicy.cil.orig` with
   `hw/sepolicy/02-vendor-permissive.sh --revert`, rebuild `vendor.img` and
   verify that no `(typepermissive ...)` statement remains.
3. **AVB and fstab mismatch.** The boot ramdisk mounts the logical partitions
   without `avb`; the vendor fstab uses `avb=vbmeta` entries and the zip does
   not write `vbmeta`. Resolve which fstab/AVB path the bootloader and
   first-stage init use before writing to the phone.
4. **Hardware glue not ported.** ColorOS-specific framework glue (Exynos
   IMS/VoLTE fixes, Samsung camera/fingerprint bridge, display fixes, carrier
   configs and overlays) is still not merged into the vivo framework.
5. **Vendor API-level declaration.** `ro.vendor.api_level` is absent from the
   Samsung vendor/odm properties; record and decide the value when adapting
   VINTF.
6. **Device validation.** Use a TWRP backup of `boot` and `dtbo`, keep the
   recovery zip and stock firmware, flash in TWRP with Format Data first, and
   collect `/tmp/update-binary.log`, `/tmp/install-logical.log` and the
   boot-log kit capture. This build does not claim a boot result.

## 8. Build outputs kept on disk and cleanup

| Output | Path |
|---|---|
| Build record | `docs/REBASE-BUILD.md` |
| Research recipe | `docs/REBASE-BUILD-RECIPE.md` |
| Research records | `docs/BOOT-PATH.md`, `docs/HIDL-LIBS.md` |
| Library manifest and staging script | `assets/hidl-libs.manifest.tsv`, `tools/device/stage-hidl-libs.sh` |
| Partition images | `work/out/{system,system_ext,product,vendor,odm,boot,dtbo,super}.img` |
| TWRP zip | `out/OriginOS7-S20.zip` |
| Zip audit text | `work/out/audit.txt` |
| Staging and closure reports | `work/rebuild/hidl-libs-stage.txt`, `work/rebuild/needed-before.txt`, `work/rebuild/needed-after.txt`, `work/rebuild/vendor-permissive.txt` |
| Super table dumps | `work/rebuild/super-table.txt`, `work/rebuild/lp-read.txt` |

All downloads and downloaded images were deleted: Samsung firmware zip, raw
Samsung `system`/`vendor` images, LineageOS zip, lz4 helper, and the
extracted source trees after packing. The final free space reported by
`df -BG .`: **37G available (36.92 GiB; 39639793664 bytes)**. All intermediate trees under `work/rebuild`
were removed after the checks; only small reports/logs and the 11 MB library
staging directory remain. The commit pushed to the remote branch is
**the integration commit pushed to the remote default branch (this build record is included in it)**.
