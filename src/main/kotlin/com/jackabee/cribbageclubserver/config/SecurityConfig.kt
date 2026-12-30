package com.jackabee.cribbageclubserver.config

import jakarta.servlet.http.HttpServletResponse
import org.springframework.context.annotation.Bean
import org.springframework.context.annotation.Configuration
import org.springframework.security.config.annotation.web.builders.HttpSecurity
import org.springframework.security.config.annotation.web.configuration.EnableWebSecurity
import org.springframework.security.config.http.SessionCreationPolicy
import org.springframework.security.crypto.bcrypt.BCryptPasswordEncoder
import org.springframework.security.crypto.password.PasswordEncoder
import org.springframework.security.web.AuthenticationEntryPoint
import org.springframework.security.web.SecurityFilterChain
import org.springframework.security.web.authentication.UsernamePasswordAuthenticationFilter
import org.springframework.web.cors.CorsConfiguration
import org.springframework.web.cors.CorsConfigurationSource
import org.springframework.web.cors.UrlBasedCorsConfigurationSource

@Configuration
@EnableWebSecurity
class SecurityConfig(
    private val jwtAuthenticationFilter: JwtAuthenticationFilter,
    private val rateLimitFilter: RateLimitFilter,
    @org.springframework.beans.factory.annotation.Value("\${cors.allowed-origin-patterns}")
    private val corsAllowedOriginPatterns: List<String>
) {

    @Bean
    fun filterChain(http: HttpSecurity): SecurityFilterChain {
        http
            .cors { it.configurationSource(corsConfigurationSource()) }
            .csrf { it.disable() }
            .sessionManagement { it.sessionCreationPolicy(SessionCreationPolicy.STATELESS) }
            .authorizeHttpRequests { auth ->
                auth
                    // Public auth endpoints (register, login, guest)
                    .requestMatchers("/api/auth/register", "/api/auth/login", "/api/auth/guest").permitAll()
                    // Account recovery, for people who can't sign in
                    .requestMatchers(
                        "/api/auth/forgot-password", "/api/auth/reset-password", "/api/auth/forgot-username"
                    ).permitAll()
                    .requestMatchers("/api/stats/leaderboard").permitAll()
                    // Catalog is public like profiles; /api/profiles/** already
                    // covers the per-player achievements endpoint.
                    .requestMatchers("/api/achievements").permitAll()
                    .requestMatchers("/api/profiles/**").permitAll()
                    .requestMatchers("/ws/**").permitAll()
                    .requestMatchers("/actuator/**").permitAll()
                    .requestMatchers("/swagger-ui/**", "/v3/api-docs/**", "/swagger-ui.html").permitAll()
                    // All other API endpoints require authentication
                    .requestMatchers("/api/**").authenticated()
                    .anyRequest().permitAll()
            }
            .exceptionHandling { it.authenticationEntryPoint(authenticationEntryPoint()) }
            .addFilterBefore(rateLimitFilter, UsernamePasswordAuthenticationFilter::class.java)
            .addFilterBefore(jwtAuthenticationFilter, UsernamePasswordAuthenticationFilter::class.java)

        return http.build()
    }

    /**
     * 401 when the client sent a token we refused (expired or revoked), which is what
     * tells the apps to sign out. Requests with no token keep getting Spring's 403.
     */
    private fun authenticationEntryPoint() = AuthenticationEntryPoint { request, response, _ ->
        val rejected = request.getAttribute(JwtAuthenticationFilter.TOKEN_REJECTED_ATTRIBUTE) == true
        response.sendError(
            if (rejected) HttpServletResponse.SC_UNAUTHORIZED else HttpServletResponse.SC_FORBIDDEN
        )
    }

    @Bean
    fun passwordEncoder(): PasswordEncoder {
        return BCryptPasswordEncoder()
    }

    @Bean
    fun corsConfigurationSource(): CorsConfigurationSource {
        val configuration = CorsConfiguration()
        configuration.allowedOriginPatterns = corsAllowedOriginPatterns
        configuration.allowedMethods = listOf("GET", "POST", "PUT", "DELETE", "OPTIONS")
        configuration.allowedHeaders = listOf("*")
        configuration.allowCredentials = true
        val source = UrlBasedCorsConfigurationSource()
        source.registerCorsConfiguration("/**", configuration)
        return source
    }
}
