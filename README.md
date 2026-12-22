<p align="center"><img src="assets/logo.png" width="220" alt="LstormPlayer"></p>

<h1 align="center">LstormPlayer</h1>

<p align="center"><b>纯粹 · 本地 · 全格式</b><br>一套 Dart 代码（Flutter + media_kit / libmpv）实现的纯本地跨端播放器，覆盖 Android 与 Windows / macOS / Linux。</p>

<p align="center">
  <a href="https://github.com/looomix/LstormPlayer/releases/latest"><img alt="Release" src="https://img.shields.io/github/v/release/looomix/LstormPlayer?style=flat-square"></a>
  <a href="LICENSE"><img alt="License" src="https://img.shields.io/badge/license-MIT-blue?style=flat-square"></a>
  <a href="DISCLAIMER.md"><img alt="Disclaimer" src="https://img.shields.io/badge/legal-disclaimer-lightgrey?style=flat-square"></a>
</p>

当前版本：**v2.2.2**（versionCode 10）

### v2.2.2 更新摘要（设置项改为下拉选择）
- **设置页**：硬件解码策略、均衡器、色调映射、GLSL 着色器、画面比例、字幕编码、画质预设统一改为紧行式下拉选择（标签在左、下拉在右），窄屏自动上下排列；语言与首选音轨 / 字幕也统一为同款下拉行，显著压缩纵向占空间。
- **播放设置面板**：画面 / 音频 / 字幕弹窗内的画质预设、画面比例、色调映射、着色器、均衡器与字幕编码同样改为下拉选择；旋转按钮与字幕颜色色块保留快捷操作。
- **一致性与测试**：抽取公共下拉组件 `StormSelectField` 并复用色调映射 / 字幕编码选项表；补齐 4 个界面标签的 10 种语言翻译；更新 12 张设置页黄金快照并新增下拉交互回归测试，110 项测试全部通过，静态分析零告警。

### v2.2.1 更新摘要（逻辑审查与缺陷修复）
- **字幕与歌词**：修复 `movie_zh.srt`、`movie[zh].srt`、`movie(chs).srt` 等同名语言标签字幕无法识别；补齐 `<影片名>.lrc` 歌词匹配；超长字幕探测按 UTF-8 字符边界采样，避免多字节字符截断误判编码；外挂主 / 副字幕加载失败不再误报成功，主轨与副轨互不覆盖。
- **播放控制**：耳机拔出 / 蓝牙断开仅暂停并记录续播，不再错误触发焦点恢复逻辑；长按 2× 临时倍速不再写回默认设置；重试打开不再重复累计播放次数；设置音量会记住上次音量；字幕开关、轨道记忆与自动字幕加载按顺序执行，避免互相覆盖。
- **播放列表与会话**：打开、切集、排序、去重、清理缺失文件统一串行防竞态；清空播放列表完整重置状态，重新打开同一文件可正常触发字幕 / 章节 / 歌词；恢复上次会话不重复计入播放统计。
- **窗口与稳定性**：最大化状态下进入迷你模式不再把全屏尺寸记为普通窗口尺寸；极小显示器窗口夹紧不抛异常；扫描 isolate 异常退出不会永久挂起；存储不可用时内存回退保持一致，损坏数据备份不再产生未捕获异常；应用退出前等待窗口尺寸落盘。
- **界面与本地化**：播放页移动端顶栏精简防窄屏溢出，字幕入口直达字幕标签页，字幕颜色行支持换行和大触控区；首页功能卡切换语言实时刷新；媒体库显示解析后的真实文件名；修正字幕首选语言下拉框非法值断言；`trArgs` 占位符参数含 `{1}` 时不再被二次替换；补齐 RTL 镜像内边距与定位；清理未使用代码、冗余设计常量与重复混淆规则。
- **测试**：109 项单测 / 组件 / 黄金快照全部通过，核心逻辑行覆盖率 76.5%，静态分析零告警。

### v2.2.0 更新摘要（不新增功能）
- **稳定性**：播放控制器拆分职责并加固销毁；打开 / 切集 / 切轨请求序号防竞态；硬解回退防重入；前后台 / 音频焦点策略化；存储写入去抖 + 退出强制落盘；损坏 JSON 备份自愈；桌面窗口按显示器可用区夹紧；快捷键在输入框 / IME 输入时不误触；媒体库后台扫描可取消、限并发、防抖。
- **性能与体积**：首帧占位后延迟初始化窗口；主题缓存 + 外观通知隔离；控制层流式刷新；列表懒构建与 RepaintBoundary；资源缓存裁剪上限；Android Release 开启 R8 与资源裁剪。
- **界面与可访问性**：修复横屏底部导航左侧留白；统一间距 / 圆角 / 字号常量；设置页分组与宽屏限宽；浅色皮肤对比度调整；播放控制层热区 / 语义标签；统一空状态；长词省略与 RTL 镜像内边距；系统状态栏 / 导航栏随皮肤同步。
- **测试门禁**：存储 / 竞态 / 生命周期 / 旋转 / 扫描取消单测，320dp 窄屏 + 2.0 倍字体回归，8 套皮肤与 10 种语言关键页面黄金快照，修复繁体中文 `zh-Hant` Locale 解析。

## 下载

所有安装包发布在 [GitHub Releases](https://github.com/looomix/LstormPlayer/releases/latest)：

| 平台 | 文件 | 说明 |
| --- | --- | --- |
| Android 7.0+ | `LstormPlayer-<版本>-android-arm64-v8a.apk` | 现代手机（64 位，推荐） |
| Android 7.0+ | `LstormPlayer-<版本>-android-armeabi-v7a.apk` | 老旧 32 位手机 |
| Android 7.0+ | `LstormPlayer-<版本>-android-x86_64.apk` | 模拟器 / x86 设备 |
| Android 7.0+ | `LstormPlayer-<版本>-android-universal.apk` | 通用包（全 ABI，体积较大） |
| Windows 10/11 x64 | `LstormPlayer-<版本>-windows-x64-portable.zip` | 解压后运行 `lstormplayer.exe`，免安装 |
| macOS 11+ | `LstormPlayer-<版本>-macos.zip` | 解压得到 `LstormPlayer.app`（未公证，需右键 → 打开） |
| Linux x64 | `LstormPlayer-<版本>-linux-x64.tar.gz` | 需系统已安装 `libmpv`（如 `mpv` / `libmpv2`） |

> 安装包由 GitHub Actions 自动构建（`.github/workflows/build.yml`）。APK 未配置正式签名时使用 Flutter 模板 debug 签名，仅便于侧载体验；正式分发请配置 `android/key.properties` 或仓库 Secrets。

## 核心功能

- **格式全**：MP4 / MKV / AVI / WMV / FLV / MOV / RMVB / RM / TS / M2TS / WEBM / VOB / MPG / 3GP；MP3 / FLAC / APE / AAC / M4A / WAV / WMA / OGG / OPUS / AC3 / DTS 等（libmpv / FFmpeg）
- **解码**：硬件解码策略可选，硬解失败自动回退软解；解码失败自动跳过；支持 `content://`（SAF）
- **系统集成**：Android「打开方式」、画中画（8.0+，12+ 自动进入）、音频焦点（来电自动暂停恢复）、播放常亮；桌面无边框标题栏、窗口位置 / 尺寸记忆、迷你模式、拖拽打开、命令行参数打开、自动隐藏鼠标；macOS / Linux 随包提供文件关联声明
- **播放**：0.25x–4.0x 倍速 + 音调修正、AB 循环、章节跳转与书签、画面比例 / 旋转 / 方向锁定、截图
- **音频**：音频延迟、6 组均衡器预设、响度归一化、多声道下混、音轨切换、按文件记忆音轨 / 字幕与首选语言
- **字幕**：同名字幕自动匹配、编码自动探测（UTF-8/16、GB18030、Big5、Shift_JIS）与手动指定、字号 / 位置 / 描边 / 字体 / 粗体 / 颜色 / 延迟、内嵌 ASS 样式保留开关、双语双字幕、LRC 歌词侧载与浮层；支持导入 `mpv.conf` 安全白名单项
- **画质**：亮度 / 对比度 / 饱和度 / 伽马 / 色相 / 锐化 / 反交错与 4 套预设、HDR 色调映射、GLSL 着色器预设、帧同步补帧
- **媒体库与播放列表**：文件夹扫描（后台 isolate）、搜索、排序、拖拽排序、去重、清理失效、M3U / M3U8 导入导出、随机播放
- **皮肤与语言**：8 套内置皮肤（经典蓝 / 暗夜黑 / 晨雾白 / 极光 / 翡翠 / 落日 / 樱花 / 海洋）+ 自定义主题 JSON 导入导出；10 种界面语言（简体中文、繁體中文、English、한국어、日本語、Русский、Deutsch、Français、Español、العربية，阿拉伯语自动 RTL 布局）
- **统计与诊断**：播放次数 / 时长统计与本地诊断导出
- **隐私**：Android 主清单**不申请 `INTERNET` 权限**，无广告、无弹窗、无在线资源、无自动更新

## 界面与品牌

- LOGO 与图标为 LstormPlayer 原创设计（蓝青风暴漩涡 + 播放键 + 英文渐变字标），见 `assets/logo.png`、`assets/logo_icon.png`，已同步生成 Android / Windows / macOS 全尺寸图标。
- 界面为原创深色媒体播放器布局：左侧导航 + 首页播放列表 / 媒体库 / 设置，播放页支持手势、快捷键与桌面迷你模式。
- 本项目与任何第三方播放器品牌及原软件均无关联，详见下方免责声明与 [DISCLAIMER.md](DISCLAIMER.md)。

## 关于

- 项目主页：<https://github.com/looomix/LstormPlayer>
- 发布页：<https://github.com/looomix/LstormPlayer/releases>
- 应用内「设置 → 关于」展示邮箱、发布页与仓库地址，点击即可复制。

## 平台支持

| 平台 | 最低版本 | 构建 | 说明 |
| --- | --- | --- | --- |
| Android | 7.0（API 24，arm64-v8a / armeabi-v7a / x86_64） | GitHub Actions | 真机实测：启动、打开方式、SAF、播放列表、续播、画中画 |
| Windows | 10 x64 | GitHub Actions | 产出 portable zip，内含 `lstormplayer.exe` |
| macOS | 11+ | GitHub Actions | 产出 `.app` zip |
| Linux | x64（GTK3） | 本地 / GitHub Actions | 产出 tar.gz，需系统 `libmpv` |

每次提交自动运行：`flutter analyze`、`flutter test`（105 个用例，含 8 套皮肤 × 10 种语言关键页面黄金快照、320dp 窄屏 + 2.0 倍字体回归、存储损坏自愈 / 竞态 / 生命周期单测）、核心逻辑覆盖率门禁（≥75%）、许可证检查，随后构建四端产物。

## 从源码构建

需要 Flutter 3.50+（验证环境 Flutter 3.50.3 / Dart 3.14.3）。

```bash
flutter pub get
flutter run -d windows | macos | linux | <android设备>
flutter build apk --release --split-per-abi    # 按 ABI 拆分 APK
flutter build apk --release                    # 通用 APK
flutter build windows --release                # build/windows/x64/runner/Release/
flutter build macos --release
flutter build linux --release
```

- Windows 需 VS 2022「使用 C++ 的桌面开发」；Linux 需 `clang cmake ninja-build pkg-config libgtk-3-dev liblzma-dev libmpv-dev`；macOS 需 Xcode。
- Android 正式签名：配置 `android/key.properties`，或 GitHub Secrets `ANDROID_KEYSTORE_BASE64 / STORE_PASSWORD / KEY_ALIAS / KEY_PASSWORD`。
- 推送 `v*` 标签触发 CI 构建并上传 Release 资产。

## 项目结构

```
lib/
├── main.dart                    # 入口：首帧占位 → 异步加载存储 → 延后初始化窗口与播放会话
├── core/
│   ├── player_controller.dart   # 播放内核封装与业务状态（生命周期 / 设置 / 外观通知）
│   ├── player_controller_*.dart # 按职责拆分的扩展：播放控制 / 播放列表 / 持久化 / 媒体库
│   ├── playback_guards.dart     # 请求序号、前后台与音频焦点策略、旋转归一化（纯逻辑可单测）
│   ├── models.dart              # 设置、皮肤、语言、书签、统计、轨道记忆、窗口状态
│   ├── storage.dart             # SharedPreferences 版本化 JSON 持久化（schema v2）
│   ├── legal.dart               # 应用名 / 版本 / 联系方式 / 中英文免责声明
│   ├── l10n/                    # 10 种语言翻译表与 tr()/trArgs() 运行时
│   ├── theme.dart               # 8 套内置皮肤 + 自定义主题
│   ├── subtitle_*.dart / lrc.dart / chapters.dart / eq.dart / m3u.dart / mpv_conf.dart
│   └── window_service.dart / playback_service.dart / pip_service.dart / intent_service.dart / device_picker.dart / media_scanner.dart
├── ui/
│   ├── app_shell.dart           # 外壳：标题栏 / 导航 / 拖拽 / 迷你模式
│   ├── player_page.dart         # 播放页：渲染 + 控制层 + 手势 + 快捷键 + 歌词 / 统计
│   ├── design.dart              # 间距 / 圆角 / 字号 / 最小 48dp 热区设计常量
│   ├── tabs/                    # 首页播放列表 / 媒体库 / 设置（防重复点击、分组、响应式）
│   └── widgets/                 # LstormLogo / 空状态 / 忙碌守卫 / 轨道与音画面板
test/                            # 11 个测试文件，105 个用例（含 test/goldens/ 18 张快照）
tool/check_coverage.sh           # 核心逻辑覆盖率门禁（排除展示层与 libmpv 原生控制器）
.github/workflows/build.yml      # 质检 + 四端构建 + Release
DISCLAIMER.md                    # 中英双语法律声明
THIRD_PARTY_NOTICES.md           # 第三方组件许可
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
- 桌面端尚未实现单实例：重复启动会打开新窗口，已运行实例不会接收新文件
- 数据层为 SharedPreferences 版本化 JSON；超大媒体库场景下查询能力有限
- Android 11+ 受分区存储限制，媒体库「文件夹扫描」可能读不到任意目录，建议使用系统文件选择器或「打开方式」
- 系统级对话框 / 原生菜单的文案由操作系统语言决定，界面语言切换作用于应用内文案
- iOS 未生成工程

## 致谢

[Flutter](https://flutter.dev) · [media_kit](https://github.com/media-kit/media-kit) · [libmpv / mpv](https://mpv.io) · [FFmpeg](https://ffmpeg.org)，以及 `file_picker`、`window_manager`、`desktop_drop`、`screen_brightness`、`shared_preferences`、`path_provider`、`audio_session`、`wakelock_plus` 等开源项目。

## 免责声明

**中文摘要**：LstormPlayer 为独立开发的开源本地媒体播放器，界面、LOGO、图标与代码均为原创，与任何第三方软件、品牌或公司无隶属、授权或合作关系。本软件仅提供本地媒体解码播放，不提供、不内置、不引导获取任何音视频内容；用户应确保所播放媒体来源合法并自行承担相应责任。本软件按「现状」（AS IS）提供，不附带任何明示或暗示担保，开发者与贡献者不对使用或无法使用本软件造成的任何直接或间接损失负责。第三方开源组件遵循各自许可。如认为内容侵权，请通过项目仓库 Issues 联系。

**English Summary**: LstormPlayer is an independently developed, open-source local media player; its UI, logo, icons, and code are original works, and it has no affiliation with or authorization from any third-party software, brand, or company. It only decodes and plays local media files and does not provide, embed, or facilitate access to any audio-visual content; users are solely responsible for ensuring the lawfulness of the media they play. THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, AND THE DEVELOPERS AND CONTRIBUTORS SHALL NOT BE LIABLE FOR ANY DIRECT, INDIRECT, INCIDENTAL, OR CONSEQUENTIAL DAMAGES ARISING FROM ITS USE. Third-party open-source components remain under their respective licenses. For infringement concerns, contact us via the project repository Issues.

完整条款见 [DISCLAIMER.md](DISCLAIMER.md) 与软件内「设置 → 关于 → 法律声明」。

## License

[MIT](LICENSE) © LstormPlayer contributors
