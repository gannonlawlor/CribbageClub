package com.jackabee.cribbageclubserver.controller

import com.jackabee.cribbageclubserver.service.NotificationPage
import com.jackabee.cribbageclubserver.service.UserNotificationService
import io.swagger.v3.oas.annotations.Operation
import io.swagger.v3.oas.annotations.tags.Tag
import org.springframework.http.ResponseEntity
import org.springframework.web.bind.annotation.GetMapping
import org.springframework.web.bind.annotation.PathVariable
import org.springframework.web.bind.annotation.PostMapping
import org.springframework.web.bind.annotation.RequestAttribute
import org.springframework.web.bind.annotation.RequestMapping
import org.springframework.web.bind.annotation.RequestParam
import org.springframework.web.bind.annotation.RestController
import java.time.Instant

@RestController
@RequestMapping("/api/notifications")
@Tag(name = "Notifications", description = "Notification center feed")
class NotificationController(
    private val userNotificationService: UserNotificationService
) {

    @Operation(
        summary = "Get my notifications, newest first",
        description = "For the next page, pass the last item's createdAt as `before` and its id as `beforeId`."
    )
    @GetMapping
    fun getNotifications(
        @RequestParam(defaultValue = "30") limit: Int,
        @RequestParam(required = false) before: Instant?,
        @RequestParam(required = false) beforeId: String?,
        @RequestAttribute("userId") userId: String
    ): NotificationPage = userNotificationService.list(userId, before, beforeId, limit)

    @Operation(summary = "Count my unread notifications")
    @GetMapping("/unread-count")
    fun getUnreadCount(@RequestAttribute("userId") userId: String): UnreadCountResponse =
        UnreadCountResponse(userNotificationService.unreadCount(userId))

    @Operation(summary = "Mark a notification as read")
    @PostMapping("/{id}/read")
    fun markRead(
        @PathVariable id: String,
        @RequestAttribute("userId") userId: String
    ): ResponseEntity<Void> {
        userNotificationService.markRead(id, userId)
        return ResponseEntity.noContent().build()
    }

    @Operation(summary = "Mark all my notifications as read")
    @PostMapping("/read-all")
    fun markAllRead(@RequestAttribute("userId") userId: String): ResponseEntity<Void> {
        userNotificationService.markAllRead(userId)
        return ResponseEntity.noContent().build()
    }
}

data class UnreadCountResponse(val count: Long)
