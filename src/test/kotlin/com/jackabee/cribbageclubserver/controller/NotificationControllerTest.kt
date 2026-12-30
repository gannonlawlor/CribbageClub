package com.jackabee.cribbageclubserver.controller

import com.fasterxml.jackson.databind.JsonNode
import com.fasterxml.jackson.databind.ObjectMapper
import com.jackabee.cribbageclubserver.service.LobbyService
import com.jackabee.cribbageclubserver.service.UserNotificationService
import com.jackabee.cribbageclubserver.websocket.FriendRequestNotification
import org.junit.jupiter.api.Test
import org.springframework.beans.factory.annotation.Autowired
import org.springframework.boot.test.autoconfigure.web.servlet.AutoConfigureMockMvc
import org.springframework.boot.test.context.SpringBootTest
import org.springframework.http.MediaType
import org.springframework.test.web.servlet.MockMvc
import org.springframework.test.web.servlet.request.MockHttpServletRequestBuilder
import org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get
import org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post
import org.springframework.test.web.servlet.result.MockMvcResultMatchers.status
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertTrue

/** The feed over HTTP, including what the friend, challenge and lobby endpoints put in it. */
@SpringBootTest
@AutoConfigureMockMvc
class NotificationControllerTest {

    @Autowired
    private lateinit var mockMvc: MockMvc

    @Autowired
    private lateinit var objectMapper: ObjectMapper

    @Autowired
    private lateinit var userNotificationService: UserNotificationService

    @Autowired
    private lateinit var lobbyService: LobbyService

    private inner class Account(val username: String) {
        val token: String
        val id: String

        init {
            val auth = call(post("/api/auth/register"), mapOf("username" to username, "password" to "password123"))
            token = auth["token"].asText()
            id = auth["userId"].asText()
        }

        fun fetch(path: String, vararg params: Pair<String, String>): JsonNode =
            call(get(path).apply { params.forEach { (name, value) -> param(name, value) } }.auth())

        fun submit(path: String, body: Any? = null): JsonNode = call(post(path).auth(), body)

        private fun MockHttpServletRequestBuilder.auth() = header("Authorization", "Bearer $token")

        fun feed(): List<JsonNode> = fetch("/api/notifications")["items"].toList()

        /** This account's feed without achievements, which befriending someone also unlocks. */
        fun social(): List<JsonNode> = feed().filter { it["type"].asText() != "ACHIEVEMENT_UNLOCKED" }

        fun unread(): Int = fetch("/api/notifications/unread-count")["count"].asInt()
    }

    private fun call(request: MockHttpServletRequestBuilder, body: Any? = null): JsonNode {
        if (body != null) {
            request.contentType(MediaType.APPLICATION_JSON).content(objectMapper.writeValueAsString(body))
        }
        val response = mockMvc.perform(request).andExpect(status().is2xxSuccessful).andReturn().response
        return objectMapper.readTree(response.contentAsString)
    }

    private fun Account.requestFriend(other: Account): String =
        submit("/api/friends/requests", mapOf("username" to other.username))["friendshipId"].asText()

    private fun Account.challenge(other: Account): String {
        val friendshipId = requestFriend(other)
        other.submit("/api/friends/requests/$friendshipId/accept")
        return submit("/api/challenges", mapOf("friendUserId" to other.id))["id"].asText()
    }

    private fun Account.challengeRow() = feed().single { it["type"].asText() == "CHALLENGE_RECEIVED" }

    @Test
    fun `pages through the feed without overlap or gaps`() {
        val me = Account("notifpage1")
        val ids = (1..5).map {
            userNotificationService.notify(
                me.id,
                FriendRequestNotification(
                    friendshipId = "f$it", fromUserId = me.id, fromUsername = "x", fromDisplayName = null
                )
            )
        }

        val seen = mutableListOf<String>()
        var page = me.fetch("/api/notifications", "limit" to "2")
        while (true) {
            seen += page["items"].map { it["id"].asText() }
            if (!page["hasMore"].asBoolean()) break
            val last = page["items"].last()
            page = me.fetch(
                "/api/notifications",
                "limit" to "2", "before" to last["createdAt"].asText(), "beforeId" to last["id"].asText()
            )
        }

        assertEquals(ids.toSet(), seen.toSet())
        assertEquals(ids.size, seen.size)
    }

    @Test
    fun `read-all can be repeated`() {
        val me = Account("notifread1")
        Account("notifread2").requestFriend(me)
        assertEquals(1, me.unread())

        repeat(2) {
            me.submit("/api/notifications/read-all")
            assertEquals(0, me.unread())
        }
        assertFalse(me.feed().single()["readAt"].isNull)
    }

    @Test
    fun `marks one notification read, but only for its owner`() {
        val me = Account("notifone1")
        val other = Account("notifone2")
        other.requestFriend(me)
        val id = me.feed().single()["id"].asText()

        mockMvc.perform(post("/api/notifications/$id/read").header("Authorization", "Bearer ${other.token}"))
            .andExpect(status().isBadRequest)
        assertEquals(1, me.unread())

        me.submit("/api/notifications/$id/read")
        assertEquals(0, me.unread())
    }

    @Test
    fun `requires authentication`() {
        // The app has no authentication entry point, so Spring Security answers 403.
        for (request in listOf(get("/api/notifications"), get("/api/notifications/unread-count"))) {
            mockMvc.perform(request).andExpect(status().isForbidden)
        }
    }

    @Test
    fun `accepting a friend request settles it and tells the requester`() {
        val requester = Account("notiffriend1")
        val addressee = Account("notiffriend2")
        val friendshipId = requester.requestFriend(addressee)

        val request = addressee.social().single()
        assertEquals("FRIEND_REQUEST", request["type"].asText())
        assertEquals(friendshipId, request["refId"].asText())
        assertEquals("notiffriend1", request["payload"]["fromUsername"].asText())
        assertTrue(request["readAt"].isNull)

        addressee.submit("/api/friends/requests/$friendshipId/accept")

        assertFalse(addressee.social().single()["readAt"].isNull)
        val accepted = requester.social().single()
        assertEquals("FRIEND_ACCEPTED", accepted["type"].asText())
        assertEquals("notiffriend2", accepted["payload"]["username"].asText())
        assertTrue(accepted["readAt"].isNull)
        // The achievement for it is stored in the same feed.
        assertEquals(2, requester.feed().size)
    }

    @Test
    fun `answering or cancelling a challenge leaves none unread`() {
        for (answer in listOf("accept", "decline", "cancel")) {
            val challenger = Account("notifch1$answer")
            val challenged = Account("notifch2$answer")
            val lobbyId = challenger.challenge(challenged)
            assertTrue(challenged.challengeRow()["readAt"].isNull)

            (if (answer == "cancel") challenger else challenged).submit("/api/challenges/$lobbyId/$answer")

            assertFalse(challenged.challengeRow()["readAt"].isNull, answer)
            // Neither the answer nor the game it starts is worth keeping.
            assertEquals(listOf("FRIEND_ACCEPTED"), challenger.social().map { it["type"].asText() }, answer)
        }
    }

    @Test
    fun `a found game is not stored`() {
        val waiting = Account("notifgame1")
        val joiner = Account("notifgame2")
        val lobby = lobbyService.createLobby("Table", waiting.id, waiting.username)

        lobbyService.joinLobbyById(lobby.id, joiner.id, joiner.username)

        assertTrue(waiting.feed().isEmpty())
    }
}
