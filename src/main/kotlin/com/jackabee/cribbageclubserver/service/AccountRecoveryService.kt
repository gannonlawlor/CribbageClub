package com.jackabee.cribbageclubserver.service

import com.jackabee.cribbageclubserver.config.UserAuthStateCache
import com.jackabee.cribbageclubserver.entity.AccountTokenEntity
import com.jackabee.cribbageclubserver.entity.AccountTokenType
import com.jackabee.cribbageclubserver.entity.UserEntity
import com.jackabee.cribbageclubserver.repository.AccountTokenRepository
import com.jackabee.cribbageclubserver.repository.UserRepository
import com.jackabee.cribbageclubserver.websocket.LiveWebSocketSessions
import org.slf4j.LoggerFactory
import org.springframework.dao.DataIntegrityViolationException
import org.springframework.scheduling.annotation.Scheduled
import org.springframework.security.crypto.password.PasswordEncoder
import org.springframework.stereotype.Service
import org.springframework.transaction.PlatformTransactionManager
import org.springframework.transaction.annotation.Transactional
import org.springframework.transaction.support.TransactionTemplate
import java.security.MessageDigest
import java.security.SecureRandom
import java.time.Clock
import java.time.Duration
import java.util.UUID

/** One message for wrong, expired, used and nonexistent codes, so none can be told apart. */
class InvalidCodeException : IllegalArgumentException("Invalid or expired code")

/**
 * Forgotten passwords and usernames, and email verification.
 *
 * The public operations never reveal whether an email has an account: the "forgot"
 * ones do all their work in the background, and a reset fails the same way for an
 * unknown email as for a wrong code.
 */
@Service
@Suppress("LongParameterList", "TooManyFunctions") // Injected collaborators; one flow per endpoint.
class AccountRecoveryService(
    private val userRepository: UserRepository,
    private val tokenRepository: AccountTokenRepository,
    private val passwordEncoder: PasswordEncoder,
    private val jwtService: JwtService,
    private val userAuthStateCache: UserAuthStateCache,
    private val emailService: EmailService,
    private val deviceTokenService: DeviceTokenService,
    private val liveSessions: LiveWebSocketSessions,
    transactionManager: PlatformTransactionManager,
    /** Overridden in tests to advance time without sleeping. */
    private val clock: Clock = Clock.systemUTC()
) {
    private val logger = LoggerFactory.getLogger(AccountRecoveryService::class.java)
    private val transactions = TransactionTemplate(transactionManager)
    private val random = SecureRandom()

    // ── Signed out ──────────────────────────────────────────────────

    /** Emails a reset code if [email] is verified on an account; otherwise does nothing. */
    fun forgotPassword(email: String) = inBackgroundForVerified(email) { user, address ->
        issue(user, AccountTokenType.PASSWORD_RESET, RESET_TTL)?.let { code ->
            runAfterCommit { emailService.sendPasswordResetCode(address, code) }
        }
    }

    /** Emails the username if [email] is verified on an account; otherwise does nothing. */
    fun forgotUsername(email: String) = inBackgroundForVerified(email) { user, address ->
        // The code itself goes unused; issuing one applies the per-account limits.
        issue(user, AccountTokenType.USERNAME_REMINDER, RESET_TTL)?.let {
            runAfterCommit { emailService.sendUsernameReminder(address, user.username) }
        }
    }

    /**
     * Sets a new password, signs every existing session out and returns a new one.
     * Whoever was signed in stops receiving anything: open sockets close and pushes stop.
     */
    @Transactional(noRollbackFor = [InvalidCodeException::class]) // Keep the failed-attempt count.
    fun resetPassword(email: String, code: String, newPassword: String): UserService.AuthResponse {
        requireValidPassword(newPassword)
        val user = userRepository.findByVerifiedEmailForUpdate(EmailAddress.normalize(email))
            ?: throw InvalidCodeException()
        consume(user, AccountTokenType.PASSWORD_RESET, code)

        user.passwordHash = passwordEncoder.encode(newPassword)
        user.tokenVersion++
        user.lastLoginAt = clock.instant()
        retireCodes(user)
        deviceTokenService.unregisterAll(user.id!!)
        userAuthStateCache.invalidate(user.id!!)
        runAfterCommit { liveSessions.closeAll(user.id!!) }
        logger.info("Password reset for user {}", user.id)
        return jwtService.issueAuthResponse(user)
    }

    // ── Signed in ───────────────────────────────────────────────────

    /**
     * Sends a verification code to a new account's address. Does nothing without
     * email delivery: the account works anyway and can verify later.
     */
    @Transactional
    fun startVerification(user: UserEntity) {
        val address = user.email ?: return
        if (emailService.isAvailable) sendAddressCode(user, AccountTokenType.EMAIL_VERIFY, address)
    }

    @Transactional
    fun resendVerification(userId: String) {
        requireEmailAvailable()
        val user = lockUser(userId)
        val address = requireNotNull(user.email) { "Add an email address first" }
        require(user.emailVerifiedAt == null) { "Your email is already verified" }
        require(sendAddressCode(user, AccountTokenType.EMAIL_VERIFY, address)) { TOO_SOON }
    }

    @Transactional(noRollbackFor = [InvalidCodeException::class])
    fun verifyEmail(userId: String, code: String) {
        val user = lockUser(userId)
        consume(user, AccountTokenType.EMAIL_VERIFY, code)
        setVerifiedEmail(user, user.email ?: throw InvalidCodeException())
    }

    /** Sends a code to [newEmail]. The current address stays active until it's confirmed. */
    @Transactional
    fun requestEmailChange(userId: String, password: String, newEmail: String) {
        requireEmailAvailable()
        val user = lockUser(userId)
        require(!user.isGuest) { "Create an account before adding an email" }
        require(passwordEncoder.matches(password, user.passwordHash)) { "Incorrect password" }
        val address = EmailAddress.parse(newEmail)
        require(user.emailVerifiedAt == null || user.email != address) { "That is already your email" }
        require(sendAddressCode(user, AccountTokenType.EMAIL_CHANGE, address)) { TOO_SOON }
    }

    @Transactional(noRollbackFor = [InvalidCodeException::class])
    fun confirmEmailChange(userId: String, code: String) {
        val user = lockUser(userId)
        val token = consume(user, AccountTokenType.EMAIL_CHANGE, code)
        setVerifiedEmail(user, token.newEmail ?: throw InvalidCodeException())
    }

    /** The address waiting on a [confirmEmailChange] code, so a client can pick up where it left off. */
    fun pendingEmail(userId: String): String? =
        tokenRepository.findFirstByUserIdAndTypeAndUsedAtIsNullOrderByCreatedAtDesc(
            userId, AccountTokenType.EMAIL_CHANGE
        )?.takeIf { clock.instant().isBefore(it.expiresAt) }?.newEmail

    @Scheduled(cron = "0 0 4 * * *")
    @Transactional
    fun purgeOldCodes() {
        // Every code expires within the window, so anything older is dead.
        val removed = tokenRepository.deleteCreatedBefore(clock.instant().minus(ISSUE_WINDOW))
        if (removed > 0) logger.info("Purged {} old account codes", removed)
    }

    // ── Codes ───────────────────────────────────────────────────────

    /** Creates a code, replacing any live one of the same type. Null when asked for too often. */
    private fun issue(user: UserEntity, type: AccountTokenType, ttl: Duration, newEmail: String? = null): String? {
        val now = clock.instant()
        val recent = tokenRepository.findByUserIdAndTypeAndCreatedAtAfter(user.id!!, type, now.minus(ISSUE_WINDOW))
        // The daily cap bounds total guesses at one account; the cooldown bounds email.
        if (recent.size >= MAX_CODES_PER_WINDOW || recent.any { it.createdAt.isAfter(now.minus(COOLDOWN)) }) {
            return null
        }
        recent.filter { it.usedAt == null }.forEach { it.usedAt = now }

        val code = "%06d".format(random.nextInt(CODE_SPACE))
        tokenRepository.save(
            AccountTokenEntity(
                id = UUID.randomUUID().toString(),
                userId = user.id!!,
                type = type,
                codeHash = hash(code),
                newEmail = newEmail,
                expiresAt = now.plus(ttl),
                createdAt = now
            )
        )
        return code
    }

    private fun consume(user: UserEntity, type: AccountTokenType, code: String): AccountTokenEntity {
        val now = clock.instant()
        val token = tokenRepository
            .findFirstByUserIdAndTypeAndUsedAtIsNullOrderByCreatedAtDesc(user.id!!, type)
            ?.takeIf { now.isBefore(it.expiresAt) }
            ?: throw InvalidCodeException()

        if (!MessageDigest.isEqual(hash(code.trim()).toByteArray(), token.codeHash.toByteArray())) {
            token.attempts++
            if (token.attempts >= MAX_ATTEMPTS) token.usedAt = now
            throw InvalidCodeException()
        }
        token.usedAt = now
        return token
    }

    private fun retireCodes(user: UserEntity) {
        val now = clock.instant()
        tokenRepository.findByUserIdAndUsedAtIsNull(user.id!!).forEach { it.usedAt = now }
    }

    // ── Helpers ─────────────────────────────────────────────────────

    private fun inBackgroundForVerified(email: String, action: (UserEntity, String) -> Unit) {
        requireEmailAvailable()
        val address = EmailAddress.normalize(email)
        emailService.runInBackground {
            transactions.executeWithoutResult {
                userRepository.findByVerifiedEmailForUpdate(address)?.let { action(it, address) }
            }
        }
    }

    /** False when a code was sent too recently. */
    private fun sendAddressCode(user: UserEntity, type: AccountTokenType, address: String): Boolean {
        val newEmail = address.takeIf { type == AccountTokenType.EMAIL_CHANGE }
        val code = issue(user, type, VERIFY_TTL, newEmail) ?: return false
        // If someone else verified this address, tell its owner instead of the caller.
        val taken = userRepository.existsByEmailAndEmailVerifiedAtIsNotNullAndIdNot(address, user.id!!)
        runAfterCommit {
            if (taken) emailService.sendAddressInUse(address) else emailService.sendVerificationCode(address, code)
        }
        return true
    }

    private fun setVerifiedEmail(user: UserEntity, address: String) {
        val taken = userRepository.existsByEmailAndEmailVerifiedAtIsNotNullAndIdNot(address, user.id!!)
        require(!taken) { EMAIL_TAKEN }
        user.email = address
        user.emailVerifiedAt = clock.instant()
        // Codes sent to the previous address must not work any more.
        retireCodes(user)
        try {
            userRepository.saveAndFlush(user)
        } catch (e: DataIntegrityViolationException) {
            throw IllegalArgumentException(EMAIL_TAKEN, e)
        }
    }

    private fun lockUser(userId: String): UserEntity =
        userRepository.findByIdForUpdate(userId) ?: throw IllegalArgumentException("User not found")

    private fun requireEmailAvailable() {
        if (!emailService.isAvailable) throw EmailUnavailableException()
    }

    private fun hash(code: String): String =
        MessageDigest.getInstance("SHA-256").digest(code.toByteArray())
            .joinToString("") { "%02x".format(it) }

    companion object {
        private const val CODE_SPACE = 1_000_000
        private const val MAX_ATTEMPTS = 5
        private const val MAX_CODES_PER_WINDOW = 10
        private val ISSUE_WINDOW: Duration = Duration.ofHours(24)
        private val COOLDOWN: Duration = Duration.ofSeconds(60)
        private val RESET_TTL: Duration = Duration.ofMinutes(30)
        private val VERIFY_TTL: Duration = Duration.ofHours(24)
        private const val TOO_SOON = "A code was sent recently. Check your email or try again later."
        private const val EMAIL_TAKEN = "That email is already on another account"
    }
}
