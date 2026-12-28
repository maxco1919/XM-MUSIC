<div align="center">
  <img width="132" height="132" src="assets/branding/xmplus.png" alt="XMPlus Music">
  <h1>XMPlus Music</h1>
  <p>基于 Flutter 的喜马拉雅第三方客户端，加入 B 站、网易云音乐与 QQ 音乐的统一搜索和播放。</p>

  [![License](https://img.shields.io/badge/license-AGPL--3.0--or--later-blue)](LICENSE)
  [![Latest release](https://img.shields.io/github/v/release/maxco1919/XM-MUSIC)](https://github.com/maxco1919/XM-MUSIC/releases/latest)
</div>

> **非官方修改版**：本项目基于 [XMPlus](https://github.com/teikengstudio/XMPlus) 修改，不是上游官方发行版；与喜马拉雅、哔哩哔哩、网易云音乐、QQ 音乐均无隶属、合作或背书关系。

## 简介

XMPlus Music 在保留 XMPlus 原有喜马拉雅浏览、播放与下载能力的基础上，新增独立的「音乐」入口，聚合 B 站、网易云音乐和 QQ 音乐的公开搜索结果，并复用同一套播放队列与系统媒体控制。

本次发布版本为 `1.3.3`（Android `versionCode 2026`），安装包仅提供 `arm64-v8a`。该版本修复音乐导航图标缺失导致的崩溃，并重新生成 Android 插件注册，修复启动时插件未注册的问题。

## 功能特性

### 音乐中心

- **多来源聚合**：B 站、网易云音乐、QQ 音乐；支持按「全部 / B 站 / 网易云 / QQ 音乐」筛选。
- **B 站**：热门视频与播客、关键词搜索、视频详情、分 P 列表和连播。
- **网易云音乐 / QQ 音乐**：歌曲搜索、分页与加载更多。
- **独立状态**：每个来源单独加载和报错，单个来源失败不会阻塞其他来源；支持搜索防抖和重试。
- **本地资料库**：收藏与最近播放保存在本机，不需要登录第三方音乐账号。
- **统一播放**：外部音乐加入 XMPlus 的播放队列，沿用倍速、音量、定时关闭、系统媒体控制与后台播放。
- **取流与兼容**：B 站优先解析高码率 AAC-LC DASH 音轨，失败时回退备用接口；外部音频通过仅监听本机回环地址的 Range 代理流式转发，不把临时远程地址直接交给播放器；可用时优先使用 HTTPS。
- **播放器适配**：显示来源标识；外部音乐使用本地收藏，不显示喜马拉雅专属的点赞、评论、文稿和主播等入口。

### 喜马拉雅与通用体验

- 保留 XMPlus 的发现、榜单/分类、搜索、专辑与声音、主播页面与关注、评论、文稿、收听历史和账号等原有能力。
- 离线下载与缓存、批量下载、下载设置与备份沿用原有实现，主要面向喜马拉雅内容。
- 支持播放队列、倍速、音量、定时关闭和系统媒体控制；具体可用项随平台和上游能力而定。
- 导航包含「发现 / 音乐 / 听过 / 下载 / 设置」：宽屏使用侧边导航，窄屏使用底部导航。
- 音乐中心宽屏双栏、窄屏单栏自适应；发现页使用渐变头部。

## 界面预览

<p align="center">
  <img src="screenshots/music-hub-desktop.png" width="72%" alt="音乐中心桌面宽屏布局">
  <img src="screenshots/music-hub-mobile.png" width="24%" alt="音乐中心移动端窄屏布局">
</p>

> 预览图用于展示布局，图中数据和封面来自界面测试。

## 下载

从 [GitHub Releases](https://github.com/maxco1919/XM-MUSIC/releases/latest) 获取最新版本。

当前发布：

- [XMPlus-Music-1.3.3-arm64-v8a.apk](https://github.com/maxco1919/XM-MUSIC/releases/latest/download/XMPlus-Music-1.3.3-arm64-v8a.apk)（39,266,779 字节）
- [SHA-256 校验文件](https://github.com/maxco1919/XM-MUSIC/releases/latest/download/XMPlus-Music-1.3.3-arm64-v8a.apk.sha256)

SHA-256：

```text
d840acbfd42772e7868d0726830f4b7547e4f83b82c7d559ae410de8f6ea56a8
```

校验方式：

```powershell
Get-FileHash .\XMPlus-Music-1.3.2-arm64-v8a.apk -Algorithm SHA256
```

```sh
sha256sum XMPlus-Music-1.3.2-arm64-v8a.apk
```

### 安装说明

1. 适用于 Android 8.0（API 26）及以上、`arm64-v8a` 设备；本包不包含 32 位或 x86_64 原生库。
2. 允许浏览器或文件管理器「安装未知应用」后，打开 APK 安装。
3. 也可使用 ADB：`adb install -r XMPlus-Music-1.3.2-arm64-v8a.apk`。
4. 本 APK 使用本项目自行生成的发布签名，**不是官方 XMPlus 签名**。如果设备上已安装官方版或其他签名的 XMPlus，需要先卸载；卸载会清除应用数据，请先备份。
5. 安装包没有上架应用商店；请只从本仓库 Releases 下载，并核对上面的 SHA-256。

## 使用方式

1. 打开应用，在底部或侧边导航进入「音乐」。
2. 直接查看 B 站热门，或输入关键词搜索；用来源筛选切换「全部 / B 站 / 网易云 / QQ 音乐」。
3. 点击歌曲开始播放；B 站结果可打开视频详情，选择分 P 后开始播放，分 P 会进入播放队列。
4. 在音乐页查看「我的收藏」和「最近播放」；播放器内可切换收藏，并使用倍速、音量、定时关闭和系统媒体控制。

> 搜索与播放依赖各平台的匿名公开接口，不需要登录网易云或 QQ 音乐账号；账号登录、歌单同步与会员权益不在此版本范围内。

## 功能边界与已知限制

- **范围**：只移植了 bili-fm / Listen1 的核心搜索与取流能力，不是两个项目的完整替代品。
- **未移植**：bili-fm 的 Go 原生音频引擎、EQ、歌词/弹幕、视频弹窗、SponsorBlock 等；Listen1 已停止服务的虾米、豆瓣来源。
- **账号与歌单**：不支持网易云音乐或 QQ 音乐账号登录、云盘、歌单同步和会员下载。
- **受限内容**：付费、会员、版权受限、地区受限或已下架的音频无法播放；程序不会绕过平台的访问控制，只会给出错误提示。
- **接口稳定性**：B 站、网易云音乐、QQ 音乐和喜马拉雅接口均可能调整或限制匿名访问，相关功能可能失效；需要随上游变化维护。
- **离线下载**：原有下载/缓存能力主要服务于喜马拉雅内容；外部音乐以在线播放为主，本版本不承诺离线下载。
- **平台**：当前只提供 Android `arm64-v8a` 构建。上游工程包含其他平台代码，但本仓库的发布包不包含它们，也未做发布验证。
- **测试范围**：当前发布包已通过构建与界面/静态检查，没有连接真机做安装测试。实际设备上的系统兼容性、后台播放和厂商 ROM 行为请以实测为准。

## 从源码构建

### 环境要求

- Flutter `3.47.9`（Dart `>=3.13.7`）
- JDK 17 或更高版本
- Android SDK Platform 36（`compileSdk` 与 `targetSdk` 均为 36，`minSdk` 为 26）
- Android NDK `28.2.13676358`
- 构建 arm64 原生媒体组件需要 Linux x86_64 环境（WSL、Linux 或 CI）；Windows 原生环境不能直接运行该脚本。

### 1. 获取代码并安装依赖

```sh
git clone https://github.com/maxco1919/XM-MUSIC.git
cd XM-MUSIC
flutter pub get --enforce-lockfile
```

请使用仓库内的 `pubspec.lock` 锁定依赖版本，不要随意升级。

### 2. 准备原生媒体组件

`android/app/src/main/jniLibs/` 中的 FFmpeg/FFprobe 可执行文件不随源码提交，需要先生成，或从同版本 XMPlus 官方 arm64 发布包中取得并放入对应 ABI 目录。

Linux x86_64 下运行（仅构建 arm64 示例）：

```sh
export ANDROID_HOME=/path/to/android-sdk
export ANDROID_NDK_HOME="$ANDROID_HOME/ndk/28.2.13676358"
bash tool/build_android_media.sh arm64-v8a
```

脚本会按 `tool/media_sources.json` 中的锁定版本构建 FFmpeg 9.0.2 与 LAME 3.100，输出 `libxmplus_ffmpeg.so` 和 `libxmplus_ffprobe.so`。若使用 WSL，请把 Android SDK 放在 WSL 可访问的路径并设置好环境变量。

如果暂时无法在本地编译，可将同版本官方包中的 `libxmplus_ffmpeg.so`、`libxmplus_ffprobe.so` 放入 `android/app/src/main/jniLibs/arm64-v8a/`。这些文件被 `.gitignore` 排除，不应提交到 Git；发布时请保留其来源与许可证说明。

### 3. 配置发布签名

Release 构建必须提供以下环境变量，不会回退到 debug 签名：

```sh
export ANDROID_KEYSTORE_PATH=/path/to/your-release.jks
export ANDROID_KEYSTORE_PASSWORD=your-keystore-password
export ANDROID_KEY_ALIAS=your-key-alias
export ANDROID_KEY_PASSWORD=your-key-password
```

请妥善保管自己的 keystore 与密码，不要提交到仓库或公开发布。

### 4. 构建 APK

```sh
flutter build apk --release --split-per-abi --target-platform android-arm64 --no-pub
```

输出位于 `build/app/outputs/flutter-apk/app-arm64-v8a-release.apk`。本仓库的发布包由该输出重命名而来，并附带 SHA-256 校验文件。

## 项目结构

与本次音乐功能相关的核心文件：

- `lib/pages/music_hub_page.dart`：音乐中心界面、搜索、来源筛选和视频详情。
- `lib/services/music_source_service.dart`：B 站、网易云音乐、QQ 音乐的搜索与取流。
- `lib/models/music_models.dart`：外部音乐与来源模型。
- `lib/services/music_library.dart`：本地收藏与最近播放。
- `lib/services/remote_audio_proxy.dart`：本机回环 Range 代理。
- `lib/models/xmly_models.dart`：`Track` 的外部来源扩展。
- `lib/services/player_service.dart`：统一播放与队列。
- `lib/pages/player_panel.dart`：外部音乐的播放器界面适配。
- `lib/pages/shell_page.dart`：导航入口与自适应布局。
- `licenses/music/`：bili-fm 与 Listen1 的许可证文本。

## 许可

本项目整体按 [AGPL-3.0-or-later](LICENSE) 发布。第三方组件保留各自许可与版权声明，详见 [NOTICE](NOTICE) 和 `licenses/`：

- 上游 [XMPlus](https://github.com/teikengstudio/XMPlus) 及其衍生组件：AGPL-3.0-or-later。
- [bili-fm](https://github.com/vst93/bili-fm)：Apache-2.0，见 [LICENSE-bili-fm.txt](licenses/music/LICENSE-bili-fm.txt)。
- [Listen1](https://github.com/listen1/listen1)：MIT，见 [LICENSE-listen1.txt](licenses/music/LICENSE-listen1.txt)。

再分发或修改时请保留版权、许可文本和源码获取方式。AGPL 的网络服务条款同样适用。

## 免责声明

- 本项目仅用于学习、研究与个人使用，不提供任何内容托管或下载服务。
- 所有内容均来自第三方平台，版权归原平台及权利人所有；请遵守平台条款、版权和当地法律。
- 本项目不会绕过付费、会员、DRM、地区限制或其他访问控制；受限内容无法播放属于预期行为。
- 本项目与喜马拉雅、哔哩哔哩、网易云音乐、QQ 音乐均无隶属、合作或背书关系。

## 致谢

- [XMPlus](https://github.com/teikengstudio/XMPlus)：基础应用与喜马拉雅能力。
- [bili-fm](https://github.com/vst93/bili-fm)：B 站音乐来源与取流思路。
- [Listen1](https://github.com/listen1/listen1)：网易云音乐、QQ 音乐来源与取流思路。
- [PiliPlus](https://github.com/bggRGjQaUbCoE/PiliPlus)：界面与 Windows runner 参考。
- [Flutter](https://flutter.dev/)、[media_kit](https://github.com/media-kit/media-kit)、[Dio](https://pub.dev/packages/dio)、[FFmpeg](https://ffmpeg.org/)。

## 反馈

本项目不是上游官方发行版。与本仓库修改相关的问题请提交到 [本仓库 Issues](https://github.com/maxco1919/XM-MUSIC/issues)，反馈时请说明设备型号、Android 版本和 APK 版本，并尽量附上经过脱敏的日志。
