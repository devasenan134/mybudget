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

    /** The layout of a real alert from 2026-12-28, with the details changed. */
    @Test
    fun readsCibcCardPurchases() {
        val title = "Custom app notification"
        val body = "CIBC Dividend Platinum Visa card, 1234 DOORDASHFIXTURE $23.45"
        assertEquals(
            ParsedBankAlert("23.45", null, "DOORDASHFIXTURE", "expense", "1234"),
            parseBankAlert(title, body, CIBC_PACKAGE),
        )
        assertEquals(
            ParsedBankAlert("1023.45", null, "BOTTLE DEPOSIT 12", "expense", "1234"),
            parseBankAlert(
                title, "CIBC Visa card, 1234 BOTTLE DEPOSIT 12 $1,023.45", CIBC_PACKAGE),
        )
        assertNull(parseBankAlert(title, body, "com.bank.example"))
        assertNull(parseBankAlert(title, "$body was declined", CIBC_PACKAGE))
        assertNull(parseBankAlert(
            title, "CIBC Visa card, 1234 FIXTURE -$23.45", CIBC_PACKAGE))
        assertNull(parseBankAlert("Currently signed in", "CIBC Mobile Banking", CIBC_PACKAGE))
    }

    @Test
    fun cibcMerchantNamesDoNotDecideWhatHappened() {
        fun read(merchant: String) = parseBankAlert(
            "Custom app notification", "CIBC Visa card, 1234 $merchant $23.45", CIBC_PACKAGE)
        for (merchant in listOf("TRANSFER CAFE", "REWARD BOOKS", "LIMITLESS OFFER CO")) {
            assertEquals(merchant, read(merchant)?.description)
            assertEquals("expense", read(merchant)?.kind)
        }
        for (other in listOf("PAYMENT THANK YOU", "FIXTURE REFUND", "FIXTURE DECLINED")) {
            assertNull(other, read(other))
        }
    }

    @Test
    fun guessesUnknownWordingForReview() {
        fun guess(title: String, body: String, source: String? = null): ParsedBankAlert? {
            assertNull(body, parseBankAlert(title, body, source))
            return guessBankAlert(title, body, source)
        }
        assertEquals(
            ParsedBankAlert("23.45", null, "Fixture Market", "expense", "1234", certain = false),
            guess("Alert", "You spent $23.45 at Fixture Market on card ending in 1234. " +
                "If you don't recognize this, call us."),
        )
        assertEquals("80.00", guess("Alert", "Purchase over your $50 limit: $80.00")?.amount)
        assertEquals("12.34", guess("Alert", "A purchase of $12.34, balance $120.00.")?.amount)
        assertEquals("CAD", guess("Alert", "Charged CA$5.00")?.currency)
        assertEquals(
            ParsedBankAlert("4.50", null, "Bean Bar", "expense", certain = false),
            guess("Bean Bar", "$4.50 with Everyday Card", GOOGLE_WALLET_PACKAGE),
        )
        assertEquals("other", guess("Alert", "Payment $25.00 Fixture Hydro")?.movement)
        val refund = guess(
            "Alert", "CIBC Visa card, 1234 FIXTURE REFUND $23.45", CIBC_PACKAGE)
        assertEquals("refund", refund?.kind)
        for (body in listOf(
            "A purchase of $12.34 was declined.",
            "Your code is 482915 to approve $50.00.",
            "Your minimum payment of $25.00 is due.",
            "Sam Lee requested an e-Transfer of $50.00.",
            "Chequing 5678 balance: $500.00",
            "Earn $5.00 on your next order.",
            "Sign in to see the details.",
        )) {
            assertNull(body, guess("Alert", body))
        }
    }

    /** This layout is assumed, not copied from a real alert. */
    @Test
    fun readsWalletPurchasesTitledWithTheMerchant() {
        for (card in listOf("Visa ••1234", "CIBC Visa Infinite •••• 1234")) {
            assertEquals(
                ParsedBankAlert("23.45", "CAD", "DoorDash", "expense", "1234"),
                parseBankAlert("DoorDash", "CA$23.45 with $card", GOOGLE_WALLET_PACKAGE),
            )
        }
        assertEquals(
            "Card purchase",
            parseBankAlert("Payment successful", "$23.45 with Visa ••1234", GOOGLE_WALLET_PACKAGE)
                ?.description,
        )
        assertNull(parseBankAlert("DoorDash", "$23.45 with Visa ••1234", "com.bank.example"))
        assertNull(parseBankAlert("DoorDash", "Save $5.00 with Wallet", GOOGLE_WALLET_PACKAGE))
        for ((title, body) in listOf(
            "DoorDash" to "$23.45 with Visa ••1234 was declined",
            "DoorDash" to "$23.45 with Visa ••1234 didn't go through",
            "DoorDash" to "$23.45 with Visa ••1234\nPayment didn’t go through",
            "Payment unsuccessful" to "$23.45 with Visa ••1234",
        )) {
            assertNull(body, parseBankAlert(title, body, GOOGLE_WALLET_PACKAGE))
        }
    }

    @Test
    fun readsTransfersAndPaymentsForReview() {
        fun read(body: String) = parseBankAlert("Account alert", body)
            ?.let { listOf(it.description, it.kind, it.movement) }
        assertEquals(
            listOf("E-transfer from Sam Lee", "inflow", "other"),
            read("Your Interac e-Transfer of $50.00 from Sam Lee has been deposited."),
        )
        assertEquals(
            listOf("E-transfer to Sam Lee", "expense", "other"),
            read("You sent an INTERAC e-Transfer to Sam Lee for $50.00."),
        )
        assertEquals(
            listOf("Card payment", "inflow", "card"),
            read("Credit card payment of $25.00 was received."),
        )
        assertEquals(
            listOf("Card payment", "inflow", "card"),
            read("Thank you for your payment of $25.00."),
        )
        assertEquals(
            listOf("Card payment", "expense", "card"),
            read("A payment of $25.00 was made to your Visa ending in 0123."),
        )
        assertEquals(
            listOf("Payment to Fixture Hydro", "expense", "other"),
            read("A payment of $25.00 to Fixture Hydro was made from account ending in 5678."),
        )
        assertEquals(
            listOf("E-transfer to Sam Lee", "expense", "other"),
            read("Your Interac e-Transfer to Sam Lee for $50.00 has been deposited."),
        )
        assertEquals(
            listOf("Payment to Netflix", "expense", "other"),
            read("A payment of $25.00 to Netflix was made using your Visa ending in 0123."),
        )
        assertEquals(
            listOf("Card payment", "inflow", "card"),
            read("Your payment of $25.00 to your CIBC Visa was received."),
        )
        assertEquals(
            listOf("Transfer", "expense", "own"),
            read("$25.00 was transferred from your chequing to your savings."),
        )
    }

    @Test
    fun skipsMoneyThatHasNotMoved() {
        for (preview in listOf(
            "Sam Lee sent you an e-Transfer of $50.00. Accept it by Friday.",
            "Sam Lee requested an e-Transfer of $50.00.",
            "Your payment of $25.00 is scheduled for Friday.",
            "Your minimum payment of $25.00 is due.",
            "A transfer of $25.00 was cancelled.",
            "An e-Transfer of $25.00 failed to send.",
            "Payment of $25.00 received. Balance $100.00.",
        )) {
            assertNull(preview, parseBankAlert("Account alert", preview))
        }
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
            "A purchase of US$12.34 CAD.",
        )) {
            assertNull(preview, parseBankAlert("Card alert", preview))
        }
    }
}
