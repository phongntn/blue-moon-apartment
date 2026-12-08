import type { Response } from "express";
import { sendError } from "../middleware/error-handler.ts";
import type { AuthenticatedHandler } from "../middleware/require-auth.ts";
import {
    getCategories,
    getRequest,
    getRequests,
    reply,
    submitRequest,
    updateStatus,
} from "../services/service-request.service.ts";

type RequestResult = Awaited<ReturnType<
    typeof getCategories | typeof getRequest | typeof getRequests | typeof reply | typeof submitRequest | typeof updateStatus
>>;

function sendResult(response: Response, result: RequestResult) {
    switch (result.kind) {
        case "ok":
            response.json({ data: result.data });
            return;
        case "created":
            response.status(201).json({ data: result.data });
            return;
        case "forbidden":
            return sendError(response, 403, "FORBIDDEN", "You cannot perform this feedback operation.");
        case "invalid-input":
            return sendError(response, 400, "INVALID_INPUT", "Feedback details are invalid.", result.fields);
        case "request-not-found":
            return sendError(response, 404, "REQUEST_NOT_FOUND", "Feedback request was not found.");
        case "category-not-found":
            return sendError(response, 409, "CATEGORY_NOT_FOUND", "The category does not exist or is no longer used.",
                [{ field: "categoryId", reason: "NOT_FOUND" }]);
        case "apartment-not-owned":
            return sendError(response, 403, "APARTMENT_NOT_OWNED", "You can only send feedback for an apartment you own now.",
                [{ field: "apartmentId", reason: "NOT_OWNED" }]);
        case "status-changed":
            return sendError(response, 409, "STATUS_CHANGED", `Someone already moved this request to ${result.current}. Reload and try again.`);
        case "transition-not-allowed":
            return sendError(response, 409, "TRANSITION_NOT_ALLOWED", `This request cannot move from ${result.current} to the requested status.`);
        case "request-closed":
            return sendError(response, 409, "REQUEST_CLOSED", `The request is already ${result.current}.`);
    }
}

export const listCategoriesController: AuthenticatedHandler = async (_request, response) => {
    sendResult(response, await getCategories(response.locals.user));
};
export const submitRequestController: AuthenticatedHandler = async (request, response) => {
    sendResult(response, await submitRequest(response.locals.user, request.body));
};
export const listRequestsController: AuthenticatedHandler = async (request, response) => {
    sendResult(response, await getRequests(response.locals.user, request.query));
};
export const getRequestController: AuthenticatedHandler = async (request, response) => {
    sendResult(response, await getRequest(response.locals.user, request.params.requestId));
};
export const updateStatusController: AuthenticatedHandler = async (request, response) => {
    sendResult(response, await updateStatus(response.locals.user, request.params.requestId, request.body));
};
export const replyController: AuthenticatedHandler = async (request, response) => {
    sendResult(response, await reply(response.locals.user, request.params.requestId, request.body));
};
