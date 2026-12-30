package com.jackabee.cribbageclubserver.service

import com.jackabee.cribbageclubserver.entity.UserEntity
import com.jackabee.cribbageclubserver.repository.UserRepository
import org.slf4j.LoggerFactory
import org.springframework.security.crypto.password.PasswordEncoder
import org.springframework.stereotype.Service
import org.springframework.transaction.annotation.Transactional
import java.time.Instant
import java.util.UUID

@Service
class UserService(
    private val userRepository: UserRepository,
    private val passwordEncoder: PasswordEncoder,
    private val jwtService: JwtService,
    private val emailService: EmailService,
    private val accountRecoveryService: AccountRecoveryService
) {
    private val logger = LoggerFactory.getLogger(UserService::class.java)

    data class AuthResponse(
        val token: String,
        val userId: String,
        val username: String,
        val displayName: String?,
        val isGuest: Boolean = false,
        val email: String? = null,
        val emailVerified: Boolean = false
    )

    @Transactional
    fun register(username: String, password: String, displayName: String?, email: String? = null): AuthResponse {
        require(username.length >= 3) { "Username must be at least 3 characters" }
        requireValidPassword(password)
        val address = parseSignupEmail(email)
        require(!userRepository.existsByUsername(username)) { "Username already taken" }

        val user = UserEntity(
            id = UUID.randomUUID().toString(),
            username = username,
            passwordHash = passwordEncoder.encode(password),
            displayName = displayName ?: username,
            email = address
        )
        val saved = userRepository.save(user)
        logger.info("Registered user: {}", username)

        accountRecoveryService.startVerification(saved)
        return jwtService.issueAuthResponse(saved)
    }

    @Transactional
    fun login(username: String, password: String): AuthResponse {
        val user = userRepository.findByUsername(username)
            ?: throw IllegalArgumentException("Invalid username or password")

        require(user.deletedAt == null) { "Invalid username or password" }
        require(!user.isGuest) { "Guest accounts cannot log in. Use upgrade instead." }

        if (!passwordEncoder.matches(password, user.passwordHash)) {
            throw IllegalArgumentException("Invalid username or password")
        }

        user.lastLoginAt = Instant.now()
        userRepository.save(user)
        logger.info("User logged in: {}", username)

        return jwtService.issueAuthResponse(user)
    }

    @Transactional
    fun createGuest(): AuthResponse {
        val guestId = "guest_${UUID.randomUUID().toString().replace("-", "").take(12)}"
        val user = UserEntity(
            username = guestId,
            passwordHash = null,
            displayName = "Guest",
            isGuest = true
        )
        user.id = guestId
        val saved = userRepository.save(user)
        logger.info("Created guest user: {}", guestId)

        return jwtService.issueAuthResponse(saved)
    }

    @Transactional
    fun upgradeGuest(
        userId: String,
        username: String,
        password: String,
        displayName: String?,
        email: String? = null
    ): AuthResponse {
        require(username.length >= 3) { "Username must be at least 3 characters" }
        requireValidPassword(password)
        val address = parseSignupEmail(email)
        require(!userRepository.existsByUsername(username)) { "Username already taken" }

        // Locked, so an upgrade can't put details back on an account being deleted.
        val user = userRepository.findByIdForUpdate(userId)
            ?: throw IllegalArgumentException("User not found")
        require(user.deletedAt == null) { "User not found" }
        require(user.isGuest) { "Only guest accounts can be upgraded" }

        user.username = username
        user.passwordHash = passwordEncoder.encode(password)
        user.displayName = displayName ?: username
        user.isGuest = false
        user.email = address
        userRepository.save(user)
        logger.info("Upgraded guest {} to user {}", userId, username)

        accountRecoveryService.startVerification(user)
        return jwtService.issueAuthResponse(user)
    }

    fun getUserById(userId: String): UserEntity? {
        return userRepository.findById(userId).orElse(null)
    }

    /**
     * Required only when this server can send a verification code. Without delivery it
     * stays optional, so clients that don't ask for an email can still sign up.
     */
    private fun parseSignupEmail(email: String?): String? {
        if (email.isNullOrBlank()) {
            require(!emailService.isAvailable) { "Email is required" }
            return null
        }
        return EmailAddress.parse(email)
    }
}

private const val MIN_PASSWORD_LENGTH = 6

internal fun requireValidPassword(password: String) =
    require(password.length >= MIN_PASSWORD_LENGTH) { "Password must be at least 6 characters" }

/** Mints a token at the account's current version, with the profile clients store beside it. */
internal fun JwtService.issueAuthResponse(user: UserEntity): UserService.AuthResponse {
    val userId = user.id!!
    return UserService.AuthResponse(
        token = generateToken(userId, user.username, user.isGuest, user.tokenVersion),
        userId = userId,
        username = user.username,
        displayName = user.displayName,
        isGuest = user.isGuest,
        email = user.email,
        emailVerified = user.emailVerifiedAt != null
    )
}
