import { createHash, randomBytes, randomUUID } from "node:crypto";
import bcrypt from "bcryptjs";
import { SignJWT, jwtVerify } from "jose";
import { findAccountForLogin } from "../repositories/account.repository.ts";
import {
  createSession,
  findActiveSessionAccount,
  revokeSessionByToken,
  rotateSession,
} from "../repositories/session.repository.ts";

const issuer = "blue-moon-api";
const audience = "blue-moon-client";
const tokenLifetimeSeconds = 900;
const refreshIdleLifetimeMs = 7 * 24 * 60 * 60 * 1000;
const refreshAbsoluteLifetimeMs = 30 * 24 * 60 * 60 * 1000;
const maxBigInt = 9_223_372_036_854_775_807n;
const fallbackHash = await bcrypt.hash("unused-placeholder-password", 10);

export type UserProfile = {
  id: string;
  username: string;
  displayName: string;
  role: string;
};

type AccountProfile = {
  account_id: bigint;
  username: string;
  display_name: string;
  role: { role_code: string };
};

export type SessionTokens = {
  accessToken: string;
  expiresIn: number;
  refreshToken: string;
  refreshTokenExpiresAt: string;
  user: UserProfile;
};

type SignInResult =
  | { kind: "invalid-input" }
  | { kind: "invalid-credentials" }
  | ({ kind: "authenticated" } & SessionTokens);

type RefreshResult =
  | { kind: "invalid-input" }
  | { kind: "invalid-refresh-token" }
  | ({ kind: "refreshed" } & SessionTokens);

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

function readRefreshToken(input: unknown) {
  if (typeof input !== "object" || input === null) return null;
  const { refreshToken } = input as Record<string, unknown>;
  return typeof refreshToken === "string" && /^[A-Za-z0-9_-]{43}$/.test(refreshToken)
    ? refreshToken
    : null;
}

function newRefreshToken() {
  return randomBytes(32).toString("base64url");
}

function hashRefreshToken(token: string) {
  return createHash("sha256").update(token).digest("hex");
}

function parseClaimId(value: unknown) {
  if (typeof value !== "string" || !/^[1-9]\d{0,18}$/.test(value)) return null;
  const id = BigInt(value);
  return id > maxBigInt ? null : id;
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

    const refreshToken = newRefreshToken();
    const expiresAt = new Date(Date.now() + refreshIdleLifetimeMs);
    const session = await createSession(account.account_id, hashRefreshToken(refreshToken), expiresAt);
    if (!session) return { kind: "invalid-credentials" };

    return {
      kind: "authenticated",
      ...(await issueTokens(account, session.session_id, refreshToken, expiresAt)),
    };
  }

  async function issueTokens(
    account: AccountProfile,
    sessionId: bigint,
    refreshToken: string,
    refreshExpiresAt: Date,
  ): Promise<SessionTokens> {
    const user = toUserProfile(account);
    const accessToken = await new SignJWT({ sid: sessionId.toString() })
      .setProtectedHeader({ alg: "HS256" })
      .setSubject(user.id)
      .setIssuer(issuer)
      .setAudience(audience)
      .setJti(randomUUID())
      .setIssuedAt()
      .setExpirationTime(`${tokenLifetimeSeconds}s`)
      .sign(signingKey);

    return {
      accessToken,
      expiresIn: tokenLifetimeSeconds,
      refreshToken,
      refreshTokenExpiresAt: refreshExpiresAt.toISOString(),
      user,
    };
  }

  async function refresh(input: unknown): Promise<RefreshResult> {
    const presented = readRefreshToken(input);
    if (!presented) return { kind: "invalid-input" };

    const nextToken = newRefreshToken();
    const result = await rotateSession({
      presentedHash: hashRefreshToken(presented),
      nextHash: hashRefreshToken(nextToken),
      now: new Date(),
      idleLifetimeMs: refreshIdleLifetimeMs,
      absoluteLifetimeMs: refreshAbsoluteLifetimeMs,
    });

    if (result.kind !== "rotated") return { kind: "invalid-refresh-token" };

    return {
      kind: "refreshed",
      ...(await issueTokens(result.account, result.sessionId, nextToken, result.expiresAt)),
    };
  }

  async function signOut(input: unknown): Promise<"invalid-input" | "signed-out"> {
    const presented = readRefreshToken(input);
    if (!presented) return "invalid-input";

    await revokeSessionByToken(hashRefreshToken(presented), new Date());
    return "signed-out";
  }

  async function getAuthenticatedUser(token: string): Promise<UserProfile | null> {
    let accountId: bigint | null;
    let sessionId: bigint | null;

    try {
      const { payload } = await jwtVerify(token, signingKey, {
        algorithms: ["HS256"],
        issuer,
        audience,
        requiredClaims: ["sub", "exp", "sid"],
      });

      accountId = parseClaimId(payload.sub);
      sessionId = parseClaimId(payload.sid);
    } catch {
      return null;
    }

    if (accountId === null || sessionId === null) return null;

    const session = await findActiveSessionAccount(sessionId, accountId, new Date());
    return session ? toUserProfile(session.user_account) : null;
  }

  return { signIn, refresh, signOut, getAuthenticatedUser };
}

export type AuthService = ReturnType<typeof createAuthService>;
