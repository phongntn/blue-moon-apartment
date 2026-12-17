import express from "express";
import { disableCaching } from "../middleware/disable-caching.ts";
import { sendError } from "../middleware/error-handler.ts";
import { createRequireAuth } from "../middleware/require-auth.ts";
import type { AuthenticatedHandler } from "../middleware/require-auth.ts";
import { readOperationMapBasements, readOperationMapFloor } from "../repositories/operation-map.repository.ts";
import type { AuthService } from "../services/auth.service.ts";

const getFloor: AuthenticatedHandler = async (request, response) => {
    if (response.locals.user.role !== "ADMIN") {
        return sendError(response, 403, "FORBIDDEN", "Chỉ ban quản lý được xem bản đồ vận hành.");
    }
    const floor = request.params.floor;
    if (typeof floor !== "string" || !/^(?:[6-9]|1[0-9]|2[0-5])$/.test(floor)) {
        return sendError(response, 400, "INVALID_FLOOR", "Vui lòng chọn tầng từ 6 đến 25.");
    }
    response.json({ data: await readOperationMapFloor(Number(floor)) });
};

const getBasements: AuthenticatedHandler = async (_request, response) => {
    if (response.locals.user.role !== "ADMIN") {
        return sendError(response, 403, "FORBIDDEN", "Chỉ ban quản lý được xem bản đồ vận hành.");
    }
    response.json({ data: await readOperationMapBasements() });
};

export function createOperationMapRouter(authService: AuthService) {
    const router = express.Router();
    router.get("/operation-map/floors/:floor", disableCaching, createRequireAuth(authService), getFloor);
    router.get("/operation-map/basements", disableCaching, createRequireAuth(authService), getBasements);
    return router;
}
