# LstormPlayer 竞品对标与优化推荐方案（v1.0）

| 项目 | 内容 |
| --- | --- |
| 对标对象 | LstormPlayer v1.0.0（Flutter 3.50.3 + media_kit 1.2.6 / libmpv） |
| 数据日期 | 2026-12-17（UTC；GitHub 检索快照） |
| 样本规模 | 50 个近一年有代码推送（`pushed:>2025-12-17`）的同类项目 |
| 筛选口径 | 跨端/本地媒体播放器、mpv/libmpv 前端、Android 原生视频播放器、KMP/Compose Multiplatform 播放器；以 Star 数作为"好评/社区认可度"代理指标 |
| 配套文档 | `README.md`、`DISCLAIMER.md`、`docs/optimization-plan-v1.0.md`（本文） |

---

## 1. 结论摘要（TL;DR）

1. **技术选型正确且稀缺**：样本中明确基于 mpv/libmpv 的至少 20 个；同时用一套 Dart 代码覆盖 Android + Windows/macOS/Linux、且定位"纯本地 + 无广告"的只有 `namida`、`harmonoid` 等少数。LstormPlayer 的 P1–P4 功能面已覆盖大多数 1k–5k Star 项目的核心能力（续播、字幕匹配、手势、PiP、媒体库、皮肤、画质预设、AB 循环、截图、桌面自绘标题栏/迷你模式/拖拽/快捷键），**方向不需要推翻**。
2. **最大风险是"不能当默认播放器用"，而不是缺功能**：当前 Android 端没有系统"打开方式"入口、没有 MediaSession/前台服务/音频焦点，INTERNET 权限仍声明在主清单；Android 选文件依赖 `file_picker` 路径而不是 SAF/MediaStore 持久 URI；桌面端没有单实例/文件关联/安装包。对播放器而言，**系统集成完成度决定留存**，全部列为 P0。
3. **"全格式全能播放"的用户预期需要更强的控制力**：硬解/软解切换与失败回退、画面比例/缩放/旋转、字幕编码探测（GBK/Big5）与双语字幕、音轨语言偏好记忆、章节/书签、进度条缩略图预览、播放统计 OSD，是与 `mpv-android`/`mpvEx`/`IINA`/`mpv.net`/`LLPlayer` 差距最明显、且投入产出比最高的 P1 项。
4. **画质增强目前偏浅**：现有实现集中在 `sharpen` 属性与亮度/对比度/饱和度/伽马/反交错（见 `lib/core/player_controller.dart` 的画质设置应用逻辑）。相比 `mpv_PlayKit`、`VisionMPV`、`Mpv-infinity`、`QMPlay2` 的 HDR 色调映射、着色器管线（Anime4K/FSR/CAS）、帧同步/补帧，差距最大；建议放到 v2.0，并先验证各 mpv 属性在目标 libmpv 版本上的真实效果。
5. **工程化是隐形短板**：`lib/` 约 5,800 行，`player_page.dart` 1,254 行、`player_home_tab.dart` 714 行、`app_shell.dart` 639 行、`player_controller.dart` 约 600–700 行；仅 18 个单元测试，无 Widget/集成测试、无 `.github` CI、无正式签名与多端安装包。**建议 v1.1 先补 P0（可用性与发布基础），v1.2 补 P1（体验对标），v2.0 做 P2（画质与架构）与 P3（生态）**。

---

## 2. 调研口径与方法

**检索方式**：通过 GitHub 仓库搜索，以下列查询组合取回候选，再人工去重、按"同类相关度 × Star × 近一年活跃度"筛选出 50 个：

- `topic:media-player pushed:>2025-12-17 stars:>300`
- `topic:video-player pushed:>2025-12-17 stars:>300`
- `language:Dart (player OR mpv OR video) pushed:>2025-12-17 stars:>30`、`language:Dart mpv pushed:>2025-12-17 stars:>20`
- `topic:mpv-player pushed:>2025-12-17 stars:>100`、`language:Kotlin mpv pushed:>2025-12-17 stars:>100`
- `language:Kotlin video player pushed:>2025-12-17 stars:>200`
- `repo:videolan/vlc`、`mpc-be in:name pushed:>2025-12-17`、`nova video player android pushed:>2025-12-17`

**口径说明**：

- "好评最多"在 GitHub 上没有评分字段，本报告以 **Star 数**作为社区认可度的代理，并叠加"近一年仍有推送"的活跃门槛；Star 不等于安装量或用户满意度。
- 未纳入闭源或无官方仓库的同类软件（如 PotPlayer）；Star 为 2026-12-17 检索返回的快照值。
- "参考项目"仅表示该项目的公开描述/主题中体现了同类做法，用于对标启发，不代表对其实现细节的代码级审计。

---

## 3. 近一年活跃的 50 个同类项目

### 3.1 Flutter / Dart 跨端播放器（13 个，最直接同类）

| # | 项目 | Stars | 最近活跃 | 定位与可借鉴亮点 |
| --- | --- | ---: | --- | --- |
| 1 | [namidaco/namida](https://github.com/namidaco/namida) | 7,147 | 2026-12-17 | Flutter 音乐+视频播放器，覆盖 Android/iOS/Linux/macOS/Windows；功能丰富、多平台打包成熟 |
| 2 | [harmonoid/harmonoid](https://github.com/harmonoid/harmonoid) | 4,854 | 2026-12-16 | Flutter 桌面+移动音乐播放器，libmpv/FFmpeg/taglib；媒体库与音频体验标杆 |
| 3 | [GhostenEditor/Ghosten-Player](https://github.com/GhostenEditor/Ghosten-Player) | 3,522 | 2026-12-17 | Flutter 视频播放器：网盘直连、元数据刮削、IPTV、文件管理、Android TV |
| 4 | [AimesSoft/NipaPlay-Reload](https://github.com/AimesSoft/NipaPlay-Reload) | 1,926 | 2026-12-17 | Flutter+Rust 跨端本地视频播放器：弹幕、多格式字幕、多音轨、Emby/Jellyfin |
| 5 | [media-kit/media-kit](https://github.com/media-kit/media-kit) | 1,865 | 2026-12-17 | LstormPlayer 正在使用的跨端播放内核（Flutter/Dart + libmpv）；关注其 issue 与升级节奏 |
| 6 | [Moonfin-Client/Moonfin-Core](https://github.com/Moonfin-Client/Moonfin-Core) | 1,379 | 2026-12-17 | Flutter 全平台 Jellyfin 客户端；多端单代码库与媒体库组织 |
| 7 | [CKopoer/BiliSail](https://github.com/CKopoer/BiliSail) | 1,251 | 2026-12-17 | Flutter 跨平台 B 站客户端，基于 mpv；桌面/移动统一观感 |
| 8 | [nini22P/iris](https://github.com/nini22P/iris) | 542 | 2026-12-16 | Flutter 轻量视频播放器（Android/Windows，WebDAV）；"轻"定位与我们接近 |
| 9 | [kbykb/CupO-X](https://github.com/kbykb/CupO-X) | 320 | 2026-12-17 | Flutter 全平台极简影院端（media-kit/mpv）；现代影院风 UI |
| 10 | [Ahurein/rein_player](https://github.com/Ahurein/rein_player) | 286 | 2026-12-09 | Flutter 视频播放器（Linux/macOS），PotPlayer 风格、干净 UI |
| 11 | [TraceApps/fathom](https://github.com/TraceApps/fathom) | 164 | 2026-12-17 | Flutter 桌面 Jellyfin 客户端，libmpv；桌面端信息架构参考 |
| 12 | [sen-to/mochi_player](https://github.com/sen-to/mochi_player) | 116 | 2026-12-15 | Flutter macOS/Windows 媒体库播放器：本地/WebDAV/SMB + TMDB |
| 13 | [mangeshghodke/DreamPlayer](https://github.com/mangeshghodke/DreamPlayer) | 95 | 2026-12-17 | Flutter 跨平台视频播放器：Dolby Vision/HDR、SMB/WebDAV/Jellyfin/Plex |

### 3.2 Android / Kotlin / Compose Multiplatform 播放器（17 个）

| # | 项目 | Stars | 最近活跃 | 定位与可借鉴亮点 |
| --- | --- | ---: | --- | --- |
| 14 | [open-ani/animeko](https://github.com/open-ani/animeko) | 22,625 | 2026-12-17 | 100% Kotlin/Compose Multiplatform 追番播放器（Android/iOS/Desktop）；KMP 架构与多端体验标杆 |
| 15 | [anilbeesetti/nextplayer](https://github.com/anilbeesetti/nextplayer) | 4,928 | 2026-12-17 | 原生 Android 视频播放器：Compose + Media3/FFmpeg + Room，系统级集成完整 |
| 16 | [nova-video-player/aos-AVP](https://github.com/nova-video-player/aos-AVP) | 4,888 | 2026-12-16 | NOVA 开源 Android 视频播放器主仓库；老牌本地/网络媒体库播放器 |
| 17 | [mpv-android/mpv-android](https://github.com/mpv-android/mpv-android) | 3,783 | 2026-12-16 | Android 原生 libmpv 播放器"正统"实现；硬解/字幕/协议支持全面 |
| 18 | [marlboro-advance/mpvEx](https://github.com/marlboro-advance/mpvEx) | 2,888 | 2026-12-16 | mpvKt 分支，Compose Material3 + mediainfo/mpv/JNI；现代 Android mpv 前端 |
| 19 | [moneytoo/Player](https://github.com/moneytoo/Player) | 2,855 | 2026-12-16 | 极简但精致的 Android ExoPlayer 视频播放器；"少而稳"的产品取舍 |
| 20 | [NihilDigit/piko](https://github.com/NihilDigit/piko) | 1,866 | 2026-12-17 | KMP/Compose Multiplatform + mpv（Android/iOS/Windows/macOS/Linux） |
| 21 | [abdallahmehiz/mpvKt](https://github.com/abdallahmehiz/mpvKt) | 1,335 | 2026-12-15 | Jetpack Compose 编写的 mpv 播放器 |
| 22 | [mpvRex/REX-Player](https://github.com/mpvRex/REX-Player) | 998 | 2026-12-16 | Compose + libmpv 的现代 Android 视频播放器 |
| 23 | [ahXN00/OwnTV](https://github.com/ahXN00/OwnTV) | 977 | 2026-12-16 | Compose for TV，ExoPlayer+mpv 双引擎 IPTV；电视端交互参考 |
| 24 | [playbridgeapp/playbridge](https://github.com/playbridgeapp/playbridge) | 428 | 2026-12-15 | 开源投屏套件（Android TV/Apple TV/桌面/DLNA，本地网络、无账号） |
| 25 | [yuroyami/syncplay-mobile](https://github.com/yuroyami/syncplay-mobile) | 414 | 2026-12-15 | Kotlin + Compose Multiplatform，ExoPlayer+mpv 的 Syncplay 客户端 |
| 26 | [dracu-lah/TMPlayer](https://github.com/dracu-lah/TMPlayer) | 296 | 2026-12-16 | Compose Multiplatform（TV/手机/桌面），ExoPlayer+mpv 双引擎 |
| 27 | [ZHINFINITY/Mpv-infinity](https://github.com/ZHINFINITY/Mpv-infinity) | 287 | 2026-12-16 | Android MPV+Media3：补帧至 120fps、HDR/Dolby Vision、AI 字幕翻译 |
| 28 | [zmz125000/LocalViewer](https://github.com/zmz125000/LocalViewer) | 278 | 2026-12-16 | Android 本地/SMB/WebDAV 文件夹与媒体库播放器 |
| 29 | [Laskco/mpvNova](https://github.com/Laskco/mpvNova) | 204 | 2026-12-16 | mpv-android 的 Android TV 优先分支，含解码器工具 |
| 30 | [music-assistant/mobile-app](https://github.com/music-assistant/mobile-app) | 806 | 2026-12-17 | 官方 KMP + Compose Multiplatform 跨端客户端；KMP 工程组织参考 |

### 3.3 桌面 / 内核 / 传统全能播放器（20 个）

| # | 项目 | Stars | 最近活跃 | 定位与可借鉴亮点 |
| --- | --- | ---: | --- | --- |
| 31 | [iina/iina](https://github.com/iina/iina) | 47,563 | 2026-12-17 | macOS 现代 mpv 播放器；macOS 体验与系统集成标杆 |
| 32 | [mpv-player/mpv](https://github.com/mpv-player/mpv) | 38,635 | 2026-12-17 | 我们使用的内核本体；属性/选项/脚本能力的权威来源 |
| 33 | [xbmc/xbmc](https://github.com/xbmc/xbmc) | 21,634 | 2026-12-17 | Kodi 全平台媒体中心；媒体库/皮肤/插件生态标杆 |
| 34 | [videolan/vlc](https://github.com/videolan/vlc) | 20,856 | 2026-12-17 | VLC 全平台全能播放器；"什么都能播"的品牌与工程基线 |
| 35 | [hooke007/mpv_PlayKit](https://github.com/hooke007/mpv_PlayKit) | 7,921 | 2026-12-17 | mpv 配置/着色器/滤镜整合（Anime4K 等）；画质与字幕折腾社区代表 |
| 36 | [mpvnet-player/mpv.net](https://github.com/mpvnet-player/mpv.net) | 5,644 | 2026-12-17 | Windows 现代 mpv GUI；菜单元数据、配置兼容、系统集成成熟 |
| 37 | [umlx5h/LLPlayer](https://github.com/umlx5h/LLPlayer) | 4,896 | 2026-12-16 | 语言学习播放器：双语字幕、AI 字幕、实时翻译、OCR |
| 38 | [huynhsontung/Screenbox](https://github.com/huynhsontung/Screenbox) | 4,836 | 2026-12-17 | LibVLC UWP 播放器；MediaPlayer 风格现代 UI |
| 39 | [Aleksoid1978/MPC-BE](https://github.com/Aleksoid1978/MPC-BE) | 4,840 | 2026-12-17 | Windows 经典全能播放器 MPC-BE；解码/渲染/字幕工程沉淀 |
| 40 | [tsukinaha/tsukimi](https://github.com/tsukinaha/tsukimi) | 3,113 | 2026-12-16 | Rust + GTK4 的 Linux Jellyfin 客户端，mpv 播放 |
| 41 | [vzhd1701/gridplayer](https://github.com/vzhd1701/gridplayer) | 2,202 | 2026-12-16 | 多路视频并排同步播放器（libvlc/PyQt） |
| 42 | [celluloid-player/celluloid](https://github.com/celluloid-player/celluloid) | 1,500 | 2026-12-16 | GTK4/libadwaita 的 mpv 前端；Linux 桌面集成参考 |
| 43 | [422658476/MPV-EASY-Player](https://github.com/422658476/MPV-EASY-Player) | 1,469 | 2026-12-17 | 基于 mpv 的易用化现代播放器（多平台） |
| 44 | [raynedotstudio/Rise-Media-Player](https://github.com/raynedotstudio/Rise-Media-Player) | 1,217 | 2026-12-16 | WinUI 3 的 Windows 现代播放器（mpv/VLC、lrclib 歌词） |
| 45 | [zaps166/QMPlay2](https://github.com/zaps166/QMPlay2) | 1,211 | 2026-12-11 | Qt + FFmpeg 全能播放器：硬解、视频滤镜、Vulkan |
| 46 | [itisyang/playerdemo](https://github.com/itisyang/playerdemo) | 1,184 | 2026-12-17 | Qt+FFmpeg+SDL2 的 PotPlayer 风格播放器教学项目；播放器基础架构参考 |
| 47 | [mpc-qt/mpc-qt](https://github.com/mpc-qt/mpc-qt) | 1,183 | 2026-12-15 | MPC 风格 Qt + libmpv 前端 |
| 48 | [Rafostar/clapper](https://github.com/Rafostar/clapper) | 983 | 2026-12-09 | GNOME GStreamer 现代播放器；硬件加速与 GTK4 体验 |
| 49 | [SuRGeoNix/Flyleaf](https://github.com/SuRGeoNix/Flyleaf) | 934 | 2026-12-16 | .NET FFmpeg/DirectX 媒体引擎；HDR/Dolby Vision、RTSP、BT 流播放 |
| 50 | [tsl0922/ImPlay](https://github.com/tsl0922/ImPlay) | 794 | 2026-12-12 | ImGui + libmpv 跨平台桌面播放器，偏极客/轻量 |

### 3.4 从 50 个样本提炼的 8 条共性趋势

1. **内核集中**：mpv/libmpv 是开源播放器前端的事实标准（样本中明确基于 mpv/libmpv 的至少 20 个），其余为 VLC/FFmpeg/Media3/GStreamer。LstormPlayer 选 libmpv 正确。
2. **一套代码多端成为主流增长点**：`animeko`（22.6k）、`piko`、`music-assistant/mobile-app`、`TMPlayer`、`syncplay-mobile` 用 KMP/Compose Multiplatform；`namida`、`harmonoid`、`NipaPlay` 用 Flutter。我们的 Flutter 路线处于主流区间。
3. **系统深度集成决定留存**：通知栏/锁屏/耳机控制、画中画、SAF/MediaStore、文件关联、媒体键、TV 遥控器，是头部项目的共同底座。
4. **字幕是差异化主战场**：从"能加载"卷到编码探测、ASS 样式、双语双字幕（LLPlayer）、AI 翻译（LLPlayer、Mpv-infinity）与弹幕（NipaPlay、Ghosten）。
5. **画质发烧需求真实存在**：mpv_PlayKit（7.9k）、VisionMPV、Mpv-infinity、mpv.net 均把 HDR/Dolby Vision、着色器、补帧、反交错作为核心卖点。
6. **媒体库体验成为第二界面**：海报墙、继续观看、最近添加、文件夹聚合、收藏、搜索，是 Ghosten/NipaPlay/iris/mochi_player/animeko/tsukimi 的高频能力。
7. **"本地 + 网络"边界在模糊**：WebDAV、SMB、Jellyfin/Emby、IPTV 在样本中大量出现。LstormPlayer 坚持"纯本地"是差异化，但要有意识地明确"不做什么"，并把本地体验做到极致。
8. **发布工程化是基本功**：多端产物（APK/AAB、桌面安装包）、CI 预构建、版本发布说明，是成熟项目标配；我们目前只有本地 fat APK + debug 签名。

---

## 4. LstormPlayer v1.0.0 现状盘点（对标基线）

**已具备（P1–P4）**：

- 内核：Flutter + media_kit（libmpv/FFmpeg），全格式音视频，硬解默认开启，硬件解码由底层决定。
- P1：续播记忆（约每 5 秒落盘，临近结尾清除）、同名字幕自动匹配（语言/双语后缀优先）、字幕字号/位置/延迟、移动端手势（单击/双击/长按 2x/横滑进度/左右竖滑亮度音量）、Android 画中画（按钮 + Home 自动小窗）、后台音频继续播放。
- P2：桌面自绘无边框标题栏（拖动/双击最大化/置顶/迷你模式/最小化/最大化/关闭）、文件/文件夹/字幕拖拽打开、键盘快捷键、播放列表/音量/倍速/循环/皮肤/画质持久化。
- P3：文件夹递归扫描（限深 6、限 2000 文件）、收藏、最近播放、续播进度展示；多套内置皮肤 + 自定义主题 JSON。
- P4：画质预设（标准/鲜艳/影院/锐利）+ 亮度/对比度/饱和度/伽马/锐化/反交错、AB 片段循环、截图。
- 质量：`flutter analyze` 0 issues，`flutter test` 18 项通过；原创 LOGO 与三端图标；中英双语免责声明、MIT、完整 README。

**代码与工程现状（本次复核实测）**：

| 项目 | 现状 |
| --- | --- |
| 代码规模 | `lib/` 约 5,800 行 / 20 个 Dart 文件；`player_page.dart` 1,254 行、`player_home_tab.dart` 714 行、`app_shell.dart` 639 行、`player_controller.dart` 约 600–700 行、`settings_tab.dart` 551 行 |
| 状态管理 | 单例 `PlayerController extends ChangeNotifier` 同时负责播放、列表、字幕、画质、媒体库、收藏、续播 |
| 数据层 | 全部用 `SharedPreferences` 存 JSON（设置、续播、列表、最近、收藏、媒体库路径），仅设置项带版本字段 |
| 目录扫描 | `scanMediaFolder` 为异步递归，但仍在主 isolate 执行；每次打开媒体库无缓存/增量 |
| Android 清单 | 声明 `INTERNET`、`WAKE_LOCK`、`READ_MEDIA_VIDEO/AUDIO`、`READ_EXTERNAL_STORAGE(≤32)`；`MainActivity` 为 `singleTop`，无 `VIEW` intent-filter；无 `onNewIntent`；PiP 固定 16:9、无 PiP 动作/Android 12 自动进入参数 |
| 播放系统集成 | 无 MediaSession、无前台服务通知、无音频焦点/耳机拔出处理、无系统媒体键/SMTC/MPRIS |
| 文件获取 | `file_picker` 取路径（Android 上可能落到缓存副本；冷启动续播依赖绝对路径，分区存储下易失效） |
| 桌面窗口 | 固定初始尺寸 1240×780；迷你模式前的尺寸/位置仅保存在内存，重启不恢复；无文件关联/单实例/托盘/安装包 |
| 测试与 CI | 2 个测试文件 18 个单元测试；无 Widget/Golden/集成测试；无 `.github` 工作流 |
| 依赖 | 无 i18n（`flutter_localizations`/`intl`）、无 `wakelock_plus`、无 `audio_service`/`just_audio`、无数据库、无媒体会话 |
| 发布物 | `dist/LstormPlayer-v1.0.0-android.apk`：87.4 MB 通用包（arm64-v8a/armeabi-v7a/x86_64），debug 签名；无桌面安装包（本机缺 VS C++/Xcode/Linux 工具链） |

---

## 5. 对标矩阵：20 个关键能力维度

| # | 能力维度 | 头部同类常见做法（代表项目） | LstormPlayer v1.0.0 现状 | 差距 |
| --- | --- | --- | --- | --- |
| 1 | 内核与格式覆盖 | libmpv / FFmpeg / VLC / Media3，全格式 + 硬解（mpv-android、mpvEx、IINA、Screenbox） | media_kit + libmpv，全格式，硬解为默认 | 持平 |
| 2 | 单代码多端 | Flutter（namida、harmonoid）或 KMP/Compose MP（animeko、piko） | Flutter 单代码覆盖 Android + 3 桌面工程 | 持平/略领先（桌面已写但未在 CI 编译） |
| 3 | 续播与字幕匹配 | 自动续播、同名字幕自动加载（IINA、mpv.net、NipaPlay） | 已实现，含语言/双语后缀权重 | 持平 |
| 4 | 手势 / PiP / 后台播放 | 手势丰富、PiP 可交互、后台由 MediaSession + 前台服务保障（mpv-android、nextplayer、moneytoo/Player） | 手势齐、PiP 基础可用；**无 MediaSession/前台服务/音频焦点** | 部分，有硬伤 |
| 5 | 桌面化（标题栏/迷你/拖放/快捷键） | 无边框自绘、迷你模式、拖放、快捷键（mpv.net、IINA、MPV-EASY-Player） | 已实现（需桌面实机回归） | 持平 |
| 6 | 媒体库 | 海报/缩略图网格、搜索、排序、增量扫描、继续观看（Ghosten、NipaPlay、iris、mochi_player、animeko） | 文件夹扫描 + 收藏 + 最近；无缩略图/搜索/排序/增量/后台 isolate | 部分，差距明显 |
| 7 | 皮肤 / 画质预设 / AB 循环 / 截图 | mpv.net、IINA、MPV-EASY-Player 有主题与 OSD 定制 | 三套皮肤、四预设、AB 循环、截图 | 持平 |
| 8 | 系统"打开方式"与单实例 | Android VIEW Intent、桌面文件关联、CLI 参数、单实例转发（mpv.net、IINA、mpv-android、nextplayer） | **均缺失**（仅应用内按钮/拖拽打开） | 缺失（P0） |
| 9 | Android 存储访问 | SAF/MediaStore、持久 URI、分区存储兼容（nextplayer、NOVA、LocalViewer、mpv-android） | `file_picker` 路径 + 绝对路径持久化 | 缺失（P0） |
| 10 | 通知栏/锁屏/耳机/蓝牙控制 | MediaSession + 通知（moneytoo/Player、mpv-android、OwnTV） | **缺失** | 缺失（P0） |
| 11 | 硬解策略与错误恢复 | 硬解/软解切换、失败回退、崩溃/损坏文件跳过、日志诊断（mpv-android、mpvEx、mpv.net） | 仅依赖默认 hwdec，无切换/回退/诊断 UI | 缺失（P0） |
| 12 | 屏幕常亮 / 屏保抑制 | 播放时保持常亮、桌面抑制屏保（IINA、mpv.net、Screenbox） | 声明 `WAKE_LOCK` 但代码未使用；未见 `stop-screensaver` 处理 | 缺失（P0） |
| 13 | 进度条预览 / 章节 / 书签 | 悬停/拖动缩略图、MKV 章节、书签（mpv_PlayKit、mpv.net、IINA） | 无 | 缺失（P1） |
| 14 | 画面比例 / 缩放 / 旋转 / 裁剪 | 原始/16:9/4:3/填充/裁剪、缩放、旋转（mpv-android、mpvEx、IINA、mpv.net） | 无 | 缺失（P1） |
| 15 | 字幕进阶 | 字体/描边/背景、ASS 样式、编码探测、双语双字幕（LLPlayer、NipaPlay、mpv_PlayKit） | 字号/位置/延迟/轨道切换/外挂加载；其余无 | 部分（P1） |
| 16 | 音频进阶 | 音轨偏好记忆、音频延迟、均衡器、响度归一、歌词（harmonoid、namida、mpv.net、IINA） | 音量/静音/倍速；其余无 | 缺失（P1） |
| 17 | 画质进阶 | HDR/Dolby Vision、色调映射、着色器（Anime4K/FSR/CAS）、帧同步/补帧（mpv_PlayKit、VisionMPV、Mpv-infinity、QMPlay2） | 仅 brightness/contrast/saturation/gamma/sharpen/deinterlace 属性 | 差距大（P2） |
| 18 | 播放列表管理 | 拖拽排序、M3U 导入导出、去重、缺失清理、随机/播完停止（IINA、mpv.net、Screenbox） | 添加/跳转/删除/清空 + 顺序/循环/单曲 | 部分（P1） |
| 19 | 桌面系统集成 | 窗口状态记忆、媒体键、SMTC/MPRIS、托盘、全屏隐藏光标（IINA、mpv.net、Screenbox、Rise-Media-Player） | 标题栏/置顶/迷你；窗口状态不持久化，其余无 | 缺失（P1） |
| 20 | 工程化与发布 | CI 多端构建、正式签名、分 ABI/AAB、桌面安装包、测试金字塔、i18n、可访问性、数据库层 | 仅本地 fat APK（debug 签名）、18 个单测、无 CI、纯中文硬编码、SharedPreferences JSON | 缺失（P0/P2） |

**小结**：20 个维度中，5 项持平/略领先，4 项部分具备，11 项缺失或差距明显；其中 6 项属于"不补就不是合格默认播放器"的 P0（8–12 与 20 的发布部分）。

---

## 6. 关键差距诊断（Top 10）

1. **Android 存储模型不可靠**：`file_picker` 在 Android 上常返回缓存副本路径或仅本次有效的路径，`AppStorage` 又持久化了绝对路径与续播 key；升级/清理缓存/重启后列表与续播会失效，且大文件（数 GB 电影）复制缓存会耗尽空间。→ 改用 SAF（`ACTION_OPEN_DOCUMENT` / `ACTION_OPEN_DOCUMENT_TREE` + `takePersistableUriPermission`）或 MediaStore 查询；对 URI 建立 `content://` 播放支持（libmpv 可播 `content://`? 需验证 media_kit 在 Android 对 fd/URI 的支持，常见做法是通过 `fd://` 或复制到代理；nextplayer/mpv-android 走 Android 原生 ContentResolver 打开 fd）。
2. **后台播放是"伪后台"**：没有前台服务与 MediaSession，Android 8+ 在后台几分钟后系统随时回收进程；没有音频焦点，来电/其他 App 出声时不会自动暂停；耳机拔出不会暂停；锁屏/通知栏/蓝牙耳机按键无法控制。→ 接入 `audio_service` 或 media3 `MediaSessionService`，由原生侧持有播放会话与通知，media_kit 回调同步状态。
3. **不是系统认可的"播放器"**：`AndroidManifest.xml` 没有 `VIEW` + `video/*`/`audio/*` intent-filter，`MainActivity` 没有 `onNewIntent`；桌面端没有文件关联、命令行参数、单实例。用户从文件管理器点视频时不会出现 LstormPlayer。→ 这是"默认播放器"的最低门槛。
4. **权限与隐私定位矛盾**：主清单声明 `INTERNET`（media_kit 本地播放通常不需要），与"纯本地无广告"卖点冲突；`WAKE_LOCK` 声明但未使用；没有隐私说明。→ 移除 `INTERNET`（仅 debug/profile 清单保留 Flutter 热重载所需）、真正使用常亮能力、README 增加"零网络/零遥测"承诺。
5. **出错时没有退路**：没有硬解失败自动回退软解、没有"文件损坏/格式不支持→提示→自动播下一项"、没有 mpv 日志/统计入口。用户遇到花屏/黑屏/无声只能卸载。→ 建 `PlayerDiagnostics`（hwdec、codec、fps、丢帧、缓存）+ 错误事件流 + 日志导出。
6. **"全格式播放器"的控制力缺失**：画面比例/裁剪/旋转/缩放、声道/音轨延迟、字幕编码（国内大量 GBK SRT）、双语双字幕、音轨语言偏好记忆。这些是经典桌面播放器老用户换机后最直接的"手感"落差。
7. **媒体库只是"文件列表"**：无缩略图、无搜索/排序、无增量索引、扫描在主 isolate；文件多了以后体验会退化。参考 `Ghosten-Player`、`NipaPlay`、`iris`、`mochi_player` 的网格/海报/继续观看。
8. **数据层天花板**：共享偏好里存 JSON 列表，条目上千后每次读写全量序列化，且没有数据库迁移能力。→ SQLite（drift/sqflite）+ schema version；SharedPreferences 只留轻量设置。
9. **UI 文件过大与全树重建**：`player_page.dart` 1,254 行；`_tick` 每 5 秒通知 `notifyListeners` 若被整页监听会导致全树重建/进度抖动。→ 拆分 Widget、位置/缓冲用局部 `ValueListenable`/`StreamBuilder`，Controller 拆分为多个服务。
10. **无法证明"另一端能跑"**：桌面代码只过了 `analyze`，未在 CI 编译；Android 只有 fat APK + debug 签名。→ GitHub Actions 四端矩阵构建 + 正式签名 Secrets + 安装包/安装说明进 Release；把"桌面构建成功"从声明变成可验证产物。

---

## 7. 优化推荐方案（43 条，按优先级）

> 工作量：**S** ≈ 0.5–1 天，**M** ≈ 2–4 天，**L** ≈ 1–2 周（单人熟悉代码后的粗略估算）。
> 每条验收标准都应是可测的，并配套至少 1 个自动化测试或手动回归清单项。

### 7.1 P0：先成为"合格的默认播放器"（v1.1 必做，10 条）

| ID | 优化项 | 参考项目 | 实现要点 | 工作量 | 验收标准 |
| --- | --- | --- | --- | --- | --- |
| P0-1 | Android 改用 SAF/MediaStore + 持久 URI | nextplayer、NOVA、mpv-android、LocalViewer | 原生桥接 `ACTION_OPEN_DOCUMENT_TREE`（文件夹）与 `ACTION_OPEN_DOCUMENT`（多选文件），`takePersistableUriPermission`；媒体模型由绝对路径改为 `MediaUri`（uri + 显示名 + 可选本地路径）；播放通过 `ContentResolver.openFileDescriptor` 得到 `fd` 交给内核；缓存路径仅作临时兜底 | L | 选择 5GB 文件不产生缓存副本；杀进程冷启动后列表与续播仍可播放；Android 10–15 真机/模拟器通过 |
| P0-2 | MediaSession + 前台服务 + 音频焦点 | moneytoo/Player、mpv-android、OwnTV | 引入 `audio_service`（或自写 media3 `MediaSessionService`）：通知栏/锁屏 播放/暂停/上一首/下一首/进度/封面；Android 12+ 媒体通知；`AudioFocusRequest`（AUDIOFOCUS_GAIN_TRANSIENT_MAY_DUCK 处理、来电暂停、永久丢失暂停）；`ACTION_AUDIO_BECOMING_NOISY` 耳机拔出暂停；蓝牙/线控媒体键 | L | 熄屏播放 30 分钟不中断；来电自动暂停、挂断可选恢复；耳机拔出暂停；通知栏/锁屏/蓝牙耳机按键可控 |
| P0-3 | 系统"打开方式"、文件关联与单实例 | IINA、mpv.net、mpv-android、nextplayer、TMPlayer | Android：`VIEW` intent-filter（`video/*`、`audio/*`、`application/octet-stream` 可选）+ `onNewIntent` + `singleTask`；桌面：解析命令行首参/多参，`window_manager` 已有窗口时激活并转发；Windows 注册表/安装器写关联，macOS `CFBundleDocumentTypes`，Linux `.desktop` MimeType；最小实现可先做"接收参数/Intent 并播放" | M | 文件管理器点视频可选 LstormPlayer 并播放；双击文件冷启动直达播放；已运行时再次双击在原窗口替换/追加播放 |
| P0-4 | 移除 INTERNET 权限与隐私最小化 | 项目定位（纯本地）+ 行业"零权限/零遥测"趋势 | 主 `AndroidManifest.xml` 删除 `INTERNET`（Flutter debug 清单会自动保留热重载用网络）；验证 release 本地播放、字幕、截图、PiP 全链路正常；README 增加隐私声明"不联网、无广告、无统计 SDK、不收集数据" | S | Release APK `aapt dump permissions` 无 INTERNET；飞行模式全功能可用；README 隐私声明可查 |
| P0-5 | 硬解策略、软解回退与错误恢复 | mpv-android、mpvEx、mpv.net、nextplayer | 设置页提供"解码：自动安全/硬件/软件"（mpv `hwdec=auto-safe` / 指定 / `no`）；记录上次播放失败文件与原因，启动/打开时自动降级并提示；监听内核 error/end 事件，坏文件弹 SnackBar 并自动跳到下一项；保留手动重试 | M | 构造/寻找一个硬解花屏样本，自动或一键回退软解后正常；删除中的文件/损坏文件不卡死且自动下一项 |
| P0-6 | 播放常亮与屏保/休眠抑制 | IINA、mpv.net、Screenbox | Android：`FLAG_KEEP_SCREEN_ON` 随播放状态（或 `wakelock_plus`）；桌面：mpv `stop-screensaver=yes`（media_kit 需确认透传，或原生 powerSaveBlocker）；暂停/退出/后台恢复系统行为；不使用 `WAKE_LOCK` 则移除该权限 | S | 手机播放 10 分钟不熄屏、暂停后按系统设置熄灭；桌面播放期间不触发屏保/休眠；退出播放页恢复 |
| P0-7 | GitHub Actions 四端矩阵 CI | 成熟项目通行做法（如 fvp 以 Actions 提供预构建） | `.github/workflows/ci.yml`：`flutter analyze`、`flutter test`、Android `build apk --split-per-abi`/`appbundle`；`windows`（windows-latest）、`linux`（ubuntu + GTK 依赖）、`macos`（macos-latest）矩阵构建；上传 artifacts；tag 触发 Release；缓存 pub/Gradle | M | push/PR 自动跑分析+测试；打 `v*` tag 后自动产出 Android 分 ABI APK/AAB、Windows zip、macOS dmg/zip、Linux tar.gz/AppImage，并能在 Release 下载 |
| P0-8 | 包体瘦身、正式签名与桌面安装包 | iina、tsukimi、mpv.net；Google Play 规范 | Android：`--split-per-abi` 或 AAB，按需裁掉 x86；release 开启 R8/资源压缩；keystore 走 GitHub Secrets（`key.properties` 仍不入库）；桌面：Windows Inno Setup/MSIX、macOS dmg（ad-hoc 或 Developer ID 公证说明）、Linux AppImage/Flatpak/deb；版本号统一 `1.x.y+n` | M | 单 ABI APK 体积下降 ≥50%（目标 arm64 ≤ 40 MB）；APK 使用正式签名（`apksigner verify`）；三端桌面各有一个可安装产物 |
| P0-9 | 测试金字塔与质量门禁 | 工程最佳实践（对照 nextplayer 等成熟原生项目） | 先抽象 `PlayerEngine` 接口 + Fake 实现（可注入 `PlayerController`）；补 `PlayerController` 状态机单测（续播阈值、自动字幕、AB 循环、播放列表边界、删除当前项）；关键页面 Golden/Widget 测试（首页、设置、播放控制条、皮肤）；`integration_test` 覆盖 打开→播放→手势→PiP→返回恢复；覆盖率门槛（core ≥ 60%）；PR 必须 CI 绿 | L | CI 中测试稳定全绿；新增 P0/P1 改动均带测试；核心模块覆盖率 ≥ 60%；无 flaky |
| P0-10 | 数据层迁移到 SQLite（带迁移） | nextplayer（Room）、animeko | `drift` 或 `sqflite` 建表：resume、playlist、recent、favorites、library_folders、library_files（含 uri/时长/大小/时间/封面缓存路径）；启动时从旧 SharedPreferences JSON 一次性迁移并保留回退开关；排序/查询下推到 SQL；SharedPreferences 仅存 AppSettings | M | 1 万条媒体记录冷启动加载 < 100 ms；旧版本用户升级不丢续播/收藏；迁移有测试与失败回滚 |

### 7.2 P1：核心播放体验对标（v1.1–v1.2，14 条）

| ID | 优化项 | 参考项目 | 实现要点 | 工作量 | 验收标准 |
| --- | --- | --- | --- | --- | --- |
| P1-1 | 进度条缩略图预览 | mpv_PlayKit（Thumbfast 思路）、mpv.net、IINA | 桌面 hover / 移动拖动时按时间点取帧（后台 libmpv 实例或 ffmpeg 缩略图带缓存到磁盘）；节流 + LRU 缓存；拖动气泡显示 "00:12:34 · 缩略图" | L | 拖动/悬停 300 ms 内显示缩略图；缓存目录有上限与清理；不卡主线程 |
| P1-2 | 章节、书签与时间点导航 | IINA、mpv.net、mpv | 读取 mpv `chapter-list` 在进度条打点与章节面板；支持跳转上一/下一章快捷键；自定义书签（时间+名称+备注）持久化；与 AB 循环、截图联动 | M | MKV 带章节文件可显示并跳转；书签重启后保留 |
| P1-3 | 画面比例、缩放、旋转、裁剪 | mpv-android、mpvEx、IINA、mpv.net | mpv 属性：`video-aspect-override`（原始/16:9/4:3/2.35:1）、`video-zoom`、`video-rotate`、`panscan`/裁剪；移动端加"锁定横屏/竖屏/跟随传感器"；手势放大画面（双指） | M | 4:3 老片、竖拍视频、宽银幕均无黑边错位；旋转后字幕/手势区域正确 |
| P1-4 | 音轨/字幕偏好按文件记忆 + 语言优先 | IINA、mpv.net、LLPlayer、NipaPlay | 记录每个媒体（按内容标识/大小+路径）的音轨与字幕选择（含"关闭字幕"）；新文件按语言偏好自动选（如 `zh`/`chi`/`chs`/`cht` 优先中文字幕，`jpn` 优先原声）；设置页可配置偏好顺序 | M | 重开同一文件恢复上次轨道；双语/多国字幕文件按偏好自动选中；"关闭字幕"被记住 |
| P1-5 | 字幕体验补齐（字体/样式/编码/双语） | LLPlayer、NipaPlay-Reload、mpv_PlayKit | 字幕设置扩展：字体族（含系统中文字体）、粗细、描边宽度、阴影、背景框、额外行距；ASS 强制/保留原样式开关；外挂字幕编码探测（BOM、UTF-8 校验、GBK/Big5 回退）并设置 `sub-codepage`；双语双字幕（`secondary-sid` + 第二字幕独立样式）；字幕搜索/微调步进 50 ms | L | GBK/Big5/UTF-16 的 SRT 打开不乱码；双字幕同屏显示；设置实时生效并持久化 |
| P1-6 | 音频进阶：延迟、均衡器、响度、音乐模式 | harmonoid、namida、mpv.net、IINA | 音频延迟 `audio-delay` ±；10 段均衡器（`af=lavfi=[equalizer=...]` 或 `superequalizer`）预设（流行/摇滚/人声/低音）；响度归一（`loudnorm`）开关；纯音频模式隐藏视频渲染；本地 LRC 歌词滚动（桌面侧栏/移动全屏歌词） | L | 音画不同步可 ±2s 修正并记忆；EQ 切换即时可听；音乐文件显示同步歌词；纯音频模式更省电 |
| P1-7 | 播放速度与音调细节 | mpvEx、REX-Player、mpv | 倍速面板 0.25–4.0（当前逻辑已 clamp 0.25–4.0，UI 需暴露完整档位）；确认 `audio-pitch-correction=yes`；长按 2x 松手恢复并可选"长按倍速值"；按文件记忆倍速（可选） | S | 0.25/0.5/0.75/1/1.25/1.5/2/3/4 均可设；变速不变调；长按恢复准确 |
| P1-8 | 播放统计与诊断 OSD | mpv、mpv.net、ImPlay、Flyleaf | 覆盖层显示：视频编码/分辨率/帧率/码率、音频编码/声道/采样率、hwdec 状态、丢帧、缓存；`stats` 快捷键；"复制诊断信息"/导出日志文件（脱敏路径）；问题反馈模板 | M | 播放页一键呼出统计；hwdec/丢帧数据来自 mpv 真实属性；日志可导出 |
| P1-9 | 桌面窗口状态记忆与系统媒体键/托盘 | IINA、mpv.net、Screenbox、Rise-Media-Player | 持久化窗口位置/大小/最大化/置顶/上次页面；启动时校验是否在多显示器范围内；媒体键（播放/暂停/上一首/下一首/音量）；Windows SMTC、Linux MPRIS、macOS Now Playing；托盘图标（播放/暂停/迷你/退出）；全屏自动隐藏鼠标；`preventClose` 记忆进度 | L | 重启恢复上次窗口；键盘媒体键可控；系统媒体面板显示曲目/封面与状态；托盘可切迷你 |
| P1-10 | 播放列表增强 | IINA、mpv.net、Screenbox | 拖拽排序（ReordableListView）；随机播放（洗牌队列不改原序）；"播完当前停止"模式；M3U/M3U8 导入导出；去重与失效文件清理；右键菜单（在文件管理器中显示、复制路径、属性、从列表移除）；Ctrl+O / Ctrl+Shift+O 打开文件/文件夹 | M | 排序/随机/导入导出/清理均可用且持久化；菜单在桌面与长按移动端都可达 |
| P1-11 | 媒体库升级：缩略图/搜索/排序/增量 | Ghosten-Player、NipaPlay、iris、mochi_player、animeko | 扫描迁移到 `Isolate.run`；生成并缓存视频首帧/封面（节流、失败占位图）；列表/网格切换；搜索（文件名模糊）、排序（名称/时间/大小/时长）、按文件夹分组；"继续观看/最近添加"；文件夹变化监听+手动刷新；空状态与加载骨架屏 | L | 2,000 文件目录扫描不阻塞 UI（< 1s 后台完成并出结果）；缩略图懒加载、滚动 60fps；搜索响应 < 200 ms |
| P1-12 | 移动端手势与屏幕适配完善 | mpvEx、nextplayer、iris | 双击左/右三分之一快退/快进 10s（中区播放暂停）；横向拖动显示目标时间气泡；亮度/音量 HUD 显示数值与图标；屏幕方向锁定；刘海/挖孔安全区；全屏沉浸式（Android 隐藏系统栏、滑动唤出）；边缘返回手势不误触进度 | M | 各手势互不冲突；安全区无遮挡；旋转不重建丢进度 |
| P1-13 | 失败与空状态体验 | 通用做法 | 统一 `AppNotice`/SnackBar 与可操作按钮（重试/换解码/播下一项/定位文件）；空文件夹、无权限、无播放列表、无收藏、无最近均有插图与引导按钮；启动恢复失败自动降级不阻塞 | S | 人为制造 权限拒绝/文件缺失/损坏 三类场景均有明确提示与出路 |
| P1-14 | 单曲/文件夹"投喂"快捷入口 | mpv.net、Screenbox | 首页"继续播放"大卡片、最近文件右键/长按菜单、文件管理器风格最近路径；桌面任务栏/Dock 最近文件；Android 桌面快捷方式（长按图标→最近播放）；Widget（可选） | M | 系统最近文件入口可直达播放；首页 1 次点击可继续观看 |

### 7.3 P2：画质、音频与工程架构（v1.2–v2.0，11 条）

| ID | 优化项 | 参考项目 | 实现要点 | 工作量 | 验收标准 |
| --- | --- | --- | --- | --- | --- |
| P2-1 | 验证并重做画质增强管线 | mpv、mpv_PlayKit、QMPlay2 | 逐项实测 `sharpen`、`deinterlace`、`brightness/contrast/saturation/gamma` 在当前 libmpv 版本的生效情况（`sharpen` 若已废弃/无效，改用 `vf=lavfi=[unsharp]` 或 `cas`）；补 `hue`；反交错模式（auto/yes/no）；参数全局 vs 当前文件覆盖；"原图对比"按键（长按看关闭增强前后） | M | 每个滑块均有肉眼可辨且可回退的效果；单测/手动验收表记录属性与版本 |
| P2-2 | HDR / Dolby Vision 与色调映射 | VisionMPV、Mpv-infinity、mpv_PlayKit、IINA | 检测 HDR10/HLG/DV 元数据；桌面 mpv `target-colorspace-hint`/`tone-mapping=bt.2390` 等选项与"直通/映射"开关；Android 侧核实 Surface HDR 能力并在不支持设备提示映射；提供 HDR→SDR 亮度调节预设 | L | 播放 HDR10 样片不过曝/不发灰；SDR 屏自动映射；设置可回退 |
| P2-3 | 着色器/滤镜预设（Anime4K/FSR/CAS） | mpv_PlayKit、mpv.net、MPV-EASY-Player | 内置精选 GLSL 着色器包（注意许可证）；预设"动漫（Anime4K 轻/中/重）""真人（CAS/FSRCNNX）""老片修复"；性能档位（低端机只用 CAS）；GPU 占用与发热提示；可导入用户 shader 目录 | L | 三种预设可切换且能关闭；低端设备默认安全档不卡顿；不支持的 GPU 自动禁用并说明 |
| P2-4 | 帧同步、补帧与流畅度 | Mpv-infinity、mpv_PlayKit、QMPlay2 | 桌面 `video-sync=display-resample` 与 `interpolation` 开关（防抖/司法）；高刷屏帧率匹配；Android 检测掉帧并提示切换 hwdec；启动时提示刷新率不匹配 | M | 24fps 影片在 60/120Hz 屏上无明显 judder（对比开启前后）；掉帧统计可量化 |
| P2-5 | 音频输出、声道与音量增强 | mpv.net、IINA、QMPlay2 | 5.1/7.1 下混立体声；`audio-channels` 设置；音量增强/夜间模式（`loudnorm` 或 `dynaudnorm`）；桌面选择输出设备（mpv `audio-device`）；播放增益 `replaygain`（音乐） | M | 5.1 样片默认下混正确不发闷；夜间模式人声清晰；桌面可切换输出设备 |
| P2-6 | 拆分 PlayerController 与 UI 大文件 | harmonoid、namida 等成熟项目的分层做法 | `PlayerController` 拆为 `PlaybackEngine`（封装 media_kit + 状态）、`PlaylistService`、`SubtitleService`、`ResumeService`、`LibraryRepository`、`SettingsRepository`；`player_page.dart` 拆 `VideoSurface/PlayerControls/TopBar/BottomBar/CenterHud/PlayerModals` 等组件；用接口 + 依赖注入便于测试与 mock | M | 单文件 ≤ 600 行；Controller 单测可不依赖真实 mpv 运行；analyze 0 issues |
| P2-7 | 局部刷新与性能 | 通用 Flutter 优化 | 5 秒 ticker 只更新进度相关组件（`ValueNotifier<Duration>`），避免 `notifyListeners` 引发整页重建；Slider 拖动本地态 + 节流 seek（~100ms）；列表 `itemExtent`/懒加载；启动耗时/首帧埋点本地日志 | M | Flutter DevTools 无超 16ms 帧；播放中每秒重建次数下降 ≥80%；拖进度不卡顿 |
| P2-8 | 国际化（zh_CN / en） | IINA、mpv.net、Screenbox | 引入 `flutter_localizations` + ARB（`gen-l10n`），替换全部硬编码中文；语言设置（跟随系统/中文/英文）；文件名/字幕 CJK 字体回退；日期/时长数字本地化；README 同步英文简介 | M | 中/英切换完整无漏词（`flutter gen-l10n` 0 未翻译 key）；RTL 不崩溃 |
| P2-9 | 可访问性与多形态适配 | mpv.net、Screenbox | 全部图标按钮加 `Semantics`/`tooltip`/`semanticLabel`；键盘 Tab 焦点顺序；高对比度与大字体不溢出；尊重"减少动画"；桌面最小窗 960×620 不溢出；平板/横屏布局校验 | M | `flutter test` a11y 指南无 warning；键盘可完成打开→播放→设置；字体 1.5x 不溢出 |
| P2-10 | 错误上报与性能预算（隐私优先） | 行业实践（对照 gander 的"offline/zero-permission"定位） | 默认完全关闭的崩溃日志本地环状缓存；用户手动"导出诊断包"（日志+设备信息+版本，不含路径/文件名）；CI 加入包体预算、启动测试（可选 `flutter drive` 性能轨迹）；README 透明说明 | M | 无任何自动联网上传；用户可一键导出/清除诊断数据；CI 校验 APK 体积阈值 |
| P2-11 | 依赖健康、许可证合规与 SBOM | 通用开源治理 | `pubspec.lock` 入库；`flutter pub outdated` 月度检查 / Dependabot；生成第三方许可证清单（Flutter `LicenseRegistry` 已有，补 `THIRD_PARTY_NOTICES`）；核实 libmpv/FFmpeg 分发变体的 LGPL/GPL 义务（动态链接、提供源码/许可文本）；免责声明与 `DISCLAIMER.md` 同步版本 | S | CI 产出许可证清单；Release 附第三方声明；许可证审查记录可追溯 |

### 7.4 P3：生态与差异化（v2.0+，可选项，8 条）

| ID | 优化项 | 参考项目 | 实现要点 | 工作量 | 验收标准 |
| --- | --- | --- | --- | --- | --- |
| P3-1 | Android TV / 遥控器 / 大屏 UI | OwnTV、mpvNova、mpv-android、TMPlayer | Leanback launcher banner、D-pad 焦点与遥控器按键映射（OK 播放暂停、左右快进快退、菜单呼出轨道）、10-foot UI 放大控制条、TV 模式设置 | L | 模拟器/真机 TV 上仅用遥控器可完成打开→播放→切轨→退出 |
| P3-2 | 可选 DLNA 投屏/接收（独立模块） | playbridge、Screenbox 生态、NymphCast | 保持核心零依赖，以可选插件/独立入口提供：本地网络投屏接收或发送；默认关闭、不引入在线内容入口 | L | 默认安装包不包含也正常；启用后局域网设备可发现并播放本地文件 |
| P3-3 | 可选 WebDAV/SMB/Jellyfin 媒体源 | NipaPlay、Ghosten、iris、mochi_player、tsukimi、Moonfin | 定位为"家庭媒体库扩展"而非在线影视：WebDAV/SMB 浏览、直连播放；Emby/Jellyfin 仅作为自有服务器客户端；功能可开关，保持"无内置在线资源"承诺 | XL | 默认关闭；开启后可浏览并播放自建服务器文件；不增加默认包体积（可选插件策略先评估） |
| P3-4 | 双语字幕/查词/翻译（学习增强） | LLPlayer、NipaPlay | 双语字幕（P1-5 已含基础版）扩展：划词查词、字幕导出、可选本地/自带 Key 的翻译；不默认联网、不默认发数据 | L | 离线可用；联网功能需用户显式开启并填 Key |
| P3-5 | 本地/网络弹幕与在线字幕（谨慎） | NipaPlay、Ghosten、Mpv-infinity | 与"纯本地播放器"定位冲突：建议**不做在线弹幕与在线资源**；最多做"用户自备本地字幕/弹幕文件自动加载（同名字幕已有，可加 `.xml` 弹幕）" | S/M | 若做，仅本地文件；默认关闭网络 |
| P3-6 | 兼容用户 mpv 配置与脚本（极客向） | mpv.net、MPV-EASY-Player、IINA、mpv_PlayKit | 设置页"高级"：导入 `mpv.conf` / `input.conf` 片段、只读加载用户着色器目录；关键冲突项（hwdec/vo）由 UI 接管；提供恢复默认 | L | 导入常见 mpv.conf 后核心选项生效；异常配置自动回退并提示 |
| P3-7 | 皮肤/主题生态 | mpv.net、IINA、Kodi、MPV-EASY-Player | 允许用户自定义配色 JSON（背景/主色/强调色/圆角/密度），跟随系统深浅色；导入导出主题文件；保持默认三皮肤 | M | 用户主题可导入生效、重启保留；深色/浅色切换无对比度问题 |
| P3-8 | 桌面托盘 / 桌面歌词 / 移动端小组件 | IINA、Rise-Media-Player、Screenbox | 系统托盘菜单（播放/暂停/迷你/退出）、全局快捷键（可选）、桌面歌词悬浮窗（音乐）、Android 桌面 Widget/快捷设置磁贴 | M | 托盘与悬浮歌词可控且不抢焦点；关闭后进程干净退出 |

---

## 8. 版本路线图与资源估算

| 版本 | 建议周期 | 范围 | 交付物 / 退出条件 |
| --- | --- | --- | --- |
| **v1.1「可用」** | 2–3 周 | P0-1 ~ P0-10；P1-4、P1-5（编码/字体/样式核心）、P1-9（窗口记忆+媒体键）、P1-10、P1-12（手势完善）、P1-13 | Android 真机可当默认播放器：SAF 选片、通知栏/锁屏/耳机可控、熄屏 30 分钟不断、系统"打开方式"可选；四端 CI 产物（正式签名 APK 分 ABI / AAB + 桌面安装包）；`analyze` 0、核心覆盖率 ≥60%、集成测试过 |
| **v1.2「好用」** | 3–4 周 | P1-1、P1-2、P1-3、P1-5（双语）、P1-6、P1-7、P1-8、P1-11、P1-14；P2-6、P2-7、P2-8、P2-9 | 体验追平 1k–5k Star 同类：进度条缩略图、章节/书签、比例/旋转/裁剪、双语字幕、音轨记忆、EQ/歌词、媒体库缩略图与搜索、播放统计 OSD；中英双语 UI；单文件 ≤600 行；无长帧 |
| **v2.0「画质与生态」** | 4–6 周 | P2-1 ~ P2-5、P2-10、P2-11；P3-1、P3-6、P3-7（按优先级取舍） | 画质增强可验证（HDR 色调映射/着色器预设/帧同步/EQ/下混）；TV 遥控器可用；可导入 mpv 配置；许可证清单与发布声明齐全 |
| **探索项** | 持续 | P3-2、P3-3、P3-4、P3-5、P3-8 | 以"可选插件、默认关闭"为原则评审，不破坏纯本地/无广告/轻量定位 |

**如果只能做 5 件事**（时间极有限时的最小投入顺序）：

1. P0-2（MediaSession + 前台服务 + 音频焦点）——决定后台能不能用；
2. P0-1（SAF/MediaStore）——决定选片与续播是否可靠；
3. P0-3 + P0-4（系统打开方式/单实例 + 去掉 INTERNET 权限）——决定能否当默认播放器与信任感；
4. P0-7 + P0-8（CI 四端构建 + 正式签名/分 ABI/桌面安装包）——决定能否被用户安装与持续迭代；
5. P1-3 + P1-5 + P1-4（比例旋转/字幕编码与样式/音轨记忆）——决定"全能播放器"手感是否对标经典桌面播放器的老用户预期。

---

## 9. KPI 与验收指标（建议纳入 CI/发布检查）

| 指标 | 目标值 |
| --- | --- |
| `flutter analyze` | 0 issues（error/warning/info 全 0，维持现状） |
| 自动化测试 | 单测 + Widget + 集成测试稳定全绿；`lib/core` 覆盖率 ≥ 60%，v2.0 目标 ≥ 70% |
| 包体 | arm64 单 ABI APK ≤ 40 MB（当前 fat 包 87.4 MB / 3 ABI，分 ABI 后预期降约 60–65%） |
| 启动与首帧 | 冷启动到首页可交互 ≤ 1.5 s；本地 1080p 首帧 ≤ 500 ms（中端真机与桌面基准机） |
| 后台稳定性 | 熄屏/切后台播放 30 分钟进程存活、无断音；来电/耳机拔出行为符合 P0-2 验收 |
| 大目录扫描 | 2,000 个文件扫描在后台 isolate 完成 ≤ 1 s，主线程无 > 16 ms 卡顿帧 |
| 崩溃与 ANR | 内部回归 0 崩溃/0 ANR；用户可选诊断导出能定位 Top 崩溃 |
| 四端产物 | 每次 tag 发布：Android（按 ABI APK + AAB）、Windows、macOS、Linux 全部构建成功并可安装运行 |
| 隐私 | Release 主清单无 INTERNET；无广告/统计 SDK；诊断默认关闭且不上传 |
| 可访问性 | 关键按钮 100% 有语义标签/tooltip；键盘可完成主流程；1.5x 字体不溢出 |

---

## 10. 不建议做的功能（守住产品边界）

- **在线影视资源、网盘搜索、磁力/BT、短视频刷流、直播聚合**：与"纯本地播放器"定位冲突，且带来版权与合规风险（对比样本中大量 TVBox/追剧类项目，不应跟风）。
- **在线弹幕、AI 字幕翻译作为默认功能**：可参考 LLPlayer/NipaPlay 做"可选本地文件/用户自备 Key"，不做默认联网组件。
- **广告、推荐位、弹窗、捆绑安装、强制账号、强制遥测**：这是用户流失到本项目的根因，任何版本都不应引入。
- **魔改内核或引入重型原生引擎**：libmpv 已覆盖全部格式；把精力投入在 mpv 属性/选项透传、系统集成与 UI 体验上，收益远大于换内核。
- **为"大而全"牺牲体积与稳定性**：v1.x 不同时做 SMB/Jellyfin/投屏/TV；先做实 P0/P1，再评估插件化。

---

## 11. 数据来源

- GitHub 仓库搜索 API（`search_repositories`）：查询时间 2026-12-17（UTC），查询式见第 2 节；50 个项目的 Star、最近活跃日期（`updated_at` 日期部分）与简介均来自本次返回结果。
- LstormPlayer 现状来自本仓库 v1.0.0 源码实测：`android/app/src/main/AndroidManifest.xml`、`android/app/src/main/kotlin/.../MainActivity.kt`、`lib/core/*`、`lib/ui/*`、`pubspec.yaml`、`test/*`、`README.md`。
- 所有项目链接可在第 3 节表格中直接访问；Star 为检索快照值，复核时可能变化。