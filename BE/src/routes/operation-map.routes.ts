import express from "express";
import { disableCaching } from "../middleware/disable-caching.ts";
import { sendError } from "../middleware/error-handler.ts";
import { createRequireAuth, type AuthenticatedHandler } from "../middleware/require-auth.ts";
import { loadOperationMap, readOperationMapBasements, readOperationMapFloor } from "../repositories/operation-map.repository.ts";
import type { AuthService } from "../services/auth.service.ts";

const getFloorLayout: AuthenticatedHandler = async (request, response) => {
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

const getFloor: AuthenticatedHandler = async (request, response) => {
    if (response.locals.user.role !== "ADMIN") {
        return sendError(response, 403, "FORBIDDEN", "Only admins can view the operation map.");
    }
    const { floor } = request.params;
    if (typeof floor !== "string" || !/^(?:0|B?[1-9][0-9]{0,9})$/.test(floor)) {
        return sendError(response, 400, "INVALID_INPUT", "Invalid floor code.");
    }
    const floorNumber = floor.startsWith("B") ? -Number(floor.slice(1)) : Number(floor);
    if (floorNumber < -2_147_483_648 || floorNumber > 2_147_483_647) {
        return sendError(response, 400, "INVALID_INPUT", "Invalid floor code.");
    }
    response.json({ data: await loadOperationMap(floor, floorNumber) });
};

export function createOperationMapRouter(authService: AuthService) {
    const router = express.Router();
    const requireAuth = createRequireAuth(authService);
    router.get("/operation-map/floors/:floor", disableCaching, requireAuth, getFloor);
    router.get("/operation-map/floors/:floor/layout", disableCaching, requireAuth, getFloorLayout);
    router.get("/operation-map/basements", disableCaching, requireAuth, getBasements);
    return router;
}
