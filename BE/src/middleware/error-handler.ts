import type { ErrorRequestHandler, Response } from "express";

export type FieldError = { field: string; reason: string };

export function sendError(
  response: Response,
  status: number,
  code: string,
  message: string,
  fields?: readonly FieldError[],
) {
  response.status(status).json({ error: fields?.length ? { code, message, fields } : { code, message } });
}

export const handleRequestError: ErrorRequestHandler = (error, _request, response, next) => {
  if (response.headersSent) return next(error);

  if (error?.type === "entity.parse.failed") {
    return sendError(response, 400, "INVALID_JSON", "The request body must be valid JSON.");
  }

  if (error?.type === "entity.too.large") {
    return sendError(response, 413, "PAYLOAD_TOO_LARGE", "The request body is too large.");
  }

  console.error("Request failed:", error instanceof Error ? error.name : "UnknownError");
  sendError(response, 500, "INTERNAL_ERROR", "The request could not be completed.");
};
