import type { RequestHandler } from "express";

export const disableCaching: RequestHandler = (_request, response, next) => {
  response.set("Cache-Control", "no-store");
  next();
};
