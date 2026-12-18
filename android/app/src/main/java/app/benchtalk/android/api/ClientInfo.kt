package app.benchtalk.android.api

import app.benchtalk.android.BuildConfig

/** Who this app is, as the server sees it. Contract: docs/api/v1/README.md. */
data class ClientInfo(
    /** The marketing version (versionName), compared with the server's minSupported */
    val version: String,
    /** The build number (versionCode) */
    val build: String,
    /** Where the API and the web pages are, without a trailing slash */
    val apiBase: String,
) {
    /**
     * `BenchTalk-Client: android/0.1.0 (1)`. Required on every call, from the
     * very first build: an app that never sent it can't be told to update.
     */
    val header: String get() = if (build.isEmpty()) "android/$version" else "android/$version ($build)"

    /** "Android 0.1.0 (1)", for people. */
    val label: String get() = "Android $version" + if (build.isEmpty()) "" else " ($build)"

    /** A page on the web, for the parts the app doesn't have yet. */
    fun web(path: String): String = apiBase.trimEnd('/') + "/" + path.trimStart('/')

    companion object {
        /** Release builds call production; Debug builds the dev server (app/build.gradle.kts). */
        fun current() = ClientInfo(
            version = BuildConfig.VERSION_NAME,
            build = BuildConfig.VERSION_CODE.toString(),
            apiBase = BuildConfig.API_BASE.trimEnd('/'),
        )
    }
}
