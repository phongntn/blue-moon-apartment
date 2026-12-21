import type { Response } from "express";
import { sendError } from "../middleware/error-handler.ts";
import type { AuthenticatedHandler } from "../middleware/require-auth.ts";
import {
    editResidentProfile,
    getAvailableResidents,
    getApartmentResidencies,
    recordMoveIn,
    recordMoveOut,
} from "../services/residency.service.ts";

type ResidencyResult = Awaited<ReturnType<
    typeof editResidentProfile | typeof getAvailableResidents | typeof getApartmentResidencies | typeof recordMoveIn | typeof recordMoveOut
>>;

function sendResult(response: Response, result: ResidencyResult) {
    switch (result.kind) {
        case "ok":
            response.json({ data: result.data });
            return;
        case "created":
            response.status(201).json({ data: result.data });
            return;
        case "forbidden":
            return sendError(response, 403, "FORBIDDEN", "You cannot perform this residency operation.");
        case "invalid-input":
            return sendError(response, 400, "INVALID_INPUT", "Residency details are invalid.");
        case "apartment-not-found":
            return sendError(response, 404, "APARTMENT_NOT_FOUND", "Apartment was not found.");
        case "resident-not-found":
            return sendError(response, 404, "RESIDENT_NOT_FOUND", "Resident was not found.");
        case "residency-not-found":
            return sendError(response, 404, "RESIDENCY_NOT_FOUND", "Residency was not found.");
        case "residency-period-conflict":
            return sendError(response, 409, "RESIDENCY_PERIOD_CONFLICT", "The residency dates conflict with another record.");
        case "residency-already-ended":
            return sendError(response, 409, "RESIDENCY_ALREADY_ENDED", "The residency has already ended.");
    }
}

export const listResidenciesController: AuthenticatedHandler = async (request, response) => {
    const result = await getApartmentResidencies(response.locals.user, request.params.apartmentId, request.query.scope);
    sendResult(response, result);
};

export const listAvailableResidentsController: AuthenticatedHandler = async (request, response) => {
    const result = await getAvailableResidents(response.locals.user, request.params.apartmentId, request.query.q);
    sendResult(response, result);
};

export const moveInController: AuthenticatedHandler = async (request, response) => {
    const result = await recordMoveIn(response.locals.user, request.params.apartmentId, request.body);
    sendResult(response, result);
};

export const editResidentController: AuthenticatedHandler = async (request, response) => {
    const result = await editResidentProfile(
        response.locals.user, request.params.apartmentId, request.params.residentId, request.body,
    );
    sendResult(response, result);
};

export const moveOutController: AuthenticatedHandler = async (request, response) => {
    const result = await recordMoveOut(
        response.locals.user, request.params.apartmentId, request.params.residencyId, request.body,
    );
    sendResult(response, result);
};
