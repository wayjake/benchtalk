package app.benchtalk.android.design

import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.interaction.collectIsPressedAsState
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.asPaddingValues
import androidx.compose.foundation.layout.safeDrawing
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.ripple
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.scale
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Shape
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.withStyle
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import app.benchtalk.android.R

// The shared pieces every screen is built from, the iOS app's
// Design/Components.swift in Compose. Touch targets are at least 48dp.

private val ButtonShape = RoundedCornerShape(14.dp)

/** Two soft ink shadows, as on iOS. 1: cards and raised buttons. 2: floating bars. 3: menus. */
fun Modifier.elevation(level: Int = 1, shape: Shape = ButtonShape): Modifier {
    val (radius, alpha) = when (level) {
        0 -> return this
        2 -> 14.dp to 0.14f
        3 -> 28.dp to 0.24f
        else -> 6.dp to 0.09f
    }
    return shadow(radius, shape, clip = false, ambientColor = Palette.ink.copy(alpha = alpha), spotColor = Palette.ink.copy(alpha = alpha))
}

@Composable
private fun PressableButton(
    onClick: () -> Unit,
    modifier: Modifier,
    enabled: Boolean,
    minHeight: Dp,
    background: Modifier.(pressed: Boolean) -> Modifier,
    content: @Composable () -> Unit,
) {
    val interaction = remember { MutableInteractionSource() }
    val pressed by interaction.collectIsPressedAsState()
    Box(
        contentAlignment = Alignment.Center,
        modifier = modifier
            .fillMaxWidth()
            .heightIn(min = minHeight)
            .scale(if (pressed && enabled) 0.97f else 1f)
            .alpha(if (enabled) 1f else 0.55f)
            .background(pressed)
            .clickable(interaction, ripple(), enabled = enabled, role = Role.Button, onClick = onClick)
            .padding(horizontal = 16.dp, vertical = 12.dp),
    ) { content() }
}

/** The one main action on a screen: primary fill, white label. */
@Composable
fun PrimaryButton(text: String, onClick: () -> Unit, modifier: Modifier = Modifier, enabled: Boolean = true, busy: Boolean = false) {
    PressableButton(
        onClick = onClick,
        modifier = modifier,
        enabled = enabled && !busy,
        minHeight = 52.dp,
        background = { pressed ->
            elevation(if (enabled) 2 else 0).background(if (pressed) Palette.primaryHover else Palette.primary, ButtonShape)
        },
    ) { BusyLabel(text, busy, Palette.onPrimary) }
}

/** A second choice: white, raised. */
@Composable
fun RaisedButton(text: String, onClick: () -> Unit, modifier: Modifier = Modifier, enabled: Boolean = true) {
    PressableButton(onClick, modifier, enabled, 52.dp, { elevation(1).background(Palette.surface, ButtonShape) }) {
        Text(text, style = BtType.bodyStrong, color = Palette.ink, textAlign = TextAlign.Center)
    }
}

/** A text action: primary label, no fill, still 48dp tall. */
@Composable
fun QuietButton(text: String, onClick: () -> Unit, modifier: Modifier = Modifier, enabled: Boolean = true) {
    TextButton(onClick = onClick, enabled = enabled, modifier = modifier.fillMaxWidth().heightIn(min = 48.dp)) {
        Text(text, style = BtType.bodyStrong, color = if (enabled) Palette.primary else Palette.subtle, textAlign = TextAlign.Center)
    }
}

/** A button label that swaps to a spinner while its action runs. */
@Composable
fun BusyLabel(text: String, busy: Boolean, color: Color) {
    if (busy) {
        CircularProgressIndicator(color = color, strokeWidth = 2.5.dp, modifier = Modifier.size(22.dp).semantics { contentDescription = text })
    } else {
        Text(text, style = BtType.bodyStrong, color = color, textAlign = TextAlign.Center)
    }
}

/** The logo tile and the wordmark, "Bench" in ink and "Talk" in primary. */
@Composable
fun Lockup(modifier: Modifier = Modifier, tile: Dp = 40.dp) {
    Row(
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(8.dp),
        modifier = modifier.clearAndSetSemantics { contentDescription = "BenchTalk" },
    ) {
        Image(painterResource(R.drawable.brand_mark), contentDescription = null, modifier = Modifier.size(tile))
        Text(
            buildAnnotatedString {
                withStyle(SpanStyle(color = Palette.ink)) { append("Bench") }
                withStyle(SpanStyle(color = Palette.primary)) { append("Talk") }
            },
            style = BtType.wordmark((tile.value * 0.56f).sp),
        )
    }
}

/** Behind the sign-in screens: a soft blue top fading to white. */
val EntryGround = Brush.verticalGradient(
    0f to Palette.groundEntry,
    0.4f to Palette.groundEntryMid,
    0.75f to Palette.surface,
)

/** Behind a signed-in screen: a light blue top fading to canvas. */
val ScreenGround = Brush.verticalGradient(0f to Palette.groundTop, 0.35f to Palette.canvas)

/** A white card with rounded corners and the level 1 shadow. */
@Composable
fun Card(modifier: Modifier = Modifier, content: @Composable ColumnScope.() -> Unit) {
    val shape = RoundedCornerShape(20.dp)
    Column(
        modifier = modifier
            .fillMaxWidth()
            .elevation(1, shape)
            .background(Palette.surface, shape)
            .clip(shape),
        content = content,
    )
}

/** What went wrong, in the server's words. */
@Composable
fun ErrorBanner(message: String, modifier: Modifier = Modifier) {
    Text(
        message,
        style = BtType.small,
        color = Palette.danger,
        modifier = modifier
            .fillMaxWidth()
            .background(Palette.dangerSoft, RoundedCornerShape(12.dp))
            .padding(horizontal = 14.dp, vertical = 12.dp)
            .semantics { liveRegion = LiveRegionMode.Polite },
    )
}

enum class ChipTone { Primary, Success, Warning, Danger, Neutral }

/** A small rounded label: "Up to date", "On its way". */
@Composable
fun Chip(text: String, tone: ChipTone, icon: ImageVector? = null) {
    val (fill, ink) = when (tone) {
        ChipTone.Primary -> Palette.primarySoft to Palette.primaryInk
        ChipTone.Success -> Palette.successSoft to Palette.success
        ChipTone.Warning -> Palette.warningSoft to Palette.warning
        ChipTone.Danger -> Palette.dangerSoft to Palette.danger
        ChipTone.Neutral -> Palette.surface2 to Palette.muted
    }
    Row(
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(4.dp),
        modifier = Modifier.background(fill, RoundedCornerShape(50)).padding(horizontal = 10.dp, vertical = 4.dp),
    ) {
        if (icon != null) Icon(icon, contentDescription = null, tint = ink, modifier = Modifier.size(14.dp))
        Text(text, style = BtType.caption, color = ink)
    }
}

/** A screen heading in the display face, marked as a heading for TalkBack. */
@Composable
fun Heading(text: String, modifier: Modifier = Modifier, textAlign: TextAlign? = null) {
    Text(text, style = BtType.display, color = Palette.ink, textAlign = textAlign, modifier = modifier.semantics { heading() })
}

/** An icon, a title, a sentence, and actions at the bottom. */
@Composable
fun CenteredMessage(icon: ImageVector, title: String, message: String, actions: @Composable ColumnScope.() -> Unit) {
    Column(
        horizontalAlignment = Alignment.CenterHorizontally,
        modifier = Modifier
            .fillMaxSize()
            .background(EntryGround)
            .padding(SafeContent)
            .padding(24.dp),
    ) {
        Spacer(Modifier.weight(1f))
        Box(
            contentAlignment = Alignment.Center,
            modifier = Modifier.size(76.dp).background(Palette.primarySoft, RoundedCornerShape(20.dp)),
        ) { Icon(icon, contentDescription = null, tint = Palette.primary, modifier = Modifier.size(36.dp)) }
        Heading(title, Modifier.padding(top = 24.dp), TextAlign.Center)
        Text(
            message,
            style = BtType.body,
            color = Palette.muted,
            textAlign = TextAlign.Center,
            modifier = Modifier.widthIn(max = 320.dp).padding(top = 12.dp),
        )
        Spacer(Modifier.weight(1f))
        Column(verticalArrangement = Arrangement.spacedBy(16.dp), horizontalAlignment = Alignment.CenterHorizontally, content = actions)
    }
}

/** The system bars' and the keyboard's space, which edge-to-edge screens pad by. */
val SafeContent: PaddingValues
    @Composable get() = WindowInsets.safeDrawing.asPaddingValues()

/** An outlined field with the BenchTalk border colours. */
fun Modifier.fieldFrame(focused: Boolean): Modifier {
    val shape = RoundedCornerShape(14.dp)
    return this
        .fillMaxWidth()
        .heightIn(min = 52.dp)
        .background(Palette.surface, shape)
        .border(if (focused) 2.dp else 1.dp, if (focused) Palette.primary else Palette.field, shape)
        .padding(horizontal = 14.dp, vertical = 14.dp)
}
