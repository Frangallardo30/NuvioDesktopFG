package com.nuvio.app.core.storage

import com.nuvio.app.features.player.desktop.NativePlayerBridge
import java.nio.file.Files
import java.nio.file.Path
import java.util.concurrent.TimeUnit

internal object WindowsPortableMode {
    private val appDirectory = findPortableDirectory(
        System.getProperty("os.name", ""),
        System.getProperty("jpackage.app-path"),
    )
    val dataDirectory: Path? = appDirectory?.resolve("Data")

    fun prepare() {
        val root = appDirectory ?: return
        val data = Files.createDirectories(root.resolve("Data"))
        val webView = root.resolve("WebView2")
        check(Files.isRegularFile(webView.resolve("msedgewebview2.exe"))) {
            "The portable WebView2 runtime is missing. Extract the whole Nuvio archive before opening it."
        }
        if (Files.getFileStore(webView).supportsFileAttributeView("acl")) {
            grantWebViewAppContainerAccess(webView)
        } else {
            check(!System.getProperty("os.name", "").startsWith("Windows 10")) {
                "On Windows 10, extract the portable version to a writable NTFS folder."
            }
        }
        NativePlayerBridge.ensureLoaded()
        NativePlayerBridge.configureWindowsPortableDirectories(data.toString(), webView.toString())
    }

    // Fixed WebView2 uses an AppContainer on Windows 10, which needs read and execute access.
    private fun grantWebViewAppContainerAccess(runtime: Path) {
        val systemDirectory = Path.of(System.getenv("SystemRoot") ?: "C:\\Windows", "System32")
        val process = ProcessBuilder(
            systemDirectory.resolve("icacls.exe").toString(),
            runtime.toString(),
            "/grant:r",
            "*S-1-15-2-1:(OI)(CI)(RX)",
            "*S-1-15-2-2:(OI)(CI)(RX)",
        ).redirectOutput(ProcessBuilder.Redirect.DISCARD)
            .redirectError(ProcessBuilder.Redirect.DISCARD)
            .start()
        val completed = process.waitFor(10, TimeUnit.SECONDS)
        if (!completed) process.destroyForcibly()
        check(completed && process.exitValue() == 0) {
            "WebView2 permissions could not be set. On Windows 10, extract Nuvio to a writable NTFS folder."
        }
    }

    internal fun findPortableDirectory(osName: String, launcherPath: String?): Path? {
        if (!osName.startsWith("Windows", ignoreCase = true) || launcherPath.isNullOrBlank()) return null
        val directory = Path.of(launcherPath).toAbsolutePath().normalize().parent ?: return null
        return directory.takeIf { Files.isRegularFile(it.resolve("nuvio-portable.marker")) }
    }
}
