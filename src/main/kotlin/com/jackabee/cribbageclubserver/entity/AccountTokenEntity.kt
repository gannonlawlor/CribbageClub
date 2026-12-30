package com.jackabee.cribbageclubserver.entity

import jakarta.persistence.Column
import jakarta.persistence.Entity
import jakarta.persistence.EnumType
import jakarta.persistence.Enumerated
import jakarta.persistence.Id
import jakarta.persistence.PostLoad
import jakarta.persistence.PostPersist
import jakarta.persistence.Table
import jakarta.persistence.Transient
import jakarta.persistence.Version
import org.springframework.data.domain.Persistable
import java.time.Instant

enum class AccountTokenType {
    PASSWORD_RESET,
    EMAIL_VERIFY,
    EMAIL_CHANGE,

    /** Not a code anyone can use: a record that a reminder was sent, so they can be limited. */
    USERNAME_REMINDER
}

/** A one-time code sent by email. Only its hash is stored. */
@Entity
@Table(name = "account_tokens")
@Suppress("LongParameterList") // Constructor mirrors the table's columns.
class AccountTokenEntity(
    @Id
    @JvmField
    var id: String? = null,

    @Column(nullable = false)
    val userId: String,

    @Enumerated(EnumType.STRING)
    @Column(nullable = false, length = 30)
    val type: AccountTokenType,

    @Column(nullable = false, length = 64)
    val codeHash: String,

    /** EMAIL_CHANGE only: the address being verified. */
    @Column(nullable = true)
    val newEmail: String? = null,

    @Column(nullable = false)
    var attempts: Int = 0,

    @Column(nullable = false)
    val expiresAt: Instant,

    /** Set when the code is used, replaced by a newer one, or locked out. */
    @Column(nullable = true)
    var usedAt: Instant? = null,

    @Column(nullable = false)
    val createdAt: Instant,

    @Version
    var version: Long = 0
) : Persistable<String> {

    @Transient
    private var _isNew: Boolean = true

    override fun getId(): String? = id

    override fun isNew(): Boolean = _isNew

    @PostPersist
    @PostLoad
    @Suppress("UnusedPrivateMember") // Called by JPA.
    private fun markNotNew() {
        _isNew = false
    }
}
