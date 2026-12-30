-- Account recovery: optional email on accounts, one-time codes, and token
-- versioning so a password reset can revoke JWTs that are already issued.

ALTER TABLE users ADD COLUMN email VARCHAR(255);
ALTER TABLE users ADD COLUMN email_verified_at TIMESTAMP WITH TIME ZONE;
ALTER TABLE users ADD COLUMN token_version INTEGER NOT NULL DEFAULT 0;

-- App code lowercases every address; this keeps plain equality lookups correct.
ALTER TABLE users ADD CONSTRAINT chk_users_email_lower CHECK (email = LOWER(email));

-- Only a verified address is unique. An unverified one proves nothing, so a typo
-- or a squatter must not stop the real owner from using their own address.
CREATE UNIQUE INDEX idx_users_verified_email ON users (email) WHERE email_verified_at IS NOT NULL;

-- One table for every code type: they share the same shape and the same rules
-- (hash-only storage, single use, expiry, a new code replaces the old one).
CREATE TABLE account_tokens (
    id          VARCHAR(255) NOT NULL PRIMARY KEY,
    user_id     VARCHAR(255) NOT NULL,
    type        VARCHAR(30) NOT NULL,       -- PASSWORD_RESET | EMAIL_VERIFY | EMAIL_CHANGE
    code_hash   VARCHAR(64) NOT NULL,       -- SHA-256 hex; the raw code is never stored
    new_email   VARCHAR(255),               -- EMAIL_CHANGE only: the address being verified
    attempts    INTEGER NOT NULL DEFAULT 0,
    expires_at  TIMESTAMP WITH TIME ZONE NOT NULL,
    used_at     TIMESTAMP WITH TIME ZONE,   -- set when used, replaced or locked out
    created_at  TIMESTAMP WITH TIME ZONE NOT NULL,
    version     BIGINT NOT NULL DEFAULT 0
);
CREATE INDEX idx_account_tokens_user_type ON account_tokens (user_id, type);
CREATE INDEX idx_account_tokens_created_at ON account_tokens (created_at);
