import type { Response } from "express";
import { sendError } from "../middleware/error-handler.ts";
import type { AuthenticatedHandler } from "../middleware/require-auth.ts";
import { addFacility, getFacilities, getFacility, updateStatus } from "../services/facility.service.ts";

type FacilityResult = Awaited<ReturnType<typeof addFacility | typeof getFacilities | typeof getFacility | typeof updateStatus>>;

function sendResult(response: Response, result: FacilityResult) {
    switch (result.kind) {
        case "ok":
            response.json({ data: result.data });
            return;
        case "created":
            response.status(201).json({ data: result.data });
            return;
        case "forbidden":
            return sendError(response, 403, "FORBIDDEN", "You cannot perform this facility operation.");
        case "invalid-input":
            return sendError(response, 400, "INVALID_INPUT", "Facility details are invalid.", result.fields);
        case "facility-not-found":
            return sendError(response, 404, "FACILITY_NOT_FOUND", "Facility was not found.");
        case "code-used":
            return sendError(response, 409, "FACILITY_CODE_USED", "Another facility already uses this code.",
                [{ field: "code", reason: "ALREADY_USED" }]);
        case "status-changed":
            return sendError(response, 409, "STATUS_CHANGED", `The facility is now ${result.current}. Reload before updating.`);
        case "same-status":
            return sendError(response, 409, "SAME_STATUS", "The facility already has this status.",
                [{ field: "status", reason: "UNCHANGED" }]);
    }
}

export const listFacilitiesController: AuthenticatedHandler = async (request, response) => {
    sendResult(response, await getFacilities(response.locals.user, request.query));
};
export const getFacilityController: AuthenticatedHandler = async (request, response) => {
    sendResult(response, await getFacility(response.locals.user, request.params.facilityId));
};
export const createFacilityController: AuthenticatedHandler = async (request, response) => {
    sendResult(response, await addFacility(response.locals.user, request.body));
};
export const updateFacilityStatusController: AuthenticatedHandler = async (request, response) => {
    sendResult(response, await updateStatus(response.locals.user, request.params.facilityId, request.body));
};
