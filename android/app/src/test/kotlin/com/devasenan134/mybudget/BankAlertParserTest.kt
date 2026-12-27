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
    fun readsAnExplicitAccountSuffixAndPostingDate() {
        val posted = parseBankAlert(
            "Card purchase",
            "A purchase of $12.34 on card ending in 0123 posted on 2026-12-27.",
        )
        assertEquals("0123", posted?.accountSuffix)
        assertEquals("2026-12-27", posted?.postedDate)
        val deposit = parseBankAlert(
            "Deposit",
            "A deposit of $30.00 to account ••5678 posted on 2026-12-27.",
        )
        assertEquals("5678", deposit?.accountSuffix)
        assertEquals("2026-12-27", deposit?.postedDate)
        val visa = parseBankAlert(
            "Card purchase",
            "A purchase of $12.34 on Visa ending 0123 posted on December 27, 2026.",
        )
        assertEquals("0123", visa?.accountSuffix)
        assertEquals("2026-12-27", visa?.postedDate)
    }

    @Test
    fun doesNotGuessTheAccountOrTreatAuthorizationAsPosting() {
        assertNull(parseBankAlert(
            "Card purchase", "Purchase of $12.34 on card ending 1234 from account ending 5678.",
        )?.accountSuffix)
        assertNull(parseBankAlert(
            "Card purchase", "Purchase of $12.34 at Merchant 1234.",
        )?.accountSuffix)
        assertNull(parseBankAlert(
            "Card purchase", "Purchase of $12.34 on card ending 12345678.",
        )?.accountSuffix)
        assertNull(parseBankAlert(
            "Card purchase approved", "Purchase of $12.34 posted on 2026-12-27.",
        )?.postedDate)
        assertNull(parseBankAlert(
            "Card purchase", "Purchase of $12.34 posted on 2026-02-30.",
        )?.postedDate)
    }

    @Test
    fun readsWalletPaymentsOnlyFromWallet() {
        val body = "You paid $12.34 at Fixture Market with virtual card ending 0123."
        val parsed = parseBankAlert("Payment successful", body, GOOGLE_WALLET_PACKAGE)
        assertEquals("Fixture Market", parsed?.description)
        assertEquals("0123", parsed?.accountSuffix)
        assertEquals("expense", parsed?.kind)
        assertNull(parsed?.postedDate)
        assertNull(parseBankAlert("Payment successful", body, "com.bank.example"))
        assertNull(parseBankAlert("New transaction", "Tap for details.", GOOGLE_WALLET_PACKAGE))
        assertNull(parseBankAlert("Credit card payment", "You paid $12.34.", GOOGLE_WALLET_PACKAGE))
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
