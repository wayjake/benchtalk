package app.benchtalk.android.design

import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Typography
import androidx.compose.material3.lightColorScheme
import androidx.compose.runtime.Composable

/**
 * Material 3 with BenchTalk's colours and type, so stock components (menus,
 * dialogs, text fields) look like the rest. One light theme, like the web and
 * iOS; Dark Mode doesn't change it.
 */
@Composable
fun BenchTalkTheme(content: @Composable () -> Unit) {
    val colors = lightColorScheme(
        primary = Palette.primary,
        onPrimary = Palette.onPrimary,
        primaryContainer = Palette.primarySoft,
        onPrimaryContainer = Palette.primaryInk,
        secondary = Palette.primary,
        onSecondary = Palette.onPrimary,
        // Selected segments and chips
        secondaryContainer = Palette.primarySoft,
        onSecondaryContainer = Palette.primaryInk,
        background = Palette.canvas,
        onBackground = Palette.ink,
        surface = Palette.surface,
        onSurface = Palette.ink,
        surfaceVariant = Palette.surface2,
        onSurfaceVariant = Palette.muted,
        surfaceContainer = Palette.surface,
        surfaceContainerHigh = Palette.surface,
        outline = Palette.field,
        outlineVariant = Palette.line,
        error = Palette.danger,
        onError = Palette.onPrimary,
        errorContainer = Palette.dangerSoft,
        onErrorContainer = Palette.danger,
    )
    val type = Typography(
        displaySmall = BtType.display,
        titleLarge = BtType.title,
        titleMedium = BtType.bodyStrong,
        bodyLarge = BtType.body,
        bodyMedium = BtType.small,
        labelLarge = BtType.label,
        labelMedium = BtType.caption,
    )
    MaterialTheme(colorScheme = colors, typography = type, content = content)
}
