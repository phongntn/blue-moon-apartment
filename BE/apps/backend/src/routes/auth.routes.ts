import express from "express";
import { createSignInController, getCurrentUser } from "../controllers/auth.controller.ts";
import { disableCaching } from "../middleware/disable-caching.ts";
import { createRequireAuth } from "../middleware/require-auth.ts";
import type { AuthService } from "../services/auth.service.ts";

export function createAuthRouter(authService: AuthService) {
  const router = express.Router();

  router.post(
    "/auth/login",
    disableCaching,
    express.json({ limit: "8kb" }),
    createSignInController(authService),
  );
  router.get("/me", disableCaching, createRequireAuth(authService), getCurrentUser);

  return router;
}
