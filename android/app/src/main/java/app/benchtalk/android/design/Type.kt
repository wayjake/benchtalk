package app.benchtalk.android.design

import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.Font
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.TextUnit
import androidx.compose.ui.unit.sp
import app.benchtalk.android.R

// Barlow Semi Condensed for display, Geist for the rest, as on iOS
// (docs/design-system/). Sizes are sp, so they follow the phone's font size.

val Geist = FontFamily(
    Font(R.font.geist_regular, FontWeight.Normal),
    Font(R.font.geist_semibold, FontWeight.SemiBold),
)
val Barlow = FontFamily(Font(R.font.barlow_semi_condensed_bold, FontWeight.Bold))

object BtType {
    val display = TextStyle(fontFamily = Barlow, fontWeight = FontWeight.Bold, fontSize = 38.sp, lineHeight = 40.sp)
    val title = TextStyle(fontFamily = Geist, fontWeight = FontWeight.SemiBold, fontSize = 19.sp, lineHeight = 24.sp)
    val body = TextStyle(fontFamily = Geist, fontWeight = FontWeight.Normal, fontSize = 17.sp, lineHeight = 23.sp)
    val bodyStrong = body.copy(fontWeight = FontWeight.SemiBold)
    val label = TextStyle(fontFamily = Geist, fontWeight = FontWeight.SemiBold, fontSize = 15.sp, lineHeight = 20.sp)
    val small = label.copy(fontWeight = FontWeight.Normal)
    val caption = TextStyle(fontFamily = Geist, fontWeight = FontWeight.SemiBold, fontSize = 13.sp, lineHeight = 17.sp)
    val codeDigit = TextStyle(fontFamily = Geist, fontWeight = FontWeight.SemiBold, fontSize = 26.sp)

    fun wordmark(size: TextUnit) = TextStyle(fontFamily = Barlow, fontWeight = FontWeight.Bold, fontSize = size)
}
