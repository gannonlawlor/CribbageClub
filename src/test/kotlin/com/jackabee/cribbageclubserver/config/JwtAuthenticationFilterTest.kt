package com.jackabee.cribbageclubserver.config

import com.jackabee.cribbageclubserver.service.JwtService
import org.junit.jupiter.api.AfterEach
import org.junit.jupiter.api.Test
import org.mockito.kotlin.doReturn
import org.mockito.kotlin.mock
import org.springframework.mock.web.MockFilterChain
import org.springframework.mock.web.MockHttpServletRequest
import org.springframework.mock.web.MockHttpServletResponse
import org.springframework.security.core.context.SecurityContextHolder
import kotlin.test.assertEquals
import kotlin.test.assertNull

class JwtAuthenticationFilterTest {

    private val jwtService = JwtService("test-secret-key-that-is-at-least-256-bits-long-for-hs256!!", 3600000)
    private val cache = mock<UserAuthStateCache> {
        on { isCurrent("u1", 0) } doReturn false
        on { isCurrent("u1", 1) } doReturn true
    }

    @AfterEach
    fun clear() = SecurityContextHolder.clearContext()

    private fun run(token: String?): MockHttpServletRequest {
        val request = MockHttpServletRequest("GET", "/api/games/me")
        if (token != null) request.addHeader("Authorization", "Bearer $token")
        JwtAuthenticationFilter(jwtService, cache).doFilter(request, MockHttpServletResponse(), MockFilterChain())
        return request
    }

    @Test
    fun `accepts a token at the current version`() {
        val request = run(jwtService.generateToken("u1", "alice", tokenVersion = 1))
        assertEquals("u1", SecurityContextHolder.getContext().authentication.principal)
        assertEquals("u1", request.getAttribute("userId"))
        assertNull(request.getAttribute(JwtAuthenticationFilter.TOKEN_REJECTED_ATTRIBUTE))
    }

    @Test
    fun `ignores a revoked token and flags it`() {
        val request = run(jwtService.generateToken("u1", "alice", tokenVersion = 0))
        assertNull(SecurityContextHolder.getContext().authentication)
        assertNull(request.getAttribute("userId"))
        assertEquals(true, request.getAttribute(JwtAuthenticationFilter.TOKEN_REJECTED_ATTRIBUTE))
    }

    @Test
    fun `a request without a token is not flagged`() {
        assertNull(run(null).getAttribute(JwtAuthenticationFilter.TOKEN_REJECTED_ATTRIBUTE))
    }
}
