import type { Response } from "express";
import { sendError } from "../middleware/error-handler.ts";
import type { AuthenticatedHandler } from "../middleware/require-auth.ts";
import { editReading, getReadings, recordReading } from "../services/utility-reading.service.ts";

type ReadingResult = Awaited<ReturnType<typeof editReading | typeof getReadings | typeof recordReading>>;

function sendResult(response: Response, result: ReadingResult) {
    switch (result.kind) {
        case "ok":
            response.json({ data: result.data });
            return;
        case "created":
            response.status(201).json({ data: result.data });
            return;
        case "forbidden":
            return sendError(response, 403, "FORBIDDEN", "You cannot perform this utility reading operation.");
        case "invalid-input":
            return sendError(response, 400, "INVALID_INPUT", "Utility reading details are invalid.", result.fields);
        case "apartment-not-found":
            return sendError(response, 404, "APARTMENT_NOT_FOUND", "Apartment was not found.");
        case "reading-not-found":
            return sendError(response, 404, "READING_NOT_FOUND", "Utility reading was not found.");
        case "reading-exists":
            return sendError(
                response, 409, "READING_ALREADY_EXISTS",
                `A different reading is already recorded for this period (id ${result.existingId}). Edit it instead.`,
                [{ field: "period", reason: "ALREADY_RECORDED" }],
            );
        case "later-reading-exists":
            return sendError(
                response, 409, "LATER_READING_EXISTS",
                "A later period already has a reading for this utility.",
                [{ field: "period", reason: "LATER_PERIOD_RECORDED" }],
            );
        case "reading-locked":
            return sendError(response, 409, "READING_LOCKED", "The reading is billed on an issued invoice.");
        case "next-reading-locked":
            return sendError(
                response, 409, "NEXT_READING_LOCKED",
                "The next period is billed on an issued invoice, so this current reading cannot change.",
                [{ field: "currentReading", reason: "NEXT_PERIOD_LOCKED" }],
            );
        case "above-next-reading":
            return sendError(
                response, 409, "ABOVE_NEXT_READING",
                "The current reading would exceed the next period's reading.",
                [{ field: "currentReading", reason: "ABOVE_NEXT_READING" }],
            );
    }
}

export const listReadingsController: AuthenticatedHandler = async (request, response) => {
    sendResult(response, await getReadings(response.locals.user, request.params.apartmentId, request.query));
};

export const recordReadingController: AuthenticatedHandler = async (request, response) => {
    sendResult(response, await recordReading(response.locals.user, request.params.apartmentId, request.body));
};

export const editReadingController: AuthenticatedHandler = async (request, response) => {
    sendResult(
        response,
        await editReading(response.locals.user, request.params.apartmentId, request.params.readingId, request.body),
    );
};
