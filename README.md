<p align="center"><img src="assets/logo.png" width="220" alt="LstormPlayer"></p>

<h1 align="center">LstormPlayer</h1>

<p align="center"><b>Pure · Local · Universal</b><br>A purely local cross-platform media player built with one Dart codebase (Flutter + media_kit / libmpv), covering Android and Windows / macOS / Linux.</p>

<p align="center">
  <a href="https://github.com/looomix/LstormPlayer/releases/latest"><img alt="Release" src="https://img.shields.io/github/v/release/looomix/LstormPlayer?style=flat-square"></a>
  <a href="LICENSE"><img alt="License" src="https://img.shields.io/badge/license-MIT-blue?style=flat-square"></a>
  <a href="DISCLAIMER.md"><img alt="Disclaimer" src="https://img.shields.io/badge/legal-disclaimer-lightgrey?style=flat-square"></a>
</p>

Current version: **v2.3.3** (versionCode 14)

### v2.3.3 Release Notes (Windows Installer Folder Picker Fix, File Associations & Language Selection)
- **Choose language first**: Opening setup now presents a language-selection page first, with a dropdown listing the same 10 native language names as the app (简体中文, 繁體中文, English, 한국어, 日本語, Русский, Deutsch, Français, Español, العربية). Selecting a language updates the page immediately and translates the whole installer UI (including progress stages and error messages; Arabic switches to RTL); clicking “下一步 / Continue” enters the install page. The player’s internal language-switching module is unchanged and the installer does not alter the app language setting.
- **Default file associations**: During installation the installer registers LstormPlayer as the default opening app for all 56 compatible media formats (32 video + 24 audio, matching `media_formats.dart`): it writes the `LstormPlayer.Media` ProgId, `Applications\lstormplayer.exe\SupportedTypes`, per-extension `OpenWithProgids`, `RegisteredApplications` / `Capabilities` entries for Windows Default Apps, and sets `HKCU\Software\Classes\.ext` to the ProgId (backing up previous defaults). Windows 10/11 only allows silent default changes for extensions without an existing per-user choice; the installer Done screen adds a one-click “设为默认播放器” link that opens the Windows Default Apps page for LstormPlayer so any remaining formats can be confirmed in Settings, and all formats are also listed under “Open with”. Uninstalling restores the backed-up defaults and removes all association entries.
- **Pick any folder**: In the Windows installer, “更改…” now accepts any folder. If the selected folder is not already named `LstormPlayer`, the installer automatically creates a `LstormPlayer` subfolder inside it and installs there (for example choosing `E:\` installs to `E:\LstormPlayer`); choosing an existing `LstormPlayer` folder uses it directly as before. No manual folder creation is needed.
- **Validation message**: The remaining conflict check only triggers for a non-empty folder that is not an existing LstormPlayer installation, and now explains the automatic subfolder behavior.
- **Remembers custom location**: Re-running setup now starts at the previously installed folder recorded in the uninstall registration (`InstallLocation`), so custom-drive installs (e.g. `E:\LstormPlayer`) are detected and upgraded in place instead of installing a second copy to the default directory.
- **App code unchanged**: No Dart/Flutter app logic changed; platforms are rebuilt from the same tag for version consistency.

### v2.3.2 Release Notes (Modern Windows Installer & Uninstaller)
- **Windows installer**: Adds a self-contained single-file `LstormPlayer-<version>-windows-x64-setup.exe` with a modern dark "aurora" install / uninstall UI: gradient progress bar with four stages, install-location picker, optional desktop shortcut and "launch after install", and in-place overwrite upgrade of an existing installation. Per-user install, no administrator rights, fully offline.
- **Uninstall experience**: Registered under Windows "Settings → Apps" (`HKCU\Software\Microsoft\Windows\CurrentVersion\Uninstall\LstormPlayer`). The same UI switches to uninstall mode and removes program files, Start menu / desktop shortcuts and the registry entry; an optional checkbox also removes settings, resume history, shaders and local caches. The installation folder cleans itself up after the uninstall window closes.
- **Packaging**: The Windows portable zip now contains a single top-level folder plus README / LICENSE / THIRD_PARTY_NOTICES and doubles as the installer's embedded payload. CI installs .NET 10 on `windows-latest`, builds the installer and publishes it alongside the portable zip.
- **App code unchanged**: No playback or UI features were changed in this release; Android APKs, macOS and Linux packages are rebuilt from the same tag for consistency.

### v2.3.1 Release Notes (Full Code-Logic Review Fixes)
- **Resume vs. track actions**: User timeline seeks and track / subtitle choices now use separate sequence counters, so switching audio tracks or loading an external subtitle in the first seconds of a video no longer cancels the pending resume jump; manual seeking still takes priority.
- **Settings sync**: `updateSettings` now also pushes volume, playback rate, playlist mode, shuffle, and subtitle encoding to the player, keeping undo / batch settings updates consistent with the live libmpv state.
- **Resume history**: Removing the current playlist item also persists the removed resume record; clearing all resume history no longer lets the 5-second auto-save immediately write the currently playing item back until the media changes.
- **Sorting / deduping / cleanup while playing**: Reopening the list with the same current item now re-runs the media hooks (auto subtitle, track memory, chapters, lyrics) after mpv resets its tracks, and restores session rotation, A-B loop, and the exact playback position without double-counting a play.
- **UI details**: The settings sheet now hosts its own scaffold so the “Undo” snackbar after resetting picture / subtitle settings is visible above the sheet; the media-library search field stays available when a query is active and search results are de-duplicated across overlapping folders; dropping a subtitle without any loaded media now gives feedback; the mini-mode center play button no longer intercepts clicks while playing.
- **Verification**: `flutter analyze` reports zero issues; all 117 unit / widget / golden tests pass.


### v2.3.0 Release Notes (Stability and Usability Refinements, No New Features)
- **Session and resume correctness**: The app now remembers which playlist item was playing and restores it on launch; resume position, track memory, and default audio / subtitle tracks wait for user actions and will never override a seek or track switch the user just made; subtitle and audio delay are per-media and reset automatically when switching files instead of leaking into the next video.
- **Playlist safety**: Removing an item shows an “Undo” snackbar that inserts it back at its original position; clearing the playlist, clearing history, removing a library folder, clearing playback statistics, and resetting picture / subtitle settings all require confirmation; resetting picture enhancement only resets colour / sharpen / deinterlace parameters and offers one-tap undo.
- **Clearer feedback**: Missing files are filtered in parallel and reported when restoring a session; unsupported dropped files, sort/dedupe results, and background notices now surface consistently; playback page shows a friendly empty state with “Open file / Back” when nothing is loaded.
- **Smoother controls**: Tapping blank areas of the control overlay collapses it; hovering pauses auto-hide on desktop; double-click toggles full-screen on desktop; the chapter / bookmark sheet highlights the current chapter live; bottom sheets are width-capped on large screens; drag-and-drop also works directly inside the player page.
- **Performance**: Hidden tabs no longer rebuild on controller notifications; the library caches sorted results, debounces search input, paginates large results with “Show more” and collapsible sections, and reports when the 2000-file scan limit is reached; lyrics update through a dedicated notifier; playlist sort reads file metadata once per file.
- **Platform details**: Android screenshots are saved to the system gallery through MediaStore with a “Copy path” action (local-file fallback on older systems or other platforms); picture-in-picture now follows the video’s actual aspect ratio including rotation; media permissions are requested only when a MediaStore URI actually needs them; the mini-mode title bar can drag the window and double-click to return; the maximize button reflects the real window state; error / startup messages are localized.
- **Maintenance**: Removed duplicated confirmation dialogs in favour of a shared helper; all new strings translated across 10 languages; added unit tests for the new storage, drag-resolution and sorting logic. All 117 tests pass with zero analyzer issues.

### v2.2.2 Release Notes (Dropdown Selections in Settings)
- **Settings page**: Hardware decoding policy, equalizer, tone mapping, GLSL shaders, aspect ratio, subtitle encoding, and video presets now use compact single-row dropdowns (label on the left, dropdown on the right), stacking automatically on narrow screens. Language and preferred audio / subtitle tracks use the same dropdown rows, substantially reducing vertical space.
- **Playback settings sheet**: Picture presets, aspect ratio, tone mapping, shaders, equalizer, and subtitle encoding in the Picture / Audio / Subtitles sheet are also dropdowns; the rotate button and subtitle color swatches remain quick actions.
- **Consistency and testing**: Extracted the shared `StormSelectField` widget and reused the tone mapping / subtitle encoding option tables; added translations for 4 new UI labels across all 10 languages; updated 12 settings golden snapshots and added a dropdown interaction regression test. All 110 tests pass with zero analyzer warnings.

### v2.2.1 Release Notes (Logic Review and Bug Fixes)
- **Subtitles and lyrics**: Fixed detection of same-name subtitle files with language tags such as `movie_zh.srt`, `movie[zh].srt`, and `movie(chs).srt`; added `<video-name>.lrc` lyric matching; encoding detection for very long subtitles now samples on UTF-8 character boundaries to avoid false encoding guesses caused by truncated multi-byte characters; external primary / secondary subtitle load failures are no longer reported as success, and the two tracks no longer overwrite each other.
- **Playback controls**: Unplugging headphones or disconnecting Bluetooth now only pauses and records the resume position without incorrectly triggering focus-resume logic; long-pressing for temporary 2× speed no longer writes back to default settings; retrying a file no longer double-counts plays; volume changes remember the last volume; subtitle toggles, track memory, and auto-subtitle loading run in order without overwriting each other.
- **Playlist and session**: Opening files, switching episodes, sorting, deduplicating, and cleaning missing files are serialized to prevent races; clearing the playlist fully resets state, so reopening the same file triggers subtitles / chapters / lyrics again; restoring the last session no longer double-counts statistics.
- **Window and stability**: Entering mini mode while maximized no longer records fullscreen dimensions as normal window dimensions; clamping windows on very small displays no longer throws; a crashed scan isolate no longer hangs forever; storage-unavailable memory fallback stays consistent, and corrupted-data backups no longer produce uncaught exceptions; window dimensions are flushed to disk before app exit.
- **UI and localization**: Simplified the mobile player top bar to avoid narrow-screen overflow; subtitle entry now jumps directly to the Subtitles tab; subtitle color row wraps and uses larger touch targets; home feature cards refresh immediately on language change; media library shows resolved real filenames; fixed invalid-value assertion in the preferred subtitle language dropdown; `trArgs` placeholder arguments containing `{1}` are no longer substituted twice; added RTL-mirrored padding and positioning; removed unused code, redundant design tokens, and duplicate ProGuard rules.
- **Testing**: All 109 unit / widget / golden tests pass; core logic line coverage is 76.5%; static analysis reports zero issues.

### v2.2.0 Release Notes (No New Features)
- **Stability**: Split controller responsibilities and hardened disposal; request sequence numbers for open / switch-item / switch-track prevent races; hardware-decode fallback prevents re-entry; foreground/background and audio focus policies; debounced storage writes plus forced flush on exit; corrupted JSON backup and self-healing; desktop windows are clamped to the monitor work area; shortcuts ignore text-field / IME input; background library scan is cancellable, concurrency-limited, and debounced.
- **Performance and size**: Windows are initialized lazily after first-frame placeholder; theme caching and isolated appearance notifications; streaming updates for the control layer; lazy list construction and `RepaintBoundary`; capped resource caches; R8 and resource shrinking enabled for Android release builds.
- **UI and accessibility**: Fixed left whitespace in the landscape bottom navigation bar; unified spacing / radius / typography tokens; grouped settings page with max-width on wide screens; contrast tuned for light skins; player control layer hit areas / semantic labels; unified empty states; long-word ellipsis and RTL-mirrored padding; system status bar / navigation bar follow the active skin.
- **Quality gates**: Storage / race / lifecycle / rotation / scan-cancellation unit tests; 320dp narrow-screen + 2.0× font regression; golden snapshots of key pages across 8 skins and 10 languages; fixed Traditional Chinese `zh-Hant` Locale parsing.

## Download

All packages are published on [GitHub Releases](https://github.com/looomix/LstormPlayer/releases/latest):

| Platform | File | Notes |
| --- | --- | --- |
| Android 7.0+ | `LstormPlayer-<version>-android-arm64-v8a.apk` | Modern phones (64-bit, recommended) |
| Android 7.0+ | `LstormPlayer-<version>-android-armeabi-v7a.apk` | Older 32-bit phones |
| Android 7.0+ | `LstormPlayer-<version>-android-x86_64.apk` | Emulators / x86 devices |
| Android 7.0+ | `LstormPlayer-<version>-android-universal.apk` | Universal package (all ABIs, larger size) |
| Windows 10/11 x64 | `LstormPlayer-<version>-windows-x64-setup.exe` | Modern installer (per-user, no admin rights); installs to `%LOCALAPPDATA%\Programs\LstormPlayer`, creates shortcuts and registers an uninstaller in Windows "Settings → Apps" |
| Windows 10/11 x64 | `LstormPlayer-<version>-windows-x64-portable.zip` | Portable package: extract and run `lstormplayer.exe`; no installation required |
| macOS 11+ | `LstormPlayer-<version>-macos.zip` | Extract to get `LstormPlayer.app` (not notarized; right-click → Open) |
| Linux x64 | `LstormPlayer-<version>-linux-x64.tar.gz` | Requires system `libmpv` (e.g. `mpv` / `libmpv2`) |

> Packages are built automatically by GitHub Actions (`.github/workflows/build.yml`). When official signing is not configured, the APK falls back to the Flutter template debug signature for convenient sideloading only; configure `android/key.properties` or repository Secrets for official distribution.

## Core Features

- **Broad format support**: MP4 / MKV / AVI / WMV / FLV / MOV / RMVB / RM / TS / M2TS / WEBM / VOB / MPG / 3GP; MP3 / FLAC / APE / AAC / M4A / WAV / WMA / OGG / OPUS / AC3 / DTS, etc. (libmpv / FFmpeg)
- **Decoding**: Selectable hardware decoding policy with automatic software fallback on failure; automatic skip on decode errors; `content://` (SAF) support.
- **System integration**: Android "Open with", picture-in-picture (8.0+, auto-enter on 12+), audio focus (auto-pause and resume for calls), keep screen on during playback; desktop borderless title bar, window position / size memory, mini mode, drag-and-drop opening, command-line arguments, auto-hide mouse; macOS / Linux file-association declarations included with the package.
- **Playback**: 0.25x–4.0x speed with pitch correction, AB repeat, chapter navigation and bookmarks, aspect ratio / rotation / orientation lock, screenshots.
- **Audio**: Audio delay, 6 equalizer presets, loudness normalization, multichannel downmix to stereo, audio track switching, per-file memory of audio / subtitle tracks, and preferred languages.
- **Subtitles**: Automatic same-name subtitle matching, encoding auto-detection (UTF-8/16, GB18030, Big5, Shift_JIS) and manual override, font size / position / outline / font family / bold / color / delay, embedded ASS style preservation toggle, dual subtitles, LRC lyrics side-loading and overlay; safe whitelist import of `mpv.conf`.
- **Picture quality**: Brightness / contrast / saturation / gamma / hue / sharpen / deinterlace with 4 presets, HDR tone mapping, GLSL shader presets, frame sync and motion smoothing.
- **Library and playlist**: Folder scanning (background isolate), search, sorting, drag-to-reorder, deduplication, missing-file cleanup, M3U / M3U8 import and export, shuffle.
- **Skins and languages**: 8 built-in skins (Sky Blue — default light-blue / Midnight / Porcelain / Aurora / Emerald / Sunset / Sakura / Ocean) plus custom theme JSON import/export; 10 UI languages (Simplified Chinese, Traditional Chinese, English, 한국어, 日本語, Русский, Deutsch, Français, Español, العربية with automatic RTL layout).
- **Statistics and diagnostics**: Play count / duration statistics and local diagnostics export.
- **Privacy**: The Android main manifest **does not request the `INTERNET` permission**; no ads, pop-ups, online resources, or auto-updates.

## UI and Brand

- The logo and icons are original LstormPlayer designs (light-blue film strip with a play button + sky-blue gradient wordmark), see `assets/logo.png` and `assets/logo_icon.png`; full-size Android / Windows / macOS icons have been generated.
- The UI is an original light-blue media-player layout (default Sky Blue palette, with eight built-in skins), featuring side navigation plus Home playlist / Library / Settings; the player page supports gestures, keyboard shortcuts, and desktop mini mode.
- This project is not affiliated with any third-party player brand or software. See the disclaimer below and [DISCLAIMER.md](DISCLAIMER.md).

## About

- Project home: <https://github.com/looomix/LstormPlayer>
- Releases: <https://github.com/looomix/LstormPlayer/releases>
- The in-app "Settings → About" page shows the contact email, releases page, and repository address; tap to copy.

## Platform Support

| Platform | Minimum version | Build | Notes |
| --- | --- | --- | --- |
| Android | 7.0 (API 24, arm64-v8a / armeabi-v7a / x86_64) | GitHub Actions | Verified on a physical device: launch, Open with, SAF, playlist, resume, picture-in-picture |
| Windows | 10 x64 | GitHub Actions | Produces a modern setup installer (`.exe`) and a portable zip containing `lstormplayer.exe` |
| macOS | 11+ | GitHub Actions | Produces a `.app` zip |
| Linux | x64 (GTK3) | Local / GitHub Actions | Produces tar.gz; requires system `libmpv` |

Every push runs: `flutter analyze`, `flutter test` (117 test cases, including golden snapshots of key pages across 8 skins × 10 languages, 320dp narrow-screen + 2.0× font regression, storage corruption self-healing / race / lifecycle unit tests), a core logic coverage gate (≥75%), license checks, and then builds all four platform targets.

## Building from Source

Requires Flutter 3.50+ (verified with Flutter 3.50.3 / Dart 3.14.3).

```bash
flutter pub get
flutter run -d windows | macos | linux | <android-device>
flutter build apk --release --split-per-abi    # split APKs by ABI
flutter build apk --release                    # universal APK
flutter build windows --release                # build/windows/x64/runner/Release/
flutter build macos --release
flutter build linux --release
```

- Windows requires VS 2022 "Desktop development with C++"; Linux requires `clang cmake ninja-build pkg-config libgtk-3-dev liblzma-dev libmpv-dev`; macOS requires Xcode.
- Windows installer (optional, .NET 10 SDK): after `flutter build windows --release`, compress the release folder into a zip, then run `pwsh ./installer/windows/build-installer.ps1 -PayloadZip <zip> -Version <version> -OutDir dist` to produce `LstormPlayer-<version>-windows-x64-setup.exe`.
- Android official signing: configure `android/key.properties`, or GitHub Secrets `ANDROID_KEYSTORE_BASE64 / STORE_PASSWORD / KEY_ALIAS / KEY_PASSWORD`.
- Pushing a `v*` tag triggers CI builds and uploads Release assets.

## Project Structure

```
lib/
├── main.dart                    # Entry: first-frame placeholder → async storage load → deferred window and playback session init
├── core/
│   ├── player_controller.dart   # Player core wrapper and app state (lifecycle / settings / appearance notifications)
│   ├── player_controller_*.dart # Extensions by responsibility: playback control / playlist / persistence / library
│   ├── playback_guards.dart     # Request sequence numbers, foreground/background and audio focus policies, rotation normalization (pure logic, unit-testable)
│   ├── models.dart              # Settings, skins, languages, bookmarks, statistics, track memory, window state
│   ├── storage.dart             # SharedPreferences versioned JSON persistence (schema v2)
│   ├── legal.dart               # App name / version / contact / Chinese and English legal notices
│   ├── l10n/                    # 10 language translation tables and tr()/trArgs() runtime
│   ├── theme.dart               # 8 built-in skins + custom themes
│   ├── subtitle_*.dart / lrc.dart / chapters.dart / eq.dart / m3u.dart / mpv_conf.dart / drop_resolver.dart
│   └── window_service.dart / playback_service.dart / pip_service.dart / intent_service.dart / device_picker.dart / media_scanner.dart
├── ui/
│   ├── app_shell.dart           # Shell: title bar / navigation / drag-and-drop / mini mode
│   ├── player_page.dart         # Player page: rendering + control layer + gestures + shortcuts + lyrics / statistics
│   ├── design.dart              # Spacing / radius / typography / minimum 48dp hit-target design tokens
│   ├── tabs/                    # Home playlist / Library / Settings (double-tap guard, grouping, responsive)
│   └── widgets/                 # LstormLogo / empty states / busy guard / confirm dialog / active-tab builder / track and picture-audio panels
test/                            # 12 test files, 117 test cases (including 18 snapshots in test/goldens/)
tool/check_coverage.sh           # Core logic coverage gate (excludes presentation layer and libmpv native controller)
installer/windows/               # Avalonia (.NET 10) self-drawn Windows installer / uninstaller + build-installer.ps1
.github/workflows/build.yml      # Quality checks + four-platform builds + Release
DISCLAIMER.md                    # Legal disclaimer
THIRD_PARTY_NOTICES.md           # Third-party component notices
```

## Shortcuts and Gestures

| Input | Action |
| --- | --- |
| `Space` / `K` | Play / Pause |
| `←` / `→` | Seek backward / forward 10 seconds |
| `↑` / `↓` | Volume ±5 |
| `M` / `F` / `S` | Mute / Fullscreen / Screenshot |
| `[` / `]` | Subtitle delay ∓100ms |
| `L` / `I` / `R` / `B` | Lyrics toggle / Statistics OSD / Rotate 90° / Add bookmark |
| `Esc` | Exit fullscreen or go back |
| Touch single tap / double tap center | Toggle controls / Play or pause |
| Touch double tap left / right | Seek backward / forward 10 seconds |
| Touch long press | 2.0x speed (restores on release) |
| Desktop double click on video | Toggle full-screen |
| Mini-mode title bar | Drag to move window, double click to return to main window |
| Touch horizontal drag / vertical drag on left or right half | Seek / Brightness and volume |

## Known Limitations

- The progress bar and media library do not currently show video thumbnails (icon placeholders).
- MediaSession notification / lock-screen controls, desktop system tray and global media keys, and dedicated Android TV remote focus are not yet integrated.
- Single-instance mode is not implemented on desktop: launching again opens a new window, and an already-running instance does not receive new files.
- The data layer uses SharedPreferences with versioned JSON; query capabilities are limited for very large media libraries.
- Due to scoped storage on Android 11+, media library "folder scan" may not be able to read arbitrary directories; use the system file picker or "Open with" instead.
- System-level dialogs / native menu text follow the OS language; switching the app language affects in-app text only.
- No iOS project is generated.

## Acknowledgements

[Flutter](https://flutter.dev) · [media_kit](https://github.com/media-kit/media-kit) · [libmpv / mpv](https://mpv.io) · [FFmpeg](https://ffmpeg.org), along with open-source projects including `file_picker`, `window_manager`, `desktop_drop`, `screen_brightness`, `shared_preferences`, `path_provider`, `audio_session`, and `wakelock_plus`.

## Disclaimer

**Summary**: LstormPlayer is an independently developed, open-source local media player; its UI, logo, icons, and code are original works, and it has no affiliation with or authorization from any third-party software, brand, or company. It only decodes and plays local media files and does not provide, embed, or facilitate access to any audio-visual content; users are solely responsible for ensuring the lawfulness of the media they play. THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, AND THE DEVELOPERS AND CONTRIBUTORS SHALL NOT BE LIABLE FOR ANY DIRECT, INDIRECT, INCIDENTAL, OR CONSEQUENTIAL DAMAGES ARISING FROM ITS USE. Third-party open-source components remain under their respective licenses. For infringement concerns, contact us via the project repository Issues.

See [DISCLAIMER.md](DISCLAIMER.md) and the in-app "Settings → About → Legal Notice" for the full terms.

## License

[MIT](LICENSE) © LstormPlayer contributors