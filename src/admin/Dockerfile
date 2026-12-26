FROM node:26-alpine AS build
WORKDIR /admin
COPY package.json package-lock.json ./
RUN npm ci
COPY angular.json tsconfig.json tsconfig.app.json .postcssrc.json ./
COPY public ./public
COPY src ./src
ARG API_ORIGIN
ARG AUTH_ORIGIN
ARG APPLE_SERVICES_ID
ARG GOOGLE_WEB_CLIENT_ID
ARG TEST_USER_SIGN_IN=false
RUN : "${API_ORIGIN:?}" "${AUTH_ORIGIN:?}" "${APPLE_SERVICES_ID:?}" "${GOOGLE_WEB_CLIENT_ID:?}" \
    && npm run build -- \
        --define "API_ORIGIN='$API_ORIGIN'" \
        --define "AUTH_ORIGIN='$AUTH_ORIGIN'" \
        --define "APPLE_SERVICES_ID='$APPLE_SERVICES_ID'" \
        --define "GOOGLE_WEB_CLIENT_ID='$GOOGLE_WEB_CLIENT_ID'" \
        --define "TEST_USER_SIGN_IN=$TEST_USER_SIGN_IN"

FROM nginx/nginx-unprivileged:1.30-alpine
ARG API_ORIGIN
ARG AUTH_ORIGIN
RUN --mount=type=bind,source=nginx.conf,target=/tmp/nginx.conf \
    : "${API_ORIGIN:?}" "${AUTH_ORIGIN:?}" \
    && envsubst '$API_ORIGIN $AUTH_ORIGIN' < /tmp/nginx.conf > /etc/nginx/conf.d/default.conf
COPY --from=build /admin/dist/admin/browser /usr/share/nginx/admin
EXPOSE 8080
