package com.jackabee.cribbageclubserver.controller

import com.fasterxml.jackson.databind.JsonNode
import com.jackabee.cribbageclubserver.service.UserService
import com.jackabee.cribbageclubserver.websocket.WebSocketSessionRegistry
import org.junit.jupiter.api.Test
import org.springframework.beans.factory.annotation.Autowired
import org.springframework.boot.test.context.SpringBootTest
import org.springframework.boot.test.context.SpringBootTest.WebEnvironment
import org.springframework.boot.test.web.client.TestRestTemplate
import org.springframework.boot.test.web.server.LocalServerPort
import org.springframework.http.HttpEntity
import org.springframework.http.HttpHeaders
import org.springframework.http.HttpMethod
import org.springframework.http.MediaType
import org.springframework.http.ResponseEntity
import org.springframework.messaging.simp.stomp.StompHeaders
import org.springframework.messaging.simp.stomp.StompSession
import org.springframework.messaging.simp.stomp.StompSessionHandlerAdapter
import org.springframework.web.socket.WebSocketHttpHeaders
import org.springframework.web.socket.client.standard.StandardWebSocketClient
import org.springframework.web.socket.messaging.WebSocketStompClient
import java.time.Duration
import java.time.Instant
import java.util.UUID
import java.util.concurrent.TimeUnit
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertTrue

/** Account deletion over real HTTP and WebSocket connections. */
@SpringBootTest(webEnvironment = WebEnvironment.RANDOM_PORT)
class AccountDeletionControllerTest {

    @Autowired private lateinit var http: TestRestTemplate
    @Autowired private lateinit var userService: UserService
    @Autowired private lateinit var registry: WebSocketSessionRegistry
    @LocalServerPort private var port = 0

    private fun register() =
        userService.register("u" + UUID.randomUUID().toString().take(12), "password123", null)

    private fun call(method: HttpMethod, token: String?, body: String? = null): ResponseEntity<JsonNode> {
        val headers = HttpHeaders()
        if (token != null) headers.setBearerAuth(token)
        if (body != null) headers.contentType = MediaType.APPLICATION_JSON
        return http.exchange("/api/auth/me", method, HttpEntity(body, headers), JsonNode::class.java)
    }

    private fun delete(token: String?, body: String? = null) = call(HttpMethod.DELETE, token, body)

    private fun connect(token: String): StompSession =
        WebSocketStompClient(StandardWebSocketClient()).connectAsync(
            "ws://localhost:$port/ws/websocket",
            WebSocketHttpHeaders(),
            StompHeaders().apply { add("Authorization", "Bearer $token") },
            object : StompSessionHandlerAdapter() {}
        ).get(WAIT_SECONDS, TimeUnit.SECONDS)

    private fun waitUntil(what: String, condition: () -> Boolean) {
        val deadline = Instant.now().plus(Duration.ofSeconds(WAIT_SECONDS))
        while (!condition()) {
            assertTrue(Instant.now().isBefore(deadline), "timed out waiting until $what")
            Thread.sleep(POLL_MS)
        }
    }

    @Test
    fun `a full account confirms with its password and is signed out`() {
        val token = register().token

        for (body in listOf(null, "{}", """{"password":"wrong"}""")) {
            val refused = delete(token, body)
            assertEquals(400, refused.statusCode.value())
            assertEquals("Incorrect password", refused.body!!["message"].asText())
        }
        assertEquals(200, call(HttpMethod.GET, token).statusCode.value())

        assertEquals(200, delete(token, """{"password":"password123"}""").statusCode.value())
        assertEquals(401, call(HttpMethod.GET, token).statusCode.value())
        assertEquals(401, delete(token, """{"password":"password123"}""").statusCode.value())
    }

    @Test
    fun `a guest needs no body, and nobody can delete without signing in`() {
        assertEquals(403, delete(null).statusCode.value())
        val token = userService.createGuest().token
        assertEquals(200, delete(token).statusCode.value())
        assertEquals(401, call(HttpMethod.GET, token).statusCode.value())
    }

    @Test
    fun `open sockets are closed, and only the deleted account's`() {
        val me = register()
        val other = register()
        val mine = listOf(connect(me.token), connect(me.token))
        val theirs = connect(other.token)
        waitUntil("both are online") { registry.isUserOnline(me.userId) && registry.isUserOnline(other.userId) }

        assertEquals(200, delete(me.token, """{"password":"password123"}""").statusCode.value())

        waitUntil("the sockets close") { mine.none { it.isConnected } && !registry.isUserOnline(me.userId) }
        assertTrue(theirs.isConnected)
        assertTrue(runCatching { connect(me.token) }.isFailure)
        assertFalse(registry.isUserOnline(me.userId))
        theirs.disconnect()
    }

    companion object {
        private const val WAIT_SECONDS = 10L
        private const val POLL_MS = 20L
    }
}
