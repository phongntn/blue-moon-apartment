import { prisma } from "../db.ts";
import { Prisma } from "../generated/prisma/client.ts";
import type { ApartmentScope } from "./invoice.repository.ts";
import { lockApartmentsForOwnership, ownedApartmentIds } from "./ownership.repository.ts";

type Tx = Prisma.TransactionClient;

const paymentSelect = {
    payment_id: true,
    payment_reference: true,
    amount: true,
    payment_method: true,
    status: true,
    initiated_at: true,
    confirmed_at: true,
    expires_at: true,
    provider_reference: true,
    failure_reason: true,
    initiated_by_account_id: true,
    user_account: { select: { account_id: true, display_name: true } },
    resolved_by: { select: { account_id: true, display_name: true } },
    payment_allocation: {
        select: {
            invoice_id: true,
            allocated_amount: true,
            invoice: {
                select: {
                    invoice_number: true,
                    apartment_id: true,
                    billing_period: true,
                    apartment: { select: { apartment_number: true } },
                },
            },
        },
        orderBy: { invoice_id: "asc" },
    },
} as const;

export type PaymentRow = Prisma.paymentGetPayload<{ select: typeof paymentSelect }>;

/** A pending payment holds its amounts until it succeeds, fails, is cancelled or expires. */
export function isActiveHold(payment: { status: string; expires_at: Date | null }, now: Date) {
    return payment.status === "PENDING" && (payment.expires_at === null || payment.expires_at > now);
}

function canSeeAllocation(allowed: bigint[], apartmentId: bigint | null) {
    return apartmentId !== null && allowed.includes(apartmentId);
}

function paymentApartmentIds(payment: PaymentRow) {
    return payment.payment_allocation.flatMap(({ invoice }) => invoice.apartment_id === null ? [] : [invoice.apartment_id]);
}

/** Locks invoices in id order so concurrent payments wait for each other instead of deadlocking. */
async function lockInvoices(tx: Tx, invoiceIds: bigint[]) {
    const sorted = [...invoiceIds].sort((a, b) => (a < b ? -1 : a > b ? 1 : 0));
    for (const id of sorted) {
        await tx.$queryRaw`SELECT invoice_id FROM blue_moon.invoice WHERE invoice_id = ${id} FOR UPDATE`;
    }
}

/** Amounts per invoice: billed total, confirmed payments and amounts held by pending payments. */
async function invoiceBalances(tx: Tx, invoiceIds: bigint[], now: Date) {
    const invoices = await tx.invoice.findMany({
        where: { invoice_id: { in: invoiceIds } },
        select: {
            invoice_id: true,
            apartment_id: true,
            document_status: true,
            invoice_item: { select: { line_amount: true } },
            payment_allocation: {
                select: { allocated_amount: true, payment: { select: { status: true, expires_at: true } } },
            },
        },
    });
    return new Map(invoices.map((invoice) => {
        const zero = new Prisma.Decimal(0);
        const total = invoice.invoice_item.reduce((sum, item) => sum.plus(item.line_amount ?? 0), zero);
        const paid = invoice.payment_allocation
            .filter((a) => a.payment.status === "SUCCEEDED")
            .reduce((sum, a) => sum.plus(a.allocated_amount), zero);
        const held = invoice.payment_allocation
            .filter((a) => isActiveHold(a.payment, now))
            .reduce((sum, a) => sum.plus(a.allocated_amount), zero);
        return [invoice.invoice_id, { ...invoice, total, paid, held, payable: total.minus(paid).minus(held) }];
    }));
}

type AllocationInput = { invoiceId: bigint; amount: Prisma.Decimal };
type CreateInput = {
    reference: string;
    method: string;
    allocations: AllocationInput[];
    initiatedBy: bigint;
    scope: ApartmentScope;
    holdMs: number;
};

export type AllocationProblem = { index: number; reason: string };

function isUniqueConflict(error: unknown, target: string) {
    return error instanceof Prisma.PrismaClientKnownRequestError && error.code === "P2002" &&
        JSON.stringify(error.meta ?? {}).includes(target);
}

async function existingPayment(tx: Tx, input: CreateInput, payment: PaymentRow) {
    const same = payment.initiated_by_account_id === input.initiatedBy &&
        payment.payment_method === input.method &&
        payment.payment_allocation.length === input.allocations.length &&
        input.allocations.every(({ invoiceId, amount }) => payment.payment_allocation.some(
            (stored) => stored.invoice_id === invoiceId && stored.allocated_amount.equals(amount),
        ));
    if (!same) return { kind: "reference-used" } as const;

    let allowed = null;
    if (input.scope.kind === "homeowner") {
        const apartmentIds = paymentApartmentIds(payment);
        await lockApartmentsForOwnership(tx, apartmentIds);
        const owned = await ownedApartmentIds(tx, input.scope.accountId);
        if (!apartmentIds.some((id) => owned.includes(id))) return { kind: "payment-not-found" } as const;
        allowed = owned;
    }
    return { kind: "ok", payment, allowed } as const;
}

export async function createPayment(input: CreateInput) {
    const attempt = () => prisma.$transaction(async (tx) => {
        const findByReference = () => tx.payment.findUnique({
            where: { payment_reference: input.reference },
            select: paymentSelect,
        });
        const existing = await findByReference();
        if (existing) return existingPayment(tx, input, existing);

        const ids = input.allocations.map((a) => a.invoiceId);
        // Take apartment locks before invoice locks, as when issuing invoices.
        if (input.scope.kind === "homeowner") {
            const invoiceApartments = await tx.invoice.findMany({
                where: { invoice_id: { in: ids }, apartment_id: { not: null } },
                select: { apartment_id: true },
            });
            await lockApartmentsForOwnership(tx, invoiceApartments.flatMap(({ apartment_id }) => apartment_id === null ? [] : [apartment_id]));
        }
        await lockInvoices(tx, ids);
        const concurrentPayment = await findByReference();
        if (concurrentPayment) return existingPayment(tx, input, concurrentPayment);

        const now = new Date();
        const balances = await invoiceBalances(tx, ids, now);
        const allowed = input.scope.kind === "homeowner" ? await ownedApartmentIds(tx, input.scope.accountId, now) : null;

        const problems: AllocationProblem[] = [];
        input.allocations.forEach((allocation, index) => {
            const invoice = balances.get(allocation.invoiceId);
            if (!invoice || (allowed !== null && !canSeeAllocation(allowed, invoice.apartment_id))) {
                problems.push({ index, reason: "INVOICE_NOT_FOUND" });
            } else if (invoice.document_status !== "ISSUED") {
                problems.push({ index, reason: "INVOICE_NOT_PAYABLE" });
            } else if (allocation.amount.greaterThan(invoice.payable)) {
                problems.push({ index, reason: "EXCEEDS_PAYABLE" });
            }
        });
        if (problems.length > 0) return { kind: "allocation-problems", problems } as const;

        const payment = await tx.payment.create({
            data: {
                payment_reference: input.reference,
                payment_method: input.method,
                amount: input.allocations.reduce((sum, a) => sum.plus(a.amount), new Prisma.Decimal(0)),
                status: "PENDING",
                initiated_at: now,
                expires_at: new Date(now.getTime() + input.holdMs),
                initiated_by_account_id: input.initiatedBy,
                payment_allocation: {
                    create: input.allocations.map((a) => ({ invoice_id: a.invoiceId, allocated_amount: a.amount })),
                },
            },
            select: paymentSelect,
        });
        return { kind: "created", payment, allowed } as const;
    }, { isolationLevel: Prisma.TransactionIsolationLevel.ReadCommitted });

    try {
        return await attempt();
    } catch (error) {
        // Two requests with the same reference: the loser reads the winner's payment.
        if (!isUniqueConflict(error, "payment_reference")) throw error;
        return attempt();
    }
}

async function lockPayment(tx: Tx, paymentId: bigint) {
    const rows = await tx.$queryRaw<{ payment_id: bigint }[]>`
        SELECT payment_id FROM blue_moon.payment WHERE payment_id = ${paymentId} FOR UPDATE
    `;
    if (rows.length === 0) return null;
    return tx.payment.findUnique({ where: { payment_id: paymentId }, select: paymentSelect });
}

/** Records that a pending payment ran out of time; its hold is already released. */
async function markExpired(tx: Tx, payment: PaymentRow) {
    await tx.payment.update({
        where: { payment_id: payment.payment_id },
        data: { status: "EXPIRED", failure_reason: "Hết thời gian giữ trước khi được xác nhận." },
    });
    return { kind: "expired" } as const;
}

export async function confirmPayment(paymentId: bigint, providerReference: string, adminId: bigint) {
    try {
        return await prisma.$transaction(async (tx) => {
            const payment = await lockPayment(tx, paymentId);
            if (!payment) return { kind: "payment-not-found" } as const;

            if (payment.status === "SUCCEEDED") {
                // The same confirmation sent again changes nothing.
                return payment.provider_reference === providerReference
                    ? { kind: "ok", payment } as const
                    : { kind: "already-confirmed" } as const;
            }
            if (payment.status !== "PENDING") return { kind: "not-pending", status: payment.status } as const;

            // Defensive re-check: confirmed amounts never exceed an invoice's total.
            const ids = payment.payment_allocation.map((a) => a.invoice_id);
            await lockInvoices(tx, ids);
            const now = new Date();
            if (!isActiveHold(payment, now)) return markExpired(tx, payment);
            const balances = await invoiceBalances(tx, ids, now);
            if (payment.payment_allocation.some((a) => balances.get(a.invoice_id)?.document_status !== "ISSUED")) {
                return { kind: "invoice-not-payable" } as const;
            }
            const overpays = payment.payment_allocation.some((a) => {
                const invoice = balances.get(a.invoice_id)!;
                return invoice.paid.plus(a.allocated_amount).greaterThan(invoice.total);
            });
            if (overpays) return { kind: "exceeds-outstanding" } as const;

            const updated = await tx.payment.update({
                where: { payment_id: paymentId },
                data: {
                    status: "SUCCEEDED",
                    confirmed_at: now,
                    provider_reference: providerReference,
                    resolved_by_account_id: adminId,
                },
                select: paymentSelect,
            });
            return { kind: "ok", payment: updated } as const;
        });
    } catch (error) {
        if (isUniqueConflict(error, "provider_reference")) return { kind: "provider-reference-used" } as const;
        throw error;
    }
}

type CloseInput = {
    paymentId: bigint;
    status: "FAILED" | "CANCELLED";
    reason: string | null;
    actor: bigint;
    /** Homeowners may only cancel payments they started. */
    onlyInitiator: boolean;
};

export function closePayment(input: CloseInput) {
    return prisma.$transaction(async (tx) => {
        const payment = await lockPayment(tx, input.paymentId);
        if (!payment) return { kind: "payment-not-found" } as const;
        let allowed = null;
        if (input.onlyInitiator) {
            if (payment.initiated_by_account_id !== input.actor || payment.payment_allocation.length === 0) {
                return { kind: "payment-not-found" } as const;
            }
            await lockApartmentsForOwnership(tx, paymentApartmentIds(payment));
            const owned = await ownedApartmentIds(tx, input.actor);
            if (!payment.payment_allocation.every(({ invoice }) => canSeeAllocation(owned, invoice.apartment_id))) {
                return { kind: "payment-not-found" } as const;
            }
            allowed = owned;
        }

        if (payment.status === input.status) return { kind: "ok", payment, allowed } as const;
        if (payment.status !== "PENDING") return { kind: "not-pending", status: payment.status } as const;

        const now = new Date();
        if (!isActiveHold(payment, now)) return markExpired(tx, payment);

        const updated = await tx.payment.update({
            where: { payment_id: input.paymentId },
            data: {
                status: input.status,
                failure_reason: input.reason,
                resolved_by_account_id: input.actor,
            },
            select: paymentSelect,
        });
        return { kind: "ok", payment: updated, allowed } as const;
    }, { isolationLevel: Prisma.TransactionIsolationLevel.ReadCommitted });
}

export function listPayments(scope: ApartmentScope, status: string | null) {
    return prisma.$transaction(async (tx) => {
        const now = new Date();
        const allowed = scope.kind === "homeowner" ? await ownedApartmentIds(tx, scope.accountId, now) : null;
        let statusFilter: Prisma.paymentWhereInput = status ? { status } : {};
        if (status === "PENDING") {
            statusFilter = { status, OR: [{ expires_at: null }, { expires_at: { gt: now } }] };
        } else if (status === "EXPIRED") {
            statusFilter = { OR: [{ status }, { status: "PENDING", expires_at: { lte: now } }] };
        }
        const rows = await tx.payment.findMany({
            where: {
                ...statusFilter,
                ...(allowed ? { payment_allocation: { some: { invoice: { apartment_id: { in: allowed } } } } } : {}),
            },
            orderBy: { payment_id: "desc" },
            select: paymentSelect,
        });
        return { rows, allowed, now };
    }, { isolationLevel: Prisma.TransactionIsolationLevel.RepeatableRead });
}

export function findPayment(scope: ApartmentScope, paymentId: bigint) {
    return prisma.$transaction(async (tx) => {
        const row = await tx.payment.findUnique({ where: { payment_id: paymentId }, select: paymentSelect });
        if (!row) return null;
        const allowed = scope.kind === "homeowner" ? await ownedApartmentIds(tx, scope.accountId) : null;
        if (allowed && !row.payment_allocation.some((a) => canSeeAllocation(allowed, a.invoice.apartment_id))) {
            return null;
        }
        return { row, allowed };
    }, { isolationLevel: Prisma.TransactionIsolationLevel.RepeatableRead });
}
