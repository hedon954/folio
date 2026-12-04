#!/bin/bash
# The verified candidate is already on the same filesystem as the installed app.
set -euo pipefail
pid=$1
target=$2
stage=$3
original=$(/usr/bin/stat -f '%d:%i' "$target")

echo "waiting for ${pid}"
deadline=$((SECONDS + 120))
while kill -0 "$pid" 2>/dev/null; do
  if (( SECONDS >= deadline )); then
    # The app can cancel termination, e.g. when a document has unsaved changes.
    echo "timed out waiting for ${pid}"
    rm -rf "$stage"
    exit 1
  fi
  if (( SECONDS >= 90 )); then
    echo "killing ${pid}"
    kill -KILL "$pid" 2>/dev/null || true
  elif (( SECONDS >= 60 )); then
    echo "terminating ${pid}"
    kill -TERM "$pid" 2>/dev/null || true
  fi
  sleep 0.2
done
sleep 0.4

if [[ "$(/usr/bin/stat -f '%d:%i' "$target")" != "$original" ]]; then
  echo "target changed before swap: ${target}"
  rm -rf "$stage"
  exit 1
fi
mv "$target" "$stage/Previous.app"
if ! mv "$stage/Candidate.app" "$target"; then
  mv "$stage/Previous.app" "$target"
  /usr/bin/open "$target"
  exit 1
fi
/usr/bin/xattr -dr com.apple.quarantine "$target" 2>/dev/null || true
echo "relaunching ${target}"
if ! /usr/bin/open "$target"; then
  mv "$target" "$stage/Candidate.app"
  mv "$stage/Previous.app" "$target"
  /usr/bin/open "$target"
  exit 1
fi
rm -rf "$stage"
