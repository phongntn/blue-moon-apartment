import { prisma } from "../db.ts";
import { Prisma } from "../generated/prisma/client.ts";
import { listRatesByFeeCode } from "./fee.repository.ts";
import type { FeeRateRow } from "./fee.repository.ts";

type Tx = Prisma.TransactionClient;
export type ApartmentScope = { kind: "admin" } | { kind: "homeowner"; accountId: bigint };

const invoiceSelect = {
    invoice_id: true,
    invoice_number: true,
    apartment_id: true,
    billing_period: true,
    issued_at: true,
    due_date: true,
    document_status: true,
    apartment: { select: { apartment_number: true } },
    user_account: { select: { account_id: true, display_name: true } },
    invoice_item: {
        select: {
            invoice_item_id: true,
            description: true,
            quantity: true,
            unit: true,
            unit_price: true,
            line_amount: true,
            utility_reading_id: true,
            fee_type: { select: { fee_code: true, fee_name: true } },
        },
        orderBy: { invoice_item_id: "asc" },
    },
    payment_allocation: {
        select: { allocated_amount: true, payment: { select: { status: true, expires_at: true } } },
    },
} as const;

export type InvoiceRow = Prisma.invoiceGetPayload<{ select: typeof invoiceSelect }>;

/** Everything needed to price one apartment for one period. */
export type BillingInputs = {
    apartment: { apartment_id: bigint; apartment_number: string; area: Prisma.Decimal };
    feeTypes: { fee_type_id: bigint; fee_code: string; fee_name: string }[];
    rates: Map<string, FeeRateRow[]>;
    readings: {
        reading_id: bigint;
        utility_type: string;
        previous_reading: Prisma.Decimal;
        current_reading: Prisma.Decimal;
    }[];
};

export type InvoiceLineDraft = {
    feeTypeId: bigint;
    description: string;
    quantity: Prisma.Decimal;
    unit: string;
    unitPrice: Prisma.Decimal;
    utilityReadingId: bigint | null;
};

async function loadBillingInputs(tx: Tx, apartmentId: bigint, period: Date): Promise<BillingInputs | null> {
    const apartment = await tx.apartment.findUnique({
        where: { apartment_id: apartmentId },
        select: { apartment_id: true, apartment_number: true, area: true },
    });
    if (!apartment) return null;

    const feeTypes = await tx.fee_type.findMany({
        where: { status: "ACTIVE" },
        select: { fee_type_id: true, fee_code: true, fee_name: true },
    });
    const rates = await listRatesByFeeCode(feeTypes.map((fee) => fee.fee_code), tx);
    const readings = await tx.utility_reading.findMany({
        where: { apartment_id: apartmentId, billing_period: period },
        select: { reading_id: true, utility_type: true, previous_reading: true, current_reading: true },
    });
    return { apartment, feeTypes, rates, readings };
}

async function lockApartment(tx: Tx, apartmentId: bigint) {
    const rows = await tx.$queryRaw<{ apartment_id: bigint }[]>`
        SELECT apartment_id FROM blue_moon.apartment
        WHERE apartment_id = ${apartmentId} FOR UPDATE
    `;
    return rows.length > 0;
}

export function previewInputs(apartmentId: bigint, period: Date, invoiceNumber: (apartmentNumber: string) => string) {
    return prisma.$transaction(async (tx) => {
        const inputs = await loadBillingInputs(tx, apartmentId, period);
        if (!inputs) return null;
        const existing = await tx.invoice.findUnique({
            where: { invoice_number: invoiceNumber(inputs.apartment.apartment_number) },
            select: { invoice_id: true },
        });
        return { inputs, existingId: existing?.invoice_id ?? null };
    }, { isolationLevel: Prisma.TransactionIsolationLevel.RepeatableRead });
}

type IssueInput = {
    apartmentId: bigint;
    period: Date;
    dueDate: Date;
    issuedBy: bigint;
    invoiceNumber: (apartmentNumber: string) => string;
    /** Prices the period; returns the lines or the reasons it cannot be billed. */
    build: (inputs: BillingInputs) => { lines: InvoiceLineDraft[]; missing: { feeCode: string; reason: string }[] };
};

function isInvoiceNumberConflict(error: unknown) {
    return error instanceof Prisma.PrismaClientKnownRequestError && error.code === "P2002";
}

export async function issueInvoice(input: IssueInput) {
    const attempt = () => prisma.$transaction(async (tx) => {
        // One issuer per apartment at a time: a double click or two admins
        // issuing the same period wait here, then see the first invoice.
        if (!(await lockApartment(tx, input.apartmentId))) return { kind: "apartment-not-found" } as const;

        const inputs = (await loadBillingInputs(tx, input.apartmentId, input.period))!;
        const number = input.invoiceNumber(inputs.apartment.apartment_number);

        const existing = await tx.invoice.findUnique({ where: { invoice_number: number }, select: invoiceSelect });
        if (existing) return { kind: "exists", invoice: existing } as const;

        const { lines, missing } = input.build(inputs);
        if (missing.length > 0) return { kind: "inputs-missing", missing } as const;
        if (lines.length === 0) return { kind: "nothing-to-bill" } as const;

        const created = await tx.invoice.create({
            data: {
                apartment_id: input.apartmentId,
                issued_by_account_id: input.issuedBy,
                invoice_number: number,
                billing_period: input.period,
                issued_at: new Date(),
                due_date: input.dueDate,
                document_status: "ISSUED",
                invoice_item: {
                    create: lines.map((line) => ({
                        fee_type_id: line.feeTypeId,
                        utility_reading_id: line.utilityReadingId,
                        description: line.description,
                        quantity: line.quantity,
                        unit: line.unit,
                        unit_price: line.unitPrice,
                    })),
                },
            },
            select: invoiceSelect,
        });
        return { kind: "created", invoice: created } as const;
    });

    try {
        return await attempt();
    } catch (error) {
        // The invoice number is unique: if another request won a race we did
        // not see under the lock, read its invoice instead of failing.
        if (!isInvoiceNumberConflict(error)) throw error;
        return attempt();
    }
}

/** Apartments the homeowner may read now. Their invoices include periods before the transfer. */
async function ownedApartmentIds(tx: Tx, accountId: bigint) {
    const now = new Date();
    const rows = await tx.ownership_assignment.findMany({
        where: {
            homeowner_account_id: accountId,
            effective_from: { lte: now },
            OR: [{ effective_until: null }, { effective_until: { gt: now } }],
        },
        select: { apartment_id: true },
    });
    return rows.map((row) => row.apartment_id);
}

type ListFilters = { apartmentId: bigint | null; period: Date | null; status: string | null };

export function listInvoices(scope: ApartmentScope, filters: ListFilters) {
    return prisma.$transaction(async (tx) => {
        const allowed = scope.kind === "homeowner" ? await ownedApartmentIds(tx, scope.accountId) : null;
        const apartmentFilter = allowed === null
            ? (filters.apartmentId === null ? {} : { apartment_id: filters.apartmentId })
            : { apartment_id: { in: filters.apartmentId === null ? allowed : allowed.filter((id) => id === filters.apartmentId) } };

        return tx.invoice.findMany({
            where: {
                ...apartmentFilter,
                ...(filters.period ? { billing_period: filters.period } : {}),
                ...(filters.status ? { document_status: filters.status } : {}),
            },
            orderBy: [{ billing_period: "desc" }, { invoice_id: "desc" }],
            select: invoiceSelect,
        });
    }, { isolationLevel: Prisma.TransactionIsolationLevel.RepeatableRead });
}

export function findInvoice(scope: ApartmentScope, invoiceId: bigint) {
    return prisma.$transaction(async (tx) => {
        const invoice = await tx.invoice.findUnique({ where: { invoice_id: invoiceId }, select: invoiceSelect });
        if (!invoice) return null;
        if (scope.kind === "homeowner") {
            const allowed = await ownedApartmentIds(tx, scope.accountId);
            if (invoice.apartment_id === null || !allowed.includes(invoice.apartment_id)) return null;
        }
        return invoice;
    }, { isolationLevel: Prisma.TransactionIsolationLevel.RepeatableRead });
}
