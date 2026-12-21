package app.benchtalk.android.api

/**
 * Money in whole cents, never floating point: the same words and rules as
 * the web's formatCents, plainAmount and parseCents (app/utils/money.ts).
 */
object Money {
    /** "$1,234.56", "-$5.00" */
    fun format(cents: Long): String {
        val sign = if (cents < 0) "-" else ""
        val abs = if (cents < 0) -cents else cents
        val dollars = (abs / 100).toString().reversed().chunked(3).joinToString(",").reversed()
        return "$sign$$dollars.${(abs % 100).toString().padStart(2, '0')}"
    }

    /** Money back shows as "−$12.00", with a true minus sign, as on the web. */
    fun signed(cents: Long): String = if (cents < 0) "\u2212${format(-cents)}" else format(cents)

    /** "102.35" for a field or the clipboard */
    fun plain(cents: Long): String {
        val sign = if (cents < 0) "-" else ""
        val abs = if (cents < 0) -cents else cents
        return "$sign${abs / 100}.${(abs % 100).toString().padStart(2, '0')}"
    }

    /**
     * What was typed, with the phone's decimal separator read as a point:
     * where it's a comma, "85,50" would otherwise read as $8,550.00 (commas
     * are thousands to the server).
     */
    fun normalized(typed: String, decimalSeparator: Char): String =
        if (decimalSeparator == ',') typed.replace(".", "").replace(',', '.') else typed

    /** Dollars as typed ("85", "85.5", "$1,234.56", ".50") in cents, or null for anything else. */
    fun parse(input: String): Long? {
        val text = input.filter { it !in "$, " && !it.isWhitespace() }
        val parts = text.split('.')
        if (parts.size > 2) return null
        val whole = parts[0]
        val fraction = parts.getOrElse(1) { "" }
        if (!whole.all { it in '0'..'9' } || !fraction.all { it in '0'..'9' } || fraction.length > 2) return null
        if (whole.isEmpty() && fraction.isEmpty()) return null
        // Inside JavaScript's safe integers, so the server reads the same number
        if (whole.length > 14) return null
        val dollars = if (whole.isEmpty()) 0L else whole.toLong()
        val cents = fraction.padEnd(2, '0').toLong()
        val total = dollars * 100 + cents
        return if (total <= 9_007_199_254_740_991L) total else null
    }
}
