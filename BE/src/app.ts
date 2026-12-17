import express from "express";
import { createAccountRouter } from "./routes/account.routes.ts";
import { createAlertRouter } from "./routes/alert.routes.ts";
import { createAnnouncementRouter } from "./routes/announcement.routes.ts";
import { createApartmentRouter } from "./routes/apartment.routes.ts";
import { getHealth } from "./controllers/health.controller.ts";
import { handleRequestError } from "./middleware/error-handler.ts";
import { createAuthRouter } from "./routes/auth.routes.ts";
import { createFacilityRouter } from "./routes/facility.routes.ts";
import { createFeeRouter } from "./routes/fee.routes.ts";
import { createInvoiceRouter } from "./routes/invoice.routes.ts";
import { createPaymentRouter } from "./routes/payment.routes.ts"; 
import { createOperationMapRouter } from "./routes/operation-map.routes.ts";
import { createParkingRouter } from "./routes/parking.routes.ts";
import { createResidencyRouter } from "./routes/residency.routes.ts";
import { createServiceRequestRouter } from "./routes/service-request.routes.ts";
import { createUtilityReadingRouter } from "./routes/utility-reading.routes.ts";
import { createAuthService } from "./services/auth.service.ts";

export function createApp(signingKey: Uint8Array) {
    const app = express();
    const authService = createAuthService(signingKey);

    app.get("/health", getHealth);
    app.use("/api/v1", createAuthRouter(authService));
    app.use("/api/v1", createAccountRouter(authService));
    app.use("/api/v1", createApartmentRouter(authService));
    app.use("/api/v1", createResidencyRouter(authService));
    app.use("/api/v1", createFeeRouter(authService));
    app.use("/api/v1", createUtilityReadingRouter(authService));
    app.use("/api/v1", createInvoiceRouter(authService));
    app.use("/api/v1", createPaymentRouter(authService));
    app.use("/api/v1", createServiceRequestRouter(authService));
    app.use("/api/v1", createAnnouncementRouter(authService));
    app.use("/api/v1", createFacilityRouter(authService));
    app.use("/api/v1", createParkingRouter(authService));
    app.use("/api/v1", createOperationMapRouter(authService));
    app.use("/api/v1", createAlertRouter(authService));
    app.use(handleRequestError);

    return app;
}
