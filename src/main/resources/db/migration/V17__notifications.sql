-- Notification center feed. Payloads never hold another player's name: the
-- actor's id is stored and the name is looked up on read, so renaming or
-- deleting an account changes everyone's feed at once.
CREATE TABLE notifications (
    id VARCHAR(255) PRIMARY KEY,
    user_id VARCHAR(255) NOT NULL REFERENCES users(id),
    type VARCHAR(40) NOT NULL,
    payload JSONB NOT NULL,
    -- What the notification is about (friendship or lobby id), so it can be
    -- marked read when that is dealt with.
    ref_id VARCHAR(255),
    -- The player who caused it, if any.
    actor_id VARCHAR(255) REFERENCES users(id),
    created_at TIMESTAMP WITH TIME ZONE NOT NULL,
    read_at TIMESTAMP WITH TIME ZONE
);
CREATE INDEX idx_notifications_user_created ON notifications(user_id, created_at DESC, id DESC);
CREATE INDEX idx_notifications_user_unread ON notifications(user_id) WHERE read_at IS NULL;
CREATE INDEX idx_notifications_user_ref ON notifications(user_id, ref_id);
CREATE INDEX idx_notifications_actor ON notifications(actor_id) WHERE actor_id IS NOT NULL;
