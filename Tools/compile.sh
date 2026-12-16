#!/bin/bash
# The optional inline image attachment API is absent from the macOS 26 SDK.
# Keep Vision OCR, video frame extraction and text models in both builds.
set -euo pipefail
sdk="$(xcrun --sdk macosx --show-sdk-version)"
if (( ${sdk%%.*} < 27 )); then
    set -- -D FOLIO_PRE_27_SDK "$@"
fi
exec xcrun --sdk macosx swiftc "$@"
