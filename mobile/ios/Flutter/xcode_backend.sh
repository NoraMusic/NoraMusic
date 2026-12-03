#!/bin/sh

# Flutter integration tests leave their temporary entry point in Generated.xcconfig.
case "${FLUTTER_TARGET:-}" in
  /*/flutter_test_listener.*/listener.dart)
    if [ ! -f "$FLUTTER_TARGET" ]; then
      unset FLUTTER_TARGET DART_DEFINES
      printf '%s\n' 'Flutter test entry point was removed. Using lib/main.dart.'
    fi
    ;;
esac

exec /bin/sh "$FLUTTER_ROOT/packages/flutter_tools/bin/xcode_backend.sh" "$@"
