package com.jackabee.cribbageclubserver.config

import jakarta.mail.internet.AddressException
import jakarta.mail.internet.InternetAddress
import org.slf4j.LoggerFactory
import org.springframework.beans.factory.annotation.Value
import org.springframework.context.annotation.Bean
import org.springframework.context.annotation.Configuration
import org.springframework.core.env.Environment
import org.springframework.core.env.Profiles
import org.springframework.mail.javamail.JavaMailSender
import org.springframework.mail.javamail.JavaMailSenderImpl
import java.util.concurrent.ExecutorService
import java.util.concurrent.LinkedBlockingQueue
import java.util.concurrent.ThreadPoolExecutor
import java.util.concurrent.TimeUnit

/** SMTP settings, bound from `app.email.*`. */
@Configuration
class EmailConfig(
    @Value("\${app.email.host:}") private val host: String,
    @Value("\${app.email.port:587}") private val port: Int,
    @Value("\${app.email.username:}") private val username: String,
    @Value("\${app.email.password:}") private val password: String,
    @Value("\${app.email.from:}") private val from: String,
    @Value("\${app.email.log-messages:false}") private val logMessages: Boolean
) {
    private val logger = LoggerFactory.getLogger(EmailConfig::class.java)

    @Bean
    fun emailTransport(environment: Environment): EmailTransport {
        val sender = buildSender()
        val isProduction = environment.acceptsProfiles(Profiles.of("prod", "production"))
        val logInstead = sender == null && logMessages && !isProduction
        if (sender == null && !logInstead) {
            logger.warn("Email not configured — accounts work without it, recovery is unavailable")
        }
        if (logInstead) logger.warn("Email messages, including codes, will be written to this log")
        return EmailTransport(sender, senderAddress(), logInstead, newExecutor())
    }

    /** SMTP_FROM, or the SMTP login for providers where that is itself an address. */
    private fun senderAddress(): String = from.ifBlank { username }

    private fun hasValidSender(): Boolean = try {
        InternetAddress(senderAddress(), true).validate()
        true
    } catch (e: AddressException) {
        logger.error("SMTP_FROM is missing or not a valid address, so email stays off: {}", e.message)
        false
    }

    private fun buildSender(): JavaMailSender? {
        if (host.isBlank() || !hasValidSender()) return null
        return JavaMailSenderImpl().also {
            it.host = host
            it.port = port
            it.javaMailProperties["mail.smtp.connectiontimeout"] = TIMEOUT_MS
            it.javaMailProperties["mail.smtp.timeout"] = TIMEOUT_MS
            it.javaMailProperties["mail.smtp.writetimeout"] = TIMEOUT_MS
            it.javaMailProperties["mail.smtp.ssl.checkserveridentity"] = "true"
            if (port == IMPLICIT_TLS_PORT) {
                it.javaMailProperties["mail.smtp.ssl.enable"] = "true"
            } else {
                it.javaMailProperties["mail.smtp.starttls.enable"] = "true"
            }
            if (username.isNotBlank()) {
                it.username = username
                it.password = password
                it.javaMailProperties["mail.smtp.auth"] = "true"
                // Never send the password over a connection that wouldn't upgrade.
                it.javaMailProperties["mail.smtp.starttls.required"] = "true"
            }
        }
    }

    private fun newExecutor() = ThreadPoolExecutor(
        THREADS, THREADS, 0, TimeUnit.SECONDS, LinkedBlockingQueue(QUEUE_CAPACITY)
    ) { task -> Thread(task, "email").apply { isDaemon = true } }

    companion object {
        private const val IMPLICIT_TLS_PORT = 465
        private const val TIMEOUT_MS = "10000"
        private const val THREADS = 2
        private const val QUEUE_CAPACITY = 100
    }
}

/**
 * How email leaves the server. [sender] is null when SMTP isn't configured. Not
 * exposed as a JavaMailSender bean, which would add SMTP to the actuator health check.
 */
class EmailTransport(
    val sender: JavaMailSender?,
    val from: String,
    val logMessages: Boolean,
    val executor: ExecutorService
) : AutoCloseable {
    override fun close() {
        executor.shutdown()
        executor.awaitTermination(SHUTDOWN_WAIT_SECONDS, TimeUnit.SECONDS)
    }

    companion object {
        private const val SHUTDOWN_WAIT_SECONDS = 5L
    }
}
