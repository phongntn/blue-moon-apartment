import { prisma } from "../db.ts";
import { Prisma } from "../generated/prisma/client.ts";

const rateSelect = {
    fee_rate_id: true,
    fee_type_id: true,
    unit: true,
    unit_price: true,
    effective_from: true,
    effective_until: true,
} as const;

export type FeeRateRow = Prisma.fee_rateGetPayload<{ select: typeof rateSelect }>;

export function listFeeTypesWithRates() {
    return prisma.fee_type.findMany({
        select: {
            fee_type_id: true,
            fee_code: true,
            fee_name: true,
            description: true,
            status: true,
            fee_rate: { select: rateSelect, orderBy: { effective_from: "asc" } },
        },
        orderBy: { fee_code: "asc" },
    });
}

/** All rates of the given fee codes, so a caller can resolve many periods with one query. */
export async function listRatesByFeeCode(feeCodes: string[], db: Prisma.TransactionClient = prisma) {
    const rows = await db.fee_rate.findMany({
        where: { fee_type: { fee_code: { in: feeCodes } } },
        select: { ...rateSelect, fee_type: { select: { fee_code: true } } },
    });

    const byCode = new Map<string, FeeRateRow[]>();
    for (const { fee_type, ...rate } of rows) {
        byCode.set(fee_type.fee_code, [...(byCode.get(fee_type.fee_code) ?? []), rate]);
    }
    return byCode;
}

/** A period is the first day of a month; a rate covers it when [from, until) contains that day. */
export function pickRateForPeriod(rates: FeeRateRow[] | undefined, period: Date) {
    return rates?.find((rate) =>
        rate.effective_from <= period && (rate.effective_until === null || rate.effective_until > period),
    ) ?? null;
}

type AddRateInput = {
    feeTypeId: bigint;
    unitPrice: Prisma.Decimal;
    effectiveFrom: Date;
    unit: string | null;
    initialOnly: boolean;
};

function isRatePeriodConstraint(error: unknown) {
    return error instanceof Prisma.PrismaClientKnownRequestError &&
        /["`](?:ex_fee_rate_period|uq_fee_rate_open|fee_rate_fee_type_id_effective_from_key)["`]/.test(error.message);
}

export async function addFeeRate(input: AddRateInput) {
    try {
        return await prisma.$transaction(async (tx) => {
            // Serialize rate changes of one fee type.
            const locked = await tx.$queryRaw<{ fee_type_id: bigint }[]>`
                SELECT fee_type_id FROM blue_moon.fee_type
                WHERE fee_type_id = ${input.feeTypeId} FOR UPDATE
            `;
            if (locked.length === 0) return { kind: "fee-type-not-found" } as const;

            if (input.initialOnly && await tx.fee_rate.findFirst({
                where: { fee_type_id: input.feeTypeId },
                select: { fee_rate_id: true },
            })) {
                return { kind: "rate-already-configured" } as const;
            }

            const open = await tx.fee_rate.findFirst({
                where: { fee_type_id: input.feeTypeId, effective_until: null },
                select: rateSelect,
            });

            if (open && input.effectiveFrom.getTime() === open.effective_from.getTime()) {
                // Re-sending the same change returns the stored rate instead of failing.
                const same = open.unit_price.equals(input.unitPrice) && (input.unit === null || input.unit === open.unit);
                return same ? { kind: "unchanged", rate: open } as const : { kind: "rate-start-conflict" } as const;
            }
            if (open && input.effectiveFrom < open.effective_from) return { kind: "rate-start-conflict" } as const;

            const unit = input.unit ?? open?.unit ?? null;
            if (unit === null) return { kind: "unit-required" } as const;
            if (open && unit !== open.unit) return { kind: "unit-mismatch" } as const;

            // Periods already billed with an issued invoice keep the price they were billed with.
            const issued = await tx.invoice_item.findFirst({
                where: {
                    fee_type_id: input.feeTypeId,
                    invoice: { document_status: "ISSUED", billing_period: { gte: input.effectiveFrom } },
                },
                select: { invoice_item_id: true },
            });
            if (issued) return { kind: "period-invoiced" } as const;

            if (open) {
                await tx.fee_rate.update({
                    where: { fee_rate_id: open.fee_rate_id },
                    data: { effective_until: input.effectiveFrom },
                });
            }

            const rate = await tx.fee_rate.create({
                data: {
                    fee_type_id: input.feeTypeId,
                    unit,
                    unit_price: input.unitPrice,
                    effective_from: input.effectiveFrom,
                },
                select: rateSelect,
            });
            return { kind: "created", rate } as const;
        });
    } catch (error) {
        if (isRatePeriodConstraint(error)) return { kind: "rate-start-conflict" } as const;
        throw error;
    }
}
