package com.jackabee.cribbageclubserver.config

import com.jackabee.cribbageclubserver.entity.UserEntity
import com.jackabee.cribbageclubserver.repository.UserRepository
import com.jackabee.cribbageclubserver.testutil.MutableClock
import org.junit.jupiter.api.Test
import org.mockito.kotlin.any
import org.mockito.kotlin.doAnswer
import org.mockito.kotlin.mock
import org.mockito.kotlin.times
import org.mockito.kotlin.verify
import org.springframework.transaction.support.TransactionSynchronizationManager
import java.time.Duration
import java.util.Optional
import kotlin.test.assertFalse
import kotlin.test.assertNull
import kotlin.test.assertTrue

class UserAuthStateCacheTest {

    private val stored = mutableMapOf("u1" to UserEntity(id = "u1", username = "alice"))
    private val users = mock<UserRepository> {
        on { findById(any()) } doAnswer { Optional.ofNullable(stored[it.getArgument<String>(0)]) }
    }
    private val clock = MutableClock()
    private val cache = UserAuthStateCache(users, clock)

    private fun revoke() {
        stored["u1"] = UserEntity(id = "u1", username = "alice", tokenVersion = 1)
    }

    @Test
    fun `loads once until the entry expires`() {
        repeat(3) { assertTrue(cache.isCurrent("u1", 0)) }
        verify(users, times(1)).findById("u1")

        revoke()
        clock.advance(Duration.ofSeconds(60))
        assertFalse(cache.isCurrent("u1", 0))
        assertTrue(cache.isCurrent("u1", 1))
    }

    @Test
    fun `invalidate takes effect at once`() {
        assertTrue(cache.isCurrent("u1", 0))
        revoke()
        cache.invalidate("u1")
        assertFalse(cache.isCurrent("u1", 0))
    }

    @Test
    fun `inside a transaction invalidate waits for the commit`() {
        cache.get("u1")
        TransactionSynchronizationManager.initSynchronization()
        try {
            cache.invalidate("u1")
            revoke()
            assertTrue(cache.isCurrent("u1", 0))
            TransactionSynchronizationManager.getSynchronizations().forEach { it.afterCommit() }
            assertFalse(cache.isCurrent("u1", 0))
        } finally {
            TransactionSynchronizationManager.clearSynchronization()
        }
    }

    @Test
    fun `an unknown account has no state and is never current`() {
        assertNull(cache.get("gone"))
        assertFalse(cache.isCurrent("gone", 0))
    }
}
