FROM node:26-alpine AS build
WORKDIR /website
ENV ASTRO_TELEMETRY_DISABLED=1
COPY package.json package-lock.json ./
RUN npm ci --omit=dev
COPY astro.config.mjs tsconfig.json ./
COPY src ./src
ARG APPLE_APP_ID
ARG ANDROID_APPLICATION_ID
ARG ANDROID_CERTIFICATE_FINGERPRINTS
RUN npm run build

FROM nginx/nginx-unprivileged:1.30-alpine
COPY nginx.conf /etc/nginx/conf.d/default.conf
COPY --from=build /website/dist /usr/share/nginx/website
EXPOSE 8080
