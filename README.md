# StormPlayer

一套 Dart 代码（Flutter + media_kit / libmpv）实现的**纯本地跨端播放器**，覆盖 Android 与 Windows / macOS / Linux 桌面端。向早年 "打开就能播、什么格式都能播" 的本地播放体验致敬；界面、图标、LOGO 均为原创，与原暴风影音软件无任何代码或素材复用，也无任何关联（见[免责声明](#免责声明)）。

当前版本：**v2.0.2** · [MIT License](LICENSE) · [完整免责声明 DISCLAIMER.md](DISCLAIMER.md)

## 下载

所有安装包发布在 [GitHub Releases](https://github.com/looomix/StormPlayer/releases/latest)：

| 平台 | 文件 | 说明 |
| --- | --- | --- |
| Android 7.0+ | `StormPlayer-<版本>-android-arm64-v8a.apk` | 现代手机（64 位，推荐） |
| Android 7.0+ | `StormPlayer-<版本>-android-armeabi-v7a.apk` | 老旧 32 位手机 |
| Android 7.0+ | `StormPlayer-<版本>-android-x86_64.apk` | 模拟器 / x86 设备 |
| Android 7.0+ | `StormPlayer-<版本>-android-universal.apk` | 通用包（全 ABI，体积较大） |
| Windows 10/11 x64 | `StormPlayer-<版本>-windows-x64-portable.zip` | 解压后运行 `stormplayer.exe`，免安装 |
| macOS 11+ | `StormPlayer-<版本>-macos.zip` | 解压得到 `.app`（未公证，需右键 → 打开） |
| Linux x64 | `StormPlayer-<版本>-linux-x64.tar.gz` | 需系统已安装 `libmpv`（如 `mpv` / `libmpv2`） |

> Release 安装包由 GitHub Actions 自动构建（`.github/workflows/build.yml`）。APK 未配置正式签名时使用 Flutter 模板 debug 签名，仅便于侧载体验；正式分发请配置 `android/key.properties` 或仓库 Secrets。各包 SHA-256 见 Release 说明。

## 核心功能

- **格式全**：MP4 / MKV / AVI / WMV / FLV / MOV / RMVB / RM / TS / M2TS / WEBM / VOB / MPG / 3GP；MP3 / FLAC / APE / AAC / M4A / WAV / WMA / OGG / OPUS / AC3 / DTS 等（libmpv / FFmpeg）
- **解码**：硬件解码可选策略，硬解失败自动回退软解；解码失败自动跳过；支持 `content://`（SAF）文件
- **系统集成**：Android「打开方式 / 文件关联」、画中画（8.0+，12+ 自动进入）、音频焦点（来电自动暂停恢复）、播放常亮；桌面无边框自绘标题栏、窗口位置 / 尺寸记忆、迷你模式、拖拽打开、命令行参数打开、自动隐藏鼠标；macOS / Linux 随包提供文件关联声明
- **播放**：0.25x–4.0x 倍速 + 音调修正、AB 循环、章节跳转与书签、画面比例 / 旋转 / 方向锁定、截图
- **音频**：音频延迟、6 组均衡器预设、响度归一化、多声道下混、音轨切换、按文件记忆音轨 / 字幕与首选语言
- **字幕**：同名字幕自动匹配、编码自动探测（UTF-8/16、GB18030、Big5、Shift_JIS）与手动指定、字号 / 位置 / 描边 / 字体 / 粗体 / 颜色 / 延迟、内嵌 ASS 样式保留开关、双语双字幕、LRC 歌词侧载与浮层；支持导入 `mpv.conf` 安全白名单项
- **画质**：亮度 / 对比度 / 饱和度 / 伽马 / 色相 / 锐化 / 反交错与 4 套预设、HDR 色调映射、GLSL 着色器预设、帧同步补帧
- **媒体库与播放列表**：文件夹扫描（后台 isolate）、搜索、排序、拖拽排序、去重、清理失效、M3U / M3U8 导入导出、随机播放
- **统计与主题**：播放次数 / 时长统计与本地诊断导出；三套内置皮肤 + 自定义主题 JSON 导入导出
- **隐私**：Android 主清单**不申请 `INTERNET` 权限**，无广告、无弹窗、无在线资源、无自动更新

## 平台支持与验证

| 平台 | 最低版本 | 构建方式 | 验证状态 |
| --- | --- | --- | --- |
| Android | 7.0（API 24） | CI（`ubuntu-latest` + Android SDK） | ✅ 真机实测通过（Redmi / HyperOS 4.0.5 / Android 17 / arm64-v8a）：启动、系统「打开方式」播放、SAF 选文件、播放列表与续播恢复、进度跳转、画中画自动进入；CI 产出 4 个 APK；合并清单无 `INTERNET` 权限 |
| Windows | 10 x64 | CI（`windows-latest`） | ✅ CI 构建产出 portable zip；本地启动冒烟通过 |
| macOS | 11+ | CI（`macos-latest`） | ✅ CI 构建产出 zip |
| Linux | x64（GTK3） | 本地 / CI | ✅ 本地 Release 构建通过并完成无头冒烟启动；CI 构建产出 tar.gz；纯无头环境无 GPU，界面绘制需实体桌面验证 |

代码质量门禁：`flutter analyze` 0 issues；`flutter test` 72 个用例全部通过；行覆盖率 84.3%（`flutter test --coverage` + `bash tool/check_coverage.sh 75` 门禁）。真机 / 实体桌面环境表现请以实际运行反馈为准，如遇问题请提 Issue。

> **v2.0.2 真机修复**：启动白屏（`runApp` 前等待 `VideoController` 首帧导致的死锁）、Android 15+ edge-to-edge 状态栏遮挡、`content://` 播放列表持久化与文件标题（不再写入进程内 `fd://` 描述符）、Android 13+ 媒体读取运行时权限申请（首次启动会请求「音乐和音频 / 照片和视频」读取权限，仅用于播放本地媒体与恢复播放列表；也可改用系统文件选择器添加文件，无需该权限）。

## 从源码构建

需要 Flutter 3.50+（本项目在 3.50.3 / Dart 3.14.3 下验证）。

```bash
flutter pub get

# 运行
flutter run -d windows | macos | linux | <android设备>

# 打包
flutter build apk --release --split-per-abi    # 按 ABI 拆分 APK
flutter build apk --release                    # 通用 APK
flutter build windows --release                # build/windows/x64/runner/Release/
flutter build macos --release
flutter build linux --release
```

- Windows 需 VS 2022「使用 C++ 的桌面开发」；Linux 需 `clang cmake ninja-build pkg-config libgtk-3-dev liblzma-dev libmpv-dev`；macOS 需 Xcode。
- Android 正式签名：在 `android/key.properties` 中配置 `storeFile / storePassword / keyAlias / keyPassword`，或配置 GitHub Secrets `ANDROID_KEYSTORE_BASE64 / STORE_PASSWORD / KEY_ALIAS / KEY_PASSWORD`，构建会自动启用。
- 推送 `v*` 标签会触发 CI 构建并把 Android / Windows / macOS / Linux 产物上传到对应 GitHub Release。

## 项目结构

```
lib/
├── main.dart                 # 入口：media_kit / 存储 / 音频焦点 / 窗口 / 外部打开
├── core/
│   ├── player_controller.dart  # 播放内核封装与全部业务状态（唯一 ChangeNotifier）
│   ├── models.dart             # 设置、预设、书签、统计、轨道记忆、窗口状态
│   ├── storage.dart            # SharedPreferences 版本化 JSON 持久化（schema v2）
│   ├── media_formats.dart      # 音视频 / 字幕扩展名
│   ├── media_scanner.dart      # 文件夹扫描与媒体筛选排序
│   ├── subtitle_finder.dart / subtitle_encoding.dart / subtitle_style.dart / lrc.dart
│   ├── m3u.dart / chapters.dart / eq.dart / mpv_conf.dart
│   ├── theme.dart              # 三套皮肤 + 自定义主题
│   ├── window_service.dart / playback_service.dart / pip_service.dart / intent_service.dart / device_picker.dart
│   └── legal.dart / format.dart
└── ui/
    ├── app_shell.dart          # 外壳：标题栏 / 导航 / 拖拽 / 迷你模式
    ├── player_page.dart        # 播放页：渲染 + 控制层 + 手势 + 快捷键 + 歌词 / 统计
    ├── tabs/                   # 首页播放列表 / 媒体库 / 设置
    └── widgets/                # LOGO / 轨道面板 / 画面音频字幕面板
test/                         # core / media_formats / features / mpv_conf / subtitle_style / robustness / widget（72 用例）
tool/check_coverage.sh        # 行覆盖率门禁脚本
.github/workflows/build.yml   # 质量门禁（analyze/test/覆盖率/许可证）+ 四端构建 + Release
.github/dependabot.yml        # 依赖与 Actions 月度更新检查
THIRD_PARTY_NOTICES.md        # 第三方依赖许可证清单
```

## 快捷键与手势

| 输入 | 功能 |
| --- | --- |
| `空格` / `K` | 播放 / 暂停 |
| `←` / `→` | 快退 / 快进 10 秒 |
| `↑` / `↓` | 音量 ±5 |
| `M` / `F` / `S` | 静音 / 全屏 / 截图 |
| `[` / `]` | 字幕延迟 ∓100ms |
| `L` / `I` / `R` / `B` | 歌词开关 / 统计 OSD / 旋转 90° / 添加书签 |
| `Esc` | 退出全屏或返回 |
| 触屏单击 / 双击中间 | 显隐控制栏 / 播放暂停 |
| 触屏双击左 / 右侧 | 快退 / 快进 10 秒 |
| 触屏长按 | 2.0x 倍速（松手恢复） |
| 触屏横向拖动 / 左右半屏竖拖 | 快进快退 / 亮度与音量 |

## 已知限制

- 进度条与媒体库暂无视频缩略图（图标占位）
- 尚未接入 MediaSession 通知栏 / 锁屏控制、桌面系统托盘与全局媒体键、Android TV 遥控器专属焦点
- 桌面端尚未实现「单实例」：重复启动会打开新窗口；文件关联声明可让系统用 StormPlayer 打开媒体，但已运行实例不会接收新文件
- 界面文案以中文为主，中英语言偏好已持久化但未做完整 i18n
- 数据层为 SharedPreferences 版本化 JSON（带上限裁剪），未迁移到 SQLite；超大媒体库场景下查询能力有限
- Android 11+ 受分区存储限制，媒体库的「文件夹扫描」可能读不到任意目录，建议通过系统文件选择器或「打开方式」添加媒体
- `player_controller.dart` 与 `player_page.dart` 仍为较大单文件，后续可按职责继续拆分
- 版本号显示与说明以 `pubspec.yaml` 为准；iOS 未生成工程

## 致谢

[Flutter](https://flutter.dev) · [media_kit](https://github.com/media-kit/media-kit) · [libmpv / mpv](https://mpv.io) · [FFmpeg](https://ffmpeg.org)，以及 `file_picker`、`window_manager`、`desktop_drop`、`screen_brightness`、`shared_preferences`、`path_provider`、`audio_session`、`wakelock_plus` 等开源项目。

## 免责声明

**中文摘要**：StormPlayer 为独立开发的本地媒体播放器，与暴风集团、暴风影音及其权利人无任何隶属、授权或合作关系，未复制或使用原软件的任何代码、皮肤、图标、LOGO、字体、文案等受保护材料，LOGO 与界面为原创设计。本软件不提供、不内置、不引导获取任何音视频内容，用户应确保所播放媒体来源合法并自行承担相应责任。本软件按「现状」（AS IS）提供，不附带任何明示或暗示担保，开发者与贡献者不对使用或无法使用本软件造成的任何直接或间接损失负责。第三方开源组件遵循各自许可（MIT / BSD / LGPL / GPL 等）。如权利人认为内容侵权，请通过 Issues 联系，我们将依法及时处理。

**English Summary**: StormPlayer is an independently developed local media player and is not affiliated with, authorized by, sponsored by, or endorsed by Baofeng Group Co., Ltd., Baofeng Player, or any of their rights holders. It does not copy or use any code, skins, icons, logos, fonts, or text of the original software; the logo and UI are original designs. The Software does not provide, embed, or facilitate access to any audio-visual content; users are solely responsible for ensuring the lawfulness of the media they play and for complying with applicable laws. THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, AND THE DEVELOPERS AND CONTRIBUTORS SHALL NOT BE LIABLE FOR ANY DIRECT, INDIRECT, INCIDENTAL, OR CONSEQUENTIAL DAMAGES ARISING FROM ITS USE. Third-party open-source components remain under their respective licenses (MIT / BSD / LGPL / GPL). Rights holders may contact us via the repository Issues channel, and we will respond promptly in accordance with applicable law.

完整版本（含逐条条款）见 [DISCLAIMER.md](DISCLAIMER.md) 与软件内「关于 → 法律声明」。

## License

[MIT](LICENSE) © 2026 StormPlayer contributors