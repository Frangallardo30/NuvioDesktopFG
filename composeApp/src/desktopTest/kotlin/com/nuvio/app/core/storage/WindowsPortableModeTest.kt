package com.nuvio.app.core.storage

import java.nio.file.Files
import org.junit.Rule
import org.junit.rules.TemporaryFolder
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNull

class WindowsPortableModeTest {
    @get:Rule
    val temporary = TemporaryFolder()

    @Test
    fun portableMarkerFollowsLauncherWhenFolderMoves() {
        val original = temporary.newFolder("Nuvio before move").toPath()
        Files.createFile(original.resolve("nuvio-portable.marker"))
        val launcher = Files.createFile(original.resolve("Nuvio.exe"))
        assertEquals(original, WindowsPortableMode.findPortableDirectory("Windows 11", launcher.toString()))

        val moved = Files.move(original, original.resolveSibling("Nuvio after move"))
        assertNull(WindowsPortableMode.findPortableDirectory("Windows 11", launcher.toString()))
        assertEquals(moved, WindowsPortableMode.findPortableDirectory("Windows 10", moved.resolve("Nuvio.exe").toString()))
    }

    @Test
    fun regularLauncherDoesNotEnablePortableMode() {
        val launcher = temporary.newFile("Nuvio.exe").toPath()
        assertNull(WindowsPortableMode.findPortableDirectory("Windows 11", launcher.toString()))
        Files.createFile(launcher.resolveSibling("nuvio-portable.marker"))
        assertNull(WindowsPortableMode.findPortableDirectory("Linux", launcher.toString()))
        assertNull(WindowsPortableMode.findPortableDirectory("Windows 11", null))
    }
}
