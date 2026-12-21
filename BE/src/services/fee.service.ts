import { Prisma } from "../generated/prisma/client.ts";
import type { FieldError } from "../middleware/error-handler.ts";
import {
    addFeeRate,
    listFeeTypesWithRates,
    pickRateForPeriod,
} from "../repositories/fee.repository.ts";
import type { FeeRateRow } from "../repositories/fee.repository.ts";
import { asObject, currentPeriod, formatDateOnly, parseDateOnly, parseDecimal, parseId, readText } from "../utils/inputs.ts";
import type { UserProfile } from "./auth.service.ts";

/** NUMERIC(18,4): 14 integer digits and 4 decimal places. */
const unitPriceDigits = { integer: 14, scale: 4 } as const;
const BillingDecimal = Prisma.Decimal.clone({ precision: 40 });

export function rateData(rate: FeeRateRow) {
    return {
        id: rate.fee_rate_id.toString(),
        unit: rate.unit,
        unitPrice: rate.unit_price.toFixed(4),
        effectiveFrom: formatDateOnly(rate.effective_from),
        effectiveUntil: rate.effective_until === null ? null : formatDateOnly(rate.effective_until),
    };
}

/**
 * Amount for one line, in whole VND: quantity x unit price, rounded half up
 * (0.5 goes away from zero). Decimal arithmetic avoids floating point error.
 */
export function calculateAmount(quantity: Prisma.Decimal, unitPrice: Prisma.Decimal) {
    return new Prisma.Decimal(new BillingDecimal(quantity).mul(unitPrice).toDecimalPlaces(0, Prisma.Decimal.ROUND_HALF_UP).toFixed(0));
}

export async function getFeeSchedule(user: UserProfile) {
    if (user.role !== "ADMIN" && user.role !== "HOMEOWNER") return { kind: "forbidden" } as const;

    const period = currentPeriod();
    const feeTypes = await listFeeTypesWithRates();
    const data = feeTypes.map((feeType) => {
        const current = pickRateForPeriod(feeType.fee_rate, period);
        return {
            id: feeType.fee_type_id.toString(),
            code: feeType.fee_code,
            name: feeType.fee_name,
            description: feeType.description,
            status: feeType.status,
            currentRate: current ? rateData(current) : null,
            rates: feeType.fee_rate.map(rateData),
        };
    });
    return { kind: "ok", data } as const;
}

export async function createFeeRate(user: UserProfile, rawFeeTypeId: unknown, body: unknown) {
    if (user.role !== "ADMIN") return { kind: "forbidden" } as const;

    const feeTypeId = parseId(rawFeeTypeId);
    const input = asObject(body);
    if (feeTypeId === null || !input) return { kind: "invalid-input", fields: [] } as const;

    const fields: FieldError[] = [];
    for (const key of Object.keys(input)) {
        if (!["unitPrice", "effectiveFrom", "unit", "initialOnly"].includes(key)) fields.push({ field: key, reason: "UNKNOWN_FIELD" });
    }

    const unitPrice = parseDecimal(input.unitPrice, unitPriceDigits.integer, unitPriceDigits.scale);
    if (input.unitPrice === undefined) fields.push({ field: "unitPrice", reason: "REQUIRED" });
    else if (!unitPrice) fields.push({ field: "unitPrice", reason: "INVALID_FORMAT" });

    const effectiveFrom = parseDateOnly(input.effectiveFrom);
    if (input.effectiveFrom === undefined) fields.push({ field: "effectiveFrom", reason: "REQUIRED" });
    else if (!effectiveFrom) fields.push({ field: "effectiveFrom", reason: "INVALID_FORMAT" });
    else if (effectiveFrom.getUTCDate() !== 1) fields.push({ field: "effectiveFrom", reason: "NOT_FIRST_DAY_OF_MONTH" });

    const unit = input.unit === undefined ? null : readText(input.unit, 50);
    if (input.unit !== undefined && unit === null) fields.push({ field: "unit", reason: "INVALID_FORMAT" });
    if (input.initialOnly !== undefined && typeof input.initialOnly !== "boolean") {
        fields.push({ field: "initialOnly", reason: "INVALID_VALUE" });
    }

    if (fields.length > 0 || !unitPrice || !effectiveFrom) return { kind: "invalid-input", fields } as const;

    const result = await addFeeRate({ feeTypeId, unitPrice, effectiveFrom, unit, initialOnly: input.initialOnly === true });
    switch (result.kind) {
        case "created":
            return { kind: "created", data: rateData(result.rate) } as const;
        case "unchanged":
            return { kind: "ok", data: rateData(result.rate) } as const;
        case "unit-required":
            return { kind: "invalid-input", fields: [{ field: "unit", reason: "REQUIRED_FOR_FIRST_RATE" }] } as const;
        case "unit-mismatch":
            return { kind: "invalid-input", fields: [{ field: "unit", reason: "DIFFERENT_FROM_CURRENT_RATE" }] } as const;
        default:
            return result;
    }
}
