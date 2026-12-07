BEGIN;

SET LOCAL search_path TO pg_catalog, public;

-- A feedback request is closed exactly when it reaches a final status.
ALTER TABLE blue_moon.service_request
    ADD CONSTRAINT service_request_closed_check
        CHECK ((current_status IN ('RESOLVED', 'REJECTED', 'CANCELLED')) = (closed_at IS NOT NULL));

-- History rows: SUBMITTED and STATUS_CHANGED carry a status change, REPLIED carries only a reply.
ALTER TABLE blue_moon.request_history
    ADD CONSTRAINT request_history_action_check
        CHECK (
            (action_type IN ('SUBMITTED', 'STATUS_CHANGED') AND new_status IS NOT NULL)
            OR (action_type = 'REPLIED' AND new_status IS NULL AND response_content IS NOT NULL)
        );

-- Announcements go to the whole building or to chosen apartments.
ALTER TABLE blue_moon.announcement
    ADD COLUMN audience VARCHAR(20) NOT NULL DEFAULT 'ALL'
        CHECK (audience IN ('ALL', 'APARTMENTS')),
    ADD COLUMN created_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP;

CREATE TABLE blue_moon.announcement_apartment (
    announcement_id BIGINT NOT NULL REFERENCES blue_moon.announcement(announcement_id),
    apartment_id BIGINT NOT NULL REFERENCES blue_moon.apartment(apartment_id),
    PRIMARY KEY (announcement_id, apartment_id)
);
CREATE INDEX ix_announcement_apartment ON blue_moon.announcement_apartment(apartment_id);

-- First time each account opened an announcement.
CREATE TABLE blue_moon.announcement_read (
    announcement_id BIGINT NOT NULL REFERENCES blue_moon.announcement(announcement_id),
    account_id BIGINT NOT NULL REFERENCES blue_moon.user_account(account_id),
    read_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    PRIMARY KEY (announcement_id, account_id)
);
CREATE INDEX ix_announcement_read_account ON blue_moon.announcement_read(account_id);

COMMIT;
