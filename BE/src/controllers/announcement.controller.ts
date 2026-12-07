import type { Response } from "express";
import { sendError } from "../middleware/error-handler.ts";
import type { AuthenticatedHandler } from "../middleware/require-auth.ts";
import { archive, create, editDraft, getAnnouncement, getAnnouncements, publish, read } from "../services/announcement.service.ts";

type AnnouncementResult = Awaited<ReturnType<
    typeof archive | typeof create | typeof editDraft | typeof getAnnouncement | typeof getAnnouncements | typeof publish | typeof read
>>;

function sendResult(response: Response, result: AnnouncementResult) {
    switch (result.kind) {
        case "ok":
            response.json({ data: result.data });
            return;
        case "created":
            response.status(201).json({ data: result.data });
            return;
        case "forbidden":
            return sendError(response, 403, "FORBIDDEN", "You cannot perform this announcement operation.");
        case "invalid-input":
            return sendError(response, 400, "INVALID_INPUT", "Announcement details are invalid.", result.fields);
        case "announcement-not-found":
            return sendError(response, 404, "ANNOUNCEMENT_NOT_FOUND", "Announcement was not found.");
        case "not-draft":
            return sendError(response, 409, "ANNOUNCEMENT_NOT_DRAFT", `The announcement is already ${result.status}.`);
        case "already-expired":
            return sendError(response, 409, "ANNOUNCEMENT_EXPIRED", "The expiry time has passed. Edit the draft first.",
                [{ field: "expiresAt", reason: "IN_THE_PAST" }]);
    }
}

export const listAnnouncementsController: AuthenticatedHandler = async (request, response) => {
    sendResult(response, await getAnnouncements(response.locals.user, request.query));
};
export const getAnnouncementController: AuthenticatedHandler = async (request, response) => {
    sendResult(response, await getAnnouncement(response.locals.user, request.params.announcementId));
};
export const createAnnouncementController: AuthenticatedHandler = async (request, response) => {
    sendResult(response, await create(response.locals.user, request.body));
};
export const editAnnouncementController: AuthenticatedHandler = async (request, response) => {
    sendResult(response, await editDraft(response.locals.user, request.params.announcementId, request.body));
};
export const publishAnnouncementController: AuthenticatedHandler = async (request, response) => {
    sendResult(response, await publish(response.locals.user, request.params.announcementId));
};
export const archiveAnnouncementController: AuthenticatedHandler = async (request, response) => {
    sendResult(response, await archive(response.locals.user, request.params.announcementId));
};
export const readAnnouncementController: AuthenticatedHandler = async (request, response) => {
    sendResult(response, await read(response.locals.user, request.params.announcementId));
};
