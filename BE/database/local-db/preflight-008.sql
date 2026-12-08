\set ON_ERROR_STOP on

BEGIN ISOLATION LEVEL REPEATABLE READ READ ONLY;

SELECT payment_id, payment_method, confirmed_at,
       NULLIF(btrim(provider_reference), '') IS NOT NULL AS has_provider_reference
FROM blue_moon.payment
WHERE status = 'SUCCEEDED'
ORDER BY payment_id;

DO $$
BEGIN
    IF EXISTS (SELECT 1 FROM blue_moon.payment WHERE status = 'SUCCEEDED') THEN
        RAISE EXCEPTION 'Migration 008 blocked by legacy SUCCEEDED payments'
            USING HINT = 'Verify the evidence and original confirmer for every listed payment before reviewing the legacy upgrade.';
    END IF;
END;
$$;

COMMIT;
