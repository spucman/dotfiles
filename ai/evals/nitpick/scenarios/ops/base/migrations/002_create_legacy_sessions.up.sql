CREATE TABLE legacy_sessions (
    account_id INTEGER NOT NULL REFERENCES accounts (id),
    token TEXT NOT NULL,
    created_at TEXT NOT NULL
);
