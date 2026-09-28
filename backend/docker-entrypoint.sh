#!/bin/sh
set -eu

if [ "${NORA_UPDATE_AUTO_PUBLISH:-true}" = "true" ] &&
    [ -f "${NORA_UPDATE_MANIFEST:-/opt/noramusic/releases/manifest.json}" ]; then
    if [ -z "${UPDATE_SIGNING_PUBLIC_KEY:-}" ]; then
        echo "UPDATE_SIGNING_PUBLIC_KEY is required when bundled updates are enabled" >&2
        exit 1
    fi
    /usr/local/bin/noramusic-maint publish-bundle \
        --manifest "${NORA_UPDATE_MANIFEST:-/opt/noramusic/releases/manifest.json}"
fi

exec "$@"
