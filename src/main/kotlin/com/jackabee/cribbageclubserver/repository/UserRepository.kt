package com.jackabee.cribbageclubserver.repository

import com.jackabee.cribbageclubserver.entity.UserEntity
import jakarta.persistence.LockModeType
import org.springframework.data.jpa.repository.JpaRepository
import org.springframework.data.jpa.repository.Lock
import org.springframework.data.jpa.repository.Query
import org.springframework.data.repository.query.Param
import org.springframework.stereotype.Repository

@Repository
interface UserRepository : JpaRepository<UserEntity, String> {
    fun findByUsername(username: String): UserEntity?
    fun existsByUsername(username: String): Boolean

    /** True when a different account has already verified [email]. */
    fun existsByEmailAndEmailVerifiedAtIsNotNullAndIdNot(email: String, id: String): Boolean

    /**
     * Recovery operations lock the account row first, so parallel requests can't
     * squeeze extra guesses out of one code or issue two live ones.
     */
    @Lock(LockModeType.PESSIMISTIC_WRITE)
    @Query("SELECT u FROM UserEntity u WHERE u.id = :id")
    fun findByIdForUpdate(@Param("id") id: String): UserEntity?

    /** Use through ActiveAccountGuard. Ordered so two callers can't deadlock. */
    @Lock(LockModeType.PESSIMISTIC_READ)
    @Query("SELECT u FROM UserEntity u WHERE u.id IN :ids ORDER BY u.id")
    fun lockForShare(@Param("ids") ids: Collection<String>): List<UserEntity>

    fun existsByIdInAndDeletedAtIsNotNull(ids: Collection<String>): Boolean

    @Lock(LockModeType.PESSIMISTIC_WRITE)
    @Query("SELECT u FROM UserEntity u WHERE u.email = :email AND u.emailVerifiedAt IS NOT NULL")
    fun findByVerifiedEmailForUpdate(@Param("email") email: String): UserEntity?

    @Query("""
        SELECT u FROM UserEntity u
        WHERE LOWER(u.username) LIKE LOWER(CONCAT('%', :query, '%'))
        AND u.isGuest = false AND u.isBot = false AND u.deletedAt IS NULL AND u.id <> :excludeId
    """)
    fun searchByUsername(@Param("query") query: String, @Param("excludeId") excludeId: String): List<UserEntity>

    fun findByIsBotTrue(): List<UserEntity>
}
