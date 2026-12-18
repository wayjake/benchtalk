package app.benchtalk.android

import app.benchtalk.android.api.ClientInfo
import app.benchtalk.android.app.Pick
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

class ClientInfoTest {
    @Test fun theHeaderTheServerReads() {
        // The server's pattern (app/utils/api-client.ts): platform/version (build)
        val header = Regex("""^(ios|android)/(\d{1,4}(?:\.\d{1,4}){0,2})(?:\s+\((\d{1,9})\))?$""")
        val client = ClientInfo("0.1.0", "1", "http://10.0.2.2:5173")
        assertEquals("android/0.1.0 (1)", client.header)
        assertEquals(true, header.matches(client.header))
        assertEquals("android/0.1.0", ClientInfo("0.1.0", "", "x").header)
    }

    @Test fun webPages() {
        assertEquals("https://www.benchtalk.app/user/signup", ClientInfo("1", "1", "https://www.benchtalk.app").web("/user/signup"))
    }

    @Test fun picksRoundTrip() {
        val picks = listOf(Pick.Staff("c58z3dt"), Pick.Family("01a2", "c58z3dt"))
        picks.forEach { assertEquals(it, Pick.parse(it.raw)) }
        assertNull(Pick.parse("coach:x"))
    }
}
