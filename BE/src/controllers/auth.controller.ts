import type { RequestHandler } from "express";
import type { AuthenticatedHandler } from "../middleware/require-auth.ts";
import { sendError } from "../middleware/error-handler.ts";
import type { AuthService } from "../services/auth.service.ts";

export function createSignInController(authService: AuthService): RequestHandler {
  return async (request, response) => {
    const result = await authService.signIn(request.body);

    if (result.kind === "invalid-input") {
      return sendError(response, 400, "INVALID_INPUT", "Enter a valid username and password.");
    }

    if (result.kind === "invalid-credentials") {
      return sendError(
        response,
        401,
        "INVALID_CREDENTIALS",
        "Unable to sign in. Check your credentials or contact building management.",
      );
    }

    const { kind: _kind, ...data } = result;
    response.json({ data });
  };
}

export function createRefreshController(authService: AuthService): RequestHandler {
  return async (request, response) => {
    const result = await authService.refresh(request.body);

    if (result.kind === "invalid-input") {
      return sendError(response, 400, "INVALID_INPUT", "A valid refresh token is required.");
    }

    if (result.kind === "invalid-refresh-token") {
      return sendError(
        response,
        401,
        "INVALID_REFRESH_TOKEN",
        "The session has expired or was signed out. Sign in again.",
      );
    }

    const { kind: _kind, ...data } = result;
    response.json({ data });
  };
}

export function createSignOutController(authService: AuthService): RequestHandler {
  return async (request, response) => {
    const result = await authService.signOut(request.body);

    if (result === "invalid-input") {
      return sendError(response, 400, "INVALID_INPUT", "A valid refresh token is required.");
    }

    response.status(204).end();
  };
}

export const getCurrentUser: AuthenticatedHandler = (_request, response) => {
  response.json({ data: response.locals.user });
};
