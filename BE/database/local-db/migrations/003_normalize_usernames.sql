BEGIN;

LOCK TABLE blue_moon.user_account IN ACCESS EXCLUSIVE MODE;

UPDATE blue_moon.user_account
SET username = lower(btrim(username))
WHERE username IS DISTINCT FROM lower(btrim(username));

ALTER TABLE blue_moon.user_account
    ADD CONSTRAINT user_account_username_key UNIQUE (username),
    ADD CONSTRAINT user_account_username_normalized_check
        CHECK (username = lower(btrim(username)));

DROP INDEX blue_moon.uq_account_username;

COMMIT;
