# StormPlayer

> 纯粹 · 本地 · 全格式 —— 一套 Dart 代码覆盖 Android 与桌面端（Windows / macOS / Linux）的跨端本地媒体播放器。

StormPlayer 是一个独立的开源本地播放器项目：用 **Flutter** 编写界面与业务，用 **media_kit（libmpv / FFmpeg）** 提供解码与渲染内核。它向早年 "打开就能播、什么格式都能播" 的本地播放体验致敬，但**不包含原暴风影音软件的任何代码、皮肤、图标或 LOGO**，界面与品牌标识均为原创设计（详见文末[法律与免责声明](#法律与免责声明)）。本项目与暴风集团、暴风影音原权利人**无任何关联**。

![StormPlayer logo](assets/logo.png)

当前版本：**v2.0.0**（在 v1.0.0 基础上完成 v1.1「可用」、v1.2「好用」、v2.0「画质与生态」三轮迭代，详见下方[版本迭代对照](#版本迭代对照)）。

## 功能特性

### 播放内核与系统集成

- 全格式本地播放：MP4 / MKV / AVI / WMV / FLV / MOV / RMVB / RM / TS / M2TS / WEBM / VOB / MPG / 3GP；MP3 / FLAC / APE / AAC / M4A / WAV / WMA / OGG / OPUS / AC3 / DTS 等（libmpv / FFmpeg）
- 硬件解码可选策略（自动 / 强制硬解 / 仅软解）；检测到硬解失败时自动回退软解重试当前文件
- 解码失败自动跳过并提示（可关闭）；错误横幅可手动关闭
- **系统「打开方式」/ 文件关联**：Android 注册 `VIEW` Intent（`content://`、`file://` 与常见音视频扩展名），`singleTask` 单实例，外部打开的文件直接进入播放列表；进度条位置可持久化（`takePersistableUriPermission`）；桌面端支持命令行参数传入媒体文件
- **音频焦点**（`audio_session`）：来电或其他 App 播放时自动暂停，焦点归还后恢复；**播放时屏幕常亮**（`wakelock_plus`，暂停即释放）
- **Android 权限最小化**：主清单**不申请 `INTERNET`**，仅保留 `WAKE_LOCK`、`READ_MEDIA_VIDEO`、`READ_MEDIA_AUDIO`、`READ_EXTERNAL_STORAGE`（≤ Android 12）
- 画中画（Android 8.0+）：播放页按钮主动进入；播放中按 Home 自动进入小窗（Android 12+ 使用 `setAutoEnterEnabled`）
- 后台音频继续播放

### v1.1「可用」

- Android SAF / `content://` 持久化：播放列表、续播、最近记录均接受 `content://` URI，不再被过滤；本地路径仍校验存在性
- 系统打开方式 / 文件关联 / 单实例；去 `INTERNET` 权限
- 硬件解码回退、坏文件自动跳过、失败提示
- 播放常亮与屏幕休眠抑制
- GitHub Actions 四端构建矩阵（`.github/workflows/build.yml`：质量门禁 + Android APK + Windows / macOS / Linux 桌面产物）
- Android 正式签名支持：仓库根 `android/key.properties` 存在时自动接入 release signingConfig，否则回退 debug 签名；CI 可从 Secrets 注入
- 音轨 / 字幕**按文件记忆**，并支持按首选语言自动选择音轨与字幕
- 字幕编码自动探测（UTF-8 / UTF-16 BOM，非法 UTF-8 时区分 GB18030 / Big5 / Shift_JIS），映射为 libmpv `sub-codepage`；支持手动指定编码、粗体、颜色
- 桌面窗口位置 / 尺寸 / 最大化状态持久化（防抖保存，退出时落盘）
- 播放列表：M3U / M3U8 导入导出、拖拽排序、按名称 / 路径排序、去重、清理失效文件、随机播放
- 移动端手势完善：双击左 / 右侧 ±10 秒（带 HUD）、双击中间播放暂停、长按 2.0x 倍速、横向拖动快进快退、左右半屏竖拖亮度 / 音量、全屏沉浸、方向锁定
- 空状态 / 失败提示：解码失败、字幕为空、歌词读取失败、M3U 解析为空等均有明确提示

### v1.2「好用」

- 章节与书签：解析 mpv `chapter-list`（章节列表跳转），按文件保存书签、跳转与删除（桌面快捷键 `B` 添加书签）
- 画面比例（适应 / 16:9 / 4:3 / 拉伸填充）、90° 步进旋转（`video-rotate`）、横竖屏锁定
- 双语双字幕：通过 mpv `sub-add` + `secondary-sid` 叠加第二字幕，支持外挂第二字幕文件
- 音频：音频延迟（±5s）、6 组均衡器预设（10 段 EQ，`af` 滤镜链）、响度归一化（`loudnorm`）、多声道下混立体声、音调修正开关
- LRC 歌词：自动匹配同名 `.lrc` 并随进度高亮当前行，播放页右侧歌词浮层（`L` 显示 / 隐藏），支持手动加载
- 倍速 0.25x–4.0x（11 档快捷选择面板）
- 播放统计：按媒体累计播放次数 / 观看时长，播放页统计 OSD（`I`）与设置页汇总；本地诊断信息导出
- 媒体库：搜索、按名称 / 修改时间 / 大小 / 路径排序、后台 isolate 增量扫描（不阻塞 UI）
- 主题生态：三套内置皮肤 + **自定义主题 JSON 导入 / 导出**
- 可访问性：播放控制按钮提供 `Semantics` 标签与 Tooltip；桌面端播放中自动隐藏鼠标指针
- 中英语言偏好设置项（界面文案当前仍以中文为主，语言字段已持久化并接入核心逻辑）

### v2.0「画质与生态」

- 画质增强重做：亮度 / 对比度 / 饱和度 / 伽马 / 色相 + 基于 ffmpeg `unsharp` 的锐化（替代已废弃的 `sharpen` 属性）+ 反交错 + 4 套画质预设
- HDR / 色调映射：`tone-mapping`（auto / spline / bt.2390 / reinhard / mobius / clip）、`target-colorspace-hint`、`hdr-compute-peak`
- 着色器预设：内置 CAS 风格锐化与轻锐化 GLSL，写入应用支持目录后通过 `glsl-shaders` 应用
- 帧同步 / 运动补帧：`video-sync=display-resample` + `interpolation` + `tscale=oversample`
- 声道下混与响度归一化（见上）；AB 片段循环保留
- 桌面窗口状态持久化、媒体键替代方案（空格 / 方向键等快捷键）、全屏隐藏光标
- 主题导入导出、跟随设置的皮肤配色
- Android 12+ 画中画 `setAutoEnterEnabled`

### 不包含 / 已知取舍

- **Android TV 遥控器专属焦点导航、MediaSession 通知栏 / 锁屏控制、托盘图标与系统媒体键、进度条缩略图、媒体库封面缩略图、完整 ARB 国际化（i18n）**：本版本未实现或仅完成数据/设置层，详见下方[版本迭代对照](#版本迭代对照)
- DLNA / 投屏推送、视频转码 / 片段导出：与 "纯本地播放器" 的定位不符且显著增加体积与许可复杂度，不包含
- 在线资源、广告、弹窗、捆绑、P2P、自动更新：**永不加入**
- iOS 工程目录未生成（可在 macOS 上 `flutter create --platforms=ios .` 补充）

## 版本迭代对照

| 路线项 | 状态 | 说明 |
| --- | --- | --- |
| v1.1 全部 P0（SAF / 单实例 / 去 INTERNET / 常亮 / 硬解回退 / CI / 正式签名 / 测试门禁） | ✅ 基本完成 | MediaSession 通知栏控制未接入（仅音频焦点 + 常亮），其余已落地 |
| v1.1 音轨记忆、字幕编码 / 样式、窗口记忆、M3U / 排序、手势、失败提示 | ✅ 完成 | 字幕样式为字号 / 位置 / 延迟 / 粗体 / 颜色 |
| v1.2 进度条缩略图 / 媒体库缩略图 | ❌ 未实现 | 需独立缩略图解码管线，当前以图标占位 |
| v1.2 章节 / 书签、比例 / 旋转 / 裁剪、双语字幕、音频延迟 / EQ / 歌词、播放统计 | ✅ 完成 | 裁剪以比例 / 拉伸填充实现 |
| v1.2 媒体库搜索 / 排序 / 增量扫描 | ✅ 完成 | 后台 isolate 扫描，增量刷新单目录 |
| v1.2 拆分 Controller 与 UI 大文件 | ⚠️ 部分 | 纯逻辑已拆入 `m3u / lrc / chapters / eq / subtitle_encoding / playback_service / intent_service`，`player_controller.dart` 与 `player_page.dart` 仍为单文件 |
| v1.2 中英双语 / 可访问性 | ⚠️ 部分 | 语言偏好持久化 + Semantics / Tooltip；完整界面 i18n 词条未逐条替换 |
| v2.0 HDR / 色调映射、着色器预设、帧同步、声道下混与响度 | ✅ 完成 | 依赖 libmpv 能力，老版本 mpv 不支持的属性会被安全忽略 |
| v2.0 Android TV、mpv 配置导入、主题生态 | ⚠️ 部分 | 主题 JSON 导入导出完成；Android TV 遥控焦点与 `mpv.conf` 导入未实现 |
| 数据层 SQLite 迁移 | ❌ 未实现 | 保留 `SharedPreferences` 并加入 `sp.schema=2` 版本迁移标记，零原生依赖、跨端最稳；如需 SQLite 可后续替换 `AppStorage` 实现 |

## 平台支持与验证状态

| 平台 | 工程目录 | 本仓库验证情况 |
| --- | --- | --- |
| Android | `android/` | ✅ `flutter build apk --release` 构建成功（v2.0.0 APK 见 `dist/`，91.2 MB） |
| Windows | `windows/` | ⚠️ 代码通过 `flutter analyze`；本机无 Visual Studio C++ 工具链，未在本机构建（已配置 CI 工作流） |
| macOS | `macos/` | ⚠️ 同上（需在 macOS + Xcode 上构建，已配置 CI 工作流） |
| Linux | `linux/` | ⚠️ 同上（需安装 clang / cmake / ninja / GTK3 开发包，已配置 CI 工作流） |
| iOS | — | 未生成 |

已验证项：

- `flutter analyze`：**0 issues**
- `flutter test`：**47 个用例全部通过**（媒体格式、时间格式化、设置序列化与夹紧、字幕匹配、存储读写与损坏容错、M3U 解析导出、LRC 歌词、字幕编码探测、章节解析、音频滤镜、自定义主题、媒体库筛选排序、诊断文本）
- Android Release 构建成功，`aapt dump badging` 确认 `versionName=2.0.0`、`versionCode=3`，主清单**无 `INTERNET` 权限**

## 快速开始

环境要求：Flutter 3.24+（本项目在 Flutter 3.50.3 / Dart 3.14.3 下验证）、对应的平台工具链。

```bash
flutter pub get

# 运行
flutter run -d windows      # Windows 桌面
flutter run -d macos        # macOS
flutter run -d linux        # Linux
flutter run -d <android设备> # Android

# 打包
flutter build apk --release            # 通用 APK
flutter build apk --release --split-per-abi  # 按 ABI 拆分
flutter build windows --release        # Windows → build/windows/x64/runner/Release/
flutter build macos --release          # macOS
flutter build linux --release          # Linux
```

桌面端依赖 `window_manager`、`desktop_drop`、`screen_brightness`、`wakelock_plus` 与 `audio_session`；不支持的平台调用已做保护或异常兜底。Windows 构建需要 VS 2022 的 "使用 C++ 的桌面开发" 工作负载；Linux 需要 `clang cmake ninja-build pkg-config libgtk-3-dev liblzma-dev`。

### Android 安装包

- 仓库 [dist/StormPlayer-v2.0.0-android.apk](dist/StormPlayer-v2.0.0-android.apk)：通用架构（arm64-v8a / armeabi-v7a / x86_64），Release 构建，使用 Flutter 模板默认 debug 签名（仅供侧载测试；正式分发请配置 `android/key.properties` 或 CI Secrets）
- 大小：95,658,118 字节（约 91.2 MB）
- SHA-256：`5BC3295DB4B5F6D0D55FA410008EE84C86DC50039563A7E12AC97FC08A28B665`
- 权限：`WAKE_LOCK`、`READ_MEDIA_VIDEO`、`READ_MEDIA_AUDIO`、`READ_EXTERNAL_STORAGE`（≤ Android 12）；**无 `INTERNET`**
- 系统打开方式：`MainActivity` 处理 `ACTION_VIEW`（`content://` / `file://`），通过 `MethodChannel("stormplayer/intent")` 交给 Dart 播放
- 画中画：`MethodChannel("stormplayer/pip")` 暴露 `enterPip` 与 `setAutoPip`

### 桌面端说明

- 无边框窗口，自绘标题栏；窗口位置、尺寸、最大化状态自动保存，下次启动恢复（会校验位置是否在屏幕可见范围内）
- 迷你模式记住进入前的窗口尺寸与位置，退出后恢复
- 命令行参数：`stormplayer.exe "D:\movie.mkv"` 或传入多个文件路径
- 窗口状态保存在 `SharedPreferences`（`sp.window.v1`）

## 项目结构

```
stormplayer/
├── lib/
│   ├── main.dart                     # 入口：media_kit / 存储 / 音频焦点 / 窗口 / 外部打开
│   ├── core/
│   │   ├── chapters.dart             # mpv chapter-list 解析
│   │   ├── eq.dart                   # 均衡器 / 响度归一化 / 声道下混参数构造
│   │   ├── format.dart               # 时间 / 倍速 / 带符号秒数格式化
│   │   ├── intent_service.dart       # Android VIEW Intent 与命令行参数桥接
│   │   ├── legal.dart                # 中英双语免责声明文本（App 内）
│   │   ├── lrc.dart                  # LRC 歌词解析与当前行定位
│   │   ├── m3u.dart                  # M3U 解析 / 导出、去重、失效清理、排序
│   │   ├── media_formats.dart        # 视频 / 音频 / 字幕扩展名注册表
│   │   ├── media_scanner.dart        # 文件夹扫描（同步 + isolate）、媒体搜索排序
│   │   ├── models.dart               # 设置 / 预设 / 书签 / 统计 / 轨道记忆 / 窗口状态
│   │   ├── pip_service.dart          # Android 画中画 Channel 封装
│   │   ├── playback_service.dart     # 音频焦点 / 屏幕常亮 / 诊断文本
│   │   ├── player_controller.dart    # 播放内核封装与全部业务状态
│   │   ├── storage.dart              # SharedPreferences 版本化 JSON 持久化（schema v2）
│   │   ├── subtitle_encoding.dart    # 字幕编码探测
│   │   ├── subtitle_finder.dart      # 同名字幕匹配算法
│   │   ├── theme.dart                # 三套皮肤 + 自定义主题 JSON 序列化
│   │   └── window_service.dart       # 桌面窗口能力 + 位置/尺寸持久化
│   └── ui/
│       ├── app_shell.dart            # 外壳：标题栏 / 侧边导航 / 底部导航 / 拖拽层 / 迷你模式
│       ├── player_page.dart          # 播放页：渲染 + 控制层 + 手势 + 快捷键 + 歌词/统计/章节
│       ├── tabs/
│       │   ├── player_home_tab.dart  # 播放标签：欢迎页 / 继续播放 / 可拖拽播放列表 / M3U
│       │   ├── library_tab.dart      # 媒体库：收藏 / 最近 / 搜索 / 排序 / isolate 扫描
│       │   └── settings_tab.dart     # 设置：播放 / 音频 / HDR / 字幕 / 画质 / 皮肤 / 诊断
│       └── widgets/
│           ├── storm_logo.dart       # 原创矢量 LOGO
│           ├── track_sheet.dart      # 音轨 / 字幕轨道面板
│           └── video_settings_sheet.dart # 画面 / 音频 / 字幕快捷面板
├── test/                             # 单元测试（core_test / media_formats_test / features_test）
├── .github/workflows/build.yml       # 质量门禁 + 四端构建 CI
├── assets/logo.png                   # 原创 ICON（1024×1024）
├── dist/StormPlayer-v2.0.0-android.apk
├── android/ windows/ macos/ linux/   # 各平台工程
├── DISCLAIMER.md                     # 中英双语法律免责声明（正式版）
├── LICENSE                           # MIT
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
| 桌面 | `L` / `I` | 歌词显示开关 / 播放统计 OSD |
| 桌面 | `R` / `B` | 旋转画面 90° / 添加书签 |
| 桌面 | `Esc` | 退出全屏，或返回上一页 |
| 触屏 | 单击 / 双击中间 | 显隐控制栏 / 播放暂停 |
| 触屏 | 双击左 / 右侧 | 快退 / 快进 10 秒（带 HUD） |
| 触屏 | 长按 | 2.0x 倍速（松手恢复） |
| 触屏 | 横向拖动 | 快进 / 快退（整屏 ≈ 120 秒） |
| 触屏 | 左半屏竖拖 / 右半屏竖拖 | 亮度 / 音量 |
| 触屏 | 右上角「更多」 | 旋转 / 章节与书签 / 统计 / 歌词 / 方向锁定 / 倍速面板 |

## 架构约定

- 全 App 仅一个 `PlayerController`（`ChangeNotifier`），首页、媒体库、设置页、播放页与迷你模式共享同一实例与同一 `VideoController`。
- 播放列表唯一数据源为 `player.state.playlist`，不维护第二份列表。
- 持久化数据（设置、续播、播放列表、最近播放、收藏、媒体库文件夹、书签、轨道记忆、统计、窗口状态）通过 `AppStorage` 以 JSON 存于 `SharedPreferences`，带 `sp.schema` 版本键并兼容 v1 数据；任何损坏数据都会安全回退默认值。
- libmpv 参数统一通过 `NativePlayer.setProperty` 写入，全部带异常兜底：mpv 版本不支持某属性时不会影响播放。
- 平台差异通过 `isDesktopPlatform` / `isMobilePlatform` / `PipService.isSupported` / `IntentService.isSupported` 守护。

## 常见问题

**Q：为什么 Windows 上没有现成 exe？**

A：本仓库的自动化验证机缺少 Visual Studio C++ 工具链，因此未能产出 Windows 安装包；在装有 VS 2022 C++ 工作负载的机器上执行 `flutter build windows --release`，或推送 tag 触发 `.github/workflows/build.yml` 的 `windows-latest` 任务，即可得到可运行目录 / portable zip。

**Q：可以播放网络串流或在线资源吗？**

A：本项目定位为纯本地播放器，不内置任何在线资源入口，且 Release 主清单不申请 `INTERNET` 权限。

**Q：为什么 Release APK 用 debug 签名？**

A：为了便于直接侧载体验。配置 `android/key.properties` 后 `build.gradle.kts` 会自动切换为正式签名；CI 可通过 Secrets（`ANDROID_KEYSTORE_BASE64` 等）注入。

**Q：字幕乱码 / 没有自动加载？**

A：字幕需与视频同目录且同名（或仅多出语言后缀）；编码在「设置 → 字幕 → 字幕编码」或播放页「字幕 → 字幕编码」中可手动指定（自动探测失败时选 GBK / GB18030 或 Big5）。

**Q：某些画质选项没有效果？**

A：色调映射、着色器、帧同步依赖较新的 libmpv 能力与 GPU 后端，部分设备 / 平台会忽略不支持的属性，属预期降级，不会影响正常播放。

## 法律与免责声明

使用、复制、分发或修改本软件即表示您已阅读并同意以下声明。完整版本另见 [DISCLAIMER.md](DISCLAIMER.md)。本项目以 [MIT License](LICENSE) 开源；以下声明不限制或替代 MIT 许可下的权利，而是在此基础上的合规告知。

### 中文免责声明

一、**独立性与非关联声明**：StormPlayer（以下简称 "本软件"）是一款独立开发的本地媒体播放器，由开源社区项目独立维护。本软件与暴风集团股份有限公司、暴风影音（Baofeng）及其关联公司、继承人或任何原软件的权利人之间不存在任何隶属、合作、授权、赞助或认可关系。"暴风影音" 等名称、商标、标识及原软件的界面设计、皮肤、图标、程序代码等知识产权均归其各自权利人所有。

二、**不包含原软件的任何受保护内容**：本软件未复制、反编译、反汇编或以其他方式使用原暴风影音软件的任何程序代码、皮肤文件、图标、LOGO、图片、字体、文案或其他受著作权、商标权保护的材料。本软件的界面布局与配色仅作为一般意义上的 "深色媒体播放器" 风格参考，图标与标识为独立原创设计，与任何第三方商标不构成相同或近似混淆。

三、**合法使用义务**：本软件仅提供本地媒体文件的解码与播放功能，不提供、不内置、不引导获取任何音视频内容。用户应确保其播放的媒体文件来源合法，并遵守所在国家或地区的法律法规。因用户使用本软件播放侵权、违法或未经授权的内容所产生的一切法律责任，由用户自行承担。

四、**免责条款**：本软件按 "现状"（AS IS）提供，不附带任何明示或暗示的担保，包括但不限于适销性、特定用途适用性、不侵权及无错误的担保。在适用法律允许的最大范围内，开发者、贡献者及分发者不对因使用或无法使用本软件而产生的任何直接、间接、附带、特殊、惩罚性或后果性损害（包括但不限于数据丢失、设备损坏、利润损失、商誉损失）承担责任。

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
- 以及 `file_picker`、`window_manager`、`desktop_drop`、`screen_brightness`、`shared_preferences`、`path_provider`、`audio_session`、`wakelock_plus`、`flutter_launcher_icons` 等开源项目的作者

## License

[MIT](LICENSE) © 2026 StormPlayer contributors