package com.jackabee.cribbageclubserver.service

/** One normal form for stored and looked-up addresses. */
object EmailAddress {
    private const val MAX_LENGTH = 254

    /** ASCII only, so look-alike characters can't pass for someone else's address. */
    private val PATTERN = Regex("""[a-z0-9.!#$%&'*+/=?^_`{|}~-]+@[a-z0-9-]+(\.[a-z0-9-]+)+""")

    fun normalize(raw: String): String = raw.trim().lowercase()

    /** Normalizes [raw], or throws when it isn't a usable address. */
    fun parse(raw: String): String = normalize(raw).also {
        require(it.length <= MAX_LENGTH && PATTERN.matches(it)) { "Enter a valid email address" }
    }
}
