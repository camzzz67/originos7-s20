# 三星 Galaxy S20 的 Origin OS 7

[English](README.md) | [Français](README.fr.md) | **简体中文**

> **归档页面。** 这是旧的中文翻译。其中的链接、大小和校验值不再更新。
> 它写的 MIT 许可已不适用：本仓库使用 GPL-3.0 或更高版本，见 [`LICENSE`](LICENSE)。
> 以 [`README.md`](README.md) 为准。

[![Build](https://github.com/florojidfj/originos7-s20/actions/workflows/build.yml/badge.svg)](https://github.com/florojidfj/originos7-s20/actions/workflows/build.yml)
[![状态](https://img.shields.io/badge/状态-预发布-orange)](#状态)
[![Android](https://img.shields.io/badge/Android-17-3ddc84)](https://www.android.com)
[![许可](https://img.shields.io/badge/许可-MIT-lightgrey)](LICENSE)

vivo OriginOS 7（Android 17）移植到三星 Galaxy S20（Exynos 990）的非官方项目。
作者：**camzzz** — TikTok: [@flobrg59](https://www.tiktok.com/@flobrg59)。

> **首个预发布：[v0.1.0-pre](https://github.com/florojidfj/originos7-s20/releases/tag/v0.1.0-pre)。**
> 刷机前请阅读[状态](#状态)。

## 下载

**只有一个文件。在 TWRP 刷入，重启。**

此归档页面不再提供链接、大小或校验值。最新构建的数字由构建写入
[docs/DOWNLOAD.md](docs/DOWNLOAD.md)，参考页面是 [`README.md`](README.md)。

## 原理

S20 是 Exynos 990 手机，出厂系统是 One UI 2。OriginOS 7 只在 vivo 手机上发布，
没有 vivo 手机使用这颗芯片。本项目使用 vivo 系统，运行在三星硬件层上：

| 层 | 来源 |
|---|---|
| `system`、`product`、`system_ext` | vivo OriginOS 7，Android 17 |
| `vendor`、`odm` | `x1s` 的三星原厂镜像 |
| `boot` | 本仓库编译的内核（`kernel/`） |
| `dtbo` | ArtisanROM Aether 4.0.2 |
| Recovery | `x1s` 的 TWRP |

方法与本机已有的 ColorOS 16 移植相同：保留三星硬件层，替换 Android 系统。

## 支持机型

| 型号 | 代号 | 支持 |
|---|---|---|
| SM-G980F（S20 4G） | `x1s` | 目标机型 |
| SM-G981B（S20 5G） | `x1s` | 目标机型 |
| SM-G985F / SM-G986B（S20+） | `y2s` | 不支持 |
| SM-G988B（S20 Ultra） | `z3s` | 不支持 |
| SM-G780F（S20 FE） | `r8s` | 不支持 |

## 状态

此归档页面不再复制测量数字：它们每次构建都会变。由构建写出的详细数据在
[docs/STATUS.md](docs/STATUS.md)。

## 功能

构建在任一检查失败时不会生成 zip：镜像可以挂载并读出 SELinux 标签，每个系统镜像都能被
同一个 zip 里的内核读取，五个分区能放进 `super`，`images.sha256` 给出每个文件的大小
和哈希。见 [docs/STATUS.md](docs/STATUS.md)。

构建按层准备的内容：显示 HIDL（[docs/AFFICHAGE-HIDL.md](docs/AFFICHAGE-HIDL.md)）、
相机（[docs/CAMERA.md](docs/CAMERA.md)）、指纹（[docs/FINGERPRINT.md](docs/FINGERPRINT.md)）、
通信（[docs/NETWORK.md](docs/NETWORK.md)）。

## 安装

预发布版是单个 TWRP 卡刷包。刷入 zip，格式化数据，重启。脚本在写入前把
`boot` 和 `dtbo` 保存到 `/sdcard/OriginOS7-backup/`。三个指南，步骤相同：
[docs/INSTALL.md](docs/INSTALL.md)（英文）、[docs/INSTALL-FR.md](docs/INSTALL-FR.md)（法文）、
[docs/INSTALL-ES.md](docs/INSTALL-ES.md)（西班牙文）。

## 编译

全部在 GitHub Actions 上运行，不需要电脑：

1. 打开 **Actions** 页面。
2. 选择 **Build Origin OS 7 for S20**。
3. 点击 **Run workflow**。
4. 运行结束后下载产物。

本地编译说明：[docs/BUILD.md](docs/BUILD.md)。

## 致谢

- **Android Artisan / ArtisanROM Aether** — Exynos 990 的 vendor、内核和 TWRP 包。
- **LineageOS** — `x1s` device tree，用作分区尺寸参考。
- **UN1CA / ExtremeROM** — 动态分区刷入方法。
- **vivo** — OriginOS 7 系统，本项目不分发。

## 免责声明

非官方项目，与 vivo 和三星无关。刷机会失去保修并触发 Knox。刷错可能让手机变砖。
风险自负。本仓库不存放 vivo 或三星的专有文件。

## 许可

本仓库的脚本和文档使用 MIT 许可。见 [LICENSE](LICENSE)。
