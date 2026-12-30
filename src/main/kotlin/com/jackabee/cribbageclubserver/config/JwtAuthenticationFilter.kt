package com.jackabee.cribbageclubserver.config

import com.jackabee.cribbageclubserver.service.JwtService
import jakarta.servlet.FilterChain
import jakarta.servlet.http.HttpServletRequest
import jakarta.servlet.http.HttpServletResponse
import org.springframework.security.authentication.UsernamePasswordAuthenticationToken
import org.springframework.security.core.context.SecurityContextHolder
import org.springframework.stereotype.Component
import org.springframework.web.filter.OncePerRequestFilter

@Component
class JwtAuthenticationFilter(
    private val jwtService: JwtService,
    private val userAuthStateCache: UserAuthStateCache
) : OncePerRequestFilter() {

    companion object {
        /** Set when a request carried a bearer token we refused, so the client gets a 401. */
        const val TOKEN_REJECTED_ATTRIBUTE = "authTokenRejected"
    }

    override fun doFilterInternal(
        request: HttpServletRequest,
        response: HttpServletResponse,
        filterChain: FilterChain
    ) {
        val token = extractToken(request)

        if (token != null && jwtService.isTokenValid(token)) {
            val userId = jwtService.getUserIdFromToken(token)
            val username = jwtService.getUsernameFromToken(token)
            val isGuest = jwtService.isGuestFromToken(token)

            if (userId != null && username != null &&
                userAuthStateCache.isCurrent(userId, jwtService.getTokenVersionFromToken(token))
            ) {
                val auth = UsernamePasswordAuthenticationToken(userId, null, emptyList())
                SecurityContextHolder.getContext().authentication = auth

                request.setAttribute("userId", userId)
                request.setAttribute("username", username)
                request.setAttribute("isGuest", isGuest)
            }
        }

        if (token != null && SecurityContextHolder.getContext().authentication == null) {
            request.setAttribute(TOKEN_REJECTED_ATTRIBUTE, true)
        }

        filterChain.doFilter(request, response)
    }

    private fun extractToken(request: HttpServletRequest): String? {
        val header = request.getHeader("Authorization") ?: return null
        if (!header.startsWith("Bearer ")) return null
        return header.substring(7)
    }
}
