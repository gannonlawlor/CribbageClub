package com.jackabee.cribbageclubserver.repository

import com.jackabee.cribbageclubserver.entity.DeviceTokenEntity
import org.springframework.data.jpa.repository.JpaRepository
import org.springframework.stereotype.Repository

@Repository
interface DeviceTokenRepository : JpaRepository<DeviceTokenEntity, String> {
    fun findByUserId(userId: String): List<DeviceTokenEntity>
    fun existsByUserId(userId: String): Boolean
    fun findByToken(token: String): DeviceTokenEntity?
    fun deleteByUserIdAndToken(userId: String, token: String)
    fun deleteByToken(token: String)
    fun deleteByUserId(userId: String)
}
