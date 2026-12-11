import { sendError } from "../middleware/error-handler.ts";
import type { AuthenticatedHandler } from "../middleware/require-auth.ts";
import type { Response } from "express";
import {
    getApartments,
    getApartmentDetail,
    getApartmentStatusHistory,
    updateApartmentStatus,
} from "../services/apartment.services.ts";
import {
    assignInitialOwner,
    transferApartmentOwner,
} from "../services/ownership.service.ts";

type StatusResult = Awaited<
    ReturnType<typeof updateApartmentStatus | typeof getApartmentStatusHistory>
>;

export const listApartmentsController: AuthenticatedHandler = async (
    _request,
    response,
) => {
    const result = await getApartments(response.locals.user);

    if (result.kind === "forbidden") {
        return sendError(
            response,
            403,
            "FORBIDDEN",
            "You cannot view apartment.",
        );
    }

    response.json({ data: result.data });
};

export const getApartmentDetailController: AuthenticatedHandler = async (
    request,
    response,
) => {
    const result = await getApartmentDetail(
        response.locals.user,
        request.params.id,
    );

    switch (result.kind) {
        case "forbidden":
            return sendError(
                response,
                403,
                "FORBIDDEN",
                "You cannot view apartment.",
            );
        case "invalid-id":
            return sendError(
                response,
                400,
                "INVALID_APARTMENT_ID",
                "Apartment ID is invalid",
            );

        case "not-found":
            return sendError(
                response,
                404,
                "APARTMENT_NOT_FOUND",
                "Apartment was not found",
            );
        case "ok":
            response.json({ data: result.data });
            return;
    }
};

export const assignInitialOwnerController: AuthenticatedHandler = async (
    request,
    response,
) => {
    const result = await assignInitialOwner(
        response.locals.user,
        request.params.id,
        request.body,
    );

    switch (result.kind) {
        case "created":
            response.status(201).json({ data: result.data });
            return;
        case "forbidden":
            return sendError(
                response,
                403,
                "FORBIDDEN",
                "You cannot assign an apartment owner.",
            );
        case "invalid-apartment-id":
            return sendError(
                response,
                400,
                "INVALID_APARTMENT_ID",
                "Apartment ID is invalid",
            );
        case "invalid-input":
            return sendError(
                response,
                400,
                "INVALID_INPUT",
                "Enter a valid homeowner account ID and a reason of 1 to 500 characters.",
            );
        case "apartment-not-found":
            return sendError(
                response,
                404,
                "APARTMENT_NOT_FOUND",
                "Apartment was not found",
            );
        case "already-assigned":
            return sendError(
                response,
                409,
                "APARTMENT_ALREADY_ASSIGNED",
                "The apartment already has an ownership assignment.",
            );
        case "invalid-homeowner":
            return sendError(
                response,
                422,
                "INVALID_HOMEOWNER",
                "Select an active homeowner account.",
            );
    }
};

export const transferApartmentOwnerController: AuthenticatedHandler = async (
    request,
    response,
) => {
    const result = await transferApartmentOwner(
        response.locals.user,
        request.params.id,
        request.body,
    );

    switch (result.kind) {
        case "created":
            response.status(201).json({ data: result.data });
            return;
        case "forbidden":
            return sendError(
                response,
                403,
                "FORBIDDEN",
                "Only admins can transfer ownership.",
            );
        case "invalid-apartment-id":
            return sendError(
                response,
                400,
                "INVALID_APARTMENT_ID",
                "Apartment ID is invalid.",
            );
        case "invalid-input":
            return sendError(
                response,
                400,
                "INVALID_INPUT",
                "Transfer details are invalid.",
            );
        case "apartment-not-found":
            return sendError(
                response,
                404,
                "APARTMENT_NOT_FOUND",
                "Apartment was not found.",
            );
        case "ownership-changed":
            return sendError(
                response,
                409,
                "OWNERSHIP_CHANGED",
                "Reload the apartment and try again.",
            );
        case "same-homeowner":
            return sendError(
                response,
                409,
                "SAME_HOMEOWNER",
                "The selected account already owns this apartment.",
            );
        case "ownership-period-conflict":
            return sendError(
                response,
                409,
                "OWNERSHIP_PERIOD_CONFLICT",
                "The transfer conflicts with an ownership period.",
            );
        case "invalid-homeowner":
            return sendError(
                response,
                422,
                "INVALID_HOMEOWNER",
                "Select an active homeowner account.",
            );
    }
};

function sendStatusResult(response: Response, result: StatusResult) {
    switch (result.kind) {
        case "ok":
            response.json({ data: result.data });
            return;
        case "forbidden":
            return sendError(
                response,
                403,
                "FORBIDDEN",
                "You cannot perform this apartment operation",
            );
        case "invalid-id":
            return sendError(
                response,
                400,
                "INVALID_APARTMENT_ID",
                "Apartment ID is invalid",
            );
        case "invalid-input":
            return sendError(
                response,
                400,
                "INVALID_INPUT",
                "Send exactly one valid status and its expected value.",
            );
        case "not-found":
            return sendError(
                response,
                404,
                "APARTMENT_NOT_FOUND",
                "Apartment was not found",
            );
        case "status-changed":
            return sendError(
                response,
                409,
                "STATUS_CHANGED",
                "Reload the apartment and try again.",
            );
        case "same-status":
            return sendError(
                response,
                409,
                "SAME_STATUS",
                "The apartment already has this status",
            );
    }
    result satisfies never;
}

export const updateApartmentStatusController: AuthenticatedHandler = async (
    request,
    response,
) => {
    sendStatusResult(
        response,
        await updateApartmentStatus(
            response.locals.user,
            request.params.id,
            request.body,
        ),
    );
};

export const getApartmentStatusHistoryController: AuthenticatedHandler = async (
    request,
    response,
) => {
    sendStatusResult(
        response,
        await getApartmentStatusHistory(
            response.locals.user,
            request.params.id,
        ),
    );
};
