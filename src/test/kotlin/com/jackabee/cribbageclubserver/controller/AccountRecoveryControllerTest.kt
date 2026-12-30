package com.jackabee.cribbageclubserver.controller

import com.fasterxml.jackson.databind.JsonNode
import com.fasterxml.jackson.databind.ObjectMapper
import com.jackabee.cribbageclubserver.testutil.FakeEmailConfig
import com.jackabee.cribbageclubserver.testutil.FakeMailSenderHolder
import com.jackabee.cribbageclubserver.testutil.wrongCode
import org.junit.jupiter.api.Test
import org.springframework.beans.factory.annotation.Autowired
import org.springframework.boot.test.autoconfigure.web.servlet.AutoConfigureMockMvc
import org.springframework.boot.test.context.SpringBootTest
import org.springframework.context.annotation.Import
import org.springframework.http.HttpMethod
import org.springframework.http.MediaType
import org.springframework.mock.web.MockHttpServletResponse
import org.springframework.test.web.servlet.MockMvc
import org.springframework.test.web.servlet.request.MockMvcRequestBuilders.request
import java.util.UUID
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertTrue

/** The recovery endpoints through the real security chain, with email configured. */
@SpringBootTest
@AutoConfigureMockMvc
@Import(FakeEmailConfig::class)
class AccountRecoveryControllerTest {

    @Autowired private lateinit var mockMvc: MockMvc
    @Autowired private lateinit var objectMapper: ObjectMapper
    @Autowired private lateinit var mail: FakeMailSenderHolder

    private fun call(
        method: HttpMethod,
        path: String,
        body: Any? = null,
        token: String? = null
    ): MockHttpServletResponse {
        val builder = request(method, path)
        if (body != null) {
            builder.contentType(MediaType.APPLICATION_JSON).content(objectMapper.writeValueAsString(body))
        }
        if (token != null) builder.header("Authorization", "Bearer $token")
        return mockMvc.perform(builder).andReturn().response
    }

    private fun post(path: String, body: Any? = null, token: String? = null) =
        call(HttpMethod.POST, path, body, token)

    private fun me(token: String) = call(HttpMethod.GET, "/api/auth/me", token = token)

    private fun json(response: MockHttpServletResponse): JsonNode = objectMapper.readTree(response.contentAsString)

    private fun register(name: String): String {
        val response = post(
            "/api/auth/register",
            mapOf("username" to name, "password" to "password123", "email" to "$name@example.com")
        )
        assertEquals(200, response.status)
        return json(response)["token"].asText()
    }

    private fun uniqueName() = "u" + UUID.randomUUID().toString().take(12)

    @Test
    fun `register, verify, reset, and the old token is refused`() {
        val name = uniqueName()
        val email = "$name@example.com"
        val oldToken = register(name)
        assertFalse(json(me(oldToken))["emailVerified"].asBoolean())

        val verify = post("/api/auth/verify-email", mapOf("code" to mail.sender.lastCode(email)), oldToken)
        assertEquals(200, verify.status)
        val info = json(me(oldToken))
        assertTrue(info["emailVerified"].asBoolean())
        assertTrue(info["emailAvailable"].asBoolean())
        assertEquals(email, info["email"].asText())

        assertEquals(200, post("/api/auth/forgot-password", mapOf("email" to email)).status)
        val reset = post(
            "/api/auth/reset-password",
            mapOf("email" to email, "code" to mail.sender.lastCode(email), "newPassword" to "newpassword")
        )
        assertEquals(200, reset.status)

        // 401, not 403: that is what makes the apps sign out.
        assertEquals(401, me(oldToken).status)
        assertEquals(401, call(HttpMethod.GET, "/api/games/me", token = oldToken).status)
        assertEquals(200, me(json(reset)["token"].asText()).status)
        // A stale token must not stop its owner from signing back in.
        val login = post("/api/auth/login", mapOf("username" to name, "password" to "newpassword"), oldToken)
        assertEquals(200, login.status)
    }

    @Test
    fun `forgot endpoints answer the same for every address`() {
        val name = uniqueName()
        val email = "$name@example.com"
        val token = register(name)
        post("/api/auth/verify-email", mapOf("code" to mail.sender.lastCode(email)), token)

        for (path in listOf("/api/auth/forgot-password", "/api/auth/forgot-username")) {
            val responses = listOf(email, email, "nobody@example.com", "not an email")
                .map { post(path, mapOf("email" to it)) }
            assertEquals(setOf(200), responses.map { it.status }.toSet())
            assertEquals(1, responses.map { it.contentAsString }.toSet().size)
        }
    }

    @Test
    fun `reset failures do not reveal whether the account exists`() {
        val name = uniqueName()
        val email = "$name@example.com"
        val token = register(name)
        post("/api/auth/verify-email", mapOf("code" to mail.sender.lastCode(email)), token)
        post("/api/auth/forgot-password", mapOf("email" to email))
        val wrong = wrongCode(mail.sender.lastCode(email))

        val (known, unknown) = listOf(email, "nobody@example.com").map {
            post("/api/auth/reset-password", mapOf("email" to it, "code" to wrong, "newPassword" to "newpassword"))
        }
        assertEquals(400, known.status)
        assertEquals(400, unknown.status)
        assertEquals(json(known)["message"], json(unknown)["message"])
    }

    @Test
    fun `account email endpoints need a signed-in user`() {
        val code = mapOf("code" to "123456")
        assertEquals(403, post("/api/auth/verify-email", code).status)
        assertEquals(403, post("/api/auth/resend-verification").status)
        assertEquals(403, post("/api/auth/email/confirm", code).status)
        val change = mapOf("password" to "password123", "newEmail" to "a@example.com")
        assertEquals(403, call(HttpMethod.PUT, "/api/auth/email", change).status)
    }

    @Test
    fun `changes the email with a code sent to the new address`() {
        val name = uniqueName()
        val token = register(name)
        val next = "next-$name@example.com"

        val change = mapOf("password" to "password123", "newEmail" to next)
        assertEquals(200, call(HttpMethod.PUT, "/api/auth/email", change, token).status)
        assertEquals(next, json(me(token))["pendingEmail"].asText())
        val confirm = post("/api/auth/email/confirm", mapOf("code" to mail.sender.lastCode(next)), token)
        assertEquals(200, confirm.status)
        assertEquals(next, json(me(token))["email"].asText())
    }
}
