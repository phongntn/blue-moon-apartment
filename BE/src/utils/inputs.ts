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
