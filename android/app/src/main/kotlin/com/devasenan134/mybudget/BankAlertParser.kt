package com.devasenan134.mybudget

internal data class ParsedBankAlert(
    val amount: String,
    val currency: String?,
    val description: String,
    val kind: String,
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
    """\b(?:transfer|e-transfer|payment)\b""", RegexOption.IGNORE_CASE,
)
private val merchant = Regex(
    """^\s+(?:at|from)\s+([^\r\n]+?)(?=\s+(?:on|using|with|to)\s|[.!?](?:\s|$)|$)""",
    RegexOption.IGNORE_CASE,
)

private val merchantBeforeAmount = Regex(
    """\b(?:at|from)\s+([^\r\n]+?)\s+for\s*$""", RegexOption.IGNORE_CASE,
)

internal fun parseBankAlert(title: String, body: String): ParsedBankAlert? {
    val text = if (body.startsWith(title, ignoreCase = true)) body else "$title\n$body"
    if (text.length > 1000 || unrelated.containsMatchIn(text) ||
        transferOrPayment.containsMatchIn(text)) return null
    val event = activity.find(text)?.value?.lowercase() ?: return null
    val value = money.findAll(text).singleOrNull() ?: return null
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
    return ParsedBankAlert(amount, suffix ?: prefix, name?.take(80) ?: label, kind)
}
