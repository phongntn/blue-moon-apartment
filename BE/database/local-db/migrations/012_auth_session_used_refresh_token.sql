BEGIN;

SET LOCAL search_path TO pg_catalog, public;

CREATE TABLE blue_moon.auth_session_used_refresh_token (
    token_hash CHAR(64) PRIMARY KEY,
    session_id BIGINT NOT NULL REFERENCES blue_moon.auth_session(session_id) ON DELETE CASCADE
);

CREATE INDEX ix_auth_used_refresh_token_session
    ON blue_moon.auth_session_used_refresh_token(session_id);

INSERT INTO blue_moon.auth_session_used_refresh_token (token_hash, session_id)
SELECT previous_token_hash, session_id
FROM blue_moon.auth_session
WHERE previous_token_hash IS NOT NULL;

COMMIT;
