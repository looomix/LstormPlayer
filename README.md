# StormPlayer

> 纯粹 · 本地 · 全格式 —— 一套 Dart 代码覆盖 Android 与桌面端（Windows / macOS / Linux）的跨端本地媒体播放器。

StormPlayer 是一个独立的开源本地播放器项目：用 **Flutter** 编写界面与业务，用 **media_kit（libmpv / FFmpeg）** 提供解码与渲染内核。它向早年"打开就能播、什么格式都能播"的本地播放体验致敬，但**不包含原暴风影音软件的任何代码、皮肤、图标或 LOGO**，界面与品牌标识均为原创设计（详见文末[法律与免责声明](#法律与免责声明)）。本项目与暴风集团、暴风影音原权利人**无任何关联**。

<p align="center"><img src="assets/logo.png" width="120" alt="StormPlayer logo"/></p>

## 功能特性

### 播放内核
- 全格式本地播放：MP4 / MKV / AVI / WMV / FLV / MOV / RMVB / RM / TS / M2TS / WEBM / VOB / MPG / 3GP；MP3 / FLAC / APE / AAC / M4A / WAV / WMA / OGG / OPUS / AC3 / DTS 等（由 libmpv / FFmpeg 提供）
- 硬件解码默认开启（Windows: D3D11VA / NVDEC，Android: MediaCodec）
- 多音轨切换、内嵌字幕 / 外挂字幕（SRT / ASS / SSA / SUB / IDX / SUP / SMI / VTT）
- 倍速播放 0.5x–2.0x、顺序 / 列表循环 / 单曲循环、截图（PNG，保存至 `~/Pictures/storm_*.png`）
- 播放列表单一数据源（mpv Playlist），随时增删、跳转，退出自动保存、下次启动恢复（暂停态）

### P1 · 播放体验
- **续播记忆**：播放中每 5 秒记录位置，再次打开同一文件自动回到上次位置并提示；看到接近结尾自动清除
- **同名字幕自动匹配**：自动查找同目录下同名 `SRT/ASS/SSA/VTT/SMI`，支持 `movie.zh.srt`、`movie_chs.ass`、`movie.zh-CN.srt` 等语言/双语后缀，中文与双语优先、同分时 ASS 优先
- **字幕调节**：字号 14–44、距底部 24–260、延迟 −10s～+10s，播放中实时生效（`sub-delay`）
- **移动端手势**：单击显隐控制栏、双击播放/暂停、长按 2.0x 倍速、横向拖动快进/快退（整屏 ≈ 120s）、左半屏竖拖调亮度、右半屏竖拖调音量，带居中 HUD 提示
- **画中画（Android）**：播放页按钮主动进入 PiP；播放中按 Home 键自动进入小窗（Android 8.0+）
- 后台音频继续播放（返回首页或切后台不打断）

### P2 · 桌面端完整化
- 自绘无边框标题栏：拖动、双击最大化、置顶、迷你模式（420×140 小窗置顶）、最小化、最大化、关闭
- 文件 / 文件夹 / 字幕**拖拽打开**（`desktop_drop`），带拖拽落点提示层
- 键盘快捷键：`空格/K` 播放暂停 · `←/→` ±10s · `↑/↓` 音量 ±5 · `M` 静音 · `F` 全屏 · `S` 截图 · `[ / ]` 字幕延迟 ∓100ms · `Esc` 退出全屏/返回
- 播放列表、音量、倍速、循环模式、皮肤、画质参数全部持久化，下次启动自动恢复
- 鼠标悬停显示控制栏，播放中 3 秒自动隐藏

### P3 · 媒体库与皮肤
- 媒体库：添加本地文件夹（递归深度 ≤6、单目录上限 2000 个文件）、收藏、最近播放、续播进度提示、一键刷新/移除
- 三套皮肤（设置页实时切换）：
  - **经典蓝**：深蓝夜幕 + 电光青，经典播放器气质
  - **暗夜黑**：中性深灰，专注观影
  - **十周年银**：银白拉丝质感，明亮清爽

### P4 · 画质增强与片段循环
- 画质预设：标准 / 鲜艳 / 影院 / 锐利 + 自定义
- 精细调节：亮度、对比度、饱和度、伽马（−50～+50）、锐化（0～1.00）、反交错
- **AB 片段循环**：任意设置 A 点 / B 点循环播放片段
- 以上参数均实时写入 libmpv 渲染管线（`brightness/contrast/saturation/gamma/sharpen/deinterlace/ab-loop-a/b`），并随设置持久化

### 不包含 / 后续路线
- DLNA / 投屏推送、视频转码 / 片段导出：与"纯本地播放器"的定位不符且会显著增加体积与许可复杂度，**v1.0 不包含**
- iOS 工程目录未生成（可在 macOS 上 `flutter create --platforms=ios .` 补充）
- 在线资源、广告、弹窗、捆绑、P2P、自动更新：**永不加入**（这也是本项目存在的原因）

## 平台支持与验证状态

| 平台 | 工程目录 | 本仓库验证情况 |
| --- | --- | --- |
| Android | `android/` | ✅ `flutter build apk --release` 构建成功（安装包见 `dist/`，发布说明见 Releases） |
| Windows | `windows/` | ⚠️ 代码通过 `flutter analyze`；本机无 Visual Studio C++ 工具链，未在本机构建 |
| macOS | `macos/` | ⚠️ 同上（需在 macOS + Xcode 上构建） |
| Linux | `linux/` | ⚠️ 同上（需在 Linux 上安装 clang / cmake / ninja / GTK3 开发包后构建） |
| iOS | — | 未生成 |

其他已验证项：
- `flutter analyze`：**0 issues**
- `flutter test`：**18 个用例全部通过**（媒体格式识别、时间/倍速格式化、设置序列化与夹紧、字幕匹配、存储层读写与损坏容错）

## 快速开始

环境要求：Flutter 3.24+（本项目在 Flutter 3.50.3 / Dart 3.14.3 下验证）、对应的平台工具链。

```bash
flutter pub get

# 运行
flutter run -d windows     # Windows 桌面
flutter run -d macos       # macOS
flutter run -d linux       # Linux
flutter run -d <android设备> # Android

# 打包
flutter build apk --release      # Android → build/app/outputs/flutter-apk/app-release.apk
flutter build windows --release  # Windows → build/windows/x64/runner/Release/
flutter build macos --release    # macOS
flutter build linux --release    # Linux
```

> 桌面端依赖插件 `window_manager` / `desktop_drop` / `screen_brightness`，代码中已按平台做保护判断（`isDesktopPlatform`），移动端不会调用桌面专属 API。
> Windows 构建需要安装 Visual Studio 2022 的"使用 C++ 的桌面开发"工作负载；Linux 需要 `clang cmake ninja-build pkg-config libgtk-3-dev`。

### Android 安装包
- 仓库 [`dist/StormPlayer-v1.0.0-android.apk`](dist/StormPlayer-v1.0.0-android.apk) 提供通用架构安装包（87.4 MB，含 arm64-v8a / armeabi-v7a / x86_64，release 构建，使用 Flutter 模板默认的 debug 签名，仅供侧载测试；正式分发请自行配置签名 `android/key.properties`）
- SHA-256：`86A9DAC648898AF33D1D0BE6FED15C6EE0A1F0F6BCF7B9E2818E4EBEE58B554B`
- 权限：`INTERNET`（media_kit 初始化）、`WAKE_LOCK`、`READ_MEDIA_VIDEO`、`READ_MEDIA_AUDIO`、`READ_EXTERNAL_STORAGE`（Android ≤12）
- 画中画：`MainActivity.kt` 通过 `MethodChannel("stormplayer/pip")` 暴露 `enterPip` 与 `setAutoPip`

### 桌面端说明
- 窗口使用 `TitleBarStyle.hidden` 无边框样式，由应用自绘标题栏；
- 迷你模式会记住进入前的窗口尺寸与位置，退出后恢复；
- 桌面端构建时 `android/` 等目录不会参与，无需额外配置。

## 项目结构

```
stormplayer/
├── lib/
│   ├── main.dart                    # 入口：初始化 media_kit / 存储 / 窗口 / 播放器
│   ├── core/
│   │   ├── format.dart              # 时间 / 倍速 / 带符号秒数格式化
│   │   ├── legal.dart               # 中英双语免责声明文本（App 内与 README 同源）
│   │   ├── media_formats.dart       # 视频 / 音频 / 字幕扩展名注册表
│   │   ├── media_scanner.dart       # 文件夹递归扫描（限深 / 限量 / 跳过隐藏项）
│   │   ├── models.dart              # ResumeEntry / AppSettings / 画质预设 / 皮肤 ID
│   │   ├── pip_service.dart         # Android 画中画 MethodChannel 封装
│   │   ├── player_controller.dart   # 播放内核封装 + 续播 / 字幕 / 画质 / AB 循环 / 媒体库状态
│   │   ├── storage.dart             # SharedPreferences JSON 持久化（含损坏容错）
│   │   ├── subtitle_finder.dart     # 同名字幕匹配算法（纯函数 + 文件查找）
│   │   ├── theme.dart               # 三套皮肤 StormPalette（ThemeExtension）与 ThemeData
│   │   └── window_service.dart      # 桌面窗口能力（置顶 / 迷你 / 全屏 / 无边框拖动）
│   └── ui/
│       ├── app_shell.dart           # 外壳：标题栏 / 侧边导航 / 底部导航 / 拖拽层 / 迷你模式
│       ├── player_page.dart         # 播放页：渲染 + 控制层 + 手势 + 快捷键 + 弹窗
│       ├── tabs/
│       │   ├── player_home_tab.dart # 播放标签：欢迎页 / 继续播放 / 播放列表
│       │   ├── library_tab.dart     # 媒体库：收藏 / 最近 / 文件夹聚合
│       │   └── settings_tab.dart    # 设置：播放 / 字幕 / 画质增强 / 皮肤 / 关于
│       └── widgets/
│           ├── storm_logo.dart      # 原创矢量 LOGO（与 assets/logo.png 同源）
│           ├── track_sheet.dart     # 音轨 / 字幕轨道面板
│           └── video_settings_sheet.dart # 播放页内画面与字幕快捷面板
├── assets/logo.png                  # 原创 ICON（1024×1024）
├── dist/StormPlayer-v1.0.0-android.apk # 已构建的 Android 通用安装包（87.4 MB）
├── android/ windows/ macos/ linux/  # 各平台工程（flutter create 生成并二次定制）
├── test/                            # 单元测试
├── DISCLAIMER.md                    # 中英双语法律免责声明（正式版）
├── LICENSE                          # MIT
└── pubspec.yaml
```

## 快捷键与手势速查

| 场景 | 操作 | 功能 |
| --- | --- | --- |
| 桌面 | `空格` / `K` | 播放 / 暂停 |
| 桌面 | `←` / `→` | 快退 / 快进 10 秒 |
| 桌面 | `↑` / `↓` | 音量 ±5 |
| 桌面 | `M` / `F` / `S` | 静音 / 全屏 / 截图 |
| 桌面 | `[` / `]` | 字幕延迟 ∓100ms |
| 桌面 | `Esc` | 退出全屏，或返回上一页 |
| 触屏 | 单击 / 双击 | 显隐控制栏 / 播放暂停 |
| 触屏 | 长按 | 2.0x 倍速（松手恢复） |
| 触屏 | 横向拖动 | 快进 / 快退（整屏 ≈ 120 秒） |
| 触屏 | 左半屏竖拖 / 右半屏竖拖 | 亮度 / 音量 |

## 架构约定
- 全 App 仅一个 `PlayerController`（`ChangeNotifier`），首页、媒体库、设置页、播放页与迷你模式共享同一实例与同一 `VideoController`。
- 播放列表唯一数据源为 `player.state.playlist`，不维护第二份列表。
- 所有持久化数据（设置、续播、播放列表、最近播放、收藏、媒体库文件夹）均通过 `AppStorage` 以 JSON 存于 `SharedPreferences`；读取时任何损坏数据都会安全回退到默认值。
- 画质 / 字幕延迟等 mpv 属性通过 `NativePlayer.setProperty` 写入，非原生平台（Web）自动跳过。
- 平台差异全部通过 `isDesktopPlatform` / `isMobilePlatform` / `PipService.isSupported` 守护，不支持的 API 不会被调用。

## 常见问题

**Q：为什么 Windows 上没有现成 exe？**
A：本仓库的自动化验证机缺少 Visual Studio C++ 工具链，因此未能产出 Windows 安装包；在装有 VS 2022 C++ 工作负载的机器上执行 `flutter build windows --release` 即可得到可运行目录（`build/windows/x64/runner/Release/stormplayer.exe` 及依赖 DLL）。

**Q：可以播放网络串流或在线资源吗？**
A：本项目的定位是纯本地播放器，不内置任何在线资源入口；mpv 内核本身支持的能力不在界面中暴露。

**Q：为什么 Release APK 用 debug 签名？**
A：为了便于直接侧载体验。正式发布请在 `android/key.properties` 配置自己的 keystore，并在 `android/app/build.gradle.kts` 中接入 release signingConfig。

**Q：字幕没有自动加载？**
A：请确认字幕与视频在同一目录且文件名相同（或仅多出语言后缀），并在"设置 → 播放 → 自动加载同名字幕"中确认开关已开启；也可在播放页点击字幕按钮手动加载。

## 法律与免责声明

使用、复制、分发或修改本软件即表示您已阅读并同意以下声明。完整版本另见 [`DISCLAIMER.md`](DISCLAIMER.md)。本项目以 [MIT License](LICENSE) 开源；以下声明不限制或替代 MIT 许可下的权利，而是在此基础上的合规告知。

### 中文免责声明

一、**独立性与非关联声明**：StormPlayer（以下简称"本软件"）是一款独立开发的本地媒体播放器，由开源社区项目独立维护。本软件与暴风集团股份有限公司、暴风影音（Baofeng）及其关联公司、继承人或任何原软件的权利人之间不存在任何隶属、合作、授权、赞助或认可关系。"暴风影音"等名称、商标、标识及原软件的界面设计、皮肤、图标、程序代码等知识产权均归其各自权利人所有。

二、**不包含原软件的任何受保护内容**：本软件未复制、反编译、反汇编或以其他方式使用原暴风影音软件的任何程序代码、皮肤文件、图标、LOGO、图片、字体、文案或其他受著作权、商标权保护的材料。本软件的界面布局与配色仅作为一般意义上的"深色媒体播放器"风格参考，图标与标识为独立原创设计，与任何第三方商标不构成相同或近似混淆。

三、**合法使用义务**：本软件仅提供本地媒体文件的解码与播放功能，不提供、不内置、不引导获取任何音视频内容。用户应确保其播放的媒体文件来源合法，并遵守所在国家或地区的法律法规。因用户使用本软件播放侵权、违法或未经授权的内容所产生的一切法律责任，由用户自行承担。

四、**免责条款**：本软件按"现状"（AS IS）提供，不附带任何明示或暗示的担保，包括但不限于适销性、特定用途适用性、不侵权及无错误的担保。在适用法律允许的最大范围内，开发者、贡献者及分发者不对因使用或无法使用本软件而产生的任何直接、间接、附带、特殊、惩罚性或后果性损害（包括但不限于数据丢失、设备损坏、利润损失、商誉损失）承担责任。

五、**第三方组件**：本软件基于 Flutter、media_kit、libmpv、FFmpeg 等开源组件构建，各组件版权归其各自作者所有，并遵循各自的开源许可协议（如 MIT、BSD、LGPL、GPL）。本软件不改变上述组件原有的许可条款；分发或再分发本软件时，应同时遵守相关开源许可协议。

六、**知识产权投诉**：如权利人认为本软件的某部分内容侵犯其合法权益，请通过项目仓库的 Issues 渠道联系，我们将依法及时处理。

### English Disclaimer

1. **Independence and Non-Affiliation**: StormPlayer (the "Software") is an independently developed local media player maintained as an open-source project. The Software has no affiliation, partnership, authorization, sponsorship, or endorsement relationship with Baofeng Group Co., Ltd., Baofeng Player, or any of their affiliates, successors, or rights holders. All names, trademarks, logos, skins, icons, program code, and other intellectual property of the original software belong to their respective owners.

2. **No Protected Material of the Original Software**: The Software does not copy, decompile, disassemble, or otherwise use any program code, skin files, icons, logos, images, fonts, or text of the original Baofeng software. The user interface layout and color scheme are merely a generic reference to the "dark media player" style; the icon and brand mark are independently and originally designed and are not identical or confusingly similar to any third-party trademark.

3. **Lawful Use**: The Software only provides decoding and playback of local media files. It does not provide, embed, or facilitate access to any audio-visual content. Users must ensure that the media they play is obtained lawfully and comply with all applicable laws and regulations. Users bear sole responsibility for any legal consequences arising from playing infringing, illegal, or unauthorized content.

4. **Limitation of Liability**: THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE, NON-INFRINGEMENT, AND ERROR-FREE OPERATION. TO THE MAXIMUM EXTENT PERMITTED BY APPLICABLE LAW, THE DEVELOPERS, CONTRIBUTORS, AND DISTRIBUTORS SHALL NOT BE LIABLE FOR ANY DIRECT, INDIRECT, INCIDENTAL, SPECIAL, PUNITIVE, OR CONSEQUENTIAL DAMAGES (INCLUDING BUT NOT LIMITED TO DATA LOSS, DEVICE DAMAGE, LOSS OF PROFITS, OR LOSS OF GOODWILL) ARISING OUT OF OR IN CONNECTION WITH THE USE OR INABILITY TO USE THE SOFTWARE.

5. **Third-Party Components**: The Software is built on open-source components including Flutter, media_kit, libmpv, and FFmpeg. All rights in such components belong to their respective authors and are governed by their respective open-source licenses (e.g., MIT, BSD, LGPL, GPL). This Software does not alter those license terms; redistribution of the Software must comply with the applicable open-source licenses.

6. **Intellectual Property Complaints**: If any rights holder believes that any part of the Software infringes their lawful rights, please contact us through the project repository's Issues channel, and we will handle the matter promptly in accordance with applicable law.

## 致谢

- [Flutter](https://flutter.dev) · [media_kit](https://github.com/media-kit/media-kit) · [libmpv / mpv](https://mpv.io) · [FFmpeg](https://ffmpeg.org)
- 以及 `file_picker`、`window_manager`、`desktop_drop`、`screen_brightness`、`shared_preferences`、`path_provider`、`flutter_launcher_icons` 等开源项目的作者

## License

[MIT](LICENSE) © 2026 StormPlayer contributors