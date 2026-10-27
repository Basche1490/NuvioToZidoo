package io.github.basche1490.nuviotozidoo

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class LaunchRoutingTest {

    private val own = "io.github.basche1490.nuviotozidoo"

    @Test
    fun nuvioPackages() {
        assertTrue(LaunchRouting.isNuvioPackage("com.nuvio.tv"))
        assertTrue(LaunchRouting.isNuvioPackage("com.nuvio.app"))
        assertTrue(LaunchRouting.isNuvioPackage("com.nuvio.tv.debug"))
        assertFalse(LaunchRouting.isNuvioPackage("com.nuvio.tvfake"))
        assertFalse(LaunchRouting.isNuvioPackage("com.plexapp.android"))
        assertFalse(LaunchRouting.isNuvioPackage(null))
    }

    @Test
    fun sourceAppSkipsAndroidAndItself() {
        assertEquals("com.nuvio.tv", LaunchRouting.sourceApp("com.nuvio.tv", "com.nuvio.tv", own))
        assertEquals("com.plexapp.android", LaunchRouting.sourceApp(null, "com.plexapp.android", own))
        assertEquals("com.nuvio.tv", LaunchRouting.sourceApp("android", "com.nuvio.tv", own))
        assertNull(LaunchRouting.sourceApp(null, "com.android.intentresolver", own))
        assertNull(LaunchRouting.sourceApp(own, null, own))
        assertNull(LaunchRouting.sourceApp(null, null, own))
    }

    @Test
    fun routing() {
        fun route(source: String?, nuvioExtras: Boolean = false, installed: Boolean = true, pass: Boolean = true) =
            LaunchRouting.route(source, nuvioExtras, installed, pass)

        assertEquals(LaunchRoute.HANDLE, route("com.nuvio.tv"))
        assertEquals(LaunchRoute.HANDLE, route("com.nuvio.app"))
        assertEquals(LaunchRoute.FORWARD_TO_PLEXTOZIDOO, route("com.plexapp.android"))
        assertEquals(LaunchRoute.FORWARD_TO_PLEXTOZIDOO, route("com.plexapp.android", nuvioExtras = true))
        // Android didn't say who launched: Nuvio's extras decide.
        assertEquals(LaunchRoute.HANDLE, route(null, nuvioExtras = true))
        assertEquals(LaunchRoute.FORWARD_TO_PLEXTOZIDOO, route(null, nuvioExtras = false))
        // A video PlexToZidoo itself opened is never sent back to it.
        assertEquals(LaunchRoute.HANDLE, route("com.hpn789.plextozidoo"))
        // Without PlexToZidoo, or with passing turned off, everything plays here.
        assertEquals(LaunchRoute.HANDLE, route("com.plexapp.android", installed = false))
        assertEquals(LaunchRoute.HANDLE, route("com.plexapp.android", pass = false))
    }

    @Test
    fun referrers() {
        assertEquals("com.nuvio.tv", LaunchRouting.referrerPackage("android-app://com.nuvio.tv"))
        assertEquals("com.plexapp.android", LaunchRouting.referrerPackage("android-app://com.plexapp.android/https/x"))
        assertNull(LaunchRouting.referrerPackage("https://example.com"))
        assertNull(LaunchRouting.referrerPackage(null))
        assertNull(LaunchRouting.referrerPackage("android-app://"))
    }
}
