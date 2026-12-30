package com.jackabee.cribbageclubserver.repository

import jakarta.persistence.EntityManager
import org.springframework.stereotype.Repository

/** Bulk removal of the rows that belong to one account. Call inside a transaction. */
@Repository
class AccountDataRepository(private val entityManager: EntityManager) {

    /** Drops loaded entities, so a retried transaction can't act on stale ones. */
    fun forgetLoadedEntities() = entityManager.clear()

    fun deleteAccountRows(userId: String) {
        entityManager.flush()
        for (rows in ACCOUNT_ROWS) {
            entityManager.createQuery("DELETE FROM $rows").setParameter("userId", userId).executeUpdate()
        }
    }

    /** Deletes the player's games against the engine, which nobody else can see. */
    fun deleteSoloGames(gameIds: Collection<String>) {
        if (gameIds.isEmpty()) return
        entityManager.flush()
        for (rows in listOf("GameAnalysisEntity x WHERE x.gameId", "GameEntity x WHERE x.id")) {
            entityManager.createQuery("DELETE FROM $rows IN :ids").setParameter("ids", gameIds).executeUpdate()
        }
    }

    companion object {
        private val ACCOUNT_ROWS = listOf(
            "AccountTokenEntity x WHERE x.userId = :userId",
            "DeviceTokenEntity x WHERE x.userId = :userId",
            "FriendshipEntity x WHERE x.requesterId = :userId OR x.addresseeId = :userId",
            "PlayerAchievementEntity x WHERE x.userId = :userId",
            "AchievementProgressEntity x WHERE x.userId = :userId",
            "PuzzleSolveEntity x WHERE x.userId = :userId",
            "PlayerStatsEntity x WHERE x.playerId = :userId"
        )
    }
}
