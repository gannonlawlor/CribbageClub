-- User-initiated account deletion (App Store guideline 5.1.1(v)).
-- The row survives because games refer to it by id and opponents keep their
-- history, but everything that identifies the person is cleared when this is
-- set. The timestamp doubles as the record that a deletion happened.
ALTER TABLE users ADD COLUMN deleted_at TIMESTAMP WITH TIME ZONE;
