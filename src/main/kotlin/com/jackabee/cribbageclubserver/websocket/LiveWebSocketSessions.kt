package com.jackabee.cribbageclubserver.websocket

import org.slf4j.LoggerFactory
import org.springframework.stereotype.Component
import org.springframework.web.socket.CloseStatus
import org.springframework.web.socket.WebSocketHandler
import org.springframework.web.socket.WebSocketSession
import org.springframework.web.socket.handler.WebSocketHandlerDecorator
import org.springframework.web.socket.handler.WebSocketHandlerDecoratorFactory
import java.io.IOException
import java.util.concurrent.ConcurrentHashMap

/**
 * The open sockets themselves, so an account's can be closed from the server.
 * Revoking tokens stops a socket from sending or subscribing, but one that is
 * already subscribed would keep receiving.
 */
@Component
class LiveWebSocketSessions : WebSocketHandlerDecoratorFactory {
    private val logger = LoggerFactory.getLogger(LiveWebSocketSessions::class.java)
    private val sessions = ConcurrentHashMap<String, WebSocketSession>()

    override fun decorate(handler: WebSocketHandler): WebSocketHandler = object : WebSocketHandlerDecorator(handler) {
        override fun afterConnectionEstablished(session: WebSocketSession) {
            sessions[session.id] = session
            super.afterConnectionEstablished(session)
        }

        override fun afterConnectionClosed(session: WebSocketSession, closeStatus: CloseStatus) {
            sessions.remove(session.id)
            super.afterConnectionClosed(session, closeStatus)
        }
    }

    /** Closes every socket [userId] signed in on. */
    fun closeAll(userId: String) {
        // StompAuthChannelInterceptor sets this attribute on CONNECT.
        for (session in sessions.values.filter { it.attributes["userId"] == userId }) {
            try {
                session.close(CloseStatus.POLICY_VIOLATION)
            } catch (e: IOException) {
                logger.warn("Could not close WebSocket {}: {}", session.id, e.message)
            }
        }
    }
}
