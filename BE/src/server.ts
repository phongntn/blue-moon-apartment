import { createApp } from "./app.ts";

const secret = process.env.AUTH_JWT_SECRET;

if (!secret || !/^[0-9a-f]{64}$/i.test(secret)) {
  throw new Error("AUTH_JWT_SECRET must contain 64 hexadecimal characters.");
}

const port = Number(process.env.PORT ?? 3000);
const host = process.env.BIND_HOST ?? "127.0.0.1";

if (!Number.isInteger(port) || port < 1 || port > 65535) {
  throw new Error("PORT must be an integer between 1 and 65535.");
}

const app = createApp(Buffer.from(secret, "hex"));
app.listen(port, host).on("listening", () => {
  console.log(`Backend listening at http://${host}:${port}`);
});
