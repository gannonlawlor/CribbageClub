package com.jackabee.cribbageclubserver.service

import com.jackabee.cribbageclubserver.config.EmailConfig
import com.jackabee.cribbageclubserver.config.EmailTransport
import com.jackabee.cribbageclubserver.testutil.DirectExecutor
import com.jackabee.cribbageclubserver.testutil.FakeMailSender
import org.junit.jupiter.api.Test
import org.junit.jupiter.api.extension.ExtendWith
import org.springframework.boot.test.system.CapturedOutput
import org.springframework.boot.test.system.OutputCaptureExtension
import org.springframework.mail.MailSendException
import org.springframework.mail.SimpleMailMessage
import org.springframework.mail.javamail.JavaMailSenderImpl
import org.springframework.mock.env.MockEnvironment
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNull
import kotlin.test.assertTrue

@ExtendWith(OutputCaptureExtension::class)
class EmailServiceTest {

    @Suppress("LongParameterList") // Mirrors the settings.
    private fun transport(
        host: String = "",
        port: Int = 587,
        username: String = "",
        from: String = "club@example.com",
        logMessages: Boolean = false,
        vararg profiles: String
    ): EmailTransport = EmailConfig(host, port, username, "", from, logMessages)
        .emailTransport(MockEnvironment().apply { setActiveProfiles(*profiles) })

    @Test
    fun `unconfigured email is unavailable and keeps codes out of the log`(output: CapturedOutput) {
        val service = EmailService(transport(profiles = arrayOf("alpha")))

        service.sendPasswordResetCode("a@example.com", "483920")

        assertFalse(service.isAvailable)
        assertFalse("483920" in output.all)
    }

    @Test
    fun `logging messages is opt-in`(output: CapturedOutput) {
        val service = EmailService(transport(logMessages = true))

        service.sendPasswordResetCode("a@example.com", "483920")

        assertTrue(service.isAvailable)
        assertTrue("483920" in output.all)
    }

    @Test
    fun `the prod profile never logs messages`(output: CapturedOutput) {
        val service = EmailService(transport(logMessages = true, profiles = arrayOf("prod")))

        service.sendPasswordResetCode("a@example.com", "483920")

        assertFalse(service.isAvailable)
        assertFalse("483920" in output.all)
    }

    @Test
    fun `a configured server never logs messages`() {
        val transport = transport(host = "smtp.example.com", logMessages = true)
        assertTrue(EmailService(transport).isAvailable)
        assertFalse(transport.logMessages)
    }

    @Test
    fun `a missing sender address leaves email off instead of failing startup`() {
        assertNull(transport(host = "smtp.example.com", from = "").sender)
        assertEquals("me@example.com", transport("smtp.example.com", username = "me@example.com", from = "").from)
    }

    @Test
    fun `a password is only sent over an encrypted connection`() {
        val starttls = transport("smtp.example.com", username = "me@example.com").sender as JavaMailSenderImpl
        assertEquals("true", starttls.javaMailProperties["mail.smtp.starttls.required"])

        val implicit = transport("smtp.example.com", port = 465).sender as JavaMailSenderImpl
        assertEquals("true", implicit.javaMailProperties["mail.smtp.ssl.enable"])
    }

    @Test
    fun `sends from the configured address`() {
        val sender = FakeMailSender()
        EmailService(EmailTransport(sender, "club@example.com", false, DirectExecutor()))
            .sendVerificationCode("a@example.com", "123456")

        val message = sender.sent.single()
        assertEquals("club@example.com", message.from)
        assertEquals("123456", sender.lastCode("a@example.com"))
    }

    @Test
    fun `a delivery failure does not reach the caller or log the code`(output: CapturedOutput) {
        val broken = object : JavaMailSenderImpl() {
            override fun send(message: SimpleMailMessage) = throw MailSendException("connection refused")
        }
        EmailService(EmailTransport(broken, "club@example.com", false, DirectExecutor()))
            .sendVerificationCode("a@example.com", "483920")

        assertTrue("connection refused" in output.all)
        assertFalse("483920" in output.all)
    }
}
