import type { RequestHandler } from "express";
import { prisma } from "../db.ts";

export const getHealth: RequestHandler = async (_request, response) => {
  try {
    await prisma.user_account.findFirst({ select: { account_id: true } });
    response.status(200).json({ status: "ok", database: "connected" });
  } catch (error) {
    console.error(
      "PostgreSQL health check failed:",
      error instanceof Error ? error.name : "UnknownError",
    );
    response.status(503).json({ status: "unavailable", database: "disconnected" });
  }
};
