package com.jackabee.cribbageclubserver.repository

import com.jackabee.cribbageclubserver.entity.AccountTokenEntity
import com.jackabee.cribbageclubserver.entity.AccountTokenType
import org.springframework.data.jpa.repository.JpaRepository
import org.springframework.data.jpa.repository.Modifying
import org.springframework.data.jpa.repository.Query
import org.springframework.data.repository.query.Param
import org.springframework.stereotype.Repository
import java.time.Instant

@Repository
interface AccountTokenRepository : JpaRepository<AccountTokenEntity, String> {

    /** The live (unused, not replaced) code, if any. The caller checks expiry. */
    fun findFirstByUserIdAndTypeAndUsedAtIsNullOrderByCreatedAtDesc(
        userId: String,
        type: AccountTokenType
    ): AccountTokenEntity?

    fun findByUserIdAndUsedAtIsNull(userId: String): List<AccountTokenEntity>

    fun findByUserIdAndTypeAndCreatedAtAfter(
        userId: String,
        type: AccountTokenType,
        cutoff: Instant
    ): List<AccountTokenEntity>

    @Modifying
    @Query("DELETE FROM AccountTokenEntity t WHERE t.createdAt < :cutoff")
    fun deleteCreatedBefore(@Param("cutoff") cutoff: Instant): Int
}
