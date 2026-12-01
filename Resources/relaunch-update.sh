#!/bin/bash
# The verified candidate is already on the same filesystem as the installed app.
set -eu
pid=$1
target=$2
stage=$3
original=$(/usr/bin/stat -f '%d:%i' "$target")
while kill -0 "$pid" 2>/dev/null; do
  if (( SECONDS >= 120 )); then
    # The app can cancel termination, e.g. when a document has unsaved changes.
    rm -rf "$stage"
    exit 1
  fi
  sleep 0.2
done
[[ "$(/usr/bin/stat -f '%d:%i' "$target")" == "$original" ]] || exit 1
mv "$target" "$stage/Previous.app"
if ! mv "$stage/Candidate.app" "$target"; then
  mv "$stage/Previous.app" "$target"
  /usr/bin/open "$target"
  exit 1
fi
if ! /usr/bin/open -n "$target"; then
  mv "$target" "$stage/Candidate.app"
  mv "$stage/Previous.app" "$target"
  /usr/bin/open "$target"
  exit 1
fi
rm -rf "$stage"
