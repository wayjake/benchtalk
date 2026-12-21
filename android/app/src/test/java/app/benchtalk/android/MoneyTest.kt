package app.benchtalk.android

import app.benchtalk.android.api.Money
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

class MoneyTest {
    @Test fun formats() {
        assertEquals("$0.00", Money.format(0))
        assertEquals("$5.07", Money.format(507))
        assertEquals("$1,234.56", Money.format(123456))
        assertEquals("$1,000,000.00", Money.format(100000000))
        assertEquals("-$5.00", Money.format(-500))
        assertEquals("\u2212$12.00", Money.signed(-1200))
        assertEquals("$12.00", Money.signed(1200))
        assertEquals("102.35", Money.plain(10235))
        assertEquals("0.05", Money.plain(5))
    }

    @Test fun parsesWhatPeopleType() {
        assertEquals(8500L, Money.parse("85"))
        assertEquals(8550L, Money.parse("85.5"))
        assertEquals(8550L, Money.parse("85.50"))
        assertEquals(123456L, Money.parse("$1,234.56"))
        assertEquals(50L, Money.parse(".50"))
        assertEquals(1200L, Money.parse("12."))
        assertEquals(1200L, Money.parse(" 12 "))
    }

    @Test fun refusesTheRest() {
        assertNull(Money.parse(""))
        assertNull(Money.parse("."))
        assertNull(Money.parse("1.234"))
        assertNull(Money.parse("-5"))
        assertNull(Money.parse("12a"))
        assertNull(Money.parse("1.2.3"))
        assertNull(Money.parse("99999999999999999"))
    }

    @Test fun readsACommaDecimalSeparator() {
        assertEquals(8550L, Money.parse(Money.normalized("85,50", ',')))
        assertEquals(855000L, Money.parse(Money.normalized("8.550", ',')))
        assertEquals(855000L, Money.parse(Money.normalized("8,550", '.')))
    }
}
