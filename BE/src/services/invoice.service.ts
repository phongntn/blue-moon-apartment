import { Prisma } from "../generated/prisma/client.ts";
import type { FieldError } from "../middleware/error-handler.ts";
import { pickRateForPeriod } from "../repositories/fee.repository.ts";
import { isActiveHold } from "../repositories/payment.repository.ts";
import {
    findInvoice,
    issueInvoice,
    listInvoices,
    previewInputs,
} from "../repositories/invoice.repository.ts";
import type { ApartmentScope, BillingInputs, InvoiceLineDraft, InvoiceRow } from "../repositories/invoice.repository.ts";
import {
    asObject,
    businessDate,
    currentPeriod,
    formatDateOnly,
    formatPeriod,
    parseDateOnly,
    parseId,
    parsePeriod,
} from "../utils/inputs.ts";
import type { UserProfile } from "./auth.service.ts";
import { calculateAmount } from "./fee.service.ts";

const invoiceStatuses = ["ISSUED", "CANCELLED", "DRAFT"];
const monthlyPassFee = "PARKING_MONTHLY";

/** Fees calculated from floor area or utility readings. */
const billedFees = [
    { feeCode: "MANAGEMENT", basis: "area" },
    { feeCode: "ELECTRICITY", basis: "reading" },
    { feeCode: "WATER", basis: "reading" },
] as const;

/** One regular invoice per apartment and period, so the number identifies it. */
export function invoiceNumberFor(period: Date) {
    const yyyymm = formatPeriod(period).replace("-", "");
    return (apartmentNumber: string) => `HD-${yyyymm}-${apartmentNumber}`;
}

function monthLabel(period: Date) {
    const [year, month] = formatPeriod(period).split("-");
    return `${month}/${year}`;
}

/** Prices area, readings and monthly passes using the rates in effect on the 1st. */
export function buildInvoiceLines(inputs: BillingInputs, period: Date) {
    const lines: InvoiceLineDraft[] = [];
    const missing: { feeCode: string; reason: string }[] = [];

    for (const fee of billedFees) {
        const feeType = inputs.feeTypes.find((type) => type.fee_code === fee.feeCode);
        if (!feeType) continue;

        const rate = pickRateForPeriod(inputs.rates.get(fee.feeCode), period);
        if (!rate) {
            missing.push({ feeCode: fee.feeCode, reason: "RATE_MISSING" });
            continue;
        }

        if (fee.basis === "area") {
            lines.push({
                feeTypeId: feeType.fee_type_id,
                description: `${feeType.fee_name} tháng ${monthLabel(period)} (${inputs.apartment.area.toFixed(2)} ${rate.unit})`,
                quantity: inputs.apartment.area,
                unit: rate.unit,
                unitPrice: rate.unit_price,
                utilityReadingId: null,
            });
            continue;
        }

        const reading = inputs.readings.find((row) => row.utility_type === fee.feeCode);
        if (!reading) {
            missing.push({ feeCode: fee.feeCode, reason: "READING_MISSING" });
            continue;
        }
        lines.push({
            feeTypeId: feeType.fee_type_id,
            description: `${feeType.fee_name} tháng ${monthLabel(period)}: chỉ số ${reading.previous_reading.toFixed(3)} → ${reading.current_reading.toFixed(3)}`,
            quantity: reading.current_reading.minus(reading.previous_reading),
            unit: rate.unit,
            unitPrice: rate.unit_price,
            utilityReadingId: reading.reading_id,
        });
    }
    if (inputs.monthlyPasses.length > 0) {
        const feeType = inputs.feeTypes.find((type) => type.fee_code === monthlyPassFee);
        const rate = pickRateForPeriod(inputs.rates.get(monthlyPassFee), period);
        if (!feeType || !rate) {
            missing.push({ feeCode: monthlyPassFee, reason: "RATE_MISSING" });
        } else {
            for (const pass of inputs.monthlyPasses) {
                lines.push({
                    feeTypeId: feeType.fee_type_id,
                    description: `${feeType.fee_name} ${monthLabel(period)} (${pass.pass_number})`,
                    quantity: new Prisma.Decimal(1),
                    unit: rate.unit,
                    unitPrice: rate.unit_price,
                    utilityReadingId: null,
                    monthlyPassId: pass.monthly_pass_id,
                });
            }
        }
    }
    for (const line of lines) {
        // invoice_item.line_amount is NUMERIC(24,2), rounded to whole VND.
        if (lineAmount(line.quantity, line.unitPrice).gte("10000000000000000000000")) {
            const feeCode = inputs.feeTypes.find((type) => type.fee_type_id === line.feeTypeId)!.fee_code;
            if (!missing.some((item) => item.feeCode === feeCode && item.reason === "AMOUNT_TOO_LARGE")) {
                missing.push({ feeCode, reason: "AMOUNT_TOO_LARGE" });
            }
        }
    }
    return { lines, missing };
}

function lineAmount(quantity: Prisma.Decimal, unitPrice: Prisma.Decimal) {
    return calculateAmount(quantity, unitPrice);
}

function money(value: Prisma.Decimal) {
    return value.toFixed(0);
}

function paymentStatus(status: string, total: Prisma.Decimal, paid: Prisma.Decimal) {
    if (status !== "ISSUED") return "NOT_PAYABLE";
    if (paid.greaterThan(total)) return "OVERPAID";
    if (paid.equals(total)) return "PAID";
    if (paid.greaterThan(0)) return "PARTIALLY_PAID";
    return "UNPAID";
}

function invoiceSummary(row: InvoiceRow) {
    const total = row.invoice_item.reduce(
        (sum, item) => sum.plus(item.line_amount ?? lineAmount(item.quantity, item.unit_price)),
        new Prisma.Decimal(0),
    );
    const paid = row.payment_allocation
        .filter((allocation) => allocation.payment.status === "SUCCEEDED")
        .reduce((sum, allocation) => sum.plus(allocation.allocated_amount), new Prisma.Decimal(0));
    const outstanding = row.document_status === "ISSUED" ? total.minus(paid) : new Prisma.Decimal(0);
    // Pending payments do not reduce the debt; they only reserve part of it.
    const now = new Date();
    const held = row.payment_allocation
        .filter((allocation) => isActiveHold(allocation.payment, now))
        .reduce((sum, allocation) => sum.plus(allocation.allocated_amount), new Prisma.Decimal(0));

    return {
        id: row.invoice_id.toString(),
        invoiceNumber: row.invoice_number,
        apartmentId: row.apartment_id?.toString() ?? null,
        apartmentNumber: row.apartment?.apartment_number ?? null,
        period: formatPeriod(row.billing_period),
        status: row.document_status,
        issuedAt: row.issued_at?.toISOString() ?? null,
        issuedBy: row.user_account
            ? { id: row.user_account.account_id.toString(), displayName: row.user_account.display_name }
            : null,
        dueDate: formatDateOnly(row.due_date),
        totalAmount: money(total),
        paidAmount: money(paid),
        outstandingAmount: money(outstanding),
        pendingAmount: money(held),
        payableAmount: money(Prisma.Decimal.max(outstanding.minus(held), 0)),
        paymentStatus: paymentStatus(row.document_status, total, paid),
    };
}

function storedLineData(item: InvoiceRow["invoice_item"][number]) {
    return {
        feeCode: item.fee_type.fee_code,
        description: item.description,
        quantity: item.quantity.toFixed(3),
        unit: item.unit,
        unitPrice: item.unit_price.toFixed(4),
        amount: money(item.line_amount ?? lineAmount(item.quantity, item.unit_price)),
        utilityReadingId: item.utility_reading_id?.toString() ?? null,
    };
}

function invoiceDetail(row: InvoiceRow) {
    return {
        ...invoiceSummary(row),
        lines: row.invoice_item.map((item) => ({
            id: item.invoice_item_id.toString(),
            feeName: item.fee_type.fee_name,
            ...storedLineData(item),
        })),
    };
}

function scopeOf(user: UserProfile): ApartmentScope | null {
    if (user.role === "ADMIN") return { kind: "admin" };
    if (user.role === "HOMEOWNER") return { kind: "homeowner", accountId: BigInt(user.id) };
    return null;
}

function readPeriodField(value: unknown, fields: FieldError[]) {
    if (value === undefined) {
        fields.push({ field: "period", reason: "REQUIRED" });
        return null;
    }
    const period = parsePeriod(value);
    if (!period) fields.push({ field: "period", reason: "INVALID_FORMAT" });
    else if (period > currentPeriod()) fields.push({ field: "period", reason: "FUTURE_PERIOD" });
    return period;
}

export async function previewInvoice(user: UserProfile, rawApartmentId: unknown, query: Record<string, unknown>) {
    if (user.role !== "ADMIN") return { kind: "forbidden" } as const;

    const apartmentId = parseId(rawApartmentId);
    const fields: FieldError[] = [];
    const period = readPeriodField(query.period, fields);
    if (apartmentId === null || !period || fields.length > 0) return { kind: "invalid-input", fields } as const;

    const numberFor = invoiceNumberFor(period);
    const loaded = await previewInputs(apartmentId, period, numberFor);
    if (!loaded) return { kind: "apartment-not-found" } as const;

    const { lines, missing } = loaded.existing ? { lines: [], missing: [] } : buildInvoiceLines(loaded.inputs, period);
    const items = loaded.existing ? loaded.existing.invoice_item.map(storedLineData) : lines.map((line) => ({
        feeCode: loaded.inputs.feeTypes.find((type) => type.fee_type_id === line.feeTypeId)!.fee_code,
        description: line.description,
        quantity: line.quantity.toFixed(3),
        unit: line.unit,
        unitPrice: line.unitPrice.toFixed(4),
        amount: money(lineAmount(line.quantity, line.unitPrice)),
        utilityReadingId: line.utilityReadingId?.toString() ?? null,
    }));
    const total = items.reduce((sum, item) => sum.plus(item.amount), new Prisma.Decimal(0));

    return {
        kind: "ok",
        data: {
            apartmentId: apartmentId.toString(),
            apartmentNumber: loaded.inputs.apartment.apartment_number,
            period: formatPeriod(period),
            invoiceNumber: numberFor(loaded.inputs.apartment.apartment_number),
            issuedInvoiceId: loaded.existing?.invoice_id.toString() ?? null,
            issuable: loaded.existing === null && missing.length === 0 && lines.length > 0,
            missing,
            lines: items,
            totalAmount: money(total),
        },
    } as const;
}

/** Default due date: the 15th of the month after the period, or 15 days from today if that has passed. */
function defaultDueDate(period: Date) {
    const due = new Date(Date.UTC(period.getUTCFullYear(), period.getUTCMonth() + 1, 15));
    const today = businessDate();
    return due >= today ? due : new Date(today.getTime() + 15 * 24 * 60 * 60 * 1000);
}

export async function publishInvoice(user: UserProfile, rawApartmentId: unknown, body: unknown) {
    if (user.role !== "ADMIN") return { kind: "forbidden" } as const;

    const apartmentId = parseId(rawApartmentId);
    const input = asObject(body);
    if (apartmentId === null || !input) return { kind: "invalid-input", fields: [] } as const;

    const fields: FieldError[] = Object.keys(input)
        .filter((key) => key !== "period" && key !== "dueDate")
        .map((field) => ({ field, reason: "UNKNOWN_FIELD" }));
    const period = readPeriodField(input.period, fields);

    let dueDate: Date | null = null;
    if (input.dueDate !== undefined) {
        dueDate = parseDateOnly(input.dueDate);
        if (!dueDate) fields.push({ field: "dueDate", reason: "INVALID_FORMAT" });
        else if (dueDate < businessDate()) fields.push({ field: "dueDate", reason: "BEFORE_TODAY" });
    }
    if (!period || fields.length > 0) return { kind: "invalid-input", fields } as const;

    const result = await issueInvoice({
        apartmentId,
        period,
        dueDate: dueDate ?? defaultDueDate(period),
        issuedBy: BigInt(user.id),
        invoiceNumber: invoiceNumberFor(period),
        build: (inputs) => buildInvoiceLines(inputs, period),
    });

    switch (result.kind) {
        case "created":
            return { kind: "created", data: invoiceDetail(result.invoice) } as const;
        case "exists": {
            // Issuing again returns the invoice already issued for the period.
            const sameDueDate = dueDate === null || dueDate.getTime() === result.invoice.due_date.getTime();
            return result.invoice.document_status === "ISSUED" && sameDueDate
                ? { kind: "ok", data: invoiceDetail(result.invoice) } as const
                : { kind: "invoice-exists", existingId: result.invoice.invoice_id.toString() } as const;
        }
        case "inputs-missing":
            return {
                kind: "inputs-missing",
                fields: result.missing.map((item) => ({ field: item.feeCode, reason: item.reason })),
            } as const;
        default:
            return result;
    }
}

export async function getInvoices(user: UserProfile, query: Record<string, unknown>) {
    const scope = scopeOf(user);
    if (!scope) return { kind: "forbidden" } as const;

    const fields: FieldError[] = [];
    const apartmentId = query.apartmentId === undefined ? null : parseId(query.apartmentId);
    if (query.apartmentId !== undefined && apartmentId === null) fields.push({ field: "apartmentId", reason: "INVALID_FORMAT" });
    const period = query.period === undefined ? null : parsePeriod(query.period);
    if (query.period !== undefined && !period) fields.push({ field: "period", reason: "INVALID_FORMAT" });
    const status = query.status === undefined ? null : query.status;
    if (status !== null && (typeof status !== "string" || !invoiceStatuses.includes(status))) {
        fields.push({ field: "status", reason: "INVALID_VALUE" });
    }
    if (fields.length > 0) return { kind: "invalid-input", fields } as const;

    const rows = await listInvoices(scope, { apartmentId, period, status: status as string | null });
    return { kind: "ok", data: rows.map(invoiceSummary) } as const;
}

export async function getInvoice(user: UserProfile, rawInvoiceId: unknown) {
    const scope = scopeOf(user);
    if (!scope) return { kind: "forbidden" } as const;

    const invoiceId = parseId(rawInvoiceId);
    if (invoiceId === null) return { kind: "invalid-input", fields: [] } as const;

    const row = await findInvoice(scope, invoiceId);
    return row ? { kind: "ok", data: invoiceDetail(row) } as const : { kind: "invoice-not-found" } as const;
}
