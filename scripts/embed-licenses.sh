#!/bin/bash
#
# Xcode build phase: writes Acknowledgements.txt into the app's resources:
# Vistara's own license and those of the software linked into it, with the
# pinned versions, taken from the FreeRDP build (scripts/build-freerdp.sh).
# About Vistara shows it (App/Sources/AboutCommands.swift). The app is
# signed after this phase.

set -euo pipefail

LICENSES="$SRCROOT/build/freerdp/prefix/share/vistara-licenses"
DEST="$TARGET_BUILD_DIR/$UNLOCALIZED_RESOURCES_FOLDER_PATH/Acknowledgements.txt"

for name in FreeRDP-LICENSE OpenSSL-LICENSE MD4-MD5-NOTICE; do
  if [[ ! -s "$LICENSES/$name.txt" ]]; then
    echo "error: $LICENSES/$name.txt is missing. Run scripts/build-freerdp.sh first." >&2
    exit 1
  fi
done

read -r freerdp _ <"$SRCROOT/FREERDP_VERSION"
read -r openssl _ <"$SRCROOT/scripts/OPENSSL_VERSION"

# A heading, underlined to its length.
heading() { printf '\n\n%s\n%s\n\n' "$1" "$(printf '%*s' "${#1}" '' | tr ' ' '=')"; }

mkdir -p "$(dirname "$DEST")"
{
  cat <<TEXT
Vistara is free software: you can redistribute it and/or modify it under
the terms of the GNU General Public License as published by the Free
Software Foundation, either version 3 of the License, or (at your option)
any later version. Its source code is at https://github.com/sysmike/vistara.

Vistara includes this software:

- FreeRDP $freerdp, under the Apache License, Version 2.0.
  https://www.freerdp.com
- OpenSSL $openssl, under the Apache License, Version 2.0.
  https://www.openssl.org
- The MD4 and MD5 code by Alexander Peslyak that FreeRDP includes, in the
  public domain, with the terms below.

Their licenses follow.
TEXT
  heading "FreeRDP $freerdp"
  cat "$LICENSES/FreeRDP-LICENSE.txt"
  heading "OpenSSL $openssl"
  cat "$LICENSES/OpenSSL-LICENSE.txt"
  heading "MD4 and MD5"
  cat "$LICENSES/MD4-MD5-NOTICE.txt"
  heading "Vistara"
  cat "$SRCROOT/LICENSE"
} >"$DEST"
