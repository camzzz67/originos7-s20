# 三星 Galaxy S20 的 OriginOS 7（x1s）

[English](README.md) | [Français](README.fr.md) | **简体中文**

vivo OriginOS 7（Android 17，vivo X500 底包 `PD2609`）移植到三星 Galaxy S20
（Exynos 990，设备代号 `x1s`）的非官方项目。

作者：Matt（camzzz）。TikTok：
[@flobrg59](https://www.tiktok.com/@flobrg59)。

参考页面为 [`README.md`](README.md)。本仓库没有记录任何真机启动结果。已测得、
已检查和未知的内容见 [`docs/STATE.md`](docs/STATE.md) 和
[`docs/ETAT-DES-FONCTIONS.md`](docs/ETAT-DES-FONCTIONS.md)。

## 镜像层

| 层 | 来源 |
|---|---|
| `system`、`product`、`system_ext` | vivo OriginOS 7，Android 17，X500，构建 `17.0.14.9.W10.V000L1` |
| `vendor`、`odm` | `x1s` 的三星原厂镜像，Android 11，`G981BXXSNHYB1`，来自 ArtisanROM Aether 4.0.2 包 |
| `boot` | 本仓库编译的内核（`kernel/`），哈希固定在 `kernel/boot-pinned.txt` |
| `dtbo` | ArtisanROM Aether 4.0.2 |
| Recovery | `x1s` 的 TWRP，单独安装 |

## 支持机型

| 型号 | 代号 | 支持 |
|---|---|---|
| SM-G980F（S20 4G） | `x1s` | 目标机型 |
| SM-G981B（S20 5G） | `x1s` | 目标机型 |
| SM-G985F / SM-G986B（S20+） | `y2s` | 不支持 |
| SM-G988B（S20 Ultra） | `z3s` | 不支持 |
| SM-G780F（S20 FE） | `r8s` | 不支持 |

## 前提与安装

Bootloader 必须解锁，并使用 ArtisanROM 包中的 `vbmeta`。`x1s` 必须已安装
TWRP。还需要在 PC 上保留对应机型的 Android 13 原厂固件供 Odin 使用，准备
microSD 卡或 U 盘（格式化会清空内部存储），电量高于 50%。

三个安装指南的步骤和文件名相同：
[`docs/INSTALL.md`](docs/INSTALL.md)（英文）、
[`docs/INSTALL-FR.md`](docs/INSTALL-FR.md)（法文）、
[`docs/INSTALL-ES.md`](docs/INSTALL-ES.md)（西班牙文）。

刷机包先完整写入 `super`（包含分区表），再写入 `boot`，最后写入 `dtbo`。
它不会改写 `vbmeta`、`metadata`、`recovery` 或 bootloader。安装脚本在第一次
写入前备份 `boot` 和 `dtbo`。当前构建的链接、大小和哈希见
[`docs/DOWNLOAD.md`](docs/DOWNLOAD.md)。

启动失败时参见
[`docs/QUE-FAIRE-SI-CA-NE-DEMARRE-PAS.md`](docs/QUE-FAIRE-SI-CA-NE-DEMARRE-PAS.md)
和 [`RECOVERY.md`](RECOVERY.md)。

## 文档

全部页面按主题列在 [`docs/INDEX.md`](docs/INDEX.md)。主要页面：
[`docs/CAMERA.md`](docs/CAMERA.md)、
[`docs/FINGERPRINT.md`](docs/FINGERPRINT.md)、
[`docs/NETWORK.md`](docs/NETWORK.md)、
[`docs/BUILD.md`](docs/BUILD.md)。

## 致谢

- **vivo**：OriginOS 7 系统，本项目不分发。
- **Samsung**：`x1s` 原厂 `vendor` 和 `odm`。
- **Android Artisan / ArtisanROM Aether**：`x1s` 包、`dtbo` 和 TWRP。
- **ArtisanKRNL**：Linux 4.19 非 GKI 内核。
- **redminote11tech**：`y2s` 参考移植。
- **LineageOS**、**UN1CA**、**ExtremeROM**：参考分区尺寸和动态分区刷入方法。

完整名单与来源见 [`CREDITS.md`](CREDITS.md)。

## 许可

本项目编写的脚本和文档使用 GPL-3.0 或更高版本。见 [`LICENSE`](LICENSE)。
vivo、三星或 Google 的专有文件不再分发，也不在本许可范围内。见
[`THIRD-PARTY.md`](THIRD-PARTY.md)。

## 免责声明

非官方项目，与 vivo、Samsung 或 ArtisanROM 无关。刷机会失去保修并触发
Knox。刷错可能使手机无法使用。刷机风险自负。见
[`DISCLAIMER.md`](DISCLAIMER.md)。
