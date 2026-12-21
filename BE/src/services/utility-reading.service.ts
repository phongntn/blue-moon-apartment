import { Prisma } from "../generated/prisma/client.ts";
import type { FieldError } from "../middleware/error-handler.ts";
import { listRatesByFeeCode, pickRateForPeriod } from "../repositories/fee.repository.ts";
import type { FeeRateRow } from "../repositories/fee.repository.ts";
import {
    createReading,
    isLocked,
    listReadings,
    updateReading,
} from "../repositories/utility-reading.repository.ts";
import type { ReadingRow } from "../repositories/utility-reading.repository.ts";
import { asObject, currentPeriod, formatPeriod, parseDecimal, parseId, parsePeriod } from "../utils/inputs.ts";
import type { UserProfile } from "./auth.service.ts";
import { calculateAmount } from "./fee.service.ts";

/** Each utility is billed with the fee type of the same code, in a fixed unit. */
const utilities = {
    ELECTRICITY: { feeCode: "ELECTRICITY", unit: "kWh" },
    WATER: { feeCode: "WATER", unit: "m3" },
} as const;
type UtilityType = keyof typeof utilities;
const utilityTypes = Object.keys(utilities) as UtilityType[];

/** NUMERIC(18,3): 15 integer digits and 3 decimal places. */
const readingDigits = { integer: 15, scale: 3 } as const;
const noteMaxLength = 500;

function isUtilityType(value: unknown): value is UtilityType {
    return typeof value === "string" && utilityTypes.includes(value as UtilityType);
}

function decimalText(value: Prisma.Decimal | null) {
    return value === null ? null : value.toFixed(readingDigits.scale);
}

function readingData(row: ReadingRow, rates: Map<string, FeeRateRow[]>) {
    const utility = utilities[row.utility_type as UtilityType];
    const rate = pickRateForPeriod(rates.get(utility.feeCode), row.billing_period);
    const consumption = row.current_reading.minus(row.previous_reading);

    return {
        id: row.reading_id.toString(),
        apartmentId: row.apartment_id.toString(),
        utilityType: row.utility_type,
        period: formatPeriod(row.billing_period),
        unit: utility.unit,
        previousReading: decimalText(row.previous_reading),
        currentReading: decimalText(row.current_reading),
        consumption: decimalText(consumption),
        note: row.note,
        recordedBy: { id: row.user_account.account_id.toString(), displayName: row.user_account.display_name },
        recordedAt: row.recorded_at.toISOString(),
        locked: isLocked(row),
        charge: rate
            ? {
                feeRateId: rate.fee_rate_id.toString(),
                unitPrice: rate.unit_price.toFixed(4),
                amount: calculateAmount(consumption, rate.unit_price).toFixed(0),
            }
            : null,
    };
}

async function loadRates() {
    return listRatesByFeeCode(utilityTypes.map((type) => utilities[type].feeCode));
}

function unknownFields(input: Record<string, unknown>, allowed: string[]): FieldError[] {
    return Object.keys(input)
        .filter((key) => !allowed.includes(key))
        .map((field) => ({ field, reason: "UNKNOWN_FIELD" }));
}

/** Reads one optional reading value; reports REQUIRED only when `required`. */
function readReading(input: Record<string, unknown>, field: string, required: boolean, fields: FieldError[]) {
    if (input[field] === undefined) {
        if (required) fields.push({ field, reason: "REQUIRED" });
        return undefined;
    }
    const value = parseDecimal(input[field], readingDigits.integer, readingDigits.scale);
    if (!value) fields.push({ field, reason: "INVALID_FORMAT" });
    return value ?? undefined;
}

function readNote(input: Record<string, unknown>, fields: FieldError[]) {
    if (input.note === undefined) return undefined;
    if (input.note === null) return null;
    if (typeof input.note !== "string" || input.note.length > noteMaxLength || input.note.includes("\0")) {
        fields.push({ field: "note", reason: "INVALID_FORMAT" });
        return undefined;
    }
    return input.note.trim() || null;
}

export async function getReadings(user: UserProfile, rawApartmentId: unknown, query: Record<string, unknown>) {
    const scope = user.role === "ADMIN"
        ? { kind: "admin" } as const
        : user.role === "HOMEOWNER" ? { kind: "homeowner", accountId: BigInt(user.id) } as const : null;
    if (!scope) return { kind: "forbidden" } as const;

    const allApartments = rawApartmentId === undefined;
    if (allApartments && scope.kind !== "admin") return { kind: "forbidden" } as const;
    const apartmentId = allApartments ? null : parseId(rawApartmentId);
    const fields: FieldError[] = [];
    if (query.utilityType !== undefined && !isUtilityType(query.utilityType)) {
        fields.push({ field: "utilityType", reason: "INVALID_VALUE" });
    }
    const from = query.from === undefined ? null : parsePeriod(query.from);
    if (query.from !== undefined && !from) fields.push({ field: "from", reason: "INVALID_FORMAT" });
    const to = query.to === undefined ? null : parsePeriod(query.to);
    if (query.to !== undefined && !to) fields.push({ field: "to", reason: "INVALID_FORMAT" });
    if (from && to && from > to) fields.push({ field: "to", reason: "BEFORE_FROM" });

    if ((!allApartments && apartmentId === null) || fields.length > 0) return { kind: "invalid-input", fields } as const;

    const utilityType = isUtilityType(query.utilityType) ? query.utilityType : null;
    const result = await listReadings(apartmentId, scope, { utilityType, from, to });
    if (result.kind !== "ok") return result;

    const rates = await loadRates();
    return { kind: "ok", data: result.rows.map((row) => readingData(row, rates)) } as const;
}

export async function recordReading(user: UserProfile, rawApartmentId: unknown, body: unknown) {
    if (user.role !== "ADMIN") return { kind: "forbidden" } as const;

    const apartmentId = parseId(rawApartmentId);
    const input = asObject(body);
    if (apartmentId === null || !input) return { kind: "invalid-input", fields: [] } as const;

    const fields = unknownFields(input, ["utilityType", "period", "currentReading", "previousReading", "note"]);

    if (input.utilityType === undefined) fields.push({ field: "utilityType", reason: "REQUIRED" });
    else if (!isUtilityType(input.utilityType)) fields.push({ field: "utilityType", reason: "INVALID_VALUE" });

    const period = parsePeriod(input.period);
    if (input.period === undefined) fields.push({ field: "period", reason: "REQUIRED" });
    else if (!period) fields.push({ field: "period", reason: "INVALID_FORMAT" });
    else if (period > currentPeriod()) fields.push({ field: "period", reason: "FUTURE_PERIOD" });

    const currentReading = readReading(input, "currentReading", true, fields);
    const previousReading = readReading(input, "previousReading", false, fields);
    const note = readNote(input, fields);

    if (fields.length > 0 || !isUtilityType(input.utilityType) || !period || !currentReading) {
        return { kind: "invalid-input", fields } as const;
    }

    const result = await createReading({
        apartmentId,
        utilityType: input.utilityType,
        period,
        currentReading,
        previousReading: previousReading ?? null,
        note: note ?? null,
        recordedBy: BigInt(user.id),
    });

    switch (result.kind) {
        case "created":
            return { kind: "created", data: readingData(result.row, await loadRates()) } as const;
        case "exists": {
            // Sending the same reading again is safe: return what is stored.
            const same = result.row.current_reading.equals(currentReading) &&
                (previousReading === undefined || result.row.previous_reading.equals(previousReading));
            return same
                ? { kind: "ok", data: readingData(result.row, await loadRates()) } as const
                : { kind: "reading-exists", existingId: result.row.reading_id.toString() } as const;
        }
        case "previous-required":
            return { kind: "invalid-input", fields: [{ field: "previousReading", reason: "REQUIRED_FOR_FIRST_READING" }] } as const;
        case "note-required":
            return { kind: "invalid-input", fields: [{ field: "note", reason: "REQUIRED_WHEN_PREVIOUS_DIFFERS" }] } as const;
        case "below-previous":
            return { kind: "invalid-input", fields: [{ field: "currentReading", reason: "BELOW_PREVIOUS_READING" }] } as const;
        default:
            return result;
    }
}

export async function editReading(user: UserProfile, rawApartmentId: unknown, rawReadingId: unknown, body: unknown) {
    if (user.role !== "ADMIN") return { kind: "forbidden" } as const;

    const apartmentId = parseId(rawApartmentId);
    const readingId = parseId(rawReadingId);
    const input = asObject(body);
    if (apartmentId === null || readingId === null || !input) return { kind: "invalid-input", fields: [] } as const;

    const fields = unknownFields(input, ["currentReading", "previousReading", "note"]);
    const currentReading = readReading(input, "currentReading", false, fields);
    const previousReading = readReading(input, "previousReading", false, fields);
    const note = readNote(input, fields);
    if (Object.keys(input).length === 0) fields.push({ field: "currentReading", reason: "REQUIRED" });
    if (fields.length > 0) return { kind: "invalid-input", fields } as const;

    const result = await updateReading({
        apartmentId,
        readingId,
        currentReading,
        previousReading,
        note,
        recordedBy: BigInt(user.id),
    });

    switch (result.kind) {
        case "ok":
            return { kind: "ok", data: readingData(result.row, await loadRates()) } as const;
        case "note-required":
            return { kind: "invalid-input", fields: [{ field: "note", reason: "REQUIRED_WHEN_PREVIOUS_DIFFERS" }] } as const;
        case "below-previous":
            return { kind: "invalid-input", fields: [{ field: "currentReading", reason: "BELOW_PREVIOUS_READING" }] } as const;
        default:
            return result;
    }
}
