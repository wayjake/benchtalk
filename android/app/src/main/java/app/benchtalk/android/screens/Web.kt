package app.benchtalk.android.screens

import android.content.ActivityNotFoundException
import android.content.Context
import android.content.Intent
import androidx.browser.customtabs.CustomTabColorSchemeParams
import androidx.browser.customtabs.CustomTabsIntent
import androidx.compose.ui.graphics.toArgb
import androidx.core.net.toUri
import app.benchtalk.android.design.Palette

/**
 * Opens a BenchTalk page (the parts the app doesn't have yet, the legal links)
 * in a browser tab over the app, so Back returns here. The web keeps its own
 * sign-in: the app's token never goes to the browser.
 */
fun openWeb(context: Context, url: String) {
    val colors = CustomTabColorSchemeParams.Builder().setToolbarColor(Palette.surface.toArgb()).build()
    val intent = CustomTabsIntent.Builder()
        .setDefaultColorSchemeParams(colors)
        .setShowTitle(true)
        .build()
    try {
        intent.launchUrl(context, url.toUri())
    } catch (_: ActivityNotFoundException) {
        openOutside(context, url)
    }
}

/** Hands a link to whatever app handles it: Google Play for the store link. */
fun openOutside(context: Context, url: String) {
    try {
        context.startActivity(Intent(Intent.ACTION_VIEW, url.toUri()).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
    } catch (_: ActivityNotFoundException) {
        // No browser at all: nothing to open it with.
    }
}
