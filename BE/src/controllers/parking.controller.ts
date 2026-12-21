import type { Response } from "express";
import { sendError } from "../middleware/error-handler.ts";
import type { AuthenticatedHandler } from "../middleware/require-auth.ts";
import { createPass, ensureVehicleDetails, enter, exit, getAreas, getAreaSpaces, getRegistrations, getSessions, register, review } from "../services/parking.service.ts";

type ParkingResult = Awaited<ReturnType<
    typeof createPass | typeof ensureVehicleDetails | typeof enter | typeof exit | typeof getAreas | typeof getAreaSpaces | typeof getRegistrations | typeof getSessions | typeof register | typeof review
>>;

function sendResult(response: Response, result: ParkingResult) {
    switch (result.kind) {
        case "ok":
            response.json({ data: result.data });
            return;
        case "created":
            response.status(201).json({ data: result.data });
            return;
        case "forbidden":
            return sendError(response, 403, "FORBIDDEN", "You cannot perform this parking operation.");
        case "invalid-input":
            return sendError(response, 400, "INVALID_INPUT", "Parking details are invalid.", result.fields);
        case "apartment-not-owned":
            return sendError(response, 403, "APARTMENT_NOT_OWNED", "You can only register a vehicle for an apartment you own now.",
                [{ field: "apartmentId", reason: "NOT_OWNED" }]);
        case "vehicle-type-mismatch":
            return sendError(response, 409, "VEHICLE_TYPE_MISMATCH", "This plate is already recorded with another vehicle type.",
                [{ field: "vehicleType", reason: "MISMATCH" }]);
        case "car-only":
            return sendError(response, 409, "CAR_ONLY", "Parking passes are available for cars only.");
        case "registration-exists":
            return sendError(response, 409, "REGISTRATION_EXISTS", "This vehicle already has a pending or approved registration.",
                [{ field: "licensePlate", reason: "ALREADY_REGISTERED" }]);
        case "registration-not-found":
            return sendError(response, 404, "REGISTRATION_NOT_FOUND", "Parking registration was not found.");
        case "not-pending":
            return sendError(response, 409, "REGISTRATION_NOT_PENDING", `The registration is already ${result.status}.`);
        case "not-approved":
            return sendError(response, 409, "REGISTRATION_NOT_APPROVED", `A pass needs an approved registration; it is ${result.status}.`);
        case "area-not-found":
            return sendError(response, 409, "AREA_NOT_FOUND", "Parking area was not found.", [{ field: "areaId", reason: "NOT_FOUND" }]);
        case "map-area-not-found":
            return sendError(response, 404, "AREA_NOT_FOUND", "Parking area was not found.");
        case "area-closed":
            return sendError(response, 409, "AREA_CLOSED", "The parking area is not open.");
        case "vehicle-type-required":
            return sendError(response, 400, "INVALID_INPUT", "A new vehicle needs its type.", [{ field: "vehicleType", reason: "REQUIRED" }]);
        case "wrong-area":
            return sendError(response, 409, "WRONG_AREA", "This area does not take this type of vehicle.");
        case "already-inside":
            return sendError(response, 409, "VEHICLE_ALREADY_INSIDE",
                `The vehicle has not left yet${result.sessionId ? ` (session ${result.sessionId})` : ""}.`);
        case "area-full":
            return sendError(response, 409, "AREA_FULL", "The parking area is full.");
        case "space-unavailable":
            return sendError(response, 409, "SPACE_UNAVAILABLE", "The space does not exist, is out of service or is taken.",
                [{ field: "spaceCode", reason: "UNAVAILABLE" }]);
        case "session-not-found":
            return sendError(response, 404, "SESSION_NOT_FOUND", "Parking session was not found.");
    }
}

export const registerVehicleController: AuthenticatedHandler = async (request, response) => {
    sendResult(response, await register(response.locals.user, request.body));
};
export const ensureVehicleDetailsController: AuthenticatedHandler = async (request, response) => {
    sendResult(response, await ensureVehicleDetails(response.locals.user, request.body));
};
export const listRegistrationsController: AuthenticatedHandler = async (request, response) => {
    sendResult(response, await getRegistrations(response.locals.user, request.query));
};
export const reviewRegistrationController: AuthenticatedHandler = async (request, response) => {
    sendResult(response, await review(response.locals.user, request.params.registrationId, request.body));
};
export const createPassController: AuthenticatedHandler = async (request, response) => {
    sendResult(response, await createPass(response.locals.user, request.params.registrationId, request.body));
};
export const listAreasController: AuthenticatedHandler = async (_request, response) => {
    sendResult(response, await getAreas(response.locals.user));
};
export const listAreaSpacesController: AuthenticatedHandler = async (request, response) => {
    sendResult(response, await getAreaSpaces(response.locals.user, request.params.areaId));
};
export const checkInController: AuthenticatedHandler = async (request, response) => {
    sendResult(response, await enter(response.locals.user, request.body));
};
export const checkOutController: AuthenticatedHandler = async (request, response) => {
    sendResult(response, await exit(response.locals.user, request.params.sessionId));
};
export const listSessionsController: AuthenticatedHandler = async (request, response) => {
    sendResult(response, await getSessions(response.locals.user, request.query));
};
