package com.devasenan134.mybudget

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

class BankAlertParserTest {
    @Test
    fun parsesPurchasesWithAndWithoutCurrency() {
        assertEquals(
            ParsedBankAlert("12.34", null, "Juniper Coffee", "expense"),
            parseBankAlert("Card purchase", "A purchase of $12.34 at Juniper Coffee."),
        )
        assertEquals(
            ParsedBankAlert("1234.56", "CAD", "Sample Store", "expense"),
            parseBankAlert("Authorized transaction", "A purchase at Sample Store for CAD 1,234.56."),
        )
        assertEquals(
            "USD",
            parseBankAlert("Transaction approved", "Your card was charged $9.00 USD.")?.currency,
        )
    }

    @Test
    fun distinguishesDepositsAndRefunds() {
        assertEquals(
            "inflow",
            parseBankAlert("Deposit", "You received a deposit of 150.00 CAD.")?.kind,
        )
        assertEquals(
            "refund",
            parseBankAlert("Refund", "A refund of US$9.00 at Sample Store.")?.kind,
        )
    }

    @Test
    fun skipsAmbiguousOrNonTransactionPreviews() {
        for (preview in listOf(
            "A purchase of $12.34 was declined.",
            "Reply to verify a $12.34 transaction.",
            "A purchase of $12.34, balance $120.00.",
            "Sign in to see the details.",
            "A purchase of $0.00.",
            "A purchase of $1.234.",
            "Sign-in code 828218 for $15.00.",
            "Credit card payment of $25.00 was received.",
            "A purchase of US$12.34 CAD.",
        )) {
            assertNull(preview, parseBankAlert("Card alert", preview))
        }
    }
}
