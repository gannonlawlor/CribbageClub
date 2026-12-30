package com.jackabee.cribbageclubserver.service

import com.jackabee.cribbageclubserver.config.EmailTransport
import org.slf4j.LoggerFactory
import org.springframework.mail.MailException
import org.springframework.mail.SimpleMailMessage
import org.springframework.stereotype.Service
import java.util.concurrent.RejectedExecutionException

/** Thrown when a feature needs email and this server has none configured. Maps to 503. */
class EmailUnavailableException : RuntimeException("Email isn't available on this server right now.")

/**
 * Sends account email in the background. Failures are logged and never reach the
 * caller, so a mail outage can't break registration or login.
 */
@Service
class EmailService(private val transport: EmailTransport) {
    private val logger = LoggerFactory.getLogger(EmailService::class.java)

    /** False when nothing can be delivered. Callers must not depend on a code arriving. */
    val isAvailable: Boolean
        get() = transport.sender != null || transport.logMessages

    /**
     * Runs [task] on the email threads. Dropped with a warning when the queue is full,
     * whoever it is for, so a flood can't exhaust the server or reveal an account.
     */
    fun runInBackground(task: () -> Unit) {
        try {
            transport.executor.execute(task)
        } catch (e: RejectedExecutionException) {
            logger.warn("Email queue is full, dropping a task: {}", e.javaClass.simpleName)
        }
    }

    fun sendPasswordResetCode(to: String, code: String) = send(
        to,
        "Your Cribbage Club password reset code",
        "Your password reset code is $code.\n\n" +
            "It expires in 30 minutes. If you didn't request this, you can ignore this email."
    )

    fun sendUsernameReminder(to: String, username: String) = send(
        to,
        "Your Cribbage Club username",
        "Your username is $username.\n\nIf you didn't request this, you can ignore this email."
    )

    fun sendVerificationCode(to: String, code: String) = send(
        to,
        "Verify your Cribbage Club email",
        "Your verification code is $code.\n\n" +
            "It expires in 24 hours. If you didn't request this, you can ignore this email."
    )

    /** Tells the address's owner, rather than whoever typed it in, that it's taken. */
    fun sendAddressInUse(to: String) = send(
        to,
        "Your email is already on a Cribbage Club account",
        "Someone tried to add this address to another Cribbage Club account. It is already " +
            "verified on an existing one, so it can't be added again.\n\n" +
            "If that was you, use \"Forgot password?\" in the app to get back into your " +
            "existing account. Otherwise you can ignore this email."
    )

    private fun send(to: String, subject: String, body: String) {
        val sender = transport.sender
        if (sender == null) {
            if (transport.logMessages) logger.info("Email to {}: {}\n{}", to, subject, body)
            return
        }
        val message = SimpleMailMessage()
        message.from = transport.from
        message.setTo(to)
        message.subject = subject
        message.text = body
        runInBackground {
            try {
                sender.send(message)
            } catch (e: MailException) {
                logger.error("Failed to send \"{}\": {}", subject, e.message)
            }
        }
    }
}
