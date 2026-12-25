FROM node:26-alpine AS build
WORKDIR /admin
COPY package.json package-lock.json ./
RUN npm ci
COPY angular.json tsconfig.json tsconfig.app.json .postcssrc.json ./
COPY public ./public
COPY src ./src
RUN npm run build

FROM nginx/nginx-unprivileged:1.30-alpine
ARG API_ORIGIN
ARG AUTH_ORIGIN
RUN --mount=type=bind,source=nginx.conf,target=/tmp/nginx.conf \
    : "${API_ORIGIN:?}" "${AUTH_ORIGIN:?}" \
    && envsubst '$API_ORIGIN $AUTH_ORIGIN' < /tmp/nginx.conf > /etc/nginx/conf.d/default.conf
COPY --from=build /admin/dist/admin/browser /usr/share/nginx/admin
EXPOSE 8080
