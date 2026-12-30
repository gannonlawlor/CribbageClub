package com.jackabee.cribbageclubserver.controller

import com.jackabee.cribbageclubserver.service.AccountDeletionService
import com.jackabee.cribbageclubserver.service.AccountRecoveryService
import com.jackabee.cribbageclubserver.service.EmailService
import com.jackabee.cribbageclubserver.service.UserService
import io.swagger.v3.oas.annotations.Operation
import io.swagger.v3.oas.annotations.tags.Tag
import org.springframework.web.bind.annotation.*

@RestController
@RequestMapping("/api/auth")
@Tag(name = "Authentication", description = "User registration, login, guest access, and profile")
@Suppress("TooManyFunctions") // One per endpoint.
class AuthController(
    private val userService: UserService,
    private val accountRecoveryService: AccountRecoveryService,
    private val emailService: EmailService,
    private val accountDeletionService: AccountDeletionService
) {

    @Operation(summary = "Register a new user account")
    @PostMapping("/register")
    fun register(@RequestBody request: RegisterRequest): UserService.AuthResponse {
        return userService.register(
            username = request.username,
            password = request.password,
            displayName = request.displayName,
            email = request.email
        )
    }

    @Operation(summary = "Login and receive a JWT token")
    @PostMapping("/login")
    fun login(@RequestBody request: LoginRequest): UserService.AuthResponse {
        return userService.login(
            username = request.username,
            password = request.password
        )
    }

    @Operation(summary = "Create a guest account and receive a JWT token")
    @PostMapping("/guest")
    fun guest(): UserService.AuthResponse {
        return userService.createGuest()
    }

    @Operation(summary = "Upgrade a guest account to a full account")
    @PostMapping("/upgrade")
    fun upgrade(
        @RequestBody request: UpgradeRequest,
        @RequestAttribute("userId") userId: String
    ): UserService.AuthResponse {
        return userService.upgradeGuest(
            userId = userId,
            username = request.username,
            password = request.password,
            displayName = request.displayName,
            email = request.email
        )
    }

    @Operation(summary = "Get current authenticated user info")
    @GetMapping("/me")
    fun me(
        @RequestAttribute("userId") userId: String,
        @RequestAttribute("isGuest") isGuest: Boolean
    ): UserInfoResponse {
        val user = userService.getUserById(userId)
            ?: throw IllegalArgumentException("User not found")
        return UserInfoResponse(
            userId = user.id!!,
            username = user.username,
            displayName = user.displayName,
            isGuest = isGuest,
            email = user.email,
            emailVerified = user.emailVerifiedAt != null,
            pendingEmail = accountRecoveryService.pendingEmail(userId),
            emailAvailable = emailService.isAvailable
        )
    }

    @Operation(summary = "Permanently delete the account; full accounts must confirm with their password")
    @DeleteMapping("/me")
    fun deleteAccount(
        @RequestBody(required = false) request: DeleteAccountRequest?,
        @RequestAttribute("userId") userId: String
    ): MessageResponse {
        accountDeletionService.deleteAccount(userId, request?.password)
        return MessageResponse("Your account has been deleted.")
    }

    @Operation(summary = "Email a password reset code; the response is the same for any address")
    @PostMapping("/forgot-password")
    fun forgotPassword(@RequestBody request: EmailRequest): MessageResponse {
        accountRecoveryService.forgotPassword(request.email)
        return MessageResponse("If that email is on a verified account, a code is on its way.")
    }

    @Operation(summary = "Set a new password with an emailed code, revoking all existing tokens")
    @PostMapping("/reset-password")
    fun resetPassword(@RequestBody request: ResetPasswordRequest): UserService.AuthResponse {
        return accountRecoveryService.resetPassword(request.email, request.code, request.newPassword)
    }

    @Operation(summary = "Email a username reminder; the response is the same for any address")
    @PostMapping("/forgot-username")
    fun forgotUsername(@RequestBody request: EmailRequest): MessageResponse {
        accountRecoveryService.forgotUsername(request.email)
        return MessageResponse("If that email is on a verified account, your username is on its way.")
    }

    @Operation(summary = "Verify the account's email with an emailed code")
    @PostMapping("/verify-email")
    fun verifyEmail(
        @RequestBody request: CodeRequest,
        @RequestAttribute("userId") userId: String
    ): MessageResponse {
        accountRecoveryService.verifyEmail(userId, request.code)
        return MessageResponse("Email verified.")
    }

    @Operation(summary = "Send a new verification code")
    @PostMapping("/resend-verification")
    fun resendVerification(@RequestAttribute("userId") userId: String): MessageResponse {
        accountRecoveryService.resendVerification(userId)
        return MessageResponse("A code is on its way.")
    }

    @Operation(summary = "Add or change the account's email; a code goes to the new address")
    @PutMapping("/email")
    fun changeEmail(
        @RequestBody request: ChangeEmailRequest,
        @RequestAttribute("userId") userId: String
    ): MessageResponse {
        accountRecoveryService.requestEmailChange(userId, request.password, request.newEmail)
        return MessageResponse("A code is on its way to the new address.")
    }

    @Operation(summary = "Confirm an email change with the emailed code")
    @PostMapping("/email/confirm")
    fun confirmEmailChange(
        @RequestBody request: CodeRequest,
        @RequestAttribute("userId") userId: String
    ): MessageResponse {
        accountRecoveryService.confirmEmailChange(userId, request.code)
        return MessageResponse("Email verified.")
    }
}

data class RegisterRequest(
    val username: String,
    val password: String,
    val displayName: String? = null,
    /** Required when the server can send email; older clients omit it. */
    val email: String? = null
)

data class LoginRequest(
    val username: String,
    val password: String
)

data class UpgradeRequest(
    val username: String,
    val password: String,
    val displayName: String? = null,
    /** Required when the server can send email; older clients omit it. */
    val email: String? = null
)

data class UserInfoResponse(
    val userId: String,
    val username: String,
    val displayName: String?,
    val isGuest: Boolean = false,
    val email: String? = null,
    val emailVerified: Boolean = false,
    /** Address waiting on an email-change code. */
    val pendingEmail: String? = null,
    /** Whether this server can send email, so clients know to offer recovery setup. */
    val emailAvailable: Boolean = false
)

/** Guests have no password to send. */
data class DeleteAccountRequest(val password: String? = null)

data class EmailRequest(val email: String)

data class CodeRequest(val code: String)

data class ResetPasswordRequest(
    val email: String,
    val code: String,
    val newPassword: String
)

data class ChangeEmailRequest(
    val password: String,
    val newEmail: String
)

data class MessageResponse(val message: String)
