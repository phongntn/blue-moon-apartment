import { Prisma } from "../generated/prisma/client.ts";
import type { FieldError } from "../middleware/error-handler.ts";
import type { ApartmentScope } from "../repositories/invoice.repository.ts";
import {
    closePayment,
    confirmPayment,
    createPayment,
    findPayment,
    isActiveHold,
    listPayments,
} from "../repositories/payment.repository.ts";
import type { PaymentRow } from "../repositories/payment.repository.ts";
import { asObject, formatPeriod, parseId, readText } from "../utils/inputs.ts";
import type { UserProfile } from "./auth.service.ts";

/** Bank transfer code or cash receipt number is the evidence an admin confirms against. */
const paymentMethods = ["BANK_TRANSFER", "CASH"];
const paymentStatuses = ["PENDING", "SUCCEEDED", "FAILED", "CANCELLED", "EXPIRED"];
/** How long a pending payment holds its amounts before it expires. */
const holdMs = 24 * 60 * 60 * 1000;
const maxAllocations = 50;

function scopeOf(user: UserProfile): ApartmentScope | null {
    if (user.role === "ADMIN") return { kind: "admin" };
    if (user.role === "HOMEOWNER") return { kind: "homeowner", accountId: BigInt(user.id) };
    return null;
}

/** Whole VND, positive. */
function parseMoney(value: unknown) {
    const text = typeof value === "number" && Number.isSafeInteger(value) ? String(value) : value;
    return typeof text === "string" && /^[1-9]\d{0,15}$/.test(text.trim()) ? new Prisma.Decimal(text.trim()) : null;
}

/**
 * Homeowners only see allocations of apartments they own now, so a payment
 * that also covered another apartment does not reveal it.
 */
function paymentData(row: PaymentRow, allowed: bigint[] | null) {
    const allocations = row.payment_allocation.filter(
        (a) => allowed === null || (a.invoice.apartment_id !== null && allowed.includes(a.invoice.apartment_id)),
    );
    const visibleAmount = allocations.reduce((sum, a) => sum.plus(a.allocated_amount), new Prisma.Decimal(0));
    const status = row.status === "PENDING" && !isActiveHold(row, new Date()) ? "EXPIRED" : row.status;

    return {
        id: row.payment_id.toString(),
        reference: row.payment_reference,
        method: row.payment_method,
        status,
        amount: (allowed === null ? row.amount : visibleAmount).toFixed(0),
        initiatedBy: allowed === null
            ? { id: row.user_account.account_id.toString(), displayName: row.user_account.display_name }
            : null,
        initiatedAt: row.initiated_at.toISOString(),
        expiresAt: row.expires_at?.toISOString() ?? null,
        confirmedAt: row.confirmed_at?.toISOString() ?? null,
        providerReference: row.provider_reference,
        failureReason: row.failure_reason,
        resolvedBy: row.resolved_by && allowed === null
            ? { id: row.resolved_by.account_id.toString(), displayName: row.resolved_by.display_name }
            : null,
        allocations: allocations.map((a) => ({
            invoiceId: a.invoice_id.toString(),
            invoiceNumber: a.invoice.invoice_number,
            apartmentId: a.invoice.apartment_id?.toString() ?? null,
            apartmentNumber: a.invoice.apartment?.apartment_number ?? null,
            period: formatPeriod(a.invoice.billing_period),
            amount: a.allocated_amount.toFixed(0),
        })),
    };
}

export async function startPayment(user: UserProfile, body: unknown) {
    const scope = scopeOf(user);
    if (!scope) return { kind: "forbidden" } as const;

    const input = asObject(body);
    if (!input) return { kind: "invalid-input", fields: [] } as const;

    const fields: FieldError[] = Object.keys(input)
        .filter((key) => !["reference", "method", "allocations"].includes(key))
        .map((field) => ({ field, reason: "UNKNOWN_FIELD" }));

    const reference = typeof input.reference === "string" && /^[A-Za-z0-9_-]{8,100}$/.test(input.reference) ? input.reference : null;
    if (input.reference === undefined) fields.push({ field: "reference", reason: "REQUIRED" });
    else if (!reference) fields.push({ field: "reference", reason: "INVALID_FORMAT" });

    if (input.method === undefined) fields.push({ field: "method", reason: "REQUIRED" });
    else if (typeof input.method !== "string" || !paymentMethods.includes(input.method)) fields.push({ field: "method", reason: "INVALID_VALUE" });

    const allocations: { invoiceId: bigint; amount: Prisma.Decimal }[] = [];
    if (!Array.isArray(input.allocations) || input.allocations.length === 0) {
        fields.push({ field: "allocations", reason: input.allocations === undefined ? "REQUIRED" : "INVALID_FORMAT" });
    } else if (input.allocations.length > maxAllocations) {
        fields.push({ field: "allocations", reason: "TOO_MANY" });
    } else {
        const seen = new Set<bigint>();
        input.allocations.forEach((raw, index) => {
            const item = asObject(raw);
            const invoiceId = parseId(item?.invoiceId);
            const amount = parseMoney(item?.amount);
            if (invoiceId === null) fields.push({ field: `allocations[${index}].invoiceId`, reason: "INVALID_FORMAT" });
            else if (seen.has(invoiceId)) fields.push({ field: `allocations[${index}].invoiceId`, reason: "DUPLICATE_INVOICE" });
            if (invoiceId !== null) seen.add(invoiceId);
            if (!amount) fields.push({ field: `allocations[${index}].amount`, reason: "INVALID_AMOUNT" });
            if (invoiceId !== null && amount) allocations.push({ invoiceId, amount });
        });
    }
    if (fields.length > 0 || !reference) return { kind: "invalid-input", fields } as const;

    const result = await createPayment({
        reference,
        method: input.method as string,
        allocations,
        initiatedBy: BigInt(user.id),
        scope,
        holdMs,
    });

    switch (result.kind) {
        case "created":
            return { kind: "created", data: paymentData(result.payment, null) } as const;
        case "exists": {
            // A retry after a timeout returns the payment the first request created.
            const same = result.payment.initiated_by_account_id === BigInt(user.id) &&
                result.payment.payment_method === input.method &&
                result.payment.payment_allocation.length === allocations.length &&
                allocations.every((a) => result.payment.payment_allocation.some(
                    (stored) => stored.invoice_id === a.invoiceId && stored.allocated_amount.equals(a.amount),
                ));
            return same
                ? { kind: "ok", data: paymentData(result.payment, null) } as const
                : { kind: "reference-used" } as const;
        }
        case "allocation-problems":
            return {
                kind: "allocation-problems",
                fields: result.problems.map((p) => ({
                    field: p.reason === "EXCEEDS_PAYABLE" ? `allocations[${p.index}].amount` : `allocations[${p.index}].invoiceId`,
                    reason: p.reason,
                })),
            } as const;
    }
}

export async function confirm(user: UserProfile, rawPaymentId: unknown, body: unknown) {
    if (user.role !== "ADMIN") return { kind: "forbidden" } as const;

    const paymentId = parseId(rawPaymentId);
    const input = asObject(body);
    const providerReference = readText(input?.providerReference, 150);
    if (paymentId === null || !input || !providerReference) {
        return {
            kind: "invalid-input",
            fields: providerReference ? [] : [{ field: "providerReference", reason: input?.providerReference === undefined ? "REQUIRED" : "INVALID_FORMAT" }],
        } as const;
    }

    const result = await confirmPayment(paymentId, providerReference, BigInt(user.id));
    return result.kind === "ok" ? { kind: "ok", data: paymentData(result.payment, null) } as const : result;
}

export async function reject(user: UserProfile, rawPaymentId: unknown, body: unknown) {
    if (user.role !== "ADMIN") return { kind: "forbidden" } as const;

    const paymentId = parseId(rawPaymentId);
    const reason = readText(asObject(body)?.reason, 500);
    if (paymentId === null || !reason) {
        return { kind: "invalid-input", fields: reason ? [] : [{ field: "reason", reason: "REQUIRED" }] } as const;
    }

    const result = await closePayment({ paymentId, status: "FAILED", reason, actor: BigInt(user.id), onlyInitiator: false });
    return result.kind === "ok" ? { kind: "ok", data: paymentData(result.payment, null) } as const : result;
}

export async function cancel(user: UserProfile, rawPaymentId: unknown) {
    const scope = scopeOf(user);
    if (!scope) return { kind: "forbidden" } as const;

    const paymentId = parseId(rawPaymentId);
    if (paymentId === null) return { kind: "invalid-input", fields: [] } as const;

    const result = await closePayment({
        paymentId,
        status: "CANCELLED",
        reason: null,
        actor: BigInt(user.id),
        onlyInitiator: scope.kind === "homeowner",
    });
    if (result.kind !== "ok") return result;

    const visible = await findPayment(scope, paymentId);
    return { kind: "ok", data: paymentData(result.payment, visible?.allowed ?? null) } as const;
}

export async function getPayments(user: UserProfile, query: Record<string, unknown>) {
    const scope = scopeOf(user);
    if (!scope) return { kind: "forbidden" } as const;

    const status = query.status === undefined ? null : query.status;
    if (status !== null && (typeof status !== "string" || !paymentStatuses.includes(status))) {
        return { kind: "invalid-input", fields: [{ field: "status", reason: "INVALID_VALUE" }] } as const;
    }

    const { rows, allowed } = await listPayments(scope, status as string | null);
    return { kind: "ok", data: rows.map((row) => paymentData(row, allowed)) } as const;
}

export async function getPayment(user: UserProfile, rawPaymentId: unknown) {
    const scope = scopeOf(user);
    if (!scope) return { kind: "forbidden" } as const;

    const paymentId = parseId(rawPaymentId);
    if (paymentId === null) return { kind: "invalid-input", fields: [] } as const;

    const found = await findPayment(scope, paymentId);
    return found ? { kind: "ok", data: paymentData(found.row, found.allowed) } as const : { kind: "payment-not-found" } as const;
}
