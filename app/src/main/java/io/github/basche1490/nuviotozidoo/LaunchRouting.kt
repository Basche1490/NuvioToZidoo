package io.github.basche1490.nuviotozidoo

/** What to do with a video another app asked this app to open. */
enum class LaunchRoute {
    /** A Nuvio video: play it here, with resume, skips and Up Next. */
    HANDLE,

    /** Any other app's video: pass it to PlexToZidoo exactly as it arrived. */
    FORWARD_TO_PLEXTOZIDOO,
}

/**
 * Lets this app be the "Always" choice in Android's "Open with" box without
 * taking over other apps' videos.
 *
 * Nuvio and the Plex app (with "Use external player") both open videos through
 * that box, and an "Always" choice there applies to every app. So this app
 * handles Nuvio's videos itself and passes everything else to PlexToZidoo
 * untouched, which then behaves exactly as if this app were not installed.
 * Apps that open PlexToZidoo by name (ZDMC's Plex add-on, the Silo Zidoo build)
 * never reach this app at all.
 */
object LaunchRouting {

    const val PLEXTOZIDOO_PACKAGE = "com.hpn789.plextozidoo"

    /** Nuvio's application ids: `com.nuvio.tv` (GitHub APK), `com.nuvio.app` (Play Store), and their debug builds. */
    fun isNuvioPackage(packageName: String?): Boolean =
        packageName != null && (packageName == "com.nuvio.tv" || packageName == "com.nuvio.app" ||
            packageName.startsWith("com.nuvio.tv.") || packageName.startsWith("com.nuvio.app."))

    /**
     * Packages that can show up as the launcher of an intent without being the
     * app the video came from: Android itself and its "Open with" box.
     */
    private val SYSTEM_CALLERS = setOf(
        "android",
        "com.android.intentresolver",
        "com.android.internal.app",
        "com.google.android.tv.frameworkpackagestubs",
    )

    /** The app the video came from, or null when Android doesn't say. */
    fun sourceApp(callingPackage: String?, referrerPackage: String?, ownPackage: String): String? =
        listOf(callingPackage, referrerPackage)
            .firstOrNull { !it.isNullOrBlank() && it !in SYSTEM_CALLERS && it != ownPackage }

    /**
     * Where a video goes.
     *
     * [sourceApp] is the launching app when known. [hasNuvioExtras] says the
     * intent carries extras only Nuvio sends among these apps, used when Android
     * doesn't name the launching app, so a Nuvio video is never sent away by mistake.
     */
    fun route(
        sourceApp: String?,
        hasNuvioExtras: Boolean,
        plexToZidooInstalled: Boolean,
        passOtherApps: Boolean,
    ): LaunchRoute {
        if (!plexToZidooInstalled || !passOtherApps) return LaunchRoute.HANDLE
        // PlexToZidoo opens videos the generic way when its "Use Zidoo player" is off;
        // sending those back to it would go round in circles.
        if (sourceApp == PLEXTOZIDOO_PACKAGE) return LaunchRoute.HANDLE
        val fromNuvio = if (sourceApp != null) isNuvioPackage(sourceApp) else hasNuvioExtras
        return if (fromNuvio) LaunchRoute.HANDLE else LaunchRoute.FORWARD_TO_PLEXTOZIDOO
    }

    /** Extras Nuvio puts on every external-player launch that the Plex app does not. */
    val NUVIO_EXTRA_KEYS = listOf("forcename", "skip_segments", "subs.filename")

    /** Package name from an `android-app://<package>` referrer. */
    fun referrerPackage(referrer: String?): String? {
        if (referrer.isNullOrBlank() || !referrer.startsWith("android-app://")) return null
        return referrer.removePrefix("android-app://").substringBefore('/').takeIf { it.isNotBlank() }
    }
}
