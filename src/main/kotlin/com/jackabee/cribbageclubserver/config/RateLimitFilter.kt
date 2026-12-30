package com.jackabee.cribbageclubserver.config

import jakarta.servlet.FilterChain
import jakarta.servlet.http.HttpServletRequest
import jakarta.servlet.http.HttpServletResponse
import org.slf4j.LoggerFactory
import org.springframework.beans.factory.annotation.Value
import org.springframework.http.HttpStatus
import org.springframework.stereotype.Component
import org.springframework.web.filter.OncePerRequestFilter
import org.springframework.web.util.UrlPathHelper
import java.util.concurrent.ConcurrentHashMap
import java.util.concurrent.atomic.AtomicInteger

/**
 * Simple sliding-window rate limiter for auth endpoints.
 * Tracks request counts per IP within a configurable time window.
 */
@Component
class RateLimitFilter(
    @Value("\${rate-limit.auth.max-requests:10}") private val maxRequests: Int,
    @Value("\${rate-limit.auth.window-seconds:60}") private val windowSeconds: Long
) : OncePerRequestFilter() {

    private val log = LoggerFactory.getLogger(RateLimitFilter::class.java)

    companion object {
        /** Every endpoint that checks a password or code, creates an account or sends email. */
        private val LIMITED_PATHS = setOf(
            "/api/auth/login",
            "/api/auth/register",
            "/api/auth/guest",
            "/api/auth/upgrade",
            "/api/auth/forgot-password",
            "/api/auth/reset-password",
            "/api/auth/forgot-username",
            "/api/auth/verify-email",
            "/api/auth/resend-verification",
            "/api/auth/email",
            "/api/auth/email/confirm"
        )

        /** Limited only for DELETE, which checks a password; clients read it freely. */
        private const val ACCOUNT_PATH = "/api/auth/me"

        private val LOOPBACK = setOf("127.0.0.1", "::1", "0:0:0:0:0:0:0:1")
    }

    data class WindowCounter(
        val count: AtomicInteger = AtomicInteger(0),
        @Volatile var windowStart: Long = System.currentTimeMillis()
    )

    private val counters = ConcurrentHashMap<String, WindowCounter>()

    override fun shouldNotFilter(request: HttpServletRequest): Boolean {
        // Decoded the way Spring MVC routes it, so "/api/auth/%6cogin" is limited too.
        val path = UrlPathHelper.defaultInstance.getPathWithinApplication(request)
        return path !in LIMITED_PATHS && !(path == ACCOUNT_PATH && request.method == "DELETE")
    }

    override fun doFilterInternal(
        request: HttpServletRequest,
        response: HttpServletResponse,
        filterChain: FilterChain
    ) {
        val clientIp = getClientIp(request)
        val now = System.currentTimeMillis()
        val windowMs = windowSeconds * 1000

        val counter = counters.computeIfAbsent(clientIp) { WindowCounter(windowStart = now) }

        // Reset window if expired
        if (now - counter.windowStart >= windowMs) {
            synchronized(counter) {
                if (now - counter.windowStart >= windowMs) {
                    counter.count.set(0)
                    counter.windowStart = now
                }
            }
        }

        if (counter.count.incrementAndGet() > maxRequests) {
            log.warn("Rate limit exceeded for IP {} on {}", clientIp, request.requestURI)
            response.status = HttpStatus.TOO_MANY_REQUESTS.value()
            response.contentType = "application/json"
            response.writer.write("""{"error":"Too many requests. Try again later."}""")
            return
        }

        filterChain.doFilter(request, response)
    }

    /**
     * Anyone can send X-Forwarded-For, so it only counts from a proxy on this host
     * (Tailscale shares the app's network namespace), and only the last entry, which
     * is the one that proxy added.
     */
    private fun getClientIp(request: HttpServletRequest): String {
        if (request.remoteAddr !in LOOPBACK) return request.remoteAddr
        val forwarded = request.getHeaders("X-Forwarded-For").toList().lastOrNull()
        return forwarded?.substringAfterLast(",")?.trim()?.ifEmpty { null } ?: request.remoteAddr
    }
}
