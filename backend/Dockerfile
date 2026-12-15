# Build context: repository root (see render.yaml, docker-compose.yml and infrastructure/k8s).
FROM node:22-alpine AS build
WORKDIR /app
COPY backend/package*.json ./
RUN npm ci
COPY backend/prisma ./prisma
RUN npx prisma generate
COPY backend/tsconfig.json backend/tsconfig.seed.json ./
COPY backend/src ./src
# The app, plus the demo-data seed compiled to plain JS so the runtime image needs no tsx.
RUN npm run build && npx tsc -p tsconfig.seed.json && npm prune --omit=dev

FROM node:22-alpine
WORKDIR /app
ENV NODE_ENV=production
COPY --from=build /app/node_modules ./node_modules
COPY --from=build /app/dist ./dist
COPY --from=build /app/dist-seed ./dist-seed
COPY --from=build /app/prisma ./prisma
COPY backend/package.json backend/openapi.json ./
COPY backend/docker-entrypoint.sh ./docker-entrypoint.sh
RUN addgroup -S app && adduser -S app -G app && mkdir -p storage && chown app storage
USER app
EXPOSE 3000
CMD ["sh", "./docker-entrypoint.sh"]
