import type { Request, RequestHandler } from "express";
import type { AuthService, UserProfile } from "../services/auth.service.ts";
import { sendError } from "./error-handler.ts";

export type AuthenticatedHandler = RequestHandler<
  Request["params"],
  unknown,
  unknown,
  Request["query"],
  { user: UserProfile }
>;

export function createRequireAuth(authService: AuthService): AuthenticatedHandler {
  return async (request, response, next) => {
    const token = request.get("Authorization")?.match(/^Bearer\s+(\S+)$/i)?.[1];
    const user = token ? await authService.getAuthenticatedUser(token) : null;

    if (!user) {
      response.set("WWW-Authenticate", "Bearer");
      return sendError(response, 401, "UNAUTHORIZED", "A valid access token is required.");
    }

    response.locals.user = user;
    next();
  };
}
