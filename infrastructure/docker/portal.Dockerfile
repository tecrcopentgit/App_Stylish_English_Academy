FROM node:22-alpine AS build
WORKDIR /app
COPY admin_portal/package*.json ./
RUN npm ci
COPY admin_portal/ .
RUN npm run build

FROM nginx:alpine
COPY infrastructure/docker/nginx.conf /etc/nginx/conf.d/default.conf
COPY --from=build /app/dist /usr/share/nginx/html
