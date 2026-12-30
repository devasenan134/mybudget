package com.devasenan134.mybudget

import java.time.LocalDate
import java.time.format.DateTimeFormatterBuilder
import java.time.format.ResolverStyle
import java.util.Locale

internal data class ParsedBankAlert(
    val amount: String,
    val currency: String?,
    val description: String,
    val kind: String,
    val accountSuffix: String? = null,
    val postedDate: String? = null,
    /** card, own or other for a transfer or payment; see parseMovement. */
    val movement: String? = null,
    /** The alert reports posting, as opposed to the purchase itself. */
    val posted: Boolean = false,
    /** False for a guess, which the user must check before it is saved. */
    val certain: Boolean = true,
)

private val unrelated = Regex(
    """\b(?:declined|failed|reversed|pre-?authori[sz](?:ation|ed)|on hold|potential|suspicious|fraud|verify|verification|passcode|security code|one[- ]time|sign[- ]in code|login code|otp|low balance|available credit|available balance|payment due|reward|offer|threshold|limit|if you|did you|do you recognize)\b""",
    RegexOption.IGNORE_CASE,
)
private val money = Regex(
    """(?<![\w.,+\-])(?:(CA\$|US\$|C\$|\$|CAD\b\s*\$?|USD\b\s*\$?|EUR\b|GBP\b|€|£)\s*)(\d{1,3}(?:,\d{3})+(?:\.\d{2})?|\d{1,9}(?:\.\d{2})?)(?:\s*(CAD|USD|EUR|GBP)\b)?(?!\w|[.,]\d)|(?<![\w.,+\-])(\d{1,9}(?:\.\d{2})?)\s+(CAD|USD|EUR|GBP)\b""",
    RegexOption.IGNORE_CASE,
)
private val activity = Regex(
    """\b(?:purchase|refund|deposit|withdrawal|card transaction|transaction (?:was )?approved|authori[sz]ed transaction)\b""",
    RegexOption.IGNORE_CASE,
)
private val transferOrPayment = Regex(
    """\b(?:e-?transfer|transfer(?:red)?|payment)\b""", RegexOption.IGNORE_CASE,
)
private val merchant = Regex(
    """^\s+(?:at|from)\s+([^\r\n]+?)(?=\s+(?:on|using|with|to)\s|[.!?](?:\s|$)|$)""",
    RegexOption.IGNORE_CASE,
)

private val merchantBeforeAmount = Regex(
    """\b(?:at|from)\s+([^\r\n]+?)\s+for\s*$""", RegexOption.IGNORE_CASE,
)

private val accountSuffix = Regex(
    """\b(?:account|card|visa|mastercard|amex|chequing|checking|savings)(?:\s+(?:number|no\.?))?\s*(?:(?:ending(?:\s+in)?|ends\s+in)\s*[:#]?\s*(?:[*•x]{2,}\s*)?|[*•x]{2,}\s*)([0-9]{4})(?![0-9])""",
    RegexOption.IGNORE_CASE,
)
private val postedDate = Regex(
    """\bposted(?:\s+on|\s+date)?\s*:?\s+(\d{4}-\d{2}-\d{2}|[A-Z]{3,9} \d{1,2}, \d{4})\b""", RegexOption.IGNORE_CASE,
)
private val postedWord = Regex("""\bposted\b""", RegexOption.IGNORE_CASE)
private val unposted = Regex("""\b(?:pending|authori[sz](?:ed|ation)|approved|not (?:yet )?posted)\b""", RegexOption.IGNORE_CASE)

private val bankDateFormats = listOf("MMM d, uuuu", "MMMM d, uuuu").map { pattern ->
    DateTimeFormatterBuilder().parseCaseInsensitive().appendPattern(pattern)
        .toFormatter(Locale.ENGLISH).withResolverStyle(ResolverStyle.STRICT)
}

private fun parsePostedDate(value: String): String? {
    if (value.firstOrNull()?.isDigit() == true) {
        return runCatching { LocalDate.parse(value).toString() }.getOrNull()
    }
    return bankDateFormats.firstNotNullOfOrNull { formatter ->
        runCatching { LocalDate.parse(value, formatter).toString() }.getOrNull()
    }
}

internal const val CIBC_PACKAGE = "com.cibc.android.mobi"
// "CIBC … Visa card, 1234 MERCHANT $12.34" says nothing else, not even "purchase".
private val cibcPurchase = Regex(
    """^\s*CIBC\b[^\r\n,]*\bcard,\s*([0-9]{4})\s+([^\r\n$]+?)\s+\$([0-9]{1,3}(?:,[0-9]{3})+|[0-9]{1,9})(\.[0-9]{2})\s*$""",
    RegexOption.IGNORE_CASE,
)
// Words in the merchant's place that may mean it wasn't a purchase.
private val cibcOther = Regex(
    """^payment\b|\b(?:thank you|refund(?:ed)?|return(?:ed)?|credit(?:ed)?|declined|reversed|reversal|cancel(?:l?ed)?|pre-?authori[sz](?:ation|ed))\b""",
    RegexOption.IGNORE_CASE,
)

/** Read before the general rules, which would trip over words in a merchant's name. */
private fun parseCibcPurchase(title: String, body: String): ParsedBankAlert? {
    if (unrelated.containsMatchIn(title) || transferOrPayment.containsMatchIn(title)) return null
    val (suffix, merchant, whole, cents) = cibcPurchase.find(body)?.destructured ?: return null
    val amount = whole.replace(",", "") + cents
    if (cibcOther.containsMatchIn(merchant) || amount.toBigDecimal().signum() != 1) return null
    return ParsedBankAlert(amount, null, merchant.take(80), "expense", suffix)
}

internal const val GOOGLE_WALLET_PACKAGE = "com.google.android.apps.walletnfcrel"
private val walletPurchase = Regex(
    """\b(?:you paid|paid|contactless payment|tap.to.pay|payment (?:made|successful|complete))\b""",
    RegexOption.IGNORE_CASE,
)
// Wallet can put the merchant in the title and "$12.34 with Visa ••1234" below.
private val walletCard = Regex(
    """^\s+with\s+[^\r\n]*?[*•·]{2,}\s*([0-9]{4})[ \t]*\.?[ \t]*(?=[\r\n]|$)""", RegexOption.IGNORE_CASE,
)
private val walletExclusion = Regex(
    """\b(?:transfer|e-transfer|card payment|credit card payment|sent money|payment (?:request|reminder)|unsuccessful|not completed|cancel(?:l?ed)?|couldn['’]t|didn['’]t|try again)\b""",
    RegexOption.IGNORE_CASE,
)

// Transfers and payments. Banks word these many ways, so they need a word that
// says the money moved, and Margin always asks before saving them.
private val notMovedYet = Regex(
    """\b(?:request(?:ed|s)?|remind(?:er)?|schedul(?:ed|e)|will be|upcoming|cancel(?:l?ed)?|expire[sd]?|pending|(?:a)?waiting|to be deposited|accept|set up|register(?:ed)?|due|minimum)\b""",
    RegexOption.IGNORE_CASE,
)
private val movedIn = Regex(
    """\b(?:received|deposit(?:ed)?|credited|sent you|thank you for your)\b""", RegexOption.IGNORE_CASE,
)
private val movedOut = Regex(
    """\b(?:sent|made|completed|transferred|posted|withdrawn|debited)\b""", RegexOption.IGNORE_CASE,
)
private val eTransfer = Regex("""\be-?transfer\b""", RegexOption.IGNORE_CASE)
private val cardPayment = Regex(
    """\b(?:thank you for your payment|(?:card|visa|mastercard|amex) payment|payment\b[^\r\n]*\b(?:to|for)\s+(?:(?!(?:from|using|with|by|on|was|is)\b)[\w-]+\s+){0,4}(?:card|visa|mastercard|amex))\b""",
    RegexOption.IGNORE_CASE,
)
private val counterparty = Regex(
    """\b(from|to)\s+(?!(?:your|my|the|an?|account|card|visa|mastercard|amex|chequing|checking|savings|credit)\b)([^\r\n$]+?)(?=\s+(?:on|using|with|to|from|for|of|has|have|was|is|and|in|made)\b|[.!?,:](?:\s|$)|\s*$)""",
    RegexOption.IGNORE_CASE,
)

/** The label, direction and movement of a transfer or payment, or null. */
private fun parseMovement(text: String): Triple<String, String, String>? {
    if (notMovedYet.containsMatchIn(text)) return null
    val incoming = movedIn.containsMatchIn(text)
    if (!incoming && !movedOut.containsMatchIn(text)) return null
    val match = counterparty.find(text)
    val party = match?.groupValues?.get(2)?.trim()
    val word = match?.groupValues?.get(1)?.lowercase()
    // Who it went to or came from outranks the verb: a sent e-transfer is also
    // "deposited" once the other person accepts it.
    val kind = when (word) {
        "from" -> "inflow"
        "to" -> "expense"
        else -> if (incoming) "inflow" else "expense"
    }
    fun label(name: String) = if (party == null) name else "$name $word $party"
    return when {
        eTransfer.containsMatchIn(text) -> Triple(label("E-transfer"), kind, "other")
        cardPayment.containsMatchIn(text) -> 
            Triple("Card payment", if (incoming) "inflow" else "expense", "card")
        Regex("""\btransfer(?:red)?\b""", RegexOption.IGNORE_CASE).containsMatchIn(text) ->
            Triple(label("Transfer"), kind, if (party == null) "own" else "other")
        else -> Triple(label("Payment"), kind, "other")
    }
}

internal fun alertText(title: String, body: String) =
    if (body.startsWith(title, ignoreCase = true)) body else "$title\n$body"

internal fun parseBankAlert(title: String, body: String, source: String? = null): ParsedBankAlert? {
    if (source == CIBC_PACKAGE && cibcPurchase.containsMatchIn(body)) {
        return parseCibcPurchase(title, body)
    }
    val text = alertText(title, body)
    if (text.length > 1000 || unrelated.containsMatchIn(text)) return null
    val wallet = source == GOOGLE_WALLET_PACKAGE
    if (wallet && walletExclusion.containsMatchIn(text)) return null
    val movement = if (!wallet && transferOrPayment.containsMatchIn(text))
        parseMovement(text) ?: return null else null
    val value = money.findAll(text).singleOrNull() ?: return null
    val paidWith = if (wallet) walletCard.find(text.substring(value.range.last + 1)) else null
    val event = if (movement != null) "" else activity.find(text)?.value?.lowercase()
        ?: if (paidWith != null || wallet && walletPurchase.containsMatchIn(text)) "purchase"
        else return null
    val amount = (value.groups[2]?.value ?: value.groups[4]?.value ?: return null)
        .replace(",", "")
    if (amount.toBigDecimalOrNull()?.signum() != 1) return null
    val prefix = when (value.groups[1]?.value?.trim()?.uppercase()?.removeSuffix("$")?.trim()) {
        "CA", "C", "CAD" -> "CAD"
        "US", "USD" -> "USD"
        "€", "EUR" -> "EUR"
        "£", "GBP" -> "GBP"
        else -> null
    }
    val suffix = (value.groups[3]?.value ?: value.groups[5]?.value)?.uppercase()
    if (prefix != null && suffix != null && prefix != suffix) return null
    val (kind, label) = when (event) {
        "refund" -> "refund" to "Refund"
        "deposit" -> "inflow" to "Deposit"
        "withdrawal" -> "expense" to "Withdrawal"
        else -> "expense" to "Card purchase"
    }
    val name = if (event == "deposit" || event == "withdrawal") null else
        (merchant.find(text.substring(value.range.last + 1))
            ?: merchantBeforeAmount.find(text.substring(0, value.range.first)))
            ?.groupValues?.get(1)?.trim()
            ?: title.trim().takeIf {
                paidWith != null && it.isNotEmpty() && it.lowercase() !in setOf("google wallet", "google pay") &&
                    listOf(money, activity, walletPurchase).none { word -> word.containsMatchIn(it) }
            }
    val account = paidWith?.groupValues?.get(1)
        ?: accountSuffix.findAll(text).map { it.groupValues[1] }.distinct().singleOrNull()
    val date = if (unposted.containsMatchIn(text)) null else
        postedDate.findAll(text).map { it.groupValues[1] }.distinct().singleOrNull()
            ?.let(::parsePostedDate)
    val posted = !unposted.containsMatchIn(text) && postedWord.containsMatchIn(text)
    if (movement != null) {
        val (label, direction, type) = movement
        return ParsedBankAlert(
            amount, suffix ?: prefix, label.take(80), direction, account, date, type, posted,
        )
    }
    return ParsedBankAlert(
        amount, suffix ?: prefix, name?.take(80) ?: label, kind, account, date, posted = posted,
    )
}

// What guessBankAlert skips: codes, money that didn't move, and advertising.
// Unlike [unrelated] it allows words that real purchase alerts also carry, such
// as "if you don't recognize this" and "over your $50 limit".
private val notATransaction = Regex(
    """\b(?:declined|failed|reversed|pre-?authori[sz](?:ation|ed)|on hold|suspicious|fraud|verify|verification|passcode|password|security code|code|one[- ]time|otp|low balance|payment due|due|statement|reward|offer|bonus|cash ?back|earn|save up to|promo(?:tion)?|unsuccessful|not completed|couldn['’]t|didn['’]t|try again|did you|do you recognize|cancel(?:l?ed)?)\b|\bsave \$|% off\b""",
    RegexOption.IGNORE_CASE,
)
private val anyMoney = Regex(
    """(?<![\w.,])(?:(CA|US|C)?\$|(CAD|USD|EUR|GBP)\b\s*\$?|(€|£))\s*(\d{1,3}(?:,\d{3})+(?:\.\d{2})?|\d{1,9}(?:\.\d{2})?)(?!\d|[.,]\d)(?:\s*(CAD|USD|EUR|GBP)\b)?""",
    RegexOption.IGNORE_CASE,
)
// "Limit: $50" isn't the amount, but the $80 in "over your $50 limit: $80" is.
private val notTheAmount = Regex(
    """(?<!\$[\d,.]{1,12}\s)\b(?:balance|limit|threshold|available|over|above|more than)\b[^$\d.!?\r\n]*$""",
    RegexOption.IGNORE_CASE,
)
private val moneyIn = Regex("""\b(?:refund(?:ed)?|received|deposit(?:ed)?|credited|sent you)\b""", RegexOption.IGNORE_CASE)

/**
 * A draft for an alert parseBankAlert can't read, so it waits for review
 * instead of being lost. Null when nothing says how much, or it isn't money
 * that moved.
 */
internal fun guessBankAlert(title: String, body: String, source: String? = null): ParsedBankAlert? {
    val text = alertText(title, body)
    if (text.length > 1000 || notATransaction.containsMatchIn(text)) return null
    val wallet = source == GOOGLE_WALLET_PACKAGE
    if (wallet && walletExclusion.containsMatchIn(text)) return null
    val moves = transferOrPayment.containsMatchIn(text)
    if (moves && notMovedYet.containsMatchIn(text)) return null
    val value = anyMoney.findAll(text)
        .firstOrNull { !notTheAmount.containsMatchIn(text.substring(0, it.range.first)) } ?: return null
    val amount = value.groupValues[4].replace(",", "")
    if (amount.toBigDecimal().signum() != 1) return null
    val sign = value.groupValues[1].uppercase()
    val currency = when {
        value.groupValues[5].isNotEmpty() -> value.groupValues[5].uppercase()
        value.groupValues[2].isNotEmpty() -> value.groupValues[2].uppercase()
        value.groupValues[3] == "€" -> "EUR"
        value.groupValues[3] == "£" -> "GBP"
        sign == "US" -> "USD"
        sign.isNotEmpty() -> "CAD"
        else -> null
    }
    val name = merchant.find(text.substring(value.range.last + 1))?.groupValues?.get(1)?.trim()
        ?: merchantBeforeAmount.find(text.substring(0, value.range.first))?.groupValues?.get(1)?.trim()
        ?: title.trim().takeIf {
            wallet && it.isNotEmpty() && it.lowercase() !in setOf("google wallet", "google pay") &&
                !anyMoney.containsMatchIn(it)
        }
    val incoming = moneyIn.find(text)?.value?.lowercase()
    return ParsedBankAlert(
        amount, currency, name?.take(80) ?: "Bank alert",
        when {
            incoming == null -> "expense"
            incoming.startsWith("refund") && !moves -> "refund"
            else -> "inflow"
        },
        accountSuffix.findAll(text).map { it.groupValues[1] }.distinct().singleOrNull(),
        movement = if (moves && !wallet) "other" else null,
        certain = false,
    )
}
