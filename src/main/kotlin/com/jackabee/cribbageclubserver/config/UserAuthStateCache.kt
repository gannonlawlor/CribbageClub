package com.jackabee.cribbageclubserver.config

import com.jackabee.cribbageclubserver.repository.UserRepository
import com.jackabee.cribbageclubserver.service.runAfterCommit
import org.springframework.stereotype.Component
import java.time.Clock
import java.time.Duration
import java.time.Instant
import java.util.concurrent.ConcurrentHashMap

/** The account facts every authenticated request is checked against. */
data class CachedUserAuthState(
    val tokenVersion: Int
)

/**
 * Short-lived cache of [CachedUserAuthState], so checking a JWT against the account
 * doesn't cost a query per request. Whoever changes a cached fact must call
 * [invalidate]. In-memory, so it assumes a single server like the rest of the app.
 */
@Component
class UserAuthStateCache(
    private val userRepository: UserRepository,
    private val clock: Clock = Clock.systemUTC()
) {
    private data class Entry(val state: CachedUserAuthState, val expiresAt: Instant)

    private val entries = ConcurrentHashMap<String, Entry>()

    /** Null when the account doesn't exist. */
    fun get(userId: String): CachedUserAuthState? {
        val now = clock.instant()
        entries[userId]?.takeIf { now.isBefore(it.expiresAt) }?.let { return it.state }

        entries.values.removeIf { !now.isBefore(it.expiresAt) }
        // Loading inside compute makes a concurrent invalidate wait and then win, so
        // a value read just before the change can't be cached after it.
        return entries.compute(userId) { _, _ ->
            userRepository.findById(userId).orElse(null)
                ?.let { Entry(CachedUserAuthState(it.tokenVersion), now.plus(TTL)) }
        }?.state
    }

    /** Whether a token carrying [tokenVersion] is still good for [userId]. */
    fun isCurrent(userId: String, tokenVersion: Int): Boolean {
        val state = get(userId) ?: return false
        return tokenVersion >= state.tokenVersion
    }

    /** Inside a transaction this takes effect on commit, when the new state is readable. */
    fun invalidate(userId: String) {
        runAfterCommit { entries.remove(userId) }
    }

    companion object {
        private val TTL: Duration = Duration.ofSeconds(60)
    }
}
