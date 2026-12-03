import express from "express";
import { createApartmentRouter } from "./routes/apartment.routes.ts";
import { getHealth } from "./controllers/health.controller.ts";
import { handleRequestError } from "./middleware/error-handler.ts";
import { createAuthRouter } from "./routes/auth.routes.ts";
import { createAuthService } from "./services/auth.service.ts";

export function createApp(signingKey: Uint8Array) {
    const app = express();
    const authService = createAuthService(signingKey);

    app.get("/health", getHealth);
    app.use("/api/v1", createAuthRouter(authService));
    app.use("/api/v1", createApartmentRouter(authService));
    app.use(handleRequestError);

    return app;
}
