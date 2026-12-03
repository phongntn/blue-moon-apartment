import bcrypt from "bcryptjs";
import { SignJWT, jwtVerify } from "jose";
import {
  findAccountForLogin,
  findActiveAccountById,
} from "../repositories/account.repository.ts";

const issuer = "blue-moon-api";
const audience = "blue-moon-client";
const tokenLifetimeSeconds = 900;
const fallbackHash = await bcrypt.hash("unused-placeholder-password", 10);

export type UserProfile = {
  id: string;
  username: string;
  displayName: string;
  role: string;
};

type AccountProfile = NonNullable<Awaited<ReturnType<typeof findActiveAccountById>>>;

type SignInResult =
  | { kind: "invalid-input" }
  | { kind: "invalid-credentials" }
  | { kind: "authenticated"; accessToken: string; expiresIn: number; user: UserProfile };

function toUserProfile(account: AccountProfile): UserProfile {
  return {
    id: account.account_id.toString(),
    username: account.username,
    displayName: account.display_name,
    role: account.role.role_code,
  };
}

function readCredentials(input: unknown) {
  if (typeof input !== "object" || input === null) return null;

  const { username, password } = input as Record<string, unknown>;
  const loginName = typeof username === "string" ? username.trim().toLowerCase() : "";

  if (
    loginName.length === 0 || loginName.length > 100 ||
    typeof password !== "string" || password.length === 0 || bcrypt.truncates(password)
  ) {
    return null;
  }

  return { username: loginName, password };
}

export function createAuthService(signingKey: Uint8Array) {
  async function signIn(input: unknown): Promise<SignInResult> {
    const credentials = readCredentials(input);
    if (!credentials) return { kind: "invalid-input" };

    const account = await findAccountForLogin(credentials.username);
    const passwordMatches = await bcrypt.compare(
      credentials.password,
      account?.password_hash ?? fallbackHash,
    );

    if (!account || !passwordMatches || account.status !== "ACTIVE") {
      return { kind: "invalid-credentials" };
    }

    const user = toUserProfile(account);
    const accessToken = await new SignJWT({})
      .setProtectedHeader({ alg: "HS256" })
      .setSubject(user.id)
      .setIssuer(issuer)
      .setAudience(audience)
      .setIssuedAt()
      .setExpirationTime(`${tokenLifetimeSeconds}s`)
      .sign(signingKey);

    return { kind: "authenticated", accessToken, expiresIn: tokenLifetimeSeconds, user };
  }

  async function getAuthenticatedUser(token: string): Promise<UserProfile | null> {
    let accountId: bigint;

    try {
      const { payload } = await jwtVerify(token, signingKey, {
        algorithms: ["HS256"],
        issuer,
        audience,
        requiredClaims: ["sub", "exp"],
      });

      if (!payload.sub || !/^[1-9]\d{0,18}$/.test(payload.sub)) return null;
      accountId = BigInt(payload.sub);
      if (accountId > 9_223_372_036_854_775_807n) return null;
    } catch {
      return null;
    }

    const account = await findActiveAccountById(accountId);
    return account ? toUserProfile(account) : null;
  }

  return { signIn, getAuthenticatedUser };
}

export type AuthService = ReturnType<typeof createAuthService>;
