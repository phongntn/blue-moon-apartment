import { randomUUID } from "node:crypto";
import { prisma } from "../db.ts";
import { Prisma } from "../generated/prisma/client.ts";
import { businessDate, formatDateOnly } from "../utils/inputs.ts";
import { findCurrentOwnershipForApartment, lockApartmentsForOwnership } from "./ownership.repository.ts";

function activeFireAlert(now: Date) {
    return { alert_type: "FIRE", resolved_at: null, triggered_at: { lte: now } } as const;
}

export async function listActiveFireAlerts(now = new Date()) {
    const active = activeFireAlert(now);
    const events = await prisma.fire_alert_event.findMany({
        where: { detected_at: { lte: now }, alert: { some: active } },
        orderBy: [{ detected_at: "desc" }, { fire_event_id: "desc" }],
        select: {
            fire_event_id: true, event_reference: true, source_reference: true,
            location_description: true, detected_at: true, is_simulated: true,
            alert: {
                where: active,
                orderBy: [{ triggered_at: "desc" }, { alert_id: "desc" }],
                take: 1,
                select: { title: true, message: true, severity: true },
            },
        },
    });
    return events.flatMap((event) => {
        const [alert] = event.alert;
        if (!alert) return [];
        return [{
            id: event.fire_event_id.toString(),
            eventReference: event.event_reference,
            sourceReference: event.source_reference,
            location: event.location_description,
            detectedAt: event.detected_at.toISOString(),
            isSimulated: event.is_simulated,
            ...alert,
        }];
    });
}

/** Resolve every alert associated with the selected fire event without deleting its history. */
export function resolveFireAlert(eventId: bigint) {
    return prisma.$transaction(async (tx) => {
        const [event] = await tx.$queryRaw<{ fire_event_id: bigint }[]>`
            SELECT fire_event_id FROM blue_moon.fire_alert_event
            WHERE fire_event_id = ${eventId} AND detected_at <= clock_timestamp() FOR UPDATE
        `;
        if (!event) return null;
        await tx.$executeRaw`
            UPDATE blue_moon.alert SET resolved_at = GREATEST(clock_timestamp(), triggered_at)
            WHERE fire_event_id = ${eventId} AND alert_type = 'FIRE' AND resolved_at IS NULL
        `;
        const alert = await tx.alert.findFirst({
            where: { fire_event_id: eventId, alert_type: "FIRE", resolved_at: { not: null } },
            orderBy: [{ resolved_at: "desc" }, { alert_id: "desc" }],
            select: { resolved_at: true },
        });
        return alert?.resolved_at ? { id: eventId.toString(), resolvedAt: alert.resolved_at.toISOString() } : null;
    });
}

/** An explicit demo action on a fire-safety device; no physical equipment is changed. */
export function simulateFireAlert(facilityCode: string) {
    return prisma.$transaction(async (tx) => {
        const device = await tx.facility.findUnique({
            where: { facility_code: facilityCode },
            select: { facility_type: true, facility_code: true, location_description: true },
        });
        if (!device || device.facility_type !== "FIRE_SAFETY") return null;
        const now = new Date();
        const event = await tx.fire_alert_event.create({
            data: {
                event_reference: `SIM-FIRE-${randomUUID()}`,
                source_type: "FACILITY",
                source_reference: device.facility_code,
                location_description: device.location_description,
                detected_at: now,
                is_simulated: true,
                alert: { create: {
                    alert_type: "FIRE", title: "Báo cháy mô phỏng",
                    message: "Sự kiện mô phỏng cảnh báo cháy tại chung cư.", severity: "CRITICAL", triggered_at: now,
                } },
            },
            select: { fire_event_id: true },
        });
        return { id: event.fire_event_id.toString() };
    });
}

function isDueWithOutstanding() {
    const today = formatDateOnly(businessDate());
    // Pending holds affect payable, but only a successful allocation reduces debt.
    return Prisma.sql`
        i.document_status = 'ISSUED' AND i.due_date <= ${today}::date
        AND COALESCE((
            SELECT SUM(item.line_amount) FROM blue_moon.invoice_item item
            WHERE item.invoice_id = i.invoice_id
        ), 0) > COALESCE((
            SELECT SUM(pa.allocated_amount) FROM blue_moon.payment_allocation pa
            JOIN blue_moon.payment p ON p.payment_id = pa.payment_id AND p.status = 'SUCCEEDED'
            WHERE pa.invoice_id = i.invoice_id
        ), 0)
    `;
}

function visibleReminder(accountId: bigint) {
    return Prisma.sql`
        r.account_id = ${accountId} AND r.delivery_status = 'DELIVERED'
        AND a.alert_type = 'PAYMENT_DUE' AND a.resolved_at IS NULL
        AND EXISTS (
            SELECT 1 FROM blue_moon.ownership_assignment o
            WHERE o.apartment_id = i.apartment_id AND o.homeowner_account_id = ${accountId}
              AND o.effective_from <= statement_timestamp()
              AND (o.effective_until IS NULL OR statement_timestamp() < o.effective_until)
        )
        AND ${isDueWithOutstanding()}
    `;
}

export function deliverPaymentReminder(invoiceId: bigint) {
    return prisma.$transaction(async (tx) => {
        const invoice = await tx.invoice.findUnique({
            where: { invoice_id: invoiceId },
            select: { apartment_id: true },
        });
        if (!invoice) return null;
        if (invoice.apartment_id === null) return { outcome: "NOT_ELIGIBLE", alertId: null };

        // Same order as payment creation: apartment first, invoice second.
        await lockApartmentsForOwnership(tx, [invoice.apartment_id]);
        const [locked] = await tx.$queryRaw<{ invoice_id: bigint }[]>`
            SELECT invoice_id FROM blue_moon.invoice WHERE invoice_id = ${invoiceId} FOR UPDATE
        `;
        if (!locked) return null;

        // Read again in a separate statement so a just-committed payment is visible.
        const [eligible] = await tx.$queryRaw<{ invoice_id: bigint }[]>`
            SELECT i.invoice_id FROM blue_moon.invoice i
            WHERE i.invoice_id = ${invoiceId} AND i.apartment_id = ${invoice.apartment_id}
              AND ${isDueWithOutstanding()}
        `;
        if (!eligible) return { outcome: "NOT_ELIGIBLE", alertId: null };

        const owner = await findCurrentOwnershipForApartment(invoice.apartment_id, new Date(), tx);
        if (!owner) return { outcome: "NO_CURRENT_OWNER", alertId: null };

        await tx.$executeRaw`
            INSERT INTO blue_moon.alert (invoice_id, alert_type, title, message, severity)
            VALUES (${invoiceId}, 'PAYMENT_DUE', 'Nhắc hạn thanh toán',
                    'Mở hóa đơn để xem số tiền còn phải thanh toán.', 'INFO')
            ON CONFLICT (invoice_id) WHERE alert_type = 'PAYMENT_DUE' DO NOTHING
        `;
        const alert = await tx.alert.findFirstOrThrow({
            where: { invoice_id: invoiceId, alert_type: "PAYMENT_DUE" },
            select: { alert_id: true, resolved_at: true },
        });
        const alertId = alert.alert_id.toString();
        if (alert.resolved_at !== null) return { outcome: "ALERT_RESOLVED", alertId };

        const delivered = await tx.$executeRaw`
            INSERT INTO blue_moon.alert_recipient AS r (alert_id, account_id, delivery_status, delivered_at)
            VALUES (${alert.alert_id}, ${owner.homeowner_account_id}, 'DELIVERED', clock_timestamp())
            ON CONFLICT (alert_id, account_id) DO UPDATE
            SET delivery_status = 'DELIVERED', delivered_at = COALESCE(r.delivered_at, EXCLUDED.delivered_at)
            WHERE r.delivery_status IN ('PENDING', 'FAILED')
        `;
        return { outcome: delivered === 1 ? "DELIVERED" : "UNCHANGED", alertId };
    }, { isolationLevel: Prisma.TransactionIsolationLevel.ReadCommitted });
}

type Reminder = {
    id: string;
    type: "PAYMENT_DUE";
    title: string;
    message: string;
    severity: string;
    invoiceId: string;
    dueDate: string;
    deliveredAt: Date;
    readAt: Date | null;
};

export function listPaymentReminders(accountId: bigint) {
    return prisma.$queryRaw<Reminder[]>`
        SELECT a.alert_id::text AS id, a.alert_type AS type, a.title, a.message, a.severity,
               i.invoice_id::text AS "invoiceId", to_char(i.due_date, 'YYYY-MM-DD') AS "dueDate",
               r.delivered_at AS "deliveredAt", r.read_at AS "readAt"
        FROM blue_moon.alert_recipient r
        JOIN blue_moon.alert a ON a.alert_id = r.alert_id
        JOIN blue_moon.invoice i ON i.invoice_id = a.invoice_id
        WHERE ${visibleReminder(accountId)}
        ORDER BY r.delivered_at DESC, a.alert_id DESC
    `;
}

export function markPaymentReminderRead(accountId: bigint, alertId: bigint) {
    return prisma.$transaction(async (tx) => {
        const [entry] = await tx.$queryRaw<{ apartment_id: bigint }[]>`
            SELECT i.apartment_id
            FROM blue_moon.alert_recipient r
            JOIN blue_moon.alert a ON a.alert_id = r.alert_id
            JOIN blue_moon.invoice i ON i.invoice_id = a.invoice_id
            WHERE r.account_id = ${accountId} AND r.alert_id = ${alertId}
              AND i.apartment_id IS NOT NULL
        `;
        if (!entry) return null;

        await lockApartmentsForOwnership(tx, [entry.apartment_id]);
        const [receipt] = await tx.$queryRaw<{ id: string; readAt: Date }[]>`
            UPDATE blue_moon.alert_recipient r
            SET read_at = COALESCE(r.read_at, GREATEST(clock_timestamp(), r.delivered_at))
            FROM blue_moon.alert a
            JOIN blue_moon.invoice i ON i.invoice_id = a.invoice_id
            WHERE r.alert_id = a.alert_id AND r.alert_id = ${alertId} AND ${visibleReminder(accountId)}
            RETURNING r.alert_id::text AS id, r.read_at AS "readAt"
        `;
        return receipt ?? null;
    }, { isolationLevel: Prisma.TransactionIsolationLevel.ReadCommitted });
}
