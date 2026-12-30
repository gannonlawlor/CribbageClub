package com.jackabee.cribbageclubserver.entity

import jakarta.persistence.Column
import jakarta.persistence.Entity
import jakarta.persistence.Id
import jakarta.persistence.PostLoad
import jakarta.persistence.PostPersist
import jakarta.persistence.Table
import jakarta.persistence.Transient
import org.hibernate.annotations.JdbcTypeCode
import org.hibernate.type.SqlTypes
import org.springframework.data.domain.Persistable
import java.time.Instant

/** One entry in a player's notification feed. */
@Entity
@Table(name = "notifications")
@Suppress("LongParameterList") // Constructor mirrors the table's columns.
class NotificationEntity(
    @Id
    @JvmField
    val id: String,

    @Column(name = "user_id", nullable = false)
    val userId: String,

    @Column(name = "type", nullable = false, length = 40)
    val type: String,

    /** JSON. Must not contain another player's name; see [actorId]. */
    @JdbcTypeCode(SqlTypes.JSON)
    @Column(name = "payload", nullable = false)
    val payload: String,

    /** The friendship or lobby this is about. */
    @Column(name = "ref_id")
    val refId: String? = null,

    /** The player who caused it. Their name is looked up when the feed is read. */
    @Column(name = "actor_id")
    val actorId: String? = null,

    @Column(name = "created_at", nullable = false)
    val createdAt: Instant,

    @Column(name = "read_at")
    var readAt: Instant? = null
) : Persistable<String> {

    @Transient
    private var _isNew: Boolean = true

    override fun getId(): String = id

    override fun isNew(): Boolean = _isNew

    @PostPersist
    @PostLoad
    @Suppress("UnusedPrivateMember") // Called by JPA.
    private fun markNotNew() {
        _isNew = false
    }
}
