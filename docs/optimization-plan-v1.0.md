# LstormPlayer Competitive Benchmark and Optimization Recommendations (v1.0)

| Item | Details |
| --- | --- |
| Benchmark baseline | LstormPlayer v1.0.0 (Flutter 3.50.3 + media_kit 1.2.6 / libmpv) |
| Data date | 2026-12-17 (UTC; GitHub search snapshot) |
| Sample size | 50 similar projects with code pushes in the past year (`pushed:>2025-12-17`) |
| Selection criteria | Cross-platform / local media players, mpv/libmpv frontends, native Android video players, KMP/Compose Multiplatform players; Star count used as a proxy for "reputation / community recognition" |
| Related documents | `README.md`, `DISCLAIMER.md`, `docs/optimization-plan-v1.0.md` (this document) |

---

## 1. Executive Summary (TL;DR)

1. **The technology choice is sound and relatively rare**: At least 20 projects in the sample are explicitly built on mpv/libmpv; only a few, such as `namida` and `harmonoid`, cover Android + Windows/macOS/Linux with one Dart codebase while positioning themselves as "purely local + ad-free". LstormPlayer's P1–P4 feature set already covers the core capabilities of most 1k–5k Star projects (resume, subtitle matching, gestures, PiP, media library, skins, picture presets, AB repeat, screenshots, custom desktop title bar / mini mode / drag-and-drop / shortcuts). **The direction does not need to be overturned.**
2. **The biggest risk is "not yet usable as the default player", not missing features**: The Android app currently has no system "Open with" entry, no MediaSession/foreground service/audio focus, and the INTERNET permission is still declared in the main manifest; Android file selection relies on `file_picker` paths instead of SAF/MediaStore persistent URIs; the desktop app has no single-instance mode, file associations, or installers. For a player, **the completeness of system integration determines retention**, so all of these are P0.
3. **The "plays everything" expectation requires stronger controls**: Hardware/software decoding switching and failure fallback, aspect ratio/scaling/rotation, subtitle encoding detection (GBK/Big5) and dual subtitles, audio track language preference memory, chapters/bookmarks, progress-bar thumbnail previews, and playback statistics OSD are the most obvious gaps compared with `mpv-android`/`mpvEx`/`IINA`/`mpv.net`/`LLPlayer`, and among the highest-ROI P1 items.
4. **Picture enhancement is currently shallow**: Existing work centers on the `sharpen` property and brightness/contrast/saturation/gamma/deinterlace (see the picture settings application logic in `lib/core/player_controller.dart`). Compared with HDR tone mapping, shader pipelines (Anime4K/FSR/CAS), and frame sync/motion interpolation in `mpv_PlayKit`, `VisionMPV`, `Mpv-infinity`, and `QMPlay2`, the gap is largest; we recommend scheduling this for v2.0 and first verifying how each mpv property actually behaves on the target libmpv version.
5. **Engineering is a hidden weakness**: `lib/` is about 5,800 lines; `player_page.dart` is 1,254 lines, `player_home_tab.dart` 714 lines, `app_shell.dart` 639 lines, and `player_controller.dart` roughly 600–700 lines; there are only 18 unit tests, no widget/integration tests, no `.github` CI, and no official signing or multi-platform packages. **We recommend completing P0 (usability and release foundations) in v1.1, P1 (experience parity) in v1.2, and P2 (picture quality and architecture) plus P3 (ecosystem) in v2.0.**

---

## 2. Research Scope and Method

**Search approach**: GitHub repository search was used with the following query combinations to collect candidates, which were then manually deduplicated and filtered down to 50 by "relevance × Stars × activity in the past year":

- `topic:media-player pushed:>2025-12-17 stars:>300`
- `topic:video-player pushed:>2025-12-17 stars:>300`
- `language:Dart (player OR mpv OR video) pushed:>2025-12-17 stars:>30`, `language:Dart mpv pushed:>2025-12-17 stars:>20`
- `topic:mpv-player pushed:>2025-12-17 stars:>100`, `language:Kotlin mpv pushed:>2025-12-17 stars:>100`
- `language:Kotlin video player pushed:>2025-12-17 stars:>200`
- `repo:videolan/vlc`, `mpc-be in:name pushed:>2025-12-17`, `nova video player android pushed:>2025-12-17`

**Notes on methodology**:

- GitHub has no rating field for "best reviews"; this report uses **Star count** as a proxy for community recognition, combined with the activity threshold of "still pushing in the past year". Stars do not equal installs or user satisfaction.
- Closed-source or non-official-repository peers (such as PotPlayer) were excluded; Stars are snapshot values returned on 2026-12-17.
- "Reference project" only means the project's public description/topics demonstrate similar approaches for benchmarking inspiration; it does not represent a code-level audit of its implementation.

---

## 3. 50 Active Similar Projects from the Past Year

### 3.1 Flutter / Dart Cross-Platform Players (13 — closest peers)

| # | Project | Stars | Last active | Positioning and notable ideas |
| --- | --- | ---: | --- | --- |
| 1 | [namidaco/namida](https://github.com/namidaco/namida) | 7,147 | 2026-12-17 | Flutter music + video player for Android/iOS/Linux/macOS/Windows; rich features and mature multi-platform packaging |
| 2 | [harmonoid/harmonoid](https://github.com/harmonoid/harmonoid) | 4,854 | 2026-12-16 | Flutter desktop + mobile music player using libmpv/FFmpeg/taglib; benchmark for library and audio experience |
| 3 | [GhostenEditor/Ghosten-Player](https://github.com/GhostenEditor/Ghosten-Player) | 3,522 | 2026-12-17 | Flutter video player: cloud drive direct playback, metadata scraping, IPTV, file management, Android TV |
| 4 | [AimesSoft/NipaPlay-Reload](https://github.com/AimesSoft/NipaPlay-Reload) | 1,926 | 2026-12-17 | Flutter+Rust cross-platform local video player: danmaku, multi-format subtitles, multiple audio tracks, Emby/Jellyfin |
| 5 | [media-kit/media-kit](https://github.com/media-kit/media-kit) | 1,865 | 2026-12-17 | The cross-platform playback core used by LstormPlayer (Flutter/Dart + libmpv); watch its issues and upgrade cadence |
| 6 | [Moonfin-Client/Moonfin-Core](https://github.com/Moonfin-Client/Moonfin-Core) | 1,379 | 2026-12-17 | Flutter all-platform Jellyfin client; multi-platform single codebase and library organization |
| 7 | [CKopoer/BiliSail](https://github.com/CKopoer/BiliSail) | 1,251 | 2026-12-17 | Flutter cross-platform Bilibili client built on mpv; unified desktop/mobile look and feel |
| 8 | [nini22P/iris](https://github.com/nini22P/iris) | 542 | 2026-12-16 | Flutter lightweight video player (Android/Windows, WebDAV); its "lightweight" positioning is close to ours |
| 9 | [kbykb/CupO-X](https://github.com/kbykb/CupO-X) | 320 | 2026-12-17 | Flutter all-platform minimalist cinema player (media-kit/mpv); modern cinema-style UI |
| 10 | [Ahurein/rein_player](https://github.com/Ahurein/rein_player) | 286 | 2026-12-09 | Flutter video player (Linux/macOS), PotPlayer style, clean UI |
| 11 | [TraceApps/fathom](https://github.com/TraceApps/fathom) | 164 | 2026-12-17 | Flutter desktop Jellyfin client with libmpv; desktop information-architecture reference |
| 12 | [sen-to/mochi_player](https://github.com/sen-to/mochi_player) | 116 | 2026-12-15 | Flutter macOS/Windows library player: local/WebDAV/SMB + TMDB |
| 13 | [mangeshghodke/DreamPlayer](https://github.com/mangeshghodke/DreamPlayer) | 95 | 2026-12-17 | Flutter cross-platform video player: Dolby Vision/HDR, SMB/WebDAV/Jellyfin/Plex |

### 3.2 Android / Kotlin / Compose Multiplatform Players (17)

| # | Project | Stars | Last active | Positioning and notable ideas |
| --- | --- | ---: | --- | --- |
| 14 | [open-ani/animeko](https://github.com/open-ani/animeko) | 22,625 | 2026-12-17 | 100% Kotlin/Compose Multiplatform anime player (Android/iOS/Desktop); KMP architecture and multi-platform experience benchmark |
| 15 | [anilbeesetti/nextplayer](https://github.com/anilbeesetti/nextplayer) | 4,928 | 2026-12-17 | Native Android video player: Compose + Media3/FFmpeg + Room with complete system integration |
| 16 | [nova-video-player/aos-AVP](https://github.com/nova-video-player/aos-AVP) | 4,888 | 2026-12-16 | Main repository of NOVA, a long-standing open-source Android local/network library video player |
| 17 | [mpv-android/mpv-android](https://github.com/mpv-android/mpv-android) | 3,783 | 2026-12-16 | The canonical native Android libmpv player; comprehensive hardware decoding/subtitle/protocol support |
| 18 | [marlboro-advance/mpvEx](https://github.com/marlboro-advance/mpvEx) | 2,888 | 2026-12-16 | mpvKt branch using Compose Material3 + mediainfo/mpv/JNI; modern Android mpv frontend |
| 19 | [moneytoo/Player](https://github.com/moneytoo/Player) | 2,855 | 2026-12-16 | Minimalist yet polished Android ExoPlayer video player; a "fewer features, more reliability" trade-off |
| 20 | [NihilDigit/piko](https://github.com/NihilDigit/piko) | 1,866 | 2026-12-17 | KMP/Compose Multiplatform + mpv (Android/iOS/Windows/macOS/Linux) |
| 21 | [abdallahmehiz/mpvKt](https://github.com/abdallahmehiz/mpvKt) | 1,335 | 2026-12-15 | mpv player written in Jetpack Compose |
| 22 | [mpvRex/REX-Player](https://github.com/mpvRex/REX-Player) | 998 | 2026-12-16 | Modern Android video player using Compose + libmpv |
| 23 | [ahXN00/OwnTV](https://github.com/ahXN00/OwnTV) | 977 | 2026-12-16 | Compose for TV with ExoPlayer+mpv dual-engine IPTV; TV interaction reference |
| 24 | [playbridgeapp/playbridge](https://github.com/playbridgeapp/playbridge) | 428 | 2026-12-15 | Open-source casting suite (Android TV/Apple TV/desktop/DLNA, local network, no account) |
| 25 | [yuroyami/syncplay-mobile](https://github.com/yuroyami/syncplay-mobile) | 414 | 2026-12-15 | Kotlin + Compose Multiplatform Syncplay client with ExoPlayer+mpv |
| 26 | [dracu-lah/TMPlayer](https://github.com/dracu-lah/TMPlayer) | 296 | 2026-12-16 | Compose Multiplatform (TV/phone/desktop) with ExoPlayer+mpv dual engines |
| 27 | [ZHINFINITY/Mpv-infinity](https://github.com/ZHINFINITY/Mpv-infinity) | 287 | 2026-12-16 | Android MPV+Media3: motion interpolation up to 120fps, HDR/Dolby Vision, AI subtitle translation |
| 28 | [zmz125000/LocalViewer](https://github.com/zmz125000/LocalViewer) | 278 | 2026-12-16 | Android local/SMB/WebDAV folder and media library player |
| 29 | [Laskco/mpvNova](https://github.com/Laskco/mpvNova) | 204 | 2026-12-16 | Android TV-first fork of mpv-android with codec tools |
| 30 | [music-assistant/mobile-app](https://github.com/music-assistant/mobile-app) | 806 | 2026-12-17 | Official KMP + Compose Multiplatform client; KMP project organization reference |

### 3.3 Desktop / Core / Traditional All-in-One Players (20)

| # | Project | Stars | Last active | Positioning and notable ideas |
| --- | --- | ---: | --- | --- |
| 31 | [iina/iina](https://github.com/iina/iina) | 47,563 | 2026-12-17 | Modern macOS mpv player; benchmark for macOS experience and system integration |
| 32 | [mpv-player/mpv](https://github.com/mpv-player/mpv) | 38,635 | 2026-12-17 | The core we use; authoritative source for properties/options/scripting capabilities |
| 33 | [xbmc/xbmc](https://github.com/xbmc/xbmc) | 21,634 | 2026-12-17 | Kodi all-platform media center; benchmark for library/skin/add-on ecosystem |
| 34 | [videolan/vlc](https://github.com/videolan/vlc) | 20,856 | 2026-12-17 | VLC all-platform universal player; brand and engineering baseline for "plays anything" |
| 35 | [hooke007/mpv_PlayKit](https://github.com/hooke007/mpv_PlayKit) | 7,921 | 2026-12-17 | mpv config/shader/filter collection (Anime4K, etc.); representative of the picture-quality and subtitle tinkering community |
| 36 | [mpvnet-player/mpv.net](https://github.com/mpvnet-player/mpv.net) | 5,644 | 2026-12-17 | Modern Windows mpv GUI; mature menu metadata, config compatibility, and system integration |
| 37 | [umlx5h/LLPlayer](https://github.com/umlx5h/LLPlayer) | 4,896 | 2026-12-16 | Language-learning player: dual subtitles, AI subtitles, real-time translation, OCR |
| 38 | [huynhsontung/Screenbox](https://github.com/huynhsontung/Screenbox) | 4,836 | 2026-12-17 | LibVLC UWP player; MediaPlayer-style modern UI |
| 39 | [Aleksoid1978/MPC-BE](https://github.com/Aleksoid1978/MPC-BE) | 4,840 | 2026-12-17 | Classic Windows universal player MPC-BE; deep decoding/rendering/subtitle engineering |
| 40 | [tsukinaha/tsukimi](https://github.com/tsukinaha/tsukimi) | 3,113 | 2026-12-16 | Rust + GTK4 Linux Jellyfin client using mpv playback |
| 41 | [vzhd1701/gridplayer](https://github.com/vzhd1701/gridplayer) | 2,202 | 2026-12-16 | Multi-video side-by-side synchronized player (libvlc/PyQt) |
| 42 | [celluloid-player/celluloid](https://github.com/celluloid-player/celluloid) | 1,500 | 2026-12-16 | GTK4/libadwaita mpv frontend; Linux desktop integration reference |
| 43 | [422658476/MPV-EASY-Player](https://github.com/422658476/MPV-EASY-Player) | 1,469 | 2026-12-17 | User-friendly modern mpv-based player (multi-platform) |
| 44 | [raynedotstudio/Rise-Media-Player](https://github.com/raynedotstudio/Rise-Media-Player) | 1,217 | 2026-12-16 | Modern WinUI 3 Windows player (mpv/VLC, lrclib lyrics) |
| 45 | [zaps166/QMPlay2](https://github.com/zaps166/QMPlay2) | 1,211 | 2026-12-11 | Qt + FFmpeg universal player: hardware decoding, video filters, Vulkan |
| 46 | [itisyang/playerdemo](https://github.com/itisyang/playerdemo) | 1,184 | 2026-12-17 | Qt+FFmpeg+SDL2 PotPlayer-style player tutorial project; player foundation architecture reference |
| 47 | [mpc-qt/mpc-qt](https://github.com/mpc-qt/mpc-qt) | 1,183 | 2026-12-15 | MPC-style Qt + libmpv frontend |
| 48 | [Rafostar/clapper](https://github.com/Rafostar/clapper) | 983 | 2026-12-09 | Modern GNOME GStreamer player; hardware acceleration and GTK4 experience |
| 49 | [SuRGeoNix/Flyleaf](https://github.com/SuRGeoNix/Flyleaf) | 934 | 2026-12-16 | .NET FFmpeg/DirectX media engine; HDR/Dolby Vision, RTSP, BT streaming |
| 50 | [tsl0922/ImPlay](https://github.com/tsl0922/ImPlay) | 794 | 2026-12-12 | ImGui + libmpv cross-platform desktop player, geek-oriented/lightweight |

### 3.4 Eight Common Trends Distilled from the 50 Samples

1. **Core concentration**: mpv/libmpv is the de facto standard for open-source player frontends (at least 20 projects in the sample explicitly use mpv/libmpv); the rest use VLC/FFmpeg/Media3/GStreamer. LstormPlayer's choice of libmpv is correct.
2. **One codebase, many platforms is the mainstream growth path**: `animeko` (22.6k), `piko`, `music-assistant/mobile-app`, `TMPlayer`, and `syncplay-mobile` use KMP/Compose Multiplatform; `namida`, `harmonoid`, and `NipaPlay` use Flutter. Our Flutter route is squarely in the mainstream.
3. **Deep system integration determines retention**: Notification/lock-screen/headset controls, picture-in-picture, SAF/MediaStore, file associations, media keys, and TV remotes form the common foundation of leading projects.
4. **Subtitles are the main differentiation battleground**: The bar has moved from "can load" to encoding detection, ASS styles, dual subtitles (LLPlayer), AI translation (LLPlayer, Mpv-infinity), and danmaku (NipaPlay, Ghosten).
5. **Demand from picture-quality enthusiasts is real**: mpv_PlayKit (7.9k), VisionMPV, Mpv-infinity, and mpv.net all treat HDR/Dolby Vision, shaders, motion interpolation, and deinterlacing as core selling points.
6. **The media library is becoming the second interface**: Poster walls, continue watching, recently added, folder aggregation, favorites, and search are high-frequency features in Ghosten/NipaPlay/iris/mochi_player/animeko/tsukimi.
7. **The boundary between "local" and "network" is blurring**: WebDAV, SMB, Jellyfin/Emby, and IPTV appear extensively in the sample. Sticking to "purely local" is a differentiator for LstormPlayer, but we should consciously define "what we do not do" and push the local experience to the extreme.
8. **Release engineering is table stakes**: Multi-platform artifacts (APK/AAB, desktop installers), CI pre-builds, and release notes are standard for mature projects; we currently only have a local fat APK with a debug signature.

---

## 4. LstormPlayer v1.0.0 Status Inventory (Benchmark Baseline)

**Already available (P1–P4)**:

- Core: Flutter + media_kit (libmpv/FFmpeg), all-format audio/video, hardware decoding enabled by default, actual decoding path determined by the underlying layer.
- P1: Resume memory (persisted about every 5 seconds, cleared near the end), automatic same-name subtitle matching (language/dual-subtitle suffix priority), subtitle font size/position/delay, mobile gestures (single tap/double tap/long press 2x/horizontal drag for seek/vertical drag on left or right for brightness and volume), Android picture-in-picture (button + auto mini window on Home), background audio playback.
- P2: Custom desktop borderless title bar (drag/double-click maximize/pin/mini mode/minimize/maximize/close), drag-and-drop opening for files/folders/subtitles, keyboard shortcuts, persistent playlist/volume/speed/loop/skin/picture settings.
- P3: Recursive folder scanning (depth 6, 2,000-file limit), favorites, recently played, resume progress display; multiple built-in skins + custom theme JSON.
- P4: Picture presets (Standard/Vivid/Cinema/Sharp) + brightness/contrast/saturation/gamma/sharpen/deinterlace, AB segment repeat, screenshots.
- Quality: `flutter analyze` 0 issues, `flutter test` 18 tests passing; original logo and icons for three platforms; Chinese-English disclaimer, MIT license, complete README.

**Code and engineering status (as re-verified in this review)**:

| Item | Current status |
| --- | --- |
| Code size | `lib/` about 5,800 lines / 20 Dart files; `player_page.dart` 1,254 lines, `player_home_tab.dart` 714 lines, `app_shell.dart` 639 lines, `player_controller.dart` about 600–700 lines, `settings_tab.dart` 551 lines |
| State management | Singleton `PlayerController extends ChangeNotifier` handles playback, playlist, subtitles, picture, library, favorites, and resume all at once |
| Data layer | Everything stored as JSON in `SharedPreferences` (settings, resume, playlist, recent, favorites, library folders); only settings have a version field |
| Directory scanning | `scanMediaFolder` is async-recursive but still runs on the main isolate; no cache/incremental update when opening the library |
| Android manifest | Declares `INTERNET`, `WAKE_LOCK`, `READ_MEDIA_VIDEO/AUDIO`, `READ_EXTERNAL_STORAGE(≤32)`; `MainActivity` is `singleTop`, no `VIEW` intent-filter; no `onNewIntent`; PiP fixed at 16:9, no PiP actions/Android 12 auto-enter parameters |
| Playback system integration | No MediaSession, no foreground service notification, no audio focus/headset unplug handling, no system media keys/SMTC/MPRIS |
| File access | `file_picker` returns paths (may fall back to cache copies on Android; cold-start resume depends on absolute paths, fragile under scoped storage) |
| Desktop window | Fixed initial size 1240×780; size/position before mini mode kept in memory only and not restored on restart; no file associations/single instance/tray/installers |
| Tests and CI | 2 test files with 18 unit tests; no widget/golden/integration tests; no `.github` workflow |
| Dependencies | No i18n (`flutter_localizations`/`intl`), no `wakelock_plus`, no `audio_service`/`just_audio`, no database, no media session |
| Release artifacts | `dist/LstormPlayer-v1.0.0-android.apk`: 87.4 MB universal package (arm64-v8a/armeabi-v7a/x86_64), debug-signed; no desktop installers (local machine lacks VS C++/Xcode/Linux toolchains) |

---

## 5. Benchmark Matrix: 20 Key Capability Dimensions

| # | Capability dimension | Common practice among leaders (representative projects) | LstormPlayer v1.0.0 status | Gap |
| --- | --- | --- | --- | --- |
| 1 | Core and format coverage | libmpv / FFmpeg / VLC / Media3, all formats + hardware decoding (mpv-android, mpvEx, IINA, Screenbox) | media_kit + libmpv, all formats, hardware decoding by default | On par |
| 2 | One codebase, many platforms | Flutter (namida, harmonoid) or KMP/Compose MP (animeko, piko) | Flutter single codebase covering Android + 3 desktop targets | On par / slightly ahead (desktop code written but not compiled in CI) |
| 3 | Resume and subtitle matching | Auto-resume, automatic same-name subtitle loading (IINA, mpv.net, NipaPlay) | Implemented, with language/dual-subtitle suffix weighting | On par |
| 4 | Gestures / PiP / background playback | Rich gestures, interactive PiP, background guaranteed by MediaSession + foreground service (mpv-android, nextplayer, moneytoo/Player) | Gestures complete, basic PiP; **no MediaSession/foreground service/audio focus** | Partial with critical gaps |
| 5 | Desktop UX (title bar/mini mode/drag-and-drop/shortcuts) | Borderless custom-drawn title bar, mini mode, drag-and-drop, shortcuts (mpv.net, IINA, MPV-EASY-Player) | Implemented (needs real desktop regression) | On par |
| 6 | Media library | Poster/thumbnail grid, search, sorting, incremental scanning, continue watching (Ghosten, NipaPlay, iris, mochi_player, animeko) | Folder scan + favorites + recent; no thumbnails/search/sorting/incremental/background isolate | Partial with obvious gap |
| 7 | Skins / picture presets / AB repeat / screenshots | mpv.net, IINA, and MPV-EASY-Player offer theme and OSD customization | Three skins, four presets, AB repeat, screenshots | On par |
| 8 | System "Open with" and single instance | Android VIEW Intent, desktop file associations, CLI arguments, single-instance forwarding (mpv.net, IINA, mpv-android, nextplayer) | **All missing** (only in-app buttons/drag-and-drop) | Missing (P0) |
| 9 | Android storage access | SAF/MediaStore, persistent URIs, scoped-storage compatibility (nextplayer, NOVA, LocalViewer, mpv-android) | `file_picker` paths + absolute-path persistence | Missing (P0) |
| 10 | Notification/lock-screen/headset/Bluetooth controls | MediaSession + notification (moneytoo/Player, mpv-android, OwnTV) | **Missing** | Missing (P0) |
| 11 | Hardware decode policy and error recovery | Hardware/software switching, failure fallback, crash/corrupt-file skipping, diagnostic logs (mpv-android, mpvEx, mpv.net) | Relies only on default hwdec; no switching/fallback/diagnostics UI | Missing (P0) |
| 12 | Keep screen on / screensaver inhibition | Stay awake during playback, inhibit screensaver on desktop (IINA, mpv.net, Screenbox) | Declares `WAKE_LOCK` but code never uses it; no `stop-screensaver` handling seen | Missing (P0) |
| 13 | Progress preview / chapters / bookmarks | Hover/drag thumbnails, MKV chapters, bookmarks (mpv_PlayKit, mpv.net, IINA) | None | Missing (P1) |
| 14 | Aspect ratio / scaling / rotation / cropping | Original/16:9/4:3/fill/crop, zoom, rotate (mpv-android, mpvEx, IINA, mpv.net) | None | Missing (P1) |
| 15 | Advanced subtitles | Font/outline/background, ASS styling, encoding detection, dual subtitles (LLPlayer, NipaPlay, mpv_PlayKit) | Font size/position/delay/track switching/external loading; nothing else | Partial (P1) |
| 16 | Advanced audio | Audio track preference memory, audio delay, equalizer, loudness normalization, lyrics (harmonoid, namida, mpv.net, IINA) | Volume/mute/speed; nothing else | Missing (P1) |
| 17 | Advanced picture quality | HDR/Dolby Vision, tone mapping, shaders (Anime4K/FSR/CAS), frame sync/motion interpolation (mpv_PlayKit, VisionMPV, Mpv-infinity, QMPlay2) | Only brightness/contrast/saturation/gamma/sharpen/deinterlace properties | Large gap (P2) |
| 18 | Playlist management | Drag-to-reorder, M3U import/export, deduplication, missing-file cleanup, shuffle/stop-after-current (IINA, mpv.net, Screenbox) | Add/jump/remove/clear + sequential/loop/single-track | Partial (P1) |
| 19 | Desktop system integration | Window state memory, media keys, SMTC/MPRIS, tray, hide cursor in fullscreen (IINA, mpv.net, Screenbox, Rise-Media-Player) | Title bar/pin/mini mode; window state not persisted, nothing else | Missing (P1) |
| 20 | Engineering and release | Multi-platform CI, official signing, split ABI/AAB, desktop installers, test pyramid, i18n, accessibility, database layer | Local fat APK only (debug-signed), 18 unit tests, no CI, hard-coded Chinese, SharedPreferences JSON | Missing (P0/P2) |

**Summary**: Of the 20 dimensions, 5 are on par or slightly ahead, 4 are partially present, and 11 are missing or clearly behind; 6 of them are P0 items required for a "qualified default player" (items 8–12 plus the release portion of item 20).

---

## 6. Key Gap Diagnostics (Top 10)

1. **Android storage model is unreliable**: `file_picker` often returns cache-copy paths or session-only paths on Android, while `AppStorage` persists absolute paths and resume keys; after upgrades, cache clearing, or restarts, lists and resume break, and copying large files (multi-GB movies) into cache can exhaust storage. → Switch to SAF (`ACTION_OPEN_DOCUMENT` / `ACTION_OPEN_DOCUMENT_TREE` + `takePersistableUriPermission`) or MediaStore queries; add `content://` playback support (can libmpv play `content://`? Verify media_kit's fd/URI support on Android; common approaches use `fd://` or a proxy copy; nextplayer/mpv-android open fds through Android's native ContentResolver).
2. **Background playback is "pseudo-background"**: Without a foreground service and MediaSession, Android 8+ may reclaim the process minutes after backgrounding; without audio focus, calls/other apps do not auto-pause playback; headset unplug does not pause; lock-screen/notification/Bluetooth headset buttons cannot control playback. → Integrate `audio_service` (or a custom media3 `MediaSessionService`) so the native side owns the playback session and notification while media_kit callbacks sync state.
3. **Not a system-recognized "player"**: `AndroidManifest.xml` has no `VIEW` + `video/*`/`audio/*` intent-filter and `MainActivity` lacks `onNewIntent`; desktop has no file associations, CLI arguments, or single instance. Tapping a video in a file manager will not offer LstormPlayer. → This is the minimum bar for being a "default player".
4. **Permission and privacy positioning conflict**: The main manifest declares `INTERNET` (usually unnecessary for local media_kit playback), conflicting with the "purely local, ad-free" selling point; `WAKE_LOCK` is declared but unused; there is no privacy statement. → Remove `INTERNET` (keep it only in debug/profile manifests for Flutter hot reload), actually use keep-awake capability, and add a "zero network / zero telemetry" commitment to README.
5. **No fallback when things go wrong**: No automatic software fallback on hardware-decode failure, no "corrupt file/unsupported format → prompt → auto-play next item", and no mpv log/statistics entry point. Users facing artifacts/black screen/no audio can only uninstall. → Build `PlayerDiagnostics` (hwdec, codec, fps, dropped frames, cache) + error event stream + log export.
6. **Missing control for an "all-format player"**: Aspect ratio/cropping/rotation/scaling, channel/audio delay, subtitle encoding (many GBK SRTs in China), dual subtitles, and audio language preference memory. These are the most direct "feel" gaps when veteran users of classic desktop players switch devices.
7. **The media library is just a "file list"**: No thumbnails, no search/sorting, no incremental indexing, scanning on the main isolate; experience degrades as files grow. Refer to `Ghosten-Player`, `NipaPlay`, `iris`, and `mochi_player` for grids/posters/continue watching.
8. **Data layer ceiling**: Storing JSON lists in shared preferences means full serialization on every read/write once entries reach thousands, with no database migration capability. → SQLite (drift/sqflite) + schema version; keep only lightweight settings in SharedPreferences.
9. **Oversized UI files and whole-tree rebuilds**: `player_page.dart` is 1,254 lines; `_tick` calls `notifyListeners` every 5 seconds, and if listened to by the whole page it causes whole-tree rebuilds/progress jitter. → Split widgets; use local `ValueListenable`/`StreamBuilder` for position/buffering; split the controller into services.
10. **Unable to prove "the other end runs"**: Desktop code only passed `analyze` and has not been compiled in CI; Android only has a fat APK with debug signing. → Build a four-platform GitHub Actions matrix + official signing Secrets + release packages/install instructions; turn "desktop build succeeds" from a claim into a verifiable artifact.

---

## 7. Recommended Optimization Plan (43 Items, Prioritized)

> Effort: **S** ≈ 0.5–1 day, **M** ≈ 2–4 days, **L** ≈ 1–2 weeks (rough estimate for one developer familiar with the codebase).
> Acceptance criteria for each item should be testable and paired with at least 1 automated test or manual regression checklist item.

### 7.1 P0: First Become a "Qualified Default Player" (v1.1 must-have, 10 items)

| ID | Optimization | Reference projects | Implementation notes | Effort | Acceptance criteria |
| --- | --- | --- | --- | --- | --- |
| P0-1 | Switch Android to SAF/MediaStore + persistent URIs | nextplayer, NOVA, mpv-android, LocalViewer | Native bridge for `ACTION_OPEN_DOCUMENT_TREE` (folders) and `ACTION_OPEN_DOCUMENT` (multi-file selection) with `takePersistableUriPermission`; change media model from absolute paths to `MediaUri` (uri + display name + optional local path); playback obtains an `fd` via `ContentResolver.openFileDescriptor` and hands it to the core; cache paths only as temporary fallback | L | Selecting a 5 GB file creates no cache copy; lists and resume still play after process kill and cold start; passes on physical devices/emulators from Android 10–15 |
| P0-2 | MediaSession + foreground service + audio focus | moneytoo/Player, mpv-android, OwnTV | Introduce `audio_service` (or write a media3 `MediaSessionService`): notification/lock-screen play/pause/previous/next/progress/cover art; Android 12+ media notification; `AudioFocusRequest` (AUDIOFOCUS_GAIN_TRANSIENT_MAY_DUCK handling, pause on calls, pause on permanent loss); `ACTION_AUDIO_BECOMING_NOISY` pause on headset unplug; Bluetooth/wired media keys | L | Screen-off playback lasts 30 minutes without interruption; calls auto-pause and can optionally resume after hang-up; headset unplug pauses; notification/lock-screen/Bluetooth headset buttons work |
| P0-3 | System "Open with", file associations, and single instance | IINA, mpv.net, mpv-android, nextplayer, TMPlayer | Android: `VIEW` intent-filter (`video/*`, `audio/*`, optional `application/octet-stream`) + `onNewIntent` + `singleTask`; desktop: parse first/multiple CLI arguments, activate an existing `window_manager` window and forward; Windows registry/installer associations, macOS `CFBundleDocumentTypes`, Linux `.desktop` MimeType; minimum viable version can start with "receive arguments/Intent and play" | M | Tapping a video in a file manager can choose LstormPlayer and play; double-clicking a file cold-starts straight into playback; double-clicking again while running replaces/appends in the existing window |
| P0-4 | Remove INTERNET permission and minimize privacy footprint | Project positioning (purely local) + industry "zero permission/zero telemetry" trend | Remove `INTERNET` from the main `AndroidManifest.xml` (Flutter debug manifest keeps network for hot reload automatically); verify release local playback, subtitles, screenshots, and PiP end-to-end; add privacy statement to README: "no network, no ads, no analytics SDK, no data collection" | S | Release APK `aapt dump permissions` has no INTERNET; all features work in airplane mode; README privacy statement is visible |
| P0-5 | Hardware decode policy, software fallback, and error recovery | mpv-android, mpvEx, mpv.net, nextplayer | Settings page offers "Decoding: auto-safe/hardware/software" (`hwdec=auto-safe` / specified / `no`); record the last failed file and reason, auto-degrade and notify on launch/open; listen to core error/end events, show SnackBar for bad files and auto-advance to the next item; keep manual retry | M | Prepare/find a sample that artifacts under hardware decoding; fallback to software (automatic or one tap) plays normally; deleted/corrupt files do not hang and auto-advance |
| P0-6 | Keep awake and screensaver/sleep inhibition | IINA, mpv.net, Screenbox | Android: `FLAG_KEEP_SCREEN_ON` tied to playback state (or `wakelock_plus`); desktop: mpv `stop-screensaver=yes` (confirm media_kit passthrough, or native powerSaveBlocker); restore system behavior on pause/exit/background; remove `WAKE_LOCK` if not used | S | Phone plays 10 minutes without screen sleep, sleeps per system settings after pause; desktop does not trigger screensaver/sleep during playback; restored on leaving the player page |
| P0-7 | GitHub Actions four-platform matrix CI | Common practice among mature projects (e.g. fvp provides prebuilds via Actions) | `.github/workflows/ci.yml`: `flutter analyze`, `flutter test`, Android `build apk --split-per-abi`/`appbundle`; matrix builds for `windows` (windows-latest), `linux` (ubuntu + GTK deps), `macos` (macos-latest); upload artifacts; tag-triggered Release; cache pub/Gradle | M | Pushes/PRs automatically run analysis + tests; pushing a `v*` tag automatically produces Android split-ABI APKs/AAB, Windows zip, macOS dmg/zip, Linux tar.gz/AppImage, all downloadable from Release |
| P0-8 | Package slimming, official signing, and desktop installers | iina, tsukimi, mpv.net; Google Play guidelines | Android: `--split-per-abi` or AAB, drop x86 as needed; enable R8/resource shrinking for release; keystore via GitHub Secrets (`key.properties` still not committed); desktop: Windows Inno Setup/MSIX, macOS dmg (ad-hoc or Developer ID notarization notes), Linux AppImage/Flatpak/deb; unified version `1.x.y+n` | M | Single-ABI APK size drops ≥50% (target arm64 ≤ 40 MB); APK uses official signing (`apksigner verify`); each desktop platform has an installable artifact |
| P0-9 | Test pyramid and quality gates | Engineering best practices (compare mature native projects like nextplayer) | First abstract a `PlayerEngine` interface + Fake implementation (injectable into `PlayerController`); add `PlayerController` state-machine unit tests (resume thresholds, auto subtitles, AB repeat, playlist boundaries, deleting current item); golden/widget tests for key pages (home, settings, player controls, skins); `integration_test` covering open→play→gestures→PiP→back/resume; coverage gate (core ≥ 60%); PRs must have green CI | L | Tests are stable and green in CI; new P0/P1 changes come with tests; core module coverage ≥ 60%; no flaky tests |
| P0-10 | Migrate data layer to SQLite (with migrations) | nextplayer (Room), animeko | Create tables with `drift` or `sqflite`: resume, playlist, recent, favorites, library_folders, library_files (uri/duration/size/time/cover cache path); one-time migration from legacy SharedPreferences JSON at startup with fallback switch; push sorting/querying down to SQL; keep only AppSettings in SharedPreferences | M | 10,000 media records load on cold start in < 100 ms; upgrades from old versions do not lose resume/favorites; migrations have tests and failure rollback |

### 7.2 P1: Core Playback Experience Parity (v1.1–v1.2, 14 items)

| ID | Optimization | Reference projects | Implementation notes | Effort | Acceptance criteria |
| --- | --- | --- | --- | --- | --- |
| P1-1 | Progress-bar thumbnail preview | mpv_PlayKit (Thumbfast approach), mpv.net, IINA | Capture frames by timestamp on desktop hover / mobile drag (background libmpv instance or ffmpeg thumbnail strip cached to disk); throttling + LRU cache; drag bubble shows "00:12:34 · thumbnail" | L | Thumbnail appears within 300 ms of hover/drag; cache directory has a size cap and cleanup; does not block the main thread |
| P1-2 | Chapters, bookmarks, and timestamp navigation | IINA, mpv.net, mpv | Read mpv `chapter-list` to mark the progress bar and build a chapters panel; shortcuts to jump to previous/next chapter; custom bookmarks (time + name + note) persisted; integrate with AB repeat and screenshots | M | MKV files with chapters display and jump correctly; bookmarks persist across restarts |
| P1-3 | Aspect ratio, zoom, rotation, cropping | mpv-android, mpvEx, IINA, mpv.net | mpv properties: `video-aspect-override` (original/16:9/4:3/2.35:1), `video-zoom`, `video-rotate`, `panscan`/cropping; mobile adds "lock landscape/portrait/follow sensor"; pinch-to-zoom video | M | 4:3 old films, portrait videos, and widescreen content have no black-bar misalignment; subtitle/gesture regions are correct after rotation |
| P1-4 | Per-file audio/subtitle track memory + language priority | IINA, mpv.net, LLPlayer, NipaPlay | Remember audio and subtitle selection per media (by content identity/size+path), including "subtitles off"; auto-select according to language preference for new files (e.g. prioritize Chinese subtitles for `zh`/`chi`/`chs`/`cht`, original audio for `jpn`); preference order configurable in settings | M | Reopening the same file restores the last tracks; bilingual/multi-language subtitle files auto-select per preference; "subtitles off" is remembered |
| P1-5 | Complete subtitle experience (font/style/encoding/dual) | LLPlayer, NipaPlay-Reload, mpv_PlayKit | Extend subtitle settings: font family (including system CJK fonts), weight, outline width, shadow, background box, extra line spacing; ASS force/keep-original-style toggle; external subtitle encoding detection (BOM, UTF-8 validation, GBK/Big5 fallback) and set `sub-codepage`; dual subtitles (`secondary-sid` + independent style for the second subtitle); subtitle search/nudge step 50 ms | L | GBK/Big5/UTF-16 SRT files open without mojibake; dual subtitles display together; settings apply live and persist |
| P1-6 | Advanced audio: delay, equalizer, loudness, music mode | harmonoid, namida, mpv.net, IINA | Audio delay `audio-delay` ±; 10-band equalizer (`af=lavfi=[equalizer=...]` or `superequalizer`) presets (Pop/Rock/Vocal/Bass); loudness normalization (`loudnorm`) toggle; audio-only mode hides video rendering; local LRC scrolling lyrics (desktop sidebar/mobile fullscreen lyrics) | L | A/V desync can be corrected by ±2s and remembered; EQ changes are audible immediately; music files show synchronized lyrics; audio-only mode saves battery |
| P1-7 | Playback speed and pitch details | mpvEx, REX-Player, mpv | Speed panel 0.25–4.0 (current logic already clamps 0.25–4.0, UI needs full presets exposed); confirm `audio-pitch-correction=yes`; long-press 2x restores on release with optional "long-press speed value"; optional per-file speed memory | S | 0.25/0.5/0.75/1/1.25/1.5/2/3/4 all settable; speed changes preserve pitch; long-press restore is accurate |
| P1-8 | Playback statistics and diagnostics OSD | mpv, mpv.net, ImPlay, Flyleaf | Overlay shows: video codec/resolution/fps/bitrate, audio codec/channels/sample rate, hwdec status, dropped frames, cache; `stats` shortcut; "copy diagnostics"/export log file (redacted paths); issue feedback template | M | One-tap statistics overlay on the player page; hwdec/dropped-frame data comes from real mpv properties; logs can be exported |
| P1-9 | Desktop window state memory and system media keys/tray | IINA, mpv.net, Screenbox, Rise-Media-Player | Persist window position/size/maximized/pinned/last page; validate on startup whether it falls within multi-monitor bounds; media keys (play/pause/previous/next/volume); Windows SMTC, Linux MPRIS, macOS Now Playing; tray icon (play/pause/mini/exit); auto-hide cursor in fullscreen; `preventClose` remembers progress | L | Restart restores last window; keyboard media keys control playback; system media panel shows track/cover and state; tray can toggle mini mode |
| P1-10 | Playlist enhancements | IINA, mpv.net, Screenbox | Drag-to-reorder (`ReorderableListView`); shuffle (shuffled queue without changing original order); "stop after current" mode; M3U/M3U8 import/export; deduplication and missing-file cleanup; context menu (show in file manager, copy path, properties, remove from list); Ctrl+O / Ctrl+Shift+O to open file/folder | M | Sort/shuffle/import-export/cleanup all work and persist; menus reachable on both desktop and mobile long-press |
| P1-11 | Media library upgrade: thumbnails/search/sorting/incremental | Ghosten-Player, NipaPlay, iris, mochi_player, animeko | Move scanning to `Isolate.run`; generate and cache video first frames/covers (throttled, fallback placeholder on failure); list/grid toggle; search (fuzzy filename), sort (name/time/size/duration), group by folder; "Continue watching/Recently added"; folder change watcher + manual refresh; empty states and loading skeletons | L | Scanning a 2,000-file directory does not block the UI (background completion and results in < 1s); thumbnails lazy-load, scrolling at 60fps; search responds in < 200 ms |
| P1-12 | Mobile gestures and screen adaptation | mpvEx, nextplayer, iris | Double-tap left/right third to seek ∓10s (center plays/pauses); horizontal drag shows target time bubble; brightness/volume HUD shows value and icon; orientation lock; notch/punch-hole safe areas; immersive fullscreen (hide Android system bars, swipe to reveal); edge back gesture does not accidentally seek | M | Gestures do not conflict; safe areas are not obscured; rotation does not rebuild and lose progress |
| P1-13 | Failure and empty-state experience | Common practice | Unified `AppNotice`/SnackBar with actionable buttons (retry/change decoding/play next/locate file); empty folders, no permission, no playlist, no favorites, and no recent items each have illustrations and guidance buttons; startup restore failures auto-degrade without blocking | S | Artificially creating permission-denied/missing-file/corrupt-file scenarios each produces a clear message and a way forward |
| P1-14 | Single-track/folder "feed" shortcuts | mpv.net, Screenbox | Home "Continue playing" large card, recent-file right-click/long-press menu, file-manager-style recent paths; desktop taskbar/Dock recent files; Android launcher shortcuts (long-press icon → recent); widget (optional) | M | System recent-file entries jump straight to playback; one tap on Home continues watching |

### 7.3 P2: Picture Quality, Audio, and Engineering Architecture (v1.2–v2.0, 11 items)

| ID | Optimization | Reference projects | Implementation notes | Effort | Acceptance criteria |
| --- | --- | --- | --- | --- | --- |
| P2-1 | Verify and rebuild the picture enhancement pipeline | mpv, mpv_PlayKit, QMPlay2 | Test `sharpen`, `deinterlace`, and `brightness/contrast/saturation/gamma` one by one on the current libmpv version (`sharpen` may be deprecated/ineffective; use `vf=lavfi=[unsharp]` or `cas` instead); add `hue`; deinterlace modes (auto/yes/no); global vs per-file parameter overrides; "compare original" button (hold to see before/after enhancement) | M | Every slider produces a clearly visible, reversible effect; unit tests/manual acceptance table record property and version |
| P2-2 | HDR / Dolby Vision and tone mapping | VisionMPV, Mpv-infinity, mpv_PlayKit, IINA | Detect HDR10/HLG/DV metadata; desktop mpv `target-colorspace-hint`/`tone-mapping=bt.2390` options and "passthrough/mapping" toggle; verify Android Surface HDR capability and prompt mapping on unsupported devices; provide HDR→SDR brightness adjustment presets | L | HDR10 samples are neither overexposed nor washed out; SDR screens map automatically; settings are reversible |
| P2-3 | Shader/filter presets (Anime4K/FSR/CAS) | mpv_PlayKit, mpv.net, MPV-EASY-Player | Bundle curated GLSL shaders (mind licenses); presets "Anime (Anime4K light/medium/heavy)", "Live action (CAS/FSRCNNX)", "Old film restoration"; performance tiers (low-end devices use CAS only); GPU usage and heat warnings; import user shader directory | L | All three presets switch and can be disabled; safe default on low-end devices does not stutter; unsupported GPUs are automatically disabled with explanation |
| P2-4 | Frame sync, motion interpolation, and smoothness | Mpv-infinity, mpv_PlayKit, QMPlay2 | Desktop `video-sync=display-resample` and `interpolation` toggles (judder reduction); high-refresh-rate screen matching; Android detects dropped frames and suggests switching hwdec; prompt on refresh-rate mismatch at startup | M | 24fps video shows no obvious judder on 60/120Hz screens (compare on/off); dropped-frame statistics are quantifiable |
| P2-5 | Audio output, channels, and volume enhancement | mpv.net, IINA, QMPlay2 | 5.1/7.1 downmix to stereo; `audio-channels` setting; volume boost/night mode (`loudnorm` or `dynaudnorm`); desktop output device selection (mpv `audio-device`); playback gain `replaygain` (music) | M | 5.1 samples downmix correctly without muddiness; night mode keeps dialogue clear; desktop can switch output devices |
| P2-6 | Split PlayerController and large UI files | Layered approaches in mature projects such as harmonoid and namida | Split `PlayerController` into `PlaybackEngine` (media_kit wrapper + state), `PlaylistService`, `SubtitleService`, `ResumeService`, `LibraryRepository`, `SettingsRepository`; split `player_page.dart` into `VideoSurface/PlayerControls/TopBar/BottomBar/CenterHud/PlayerModals` components; use interfaces + dependency injection for testing and mocking | M | Single file ≤ 600 lines; controller unit tests run without real mpv; analyze 0 issues |
| P2-7 | Localized rebuilds and performance | General Flutter optimization | 5-second ticker updates only progress-related widgets (`ValueNotifier<Duration>`), avoiding `notifyListeners` causing whole-page rebuilds; Slider drag local state + throttled seek (~100ms); list `itemExtent`/lazy loading; local startup/first-frame instrumentation logs | M | Flutter DevTools shows no frames over 16 ms; per-second rebuild count during playback drops ≥80%; progress dragging is smooth |
| P2-8 | Internationalization (zh_CN / en) | IINA, mpv.net, Screenbox | Introduce `flutter_localizations` + ARB (`gen-l10n`), replace all hard-coded Chinese; language setting (follow system/Chinese/English); CJK font fallback for filenames/subtitles; localized dates/duration numbers; sync English README | M | Full Chinese/English switching with no missing strings (`flutter gen-l10n` 0 untranslated keys); RTL does not crash |
| P2-9 | Accessibility and multi-form-factor adaptation | mpv.net, Screenbox | Add `Semantics`/`tooltip`/`semanticLabel` to all icon buttons; keyboard Tab focus order; no overflow at high contrast and large fonts; respect "reduce motion"; desktop minimum window 960×620 without overflow; tablet/landscape layout checks | M | `flutter test` a11y guidelines show no warnings; keyboard can complete open→play→settings; 1.5x font does not overflow |
| P2-10 | Error reporting and performance budgets (privacy first) | Industry practice (compare gander's "offline/zero-permission" positioning) | Local ring buffer for crash logs, fully disabled by default; manual "export diagnostics bundle" (logs + device info + version, excluding paths/filenames); add package-size budgets and startup tests to CI (optional `flutter drive` performance trace); explain transparently in README | M | No automatic network uploads; users can export/clear diagnostics in one tap; CI enforces APK size thresholds |
| P2-11 | Dependency health, license compliance, and SBOM | General open-source governance | Commit `pubspec.lock`; monthly `flutter pub outdated` checks / Dependabot; generate third-party license list (Flutter `LicenseRegistry` exists; supplement `THIRD_PARTY_NOTICES`); verify LGPL/GPL obligations for distributed libmpv/FFmpeg variants (dynamic linking, source/license text); keep disclaimer and `DISCLAIMER.md` in sync with releases | S | CI produces a license list; releases include third-party notices; license review records are traceable |

### 7.4 P3: Ecosystem and Differentiation (v2.0+, optional, 8 items)

| ID | Optimization | Reference projects | Implementation notes | Effort | Acceptance criteria |
| --- | --- | --- | --- | --- | --- |
| P3-1 | Android TV / remote / large-screen UI | OwnTV, mpvNova, mpv-android, TMPlayer | Leanback launcher banner, D-pad focus and remote key mapping (OK play/pause, left/right seek, menu shows tracks), 10-foot UI with enlarged control bar, TV mode settings | L | On an emulator/physical TV, a remote alone can complete open→play→switch tracks→exit |
| P3-2 | Optional DLNA casting/receiving (separate module) | playbridge, Screenbox ecosystem, NymphCast | Keep the core dependency-free; provide as an optional plugin/separate entry: local-network cast receiving or sending; off by default, no online content entry | L | Default package works fine without it; when enabled, LAN devices can discover and play local files |
| P3-3 | Optional WebDAV/SMB/Jellyfin media sources | NipaPlay, Ghosten, iris, mochi_player, tsukimi, Moonfin | Position as a "home media library extension" rather than online video: WebDAV/SMB browsing and direct playback; Emby/Jellyfin only as clients for self-hosted servers; features can be toggled to preserve the "no built-in online resources" promise | XL | Off by default; when enabled, can browse and play files on self-hosted servers; no increase in default package size (evaluate optional plugin strategy first) |
| P3-4 | Dual subtitles/vocabulary lookup/translation (learning enhancement) | LLPlayer, NipaPlay | Extend dual subtitles (base version already in P1-5): tap-to-look-up words, subtitle export, optional local or bring-your-own-key translation; no network by default, no data sent by default | L | Works offline; network features require explicit opt-in and a user-provided key |
| P3-5 | Local/network danmaku and online subtitles (cautious) | NipaPlay, Ghosten, Mpv-infinity | Conflicts with the "purely local player" positioning: we recommend **not** doing online danmaku or online resources; at most support auto-loading user-provided local subtitle/danmaku files (same-name subtitles already exist; `.xml` danmaku could be added) | S/M | If implemented, local files only; network off by default |
| P3-6 | Compatibility with user mpv configs and scripts (geek-oriented) | mpv.net, MPV-EASY-Player, IINA, mpv_PlayKit | Settings "Advanced": import `mpv.conf` / `input.conf` fragments, read-only loading of user shader directories; key conflicting options (hwdec/vo) are controlled by the UI; provide restore defaults | L | Core options take effect after importing common mpv.conf files; invalid configs fall back automatically with a prompt |
| P3-7 | Skin/theme ecosystem | mpv.net, IINA, Kodi, MPV-EASY-Player | Allow user-defined color JSON (background/primary/accent/radius/density), follow system dark/light mode; import/export theme files; keep the three default skins | M | User themes import and take effect, persist across restarts; dark/light switching has no contrast issues |
| P3-8 | Desktop tray / desktop lyrics / mobile widgets | IINA, Rise-Media-Player, Screenbox | System tray menu (play/pause/mini/exit), global hotkeys (optional), desktop lyrics floating window (music), Android home-screen widget/quick-settings tile | M | Tray and floating lyrics are controllable and do not steal focus; process exits cleanly when disabled |

---

## 8. Version Roadmap and Resource Estimates

| Version | Suggested timeframe | Scope | Deliverables / exit criteria |
| --- | --- | --- | --- |
| **v1.1 "Usable"** | 2–3 weeks | P0-1 ~ P0-10; P1-4, P1-5 (encoding/font/style core), P1-9 (window memory + media keys), P1-10, P1-12 (gesture refinement), P1-13 | Android physical device usable as default player: SAF file picking, notification/lock-screen/headset control, 30 minutes screen-off playback, system "Open with" option; four-platform CI artifacts (officially signed split-ABI APK / AAB + desktop installers); `analyze` 0, core coverage ≥60%, integration tests pass |
| **v1.2 "Polished"** | 3–4 weeks | P1-1, P1-2, P1-3, P1-5 (dual subtitles), P1-6, P1-7, P1-8, P1-11, P1-14; P2-6, P2-7, P2-8, P2-9 | Experience catches up with 1k–5k Star peers: progress thumbnails, chapters/bookmarks, aspect/rotation/cropping, dual subtitles, track memory, EQ/lyrics, library thumbnails and search, playback statistics OSD; Chinese/English UI; single file ≤600 lines; no long frames |
| **v2.0 "Picture Quality and Ecosystem"** | 4–6 weeks | P2-1 ~ P2-5, P2-10, P2-11; P3-1, P3-6, P3-7 (prioritized as appropriate) | Verifiable picture enhancement (HDR tone mapping/shader presets/frame sync/EQ/downmix); TV remote usable; mpv config import; complete license list and release notices |
| **Exploration** | Ongoing | P3-2, P3-3, P3-4, P3-5, P3-8 | Evaluated under the principle of "optional plugin, off by default", without compromising the purely local/ad-free/lightweight positioning |

**If you can only do 5 things** (minimum investment order under extreme time constraints):

1. P0-2 (MediaSession + foreground service + audio focus) — determines whether background playback is usable;
2. P0-1 (SAF/MediaStore) — determines whether file picking and resume are reliable;
3. P0-3 + P0-4 (system Open with/single instance + remove INTERNET permission) — determines whether it can be the default player and builds trust;
4. P0-7 + P0-8 (four-platform CI builds + official signing/split ABI/desktop installers) — determines whether users can install it and whether it can iterate sustainably;
5. P1-3 + P1-5 + P1-4 (aspect/rotation, subtitle encoding and style, track memory) — determines whether the "all-in-one player" feel matches the expectations of veteran users of classic desktop players.

---

## 9. KPIs and Acceptance Metrics (Recommended for CI/Release Checks)

| Metric | Target |
| --- | --- |
| `flutter analyze` | 0 issues (0 errors/warnings/info; maintain current status) |
| Automated tests | Unit + widget + integration tests stable and green; `lib/core` coverage ≥ 60%, v2.0 target ≥ 70% |
| Package size | arm64 single-ABI APK ≤ 40 MB (current fat package 87.4 MB / 3 ABIs; expected ~60–65% reduction after splitting) |
| Startup and first frame | Cold start to interactive home ≤ 1.5 s; local 1080p first frame ≤ 500 ms (mid-range physical device and desktop reference machine) |
| Background stability | Process survives 30 minutes of screen-off/background playback with no audio interruption; call/headset-unplug behavior meets P0-2 acceptance |
| Large directory scan | 2,000 files scanned in a background isolate in ≤ 1 s, with no main-thread frames > 16 ms |
| Crashes and ANRs | Internal regression 0 crashes/0 ANRs; optional user diagnostics export can pinpoint top crashes |
| Four-platform artifacts | Every tag release: Android (split-ABI APK + AAB), Windows, macOS, Linux all build successfully and can be installed and run |
| Privacy | Release main manifest has no INTERNET; no ads/analytics SDKs; diagnostics off by default and never uploaded |
| Accessibility | 100% of key buttons have semantic labels/tooltips; keyboard can complete the main flow; 1.5x font does not overflow |

---

## 10. Features Not Recommended (Protect Product Boundaries)

- **Online video resources, cloud-drive search, magnet/BT, short-video feeds, live-stream aggregation**: Conflicts with the "purely local player" positioning and brings copyright and compliance risks (many TVBox/streaming-chasing projects appear in the comparison sample; we should not follow that trend).
- **Online danmaku and AI subtitle translation as default features**: Can reference LLPlayer/NipaPlay for "optional local files/user-provided keys", but do not ship default networked components.
- **Ads, recommendation slots, pop-ups, bundled installers, forced accounts, forced telemetry**: These are the root reasons users leave to this project; no version should introduce them.
- **Heavily modifying the core or introducing heavy native engines**: libmpv already covers all formats; investing effort in mpv property/option passthrough, system integration, and UI experience yields far more than swapping cores.
- **Sacrificing size and stability for "big and complete"**: v1.x should not simultaneously do SMB/Jellyfin/casting/TV; first solidify P0/P1, then evaluate pluginization.

---

## 11. Data Sources

- GitHub repository search API (`search_repositories`): query time 2026-12-17 (UTC), queries listed in Section 2; the Stars, last-active dates (`updated_at` date portion), and descriptions of the 50 projects all come from this result set.
- LstormPlayer status comes from source verification of this repository at v1.0.0: `android/app/src/main/AndroidManifest.xml`, `android/app/src/main/kotlin/.../MainActivity.kt`, `lib/core/*`, `lib/ui/*`, `pubspec.yaml`, `test/*`, `README.md`.
- All project links are directly accessible in the Section 3 tables; Stars are search-snapshot values and may change upon re-check.