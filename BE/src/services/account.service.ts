import bcrypt from "bcryptjs";
import { Prisma } from "../generated/prisma/client.ts";
import {
    createHomeownerAccount,
    setHomeownerStatus,
    findAccounts,
} from "../repositories/account.repository.ts";
import { asObject, parseId, readText } from "../utils/inputs.ts";
import type { UserProfile } from "./auth.service.ts";

type ManagedAccount = Awaited<ReturnType<typeof createHomeownerAccount>>;

const accountRoles = new Set(["ADMIN", "HOMEOWNER", "TECHNICIAN", "GUARD"]);

const accountStatuses = new Set(["ACTIVE", "LOCKED", "INACTIVE"]);

function toAccountData(account: ManagedAccount) {
    return {
        id: account.account_id.toString(),
        username: account.username,
        displayName: account.display_name,
        role: account.role.role_code,
        status: account.status,
    };
}

export async function createAccount(user: UserProfile, body: unknown) {
    if (user.role !== "ADMIN") return { kind: "forbidden" } as const;

    const input = asObject(body);
    if (!input) return { kind: "invalid-input" } as const;

    const username = readText(input.username, 100)?.toLowerCase();
    const displayName = readText(input.displayName, 150);
    const email = readText(input.email, 254)?.toLowerCase();
    const password = input.password;
    const phoneNumber = readText(input.phoneNumber, 30);

    if (
        !username ||
        username.length > 100 ||
        !displayName ||
        !email ||
        email.length > 254 ||
        !/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email) ||
        typeof password !== "string" ||
        [...password].length < 12 ||
        bcrypt.truncates(password) ||
        (input.phoneNumber !== undefined && phoneNumber === null)
    ) {
        return { kind: "invalid-input" } as const;
    }

    const passwordHash = await bcrypt.hash(password, 10);

    try {
        const account = await createHomeownerAccount({
            username,
            displayName,
            email,
            phoneNumber,
            passwordHash,
        });
        return { kind: "created", data: toAccountData(account) } as const;
    } catch (error) {
        if (
            error instanceof Prisma.PrismaClientKnownRequestError &&
            error.code === "P2002"
        ) {
            return { kind: "duplicate" } as const;
        }
        throw error;
    }
}

export async function updateAccountStatus(
    user: UserProfile,
    rawId: unknown,
    body: unknown,
) {
    if (user.role !== "ADMIN") return { kind: "forbidden" } as const;

    const accountId = parseId(rawId);
    const input = asObject(body);
    if (
        accountId === null ||
        !input ||
        (input.status !== "LOCKED" && input.status !== "ACTIVE") ||
        Object.keys(input).length !== 1
    ) {
        return { kind: "invalid-input" } as const;
    }

    const account = await setHomeownerStatus(accountId, input.status);
    if (!account) return { kind: "not-found" } as const;
    if (account.status !== input.status)
        return { kind: "status-conflict" } as const;

    return { kind: "ok", data: toAccountData(account) } as const;
}

function isOptionalCode(
    value: unknown,
    allowed: ReadonlySet<string>,
): value is string | undefined {
    return (
        value === undefined || (typeof value === "string" && allowed.has(value))
    );
}

function readPositiveInteger(value: unknown, fallback: number) {
    if (value === undefined) return fallback;
    if (typeof value !== "string" || !/^[1-9]\d*$/.test(value)) return null;

    const parsed = Number(value);
    return Number.isSafeInteger(parsed) ? parsed : null;
}

export async function listAccounts(
    user: UserProfile,
    query: Record<string, unknown>,
) {
    if (user.role !== "ADMIN") return { kind: "forbidden" } as const;

    const { role, status, q } = query;
    const page = readPositiveInteger(query.page, 1);
    const pageSize = readPositiveInteger(query.pageSize, 20);

    if (
        !isOptionalCode(role, accountRoles) ||
        !isOptionalCode(status, accountStatuses) ||
        (q !== undefined && typeof q !== "string") ||
        page === null ||
        pageSize === null ||
        pageSize > 100
    ) {
        return { kind: "invalid-input" } as const;
    }

    const search = typeof q === "string" ? q.trim() : "";
    const skip = (page - 1) * pageSize;
    if ([...search].length > 100 || search.includes("\0") || skip > 2_147_483_647) {
        return { kind: "invalid-input" } as const;
    }

    const [accounts, total] = await findAccounts({
        role,
        status,
        q: search,
        skip,
        take: pageSize,
    });

    return {
        kind: "ok",
        data: accounts.map(toAccountData),
        meta: { page, pageSize, total },
    } as const;
}
