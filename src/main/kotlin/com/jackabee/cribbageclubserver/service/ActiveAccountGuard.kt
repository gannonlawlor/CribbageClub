package com.jackabee.cribbageclubserver.service

import com.jackabee.cribbageclubserver.repository.UserRepository
import org.springframework.stereotype.Component
import org.springframework.transaction.annotation.Transactional

/**
 * Keeps writes that name or contact an account from landing after its deletion.
 *
 * A request authenticated just before a deletion can still be running once it
 * commits. Deletion locks the account row for writing, so sharing that lock here
 * means a write either finishes first, and is cleaned up, or sees the deletion.
 */
@Component
class ActiveAccountGuard(private val userRepository: UserRepository) {

    /** Runs [write] in a transaction, refusing if any of [userIds] is deleted. Unknown ids (AI players) pass. */
    @Transactional
    fun <T> whileActive(userIds: Collection<String>, write: () -> T): T {
        userRepository.lockForShare(userIds)
        // A separate query: the lock can hand back rows this session loaded earlier.
        require(!userRepository.existsByIdInAndDeletedAtIsNotNull(userIds)) { "This account no longer exists" }
        return write()
    }
}
