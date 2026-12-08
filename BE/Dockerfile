# syntax=docker/dockerfile:1
FROM node:24.22.0-bookworm-slim

RUN apt-get update \
    && apt-get install -y --no-install-recommends ca-certificates openssl \
    && rm -rf /var/lib/apt/lists/*

WORKDIR /app

COPY package.json package-lock.json ./
RUN npm ci

COPY prisma.config.ts tsconfig.json ./
COPY prisma ./prisma
COPY src ./src
COPY docker-start.mjs ./

# Prisma's config requires a URL even when it only generates the client.
RUN DATABASE_URL=postgresql://blue_moon@db:5432/blue_moon npm run prisma:generate \
    && npm run typecheck

USER node
EXPOSE 3000

CMD ["node", "docker-start.mjs"]
