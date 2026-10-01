#!/bin/sh
set -eu

if [ "${NORA_UPDATE_AUTO_PUBLISH:-true}" = "true" ] &&
    [ -f "${NORA_UPDATE_MANIFEST:-/opt/noramusic/releases/manifest.json}" ]; then
    # The public update endpoints read this manifest directly. Importing it
    # into SQLite remains an optional compatibility path for the admin page,
    # and must never prevent the API from starting.
    if [ -n "${UPDATE_SIGNING_PUBLIC_KEY:-}" ]; then
        /usr/local/bin/noramusic-maint publish-bundle \
            --manifest "${NORA_UPDATE_MANIFEST:-/opt/noramusic/releases/manifest.json}" ||
            echo "warning: could not import bundled updates into SQLite; filesystem updates remain available" >&2
    fi
fi

exec "$@"
