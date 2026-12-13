# syntax=docker/dockerfile:1
FROM --platform=$BUILDPLATFORM node:22-alpine AS build
WORKDIR /app
COPY package.json package-lock.json ./
RUN --mount=type=cache,target=/root/.npm npm ci --no-audit --no-fund
COPY . .
ARG VITE_API_URL=""
ARG VITE_GA_TRACKING_ID=""
ARG VITE_HOTJAR_ID=""
RUN npm run build

FROM golang:alpine AS proxy
WORKDIR /build
RUN go mod init omypic.local/proxy \
 && go get github.com/caddyserver/caddy/v2/cmd/caddy@v2.11.9 github.com/klauspost/compress@v1.20.2 golang.org/x/net@v0.65.0 \
      golang.org/x/crypto@v0.61.0 go.opentelemetry.io/otel/sdk@v1.48.0 go.opentelemetry.io/otel/sdk/log@v1.48.0 \
 && CGO_ENABLED=0 go build -trimpath -ldflags="-s -w" -o /caddy github.com/caddyserver/caddy/v2/cmd/caddy

FROM caddy:2-alpine
RUN apk upgrade --no-cache
COPY --from=proxy /caddy /usr/bin/caddy
COPY Caddyfile /etc/caddy/Caddyfile
COPY --from=build /app/dist/ /srv/
EXPOSE 80 443
