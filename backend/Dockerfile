FROM --platform=$BUILDPLATFORM golang:1.27-bookworm AS build
ARG TARGETOS
ARG TARGETARCH

WORKDIR /src/backend
COPY backend/go.mod backend/go.sum ./
RUN go mod download
COPY backend/ ./
RUN CGO_ENABLED=0 GOOS=$TARGETOS GOARCH=$TARGETARCH go build -trimpath -ldflags="-s -w" -o /out/noramusic-api ./cmd/api \
    && CGO_ENABLED=0 GOOS=$TARGETOS GOARCH=$TARGETARCH go build -trimpath -ldflags="-s -w" -o /out/noramusic-maint ./cmd/maint

FROM alpine:3.22

RUN apk add --no-cache ca-certificates \
    && addgroup -S noramusic \
    && adduser -S -G noramusic noramusic

WORKDIR /app
COPY --from=build /out/noramusic-api /usr/local/bin/noramusic-api
COPY --from=build /out/noramusic-maint /usr/local/bin/noramusic-maint
COPY backend/docker-entrypoint.sh /usr/local/bin/noramusic-entrypoint

RUN chmod 0755 /usr/local/bin/noramusic-entrypoint /usr/local/bin/noramusic-api /usr/local/bin/noramusic-maint \
    && mkdir -p /data /opt/noramusic/releases \
    && chown -R noramusic:noramusic /data /opt/noramusic

ENV LISTEN_ADDR=0.0.0.0:8090 \
    DATABASE_PATH=/data/noramusic.db \
    DATA_DIR=/data \
    NORA_UPDATE_AUTO_PUBLISH=true \
    NORA_UPDATE_MANIFEST=/opt/noramusic/releases/manifest.json

EXPOSE 8090
VOLUME ["/data"]
USER noramusic
ENTRYPOINT ["/usr/local/bin/noramusic-entrypoint"]
CMD ["/usr/local/bin/noramusic-api"]
