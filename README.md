<div align="center">

  <img src="https://nuvio.tv/assets/nuvio-app-logo-wordmark.webp" alt="Nuvio" width="320" />

  <p>
    A free, open-source media app for Windows, macOS, and Linux.
    <br />
    Bring your own sources. Nuvio turns them into a library with artwork, ratings, subtitles, and your place saved on every screen.
  </p>

  [Website](https://nuvio.tv) · [GitHub releases](https://github.com/NuvioMedia/NuvioDesktop/releases/latest) · [Support Nuvio](https://nuvio.tv/support)

</div>

## ⚠️ Alpha Software - Slow Development - Testers Only

Nuvio Desktop is currently in alpha and is intended only for testers. It is under development and is not suitable for daily use.

Expect breaking changes with every update. Features, settings, stored data, and compatibility may change or stop working without notice. Do not rely on this build as your primary media app, and report any issues you encounter during testing.

## Get Nuvio Desktop

Download the latest build from [GitHub Releases](https://github.com/NuvioMedia/NuvioDesktop/releases/latest).

- Windows: MSI installer
- macOS: DMG installer
- Linux: DEB, RPM, Flatpak, or AppImage

### Windows portable

Download the ZIP inside the `nuvio-windows-x64-portable` GitHub Actions artifact. Extract the whole ZIP to a writable local folder and double-click `Nuvio.exe`. The ZIP includes Java and WebView2. On Windows 10, use an NTFS drive.

Close Nuvio before moving the folder. Keep `Data` alongside `Nuvio.exe` to take your profiles, settings, and downloads with you. To update, extract the new version and copy `Data` into its folder.

## Build from source

```bash
git clone https://github.com/NuvioMedia/NuvioDesktop.git
cd NuvioDesktop
```

### Run the app

```bash
./gradlew :composeApp:run
```

On Windows PowerShell:

```powershell
.\gradlew.bat :composeApp:run
```

### Package the app

Build a release package for the current host:

```bash
./gradlew :composeApp:packageReleaseDistributionForCurrentOS
```

For platform-specific packaging:

Windows PowerShell:

```powershell
.\gradlew.bat :composeApp:packageReleaseMsi --rerun-tasks
```

To build the portable ZIP on Windows x64, use JDK 25, the Visual Studio C++ build tools, and the Microsoft.Web.WebView2 NuGet SDK. Fetch the bundled mpv runtime and pass the SDK directory to the packaging script:

```powershell
git lfs pull --include="composeApp/src/desktopMain/native/windows/runtime/**" --exclude=""
.\scripts\windows\package-portable.ps1 -WebView2Sdk C:\path\to\Microsoft.Web.WebView2.1.0.4078.44 -SmokeTest
```

macOS:

```bash
./scripts/build-macos-release-dmgs.sh --package-only
```

Linux:

```bash
./gradlew :composeApp:packageReleaseDeb
```

The shared app is built with Kotlin Multiplatform and Compose Multiplatform.

## License

[GNU General Public License v3.0](./LICENSE)
