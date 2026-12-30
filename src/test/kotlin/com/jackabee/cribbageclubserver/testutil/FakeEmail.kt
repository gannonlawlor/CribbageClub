package com.jackabee.cribbageclubserver.testutil

import com.jackabee.cribbageclubserver.config.EmailTransport
import org.springframework.boot.test.context.TestConfiguration
import org.springframework.context.annotation.Bean
import org.springframework.context.annotation.Primary
import org.springframework.mail.SimpleMailMessage
import org.springframework.mail.javamail.JavaMailSenderImpl
import java.util.concurrent.AbstractExecutorService
import java.util.concurrent.CopyOnWriteArrayList
import java.util.concurrent.TimeUnit

/** Records messages instead of sending them. */
class FakeMailSender : JavaMailSenderImpl() {
    val sent = CopyOnWriteArrayList<SimpleMailMessage>()

    override fun send(message: SimpleMailMessage) {
        sent += message
    }

    fun to(address: String): List<SimpleMailMessage> = sent.filter { address in it.to.orEmpty() }

    fun lastCode(address: String): String =
        Regex("""\b\d{6}\b""").find(to(address).last().text!!)!!.value
}

/** Runs "background" work on the calling thread so tests see its effects right away. */
class DirectExecutor : AbstractExecutorService() {
    override fun execute(command: Runnable) = command.run()
    override fun shutdown() = Unit
    override fun shutdownNow(): List<Runnable> = emptyList()
    override fun isShutdown() = false
    override fun isTerminated() = false
    override fun awaitTermination(timeout: Long, unit: TimeUnit) = true
}

/** Import into a Spring test to run it with email configured. */
@TestConfiguration
class FakeEmailConfig {
    @Bean
    fun fakeMailSenderHolder() = FakeMailSenderHolder(FakeMailSender())

    @Bean
    @Primary
    fun fakeEmailTransport(holder: FakeMailSenderHolder) =
        EmailTransport(holder.sender, "club@example.com", logMessages = false, executor = DirectExecutor())
}

class FakeMailSenderHolder(val sender: FakeMailSender)

/** A six-digit code that is not [code]. */
fun wrongCode(code: String): String = if (code == "000000") "000001" else "000000"
