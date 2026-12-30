# fs-api for Cloud Run. Built by `make deploy-dev` (Cloud Build); see docs/deploy.md.
FROM node:24-slim AS build
WORKDIR /app
COPY package.json package-lock.json ./
RUN npm ci
COPY tsconfig.json tsconfig.build.json ./
COPY src ./src
RUN npm run build

FROM node:24-slim
WORKDIR /app
ENV NODE_ENV=production PORT=8080
COPY package.json package-lock.json ./
RUN npm ci --omit=dev
COPY --from=build /app/dist ./dist
# src/cities.ts and src/projection.ts read ../data/*.json relative to dist/src.
COPY data ./dist/data
USER node
CMD ["node", "dist/src/server.js"]
