import { Prisma } from "../generated/prisma/client.ts";

const maxDatabaseId = 9_223_372_036_854_775_807n;
const vietnamDayFormatter = new Intl.DateTimeFormat("en-CA", {
    timeZone: "Asia/Ho_Chi_Minh",
    year: "numeric",
    month: "2-digit",
    day: "2-digit",
});

export function asObject(value: unknown): Record<string, unknown> | null {
    if (typeof value !== "object" || value === null || Array.isArray(value)) {
        return null;
    }
    return value as Record<string, unknown>;
}

export function readText(value: unknown, maxLength: number): string | null {
    if (typeof value !== "string") return null;
    const text = value.trim();
    return text.length > 0 && text.length <= maxLength && !text.includes("\0")
        ? text
        : null;
}

export function parseId(value: unknown): bigint | null {
    if (typeof value !== "string" || !/^[1-9]\d{0,18}$/.test(value)) {
        return null;
    }
    const id = BigInt(value);
    return id <= maxDatabaseId ? id : null;
}

export function formatDateOnly(value: Date): string {
    return value.toISOString().slice(0, 10);
}

export function parseDateOnly(value: unknown): Date | null {
    if (
        typeof value !== "string" ||
        !/^\d{4}-\d{2}-\d{2}$/.test(value) ||
        value.startsWith("0000")
    ) {
        return null;
    }
    const date = new Date(`${value}T00:00:00.000Z`);
    return Number.isFinite(date.getTime()) && formatDateOnly(date) === value
        ? date
        : null;
}

export function businessDate(): Date {
    const parts = vietnamDayFormatter.formatToParts(new Date());
    const year = parts.find((part) => part.type === "year")!.value;
    const month = parts.find((part) => part.type === "month")!.value;
    const day = parts.find((part) => part.type === "day")!.value;
    return new Date(`${year}-${month}-${day}T00:00:00.000Z`);
}

/** Reads a billing period written as YYYY-MM and returns its first day (UTC). */
export function parsePeriod(value: unknown): Date | null {
    if (typeof value !== "string" || !/^\d{4}-(0[1-9]|1[0-2])$/.test(value) || value.startsWith("0000")) {
        return null;
    }
    return new Date(`${value}-01T00:00:00.000Z`);
}

export function formatPeriod(value: Date): string {
    return value.toISOString().slice(0, 7);
}

/** A date-only value stores the calendar fields in UTC. Midnight in Vietnam is UTC+07:00. */
export function vietnamMonthStart(dateOnly: Date): Date {
    const first = new Date(dateOnly);
    first.setUTCDate(1);
    first.setUTCHours(-7, 0, 0, 0);
    return first;
}

/** An API-issued pass number preserves the period if an older timestamp shifted. */
export function monthlyPassPeriodStart(passNumber: string, validFrom: Date) {
    const match = /^VT-(\d{4})(\d{2})-\d{6,}$/.exec(passNumber);
    const period = match ? parsePeriod(`${match[1]}-${match[2]}`) : null;
    return period ? vietnamMonthStart(period) : validFrom;
}

/** The billing period that contains today in Asia/Ho_Chi_Minh. */
export function currentPeriod(): Date {
    return parsePeriod(formatDateOnly(businessDate()).slice(0, 7))!;
}

/**
 * Reads a non-negative decimal sent as a JSON number or string, without going
 * through floating point arithmetic. Returns null when it does not fit
 * NUMERIC(integerDigits + scale, scale).
 */
export function parseDecimal(value: unknown, integerDigits: number, scale: number): Prisma.Decimal | null {
    let text: string;
    if (typeof value === "string") text = value.trim();
    else if (typeof value === "number" && Number.isFinite(value)) text = String(value);
    else return null;

    const pattern = new RegExp(`^\\d{1,${integerDigits}}(\\.\\d{1,${scale}})?$`);
    return pattern.test(text) ? new Prisma.Decimal(text) : null;
}
