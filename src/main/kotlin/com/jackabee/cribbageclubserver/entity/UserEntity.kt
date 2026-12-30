package com.jackabee.cribbageclubserver.entity

import jakarta.persistence.*
import org.hibernate.annotations.DynamicUpdate
import org.springframework.data.domain.Persistable
import java.time.Instant

@Entity
@Table(name = "users")
// Write only changed columns: a login saving lastLoginAt must not put back the
// password hash or token version that a concurrent password reset just replaced.
@DynamicUpdate
@Suppress("LongParameterList") // Constructor mirrors the table's columns.
class UserEntity(
    @Id
    @JvmField
    var id: String? = null,

    @Column(nullable = false, unique = true)
    var username: String,

    @Column(nullable = true)
    var passwordHash: String? = null,

    @Column(nullable = true)
    var displayName: String? = null,

    @Column(nullable = false)
    var isGuest: Boolean = false,

    @Column(nullable = false)
    val createdAt: Instant = Instant.now(),

    @Column(nullable = false)
    var lastLoginAt: Instant = Instant.now(),

    @Column(nullable = true)
    var avatarIndex: Int? = null,

    /** Server-only: bot pool members for fallback matchmaking. Never exposed in DTOs. */
    @Column(nullable = false)
    var isBot: Boolean = false,

    /** Fixed engine difficulty for bot personas (basic/medium/hard); null for humans. */
    @Column(nullable = true)
    var botDifficulty: String? = null,

    /** Normalized (trimmed, lowercase). Recovery only trusts it once [emailVerifiedAt] is set. */
    @Column(nullable = true)
    var email: String? = null,

    @Column(nullable = true)
    var emailVerifiedAt: Instant? = null,

    /** Bump to revoke every JWT issued so far, then call UserAuthStateCache.invalidate. */
    @Column(name = "token_version", nullable = false)
    var tokenVersion: Int = 0,

    /** Set once the owner deletes the account; everything identifying is cleared with it. */
    @Column(nullable = true)
    var deletedAt: Instant? = null
) : Persistable<String> {

    @Transient
    private var _isNew: Boolean = true

    override fun getId(): String? = id

    override fun isNew(): Boolean = _isNew

    @PostPersist
    @PostLoad
    private fun markNotNew() {
        _isNew = false
    }
}
