FROM --platform=$BUILDPLATFORM golang:1.27-bookworm AS build
ARG TARGETOS
ARG TARGETARCH

WORKDIR /src
COPY . .
WORKDIR /src/backend
RUN go mod download
RUN CGO_ENABLED=0 GOOS=$TARGETOS GOARCH=$TARGETARCH go build -trimpath -ldflags="-s -w" -o /out/noramusic-api ./cmd/api \
    && CGO_ENABLED=0 GOOS=$TARGETOS GOARCH=$TARGETARCH go build -trimpath -ldflags="-s -w" -o /out/noramusic-maint ./cmd/maint
# Release and manual-build workflows generate a signed bundle at the repository
# root before building the image. Keep it in the image so the entrypoint can
# import the manifests into the instance database on first start.
RUN mkdir -p /out/releases \
    && if [ -d /src/.release ]; then cp -a /src/.release/. /out/releases/; fi

FROM alpine:3.22

ARG UPDATE_SIGNING_PUBLIC_KEY

RUN apk add --no-cache ca-certificates \
    && addgroup -S noramusic \
    && adduser -S -G noramusic noramusic

WORKDIR /app
COPY --from=build /out/noramusic-api /usr/local/bin/noramusic-api
COPY --from=build /out/noramusic-maint /usr/local/bin/noramusic-maint
COPY --from=build /out/releases/ /opt/noramusic/releases/
COPY backend/docker-entrypoint.sh /usr/local/bin/noramusic-entrypoint

RUN chmod 0755 /usr/local/bin/noramusic-entrypoint /usr/local/bin/noramusic-api /usr/local/bin/noramusic-maint \
    && mkdir -p /data /opt/noramusic/releases \
    && chown -R noramusic:noramusic /data /opt/noramusic

ENV LISTEN_ADDR=0.0.0.0:8090 \
    DATABASE_PATH=/data/noramusic.db \
    DATA_DIR=/data \
    NORA_UPDATE_AUTO_PUBLISH=false \
    NORA_UPDATE_MANIFEST=/opt/noramusic/releases/manifest.json \
    UPDATE_SIGNING_PUBLIC_KEY=$UPDATE_SIGNING_PUBLIC_KEY

EXPOSE 8090
VOLUME ["/data"]
USER noramusic
ENTRYPOINT ["/usr/local/bin/noramusic-entrypoint"]
CMD ["/usr/local/bin/noramusic-api"]
