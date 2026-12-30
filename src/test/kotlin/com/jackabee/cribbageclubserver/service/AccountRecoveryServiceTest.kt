package com.jackabee.cribbageclubserver.service

import com.jackabee.cribbageclubserver.config.UserAuthStateCache
import com.jackabee.cribbageclubserver.repository.AccountTokenRepository
import com.jackabee.cribbageclubserver.repository.UserRepository
import com.jackabee.cribbageclubserver.testutil.FakeEmailConfig
import com.jackabee.cribbageclubserver.testutil.FakeMailSenderHolder
import com.jackabee.cribbageclubserver.testutil.MutableClock
import com.jackabee.cribbageclubserver.testutil.wrongCode
import com.jackabee.cribbageclubserver.websocket.LiveWebSocketSessions
import org.junit.jupiter.api.Test
import org.junit.jupiter.api.assertThrows
import org.mockito.Mockito.never
import org.mockito.Mockito.verify
import org.springframework.beans.factory.annotation.Autowired
import org.springframework.boot.test.context.SpringBootTest
import org.springframework.boot.test.context.TestConfiguration
import org.springframework.context.annotation.Bean
import org.springframework.context.annotation.Import
import org.springframework.context.annotation.Primary
import org.springframework.test.context.bean.override.mockito.MockitoSpyBean
import java.time.Clock
import java.time.Duration
import java.util.UUID
import java.util.concurrent.Callable
import java.util.concurrent.Executors
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNotEquals
import kotlin.test.assertNotNull
import kotlin.test.assertNull
import kotlin.test.assertTrue

@SpringBootTest
@Import(FakeEmailConfig::class, AccountRecoveryServiceTest.ClockConfig::class)
class AccountRecoveryServiceTest {

    @TestConfiguration
    class ClockConfig {
        @Bean
        @Primary
        fun mutableClock() = MutableClock()
    }

    @Autowired private lateinit var recovery: AccountRecoveryService
    @Autowired private lateinit var userService: UserService
    @Autowired private lateinit var users: UserRepository
    @Autowired private lateinit var tokens: AccountTokenRepository
    @Autowired private lateinit var jwtService: JwtService
    @Autowired private lateinit var authStates: UserAuthStateCache
    @Autowired private lateinit var mail: FakeMailSenderHolder
    @Autowired private lateinit var clock: Clock
    @Autowired private lateinit var deviceTokens: DeviceTokenService
    @MockitoSpyBean private lateinit var liveSessions: LiveWebSocketSessions

    private data class Account(val id: String, val username: String, val email: String, val token: String)

    private fun advance(duration: Duration) = (clock as MutableClock).advance(duration)

    private fun register(): Account {
        val name = "u" + UUID.randomUUID().toString().take(12)
        val auth = userService.register(name, "password123", null, "$name@example.com")
        return Account(auth.userId, name, "$name@example.com", auth.token)
    }

    private fun registerVerified(): Account = register().also {
        recovery.verifyEmail(it.id, mail.sender.lastCode(it.email))
        advance(Duration.ofMinutes(2))
    }

    private fun resetCode(account: Account): String {
        recovery.forgotPassword(account.email)
        return mail.sender.lastCode(account.email)
    }

    private fun user(account: Account) = users.findById(account.id).get()

    // ── Reset ───────────────────────────────────────────────────────

    @Test
    fun `reset changes the password, revokes old tokens and signs in`() {
        val account = registerVerified()
        assertTrue(authStates.isCurrent(account.id, jwtService.getTokenVersionFromToken(account.token)))

        val auth = recovery.resetPassword(" ${account.email.uppercase()} ", resetCode(account), "newpassword")

        assertEquals(1, user(account).tokenVersion)
        assertFalse(authStates.isCurrent(account.id, jwtService.getTokenVersionFromToken(account.token)))
        assertTrue(authStates.isCurrent(account.id, jwtService.getTokenVersionFromToken(auth.token)))
        assertThrows<IllegalArgumentException> { userService.login(account.username, "password123") }
        val login = userService.login(account.username, "newpassword")
        assertEquals(1, jwtService.getTokenVersionFromToken(login.token))
    }

    @Test
    fun `a reset closes the account's sockets and stops its pushes`() {
        val account = registerVerified()
        val other = registerVerified()
        deviceTokens.registerToken(account.id, "push-${account.id}", "IOS")
        deviceTokens.registerToken(other.id, "push-${other.id}", "IOS")
        val code = resetCode(account)

        assertThrows<InvalidCodeException> { recovery.resetPassword(account.email, wrongCode(code), "newpassword") }
        verify(liveSessions, never()).closeAll(account.id)
        assertTrue(deviceTokens.hasTokensForUser(account.id))

        recovery.resetPassword(account.email, code, "newpassword")

        verify(liveSessions).closeAll(account.id)
        verify(liveSessions, never()).closeAll(other.id)
        assertFalse(deviceTokens.hasTokensForUser(account.id))
        assertTrue(deviceTokens.hasTokensForUser(other.id))
    }

    @Test
    fun `a code works once`() {
        val account = registerVerified()
        val code = resetCode(account)
        recovery.resetPassword(account.email, code, "newpassword")

        assertThrows<InvalidCodeException> { recovery.resetPassword(account.email, code, "another-one") }
        assertEquals(1, user(account).tokenVersion)
    }

    @Test
    fun `a reset code expires after 30 minutes`() {
        val account = registerVerified()
        val code = resetCode(account)
        advance(Duration.ofMinutes(30))

        assertThrows<InvalidCodeException> { recovery.resetPassword(account.email, code, "newpassword") }
        assertEquals(0, user(account).tokenVersion)
    }

    @Test
    fun `a reset code still works just before it expires`() {
        val account = registerVerified()
        val code = resetCode(account)
        advance(Duration.ofMinutes(30).minusSeconds(1))

        recovery.resetPassword(account.email, code, "newpassword")
    }

    @Test
    fun `five wrong guesses kill the code`() {
        val account = registerVerified()
        val code = resetCode(account)
        repeat(5) {
            assertThrows<InvalidCodeException> {
                recovery.resetPassword(account.email, wrongCode(code), "newpassword")
            }
        }

        assertThrows<InvalidCodeException> { recovery.resetPassword(account.email, code, "newpassword") }
    }

    @Test
    fun `four wrong guesses leave the code usable`() {
        val account = registerVerified()
        val code = resetCode(account)
        repeat(4) {
            assertThrows<InvalidCodeException> {
                recovery.resetPassword(account.email, wrongCode(code), "newpassword")
            }
        }

        recovery.resetPassword(account.email, code, "newpassword")
    }

    @Test
    fun `parallel guesses all count towards the limit`() {
        val account = registerVerified()
        val code = resetCode(account)
        val pool = Executors.newFixedThreadPool(5)
        try {
            pool.invokeAll(List(5) {
                Callable {
                    runCatching { recovery.resetPassword(account.email, wrongCode(code), "newpassword") }
                }
            }).forEach { assertTrue(it.get().exceptionOrNull() is InvalidCodeException) }
        } finally {
            pool.shutdown()
        }

        assertThrows<InvalidCodeException> { recovery.resetPassword(account.email, code, "newpassword") }
    }

    @Test
    fun `a short password is refused without using the code`() {
        val account = registerVerified()
        val code = resetCode(account)

        assertThrows<IllegalArgumentException> { recovery.resetPassword(account.email, code, "12345") }
        recovery.resetPassword(account.email, code, "newpassword")
    }

    @Test
    fun `codes are stored hashed`() {
        val account = registerVerified()
        val code = resetCode(account)

        val stored = tokens.findByUserIdAndUsedAtIsNull(account.id).single()
        assertNotEquals(code, stored.codeHash)
        assertEquals(64, stored.codeHash.length)
    }

    // ── Issuing ─────────────────────────────────────────────────────

    @Test
    fun `a second request within a minute sends nothing and says nothing`() {
        val account = registerVerified()
        val code = resetCode(account)
        val sent = mail.sender.to(account.email).size

        recovery.forgotPassword(account.email)

        assertEquals(sent, mail.sender.to(account.email).size)
        recovery.resetPassword(account.email, code, "newpassword")
    }

    @Test
    fun `a new code replaces the old one`() {
        val account = registerVerified()
        val first = resetCode(account)
        advance(Duration.ofSeconds(61))
        val second = resetCode(account)

        if (first != second) {
            assertThrows<InvalidCodeException> { recovery.resetPassword(account.email, first, "newpassword") }
        }
        recovery.resetPassword(account.email, second, "newpassword")
    }

    @Test
    fun `an account gets at most ten codes a day`() {
        val account = registerVerified()
        val before = mail.sender.to(account.email).size
        repeat(12) {
            recovery.forgotPassword(account.email)
            advance(Duration.ofMinutes(2))
        }

        assertEquals(10, mail.sender.to(account.email).size - before)
    }

    @Test
    fun `unknown and unverified addresses get nothing`() {
        val unverified = register()
        val sent = mail.sender.sent.size

        recovery.forgotPassword("nobody-${UUID.randomUUID()}@example.com")
        recovery.forgotUsername("nobody-${UUID.randomUUID()}@example.com")
        recovery.forgotPassword(unverified.email)
        recovery.forgotUsername(unverified.email)

        assertEquals(sent, mail.sender.sent.size)
    }

    @Test
    fun `an unknown email fails a reset exactly like a wrong code`() {
        val account = registerVerified()
        val code = resetCode(account)

        val unknown = assertThrows<InvalidCodeException> {
            recovery.resetPassword("nobody@example.com", "123456", "newpassword")
        }
        val wrong = assertThrows<InvalidCodeException> {
            recovery.resetPassword(account.email, wrongCode(code), "newpassword")
        }
        assertEquals(unknown.message, wrong.message)
    }

    @Test
    fun `forgot username sends the username`() {
        val account = registerVerified()
        recovery.forgotUsername(account.email)
        assertTrue(account.username in mail.sender.to(account.email).last().text!!)
    }

    @Test
    fun `username reminders have the same limits as codes, counted separately`() {
        val account = registerVerified()
        val before = mail.sender.to(account.email).size
        repeat(3) { recovery.forgotUsername(account.email) }
        assertEquals(1, mail.sender.to(account.email).size - before)

        repeat(12) {
            advance(Duration.ofMinutes(2))
            recovery.forgotUsername(account.email)
        }
        assertEquals(10, mail.sender.to(account.email).size - before)

        recovery.resetPassword(account.email, resetCode(account), "newpassword")
    }

    @Test
    fun `old codes are purged and live ones kept`() {
        val account = registerVerified()
        advance(Duration.ofHours(25))
        val code = resetCode(account)

        recovery.purgeOldCodes()

        assertEquals(1, tokens.findAll().count { it.userId == account.id })
        recovery.resetPassword(account.email, code, "newpassword")
    }

    // ── Verification and change ─────────────────────────────────────

    @Test
    fun `verification expires after a day and can be resent`() {
        val account = register()
        val code = mail.sender.lastCode(account.email)
        assertThrows<IllegalArgumentException> { recovery.resendVerification(account.id) }
        advance(Duration.ofHours(24))
        assertThrows<InvalidCodeException> { recovery.verifyEmail(account.id, code) }

        recovery.resendVerification(account.id)
        recovery.verifyEmail(account.id, mail.sender.lastCode(account.email))

        assertNotNull(user(account).emailVerifiedAt)
        assertThrows<IllegalArgumentException> { recovery.resendVerification(account.id) }
    }

    @Test
    fun `a code only works for its own purpose`() {
        val account = registerVerified()
        val code = resetCode(account)
        assertThrows<InvalidCodeException> { recovery.verifyEmail(account.id, code) }
        assertThrows<InvalidCodeException> { recovery.confirmEmailChange(account.id, code) }
    }

    @Test
    fun `an email change needs the password and keeps the old address until confirmed`() {
        val account = registerVerified()
        val next = "new-${account.email}"
        assertThrows<IllegalArgumentException> { recovery.requestEmailChange(account.id, "wrong", next) }

        recovery.requestEmailChange(account.id, "password123", next)
        assertEquals(account.email, user(account).email)
        assertEquals(next, recovery.pendingEmail(account.id))
        val oldReset = resetCode(account)

        recovery.confirmEmailChange(account.id, mail.sender.lastCode(next))
        assertEquals(next, user(account).email)
        assertNull(recovery.pendingEmail(account.id))
        // The code sent to the old mailbox must not reset the account now.
        assertThrows<InvalidCodeException> { recovery.resetPassword(next, oldReset, "newpassword") }
        assertThrows<InvalidCodeException> { recovery.resetPassword(account.email, oldReset, "newpassword") }
    }

    @Test
    fun `an account without an email can add one`() {
        val account = register()
        users.save(user(account).apply { email = null })
        val address = "legacy-${account.email}"

        recovery.requestEmailChange(account.id, "password123", address)
        recovery.confirmEmailChange(account.id, mail.sender.lastCode(address))

        assertEquals(address, user(account).email)
        assertNotNull(user(account).emailVerifiedAt)
    }

    @Test
    fun `guests cannot add an email`() {
        val guest = userService.createGuest()
        assertThrows<IllegalArgumentException> {
            recovery.requestEmailChange(guest.userId, "anything", "guest@example.com")
        }
    }

    @Test
    fun `signing up with a taken address looks normal but only tells its owner`() {
        val owner = registerVerified()
        val name = "u" + UUID.randomUUID().toString().take(12)

        val auth = userService.register(name, "password123", null, owner.email)

        assertEquals(owner.email, auth.email)
        assertFalse(auth.emailVerified)
        val notice = mail.sender.to(owner.email).last()
        assertTrue("already" in notice.subject!!)
        assertFalse(Regex("""\d{6}""").containsMatchIn(notice.text!!))
        recovery.forgotUsername(owner.email)
        assertTrue(owner.username in mail.sender.to(owner.email).last().text!!)
    }

    @Test
    fun `an unverified address does not block its real owner`() {
        val squatter = register()
        val name = "u" + UUID.randomUUID().toString().take(12)
        val squatterCode = mail.sender.lastCode(squatter.email)

        val owner = userService.register(name, "password123", null, squatter.email)
        recovery.verifyEmail(owner.userId, mail.sender.lastCode(squatter.email))

        assertThrows<IllegalArgumentException> { recovery.verifyEmail(squatter.id, squatterCode) }
        assertNull(user(squatter).emailVerifiedAt)
    }

    // ── Sign-up rules with email configured ─────────────────────────

    @Test
    fun `sign-up needs a valid email and normalizes it`() {
        val name = "u" + UUID.randomUUID().toString().take(12)
        assertThrows<IllegalArgumentException> { userService.register(name, "password123", null, null) }
        val malformed = listOf(
            "", "nope", "a@b", "a b@example.com", "a@example.com,b@example.com", "a@example.com\r\nBcc: x@y.zz"
        )
        for (bad in malformed) {
            assertThrows<IllegalArgumentException>(bad) { userService.register(name, "password123", null, bad) }
        }

        val auth = userService.register(name, "password123", null, "  $name@Example.COM ")
        assertEquals("$name@example.com", auth.email)
        assertFalse(auth.emailVerified)
    }

    @Test
    fun `upgrading a guest needs an email and sends a code`() {
        val guest = userService.createGuest()
        val name = "u" + UUID.randomUUID().toString().take(12)
        assertThrows<IllegalArgumentException> {
            userService.upgradeGuest(guest.userId, name, "password123", null, null)
        }

        userService.upgradeGuest(guest.userId, name, "password123", null, "$name@example.com")
        recovery.verifyEmail(guest.userId, mail.sender.lastCode("$name@example.com"))
        assertNotNull(users.findById(guest.userId).get().emailVerifiedAt)
    }
}
