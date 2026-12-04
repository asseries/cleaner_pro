# Cleaner Pro

**Flutter desktop cleaner and developer workspace utility for macOS and Windows.**

Cleaner Pro helps developers inspect reclaimable disk space, review large or old files, and understand running processes before taking action. The interface groups cleanup tools into clear sections and asks for confirmation before cleanup.

## Features

- **Smart Scan** — scan available cleanup categories in one flow.
- **Project cleanup** — find generated folders such as `build`, `.dart_tool`, `node_modules`, `Pods`, `target`, and `__pycache__` in folders you add.
- **Developer junk** — inspect selected Xcode, Gradle, npm/Yarn, CocoaPods, simulator, and tool caches.
- **System junk** — review cache, temporary, log, and crash-report files that the app can access.
- **Large and old files** — filter by size and age before deciding what to remove.
- **Browser privacy cleanup** — targets browser cache; browsing history, passwords, and cookies are not part of this cleanup.
- **Trash review** — inspect trash items individually. Normal cleanup uses the system trash where supported.
- **Process monitor** — view CPU and memory use, filter and sort processes, and review process rules.
- **Game Mode** — inspect configured background tasks and apply the app's available game-mode actions.
- **Safety protections** — important system processes and Cleaner Pro are protected from termination; cleanup actions are selected and confirmed by the user.

> Cleanup tools can remove files. Review selected items before confirming. Access depends on operating-system permissions and the folders you choose.

## Platforms

- macOS
- Windows

Feature coverage differs by platform. Windows reports Windows-specific memory information; macOS has separate sandbox and privacy permissions. See the platform notes in the source and the in-app permission guidance.

## Run from source

Requirements: Flutter SDK. Windows desktop builds also require Visual Studio 2022 Build Tools with **Desktop development with C++** and the Windows SDK.

```sh
flutter pub get
flutter run -d macos
```

On Windows:

```powershell
flutter run -d windows
```

Build a release:

```sh
flutter build macos --release
flutter build windows --release
```

## macOS permissions

macOS privacy controls may prevent access to Desktop, Downloads, Documents, Trash, or other protected folders. Grant only the permissions needed for the folders you want to scan. The app includes guidance for Full Disk Access where required. The current macOS sandbox configuration and distribution implications are documented in the project source; review them before packaging or distributing a build.

## Tech

Flutter · Dart · Shared Preferences · File Picker

## Contributing

Issues and pull requests are welcome. Please include your OS version, Flutter version, reproduction steps, and relevant logs. Be careful not to attach private file paths or personal data in bug reports.

## License

No license has been selected for this project yet. Until a `LICENSE` file is added, all rights are reserved by default. Add the license you choose before describing the repository as open source.
"# cleaner_pro" 

## Screenshots

<p align="center">
  <img src="screenshots/smart-scan.png" alt="Cleaner Pro Smart Scan" width="49%" />
  <img src="screenshots/developer-junk.png" alt="Developer Junk cleanup" width="49%" />
</p>
<p align="center">
  <img src="screenshots/privacy-cleanup.png" alt="Privacy cleanup" width="49%" />
  <img src="screenshots/process-monitor.png" alt="Live process monitor" width="49%" />
</p>
<p align="center">
  <img src="screenshots/game-mode.png" alt="Game Mode" width="80%" />
</p>

