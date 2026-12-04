import bcrypt from "bcryptjs";
import { Prisma } from "../generated/prisma/client.ts";
import {
    createHomeownerAccount,
    lockHomeownerAccount,
} from "../repositories/account.repository.ts";
import { asObject, parseId, readText } from "../utils/inputs.ts";
import type { UserProfile } from "./auth.service.ts";

type ManagedAccount = Awaited<ReturnType<typeof createHomeownerAccount>>;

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
        !username || username.length > 100 ||
        !displayName ||
        !email || email.length > 254 || !/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email) ||
        typeof password !== "string" || [...password].length < 12 || bcrypt.truncates(password) ||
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
        if (error instanceof Prisma.PrismaClientKnownRequestError && error.code === "P2002") {
            return { kind: "duplicate" } as const;
        }
        throw error;
    }
}

export async function lockAccount(user: UserProfile, rawId: unknown, body: unknown) {
    if (user.role !== "ADMIN") return { kind: "forbidden" } as const;

    const accountId = parseId(rawId);
    const input = asObject(body);
    if (accountId === null || !input || input.status !== "LOCKED" || Object.keys(input).length !== 1) {
        return { kind: "invalid-input" } as const;
    }

    const account = await lockHomeownerAccount(accountId);
    if (!account) return { kind: "not-found" } as const;
    if (account.status !== "LOCKED") return { kind: "status-conflict" } as const;

    return { kind: "ok", data: toAccountData(account) } as const;
}
