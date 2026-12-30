package com.jackabee.cribbageclubserver.repository

import com.jackabee.cribbageclubserver.entity.NotificationEntity
import org.springframework.data.domain.Limit
import org.springframework.data.jpa.repository.JpaRepository
import org.springframework.data.jpa.repository.Modifying
import org.springframework.data.jpa.repository.Query
import org.springframework.data.repository.query.Param
import org.springframework.stereotype.Repository
import org.springframework.transaction.annotation.Transactional
import java.time.Instant

@Repository
interface NotificationRepository : JpaRepository<NotificationEntity, String> {

    fun findByUserIdOrderByCreatedAtDescIdDesc(userId: String, limit: Limit): List<NotificationEntity>

    /** The page after the row ([before], [beforeId]). The id settles rows created at the same instant. */
    @Query(
        """
        SELECT n FROM NotificationEntity n
        WHERE n.userId = :userId
        AND (n.createdAt < :before OR (n.createdAt = :before AND n.id < :beforeId))
        ORDER BY n.createdAt DESC, n.id DESC
        """
    )
    fun findPageBefore(
        @Param("userId") userId: String,
        @Param("before") before: Instant,
        @Param("beforeId") beforeId: String,
        limit: Limit
    ): List<NotificationEntity>

    fun countByUserIdAndReadAtIsNull(userId: String): Long

    @Transactional
    @Modifying(flushAutomatically = true)
    @Query("UPDATE NotificationEntity n SET n.readAt = :now WHERE n.userId = :userId AND n.readAt IS NULL")
    fun markAllRead(@Param("userId") userId: String, @Param("now") now: Instant): Int

    @Transactional
    @Modifying(flushAutomatically = true)
    @Query(
        """
        UPDATE NotificationEntity n SET n.readAt = :now
        WHERE n.userId = :userId AND n.refId = :refId AND n.type = :type AND n.readAt IS NULL
        """
    )
    fun markRefRead(
        @Param("userId") userId: String,
        @Param("refId") refId: String,
        @Param("type") type: String,
        @Param("now") now: Instant
    ): Int

    /** Marks everything of these [types] that [actorId] caused as read, in anyone's feed. */
    @Transactional
    @Modifying(flushAutomatically = true)
    @Query(
        """
        UPDATE NotificationEntity n SET n.readAt = :now
        WHERE n.actorId = :actorId AND n.type IN :types AND n.readAt IS NULL
        """
    )
    fun markActorRead(
        @Param("actorId") actorId: String,
        @Param("types") types: Collection<String>,
        @Param("now") now: Instant
    ): Int

    /** Drops all but the user's newest [keep] notifications. */
    @Transactional
    @Modifying(flushAutomatically = true)
    @Query(
        value = """
        DELETE FROM notifications WHERE user_id = :userId AND id NOT IN (
            SELECT id FROM notifications WHERE user_id = :userId
            ORDER BY created_at DESC, id DESC LIMIT :keep
        )
        """,
        nativeQuery = true
    )
    fun trimToNewest(@Param("userId") userId: String, @Param("keep") keep: Int): Int

    @Transactional
    @Modifying(flushAutomatically = true)
    @Query("DELETE FROM NotificationEntity n WHERE n.readAt < :cutoff")
    fun deleteReadBefore(@Param("cutoff") cutoff: Instant): Int

    /** Deletes a user's whole feed. */
    @Transactional
    @Modifying(flushAutomatically = true)
    @Query("DELETE FROM NotificationEntity n WHERE n.userId = :userId")
    fun deleteAllForUser(@Param("userId") userId: String): Int
}
