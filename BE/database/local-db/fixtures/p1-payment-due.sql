-- Disposable database only. A0601 belongs to hung in the standard seed.
BEGIN;
SET LOCAL search_path TO blue_moon, public;

INSERT INTO invoice
    (apartment_id, issued_by_account_id, invoice_number, billing_period, due_date, issued_at, document_status)
SELECT a.apartment_id, u.account_id, f.number, DATE '2025-01-01', f.due, now(), f.status
FROM (VALUES ('P1-DEMO-DUE', DATE '2025-01-20', 'ISSUED', 'A0601'),
             ('P1-DEMO-PAID', DATE '2025-01-20', 'ISSUED', 'A0601'),
             ('P1-DEMO-FUTURE', DATE '2099-01-20', 'ISSUED', 'A0601'),
             ('P1-DEMO-DRAFT', DATE '2025-01-20', 'DRAFT', 'A0601'),
             ('P1-DEMO-NOOWNER', DATE '2025-01-20', 'ISSUED', 'A0603'))
    AS f(number, due, status, apartment_number)
JOIN apartment a ON a.apartment_number = f.apartment_number
CROSS JOIN user_account u
WHERE u.username = 'admin'
ON CONFLICT (invoice_number) DO NOTHING;

INSERT INTO invoice_item (invoice_id, fee_type_id, description, quantity, unit, unit_price)
SELECT i.invoice_id, f.fee_type_id, 'Phí fixture P1', 1, 'lần', 100000
FROM invoice i CROSS JOIN fee_type f
WHERE i.invoice_number IN ('P1-DEMO-DUE', 'P1-DEMO-PAID', 'P1-DEMO-FUTURE', 'P1-DEMO-DRAFT', 'P1-DEMO-NOOWNER')
  AND f.fee_code = 'MANAGEMENT'
  AND NOT EXISTS (SELECT 1 FROM invoice_item item WHERE item.invoice_id = i.invoice_id);

INSERT INTO payment
    (initiated_by_account_id, payment_reference, amount, payment_method, status, confirmed_at,
     provider_reference, resolved_by_account_id)
SELECT owner.account_id, f.reference, f.amount, 'CASH', f.status,
       CASE WHEN f.status = 'SUCCEEDED' THEN now() END,
       CASE WHEN f.status = 'SUCCEEDED' THEN f.reference END,
       CASE WHEN f.status = 'SUCCEEDED' THEN manager.account_id END
FROM (VALUES ('P1-DEMO-PARTIAL', 40000, 'SUCCEEDED'), ('P1-DEMO-HOLD', 60000, 'PENDING'),
             ('P1-DEMO-FULL', 100000, 'SUCCEEDED')) AS f(reference, amount, status)
CROSS JOIN user_account owner CROSS JOIN user_account manager
WHERE owner.username = 'hung' AND manager.username = 'admin'
ON CONFLICT (payment_reference) DO NOTHING;

INSERT INTO payment_allocation (payment_id, invoice_id, allocated_amount)
SELECT p.payment_id, i.invoice_id, p.amount
FROM payment p JOIN invoice i ON i.invoice_number = CASE
    WHEN p.payment_reference = 'P1-DEMO-FULL' THEN 'P1-DEMO-PAID' ELSE 'P1-DEMO-DUE' END
WHERE p.payment_reference IN ('P1-DEMO-PARTIAL', 'P1-DEMO-HOLD', 'P1-DEMO-FULL')
ON CONFLICT (payment_id, invoice_id) DO NOTHING;

COMMIT;
