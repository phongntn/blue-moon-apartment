BEGIN;

SET LOCAL search_path TO pg_catalog, public;

-- Payments are confirmed by an admin against a bank transfer code or a cash
-- receipt number (provider_reference). Record who confirmed or rejected it.
ALTER TABLE blue_moon.payment
    ADD COLUMN resolved_by_account_id BIGINT REFERENCES blue_moon.user_account(account_id),
    ADD CONSTRAINT payment_confirmation_evidence_check
        CHECK (status <> 'SUCCEEDED' OR (provider_reference IS NOT NULL AND resolved_by_account_id IS NOT NULL));

COMMIT;
