#!/usr/bin/env bash
# Age Updater: keeps the age, the Dec 24 birthday greeting and the
# "Last Updated" stamp in README.md current.
#
# Usage: update-readme.sh [README path]
set -euo pipefail

README="${1:-README.md}"

YEAR=$(date +%Y)
MONTH=$(date +%-m)
DAY=$(date +%-d)

AGE=$((YEAR - 2009))
if [ "$MONTH" -le 11 ] || { [ "$MONTH" -eq 12 ] && [ "$DAY" -lt 24 ]; }; then
  AGE=$((AGE - 1))
fi

echo "Age: $AGE"

# typing svg line, e.g. "16+and+shipping"
sed -i -E "s/[0-9]+\+and\+shipping/${AGE}+and+shipping/g" "$README"

# about section line, e.g. "At 16, the sky"
sed -i -E "s/[0-9]+, the sky/${AGE}, the sky/" "$README"

BIRTHDAY_LINE="today%27s+my+birthday+%F0%9F%8E%82;"

if [ "$MONTH" -eq 12 ] && [ "$DAY" -eq 24 ]; then
  # Normalize to exactly one greeting: drop any duplicates, then add one
  sed -i "s|${BIRTHDAY_LINE}||g" "$README"
  sed -i "s|lines=dev|lines=${BIRTHDAY_LINE}dev|" "$README"
else
  # Revert the birthday greeting the day after, and every other day
  sed -i "s|${BIRTHDAY_LINE}||g" "$README"
fi

# ---- Last Updated stamp ----
# Only bump the date when the upper body region (header through about,
# everything above the "Last Updated" block) actually changed.
# The region's hash is stored in a hidden marker in the README so this does not
# depend on git history (survives squash merges, shallow clones).
STAMP_LINE='<sub>Last Updated - '

# Content = all of README above the "Last Updated" line
END=$(grep -n -m1 -F "$STAMP_LINE" "$README" | cut -d: -f1)
if [ -z "$END" ]; then
  echo "::error::Could not find '$STAMP_LINE' line in $README"
  exit 1
fi
CONTENT=$(mktemp)
trap 'rm -f "$CONTENT"' EXIT
head -n $((END - 1)) "$README" | grep -v -F '<!-- content-hash' > "$CONTENT"

NEW_HASH=$(sha256sum "$CONTENT" | cut -d' ' -f1)
OLD_HASH=$(sed -n -E 's|.*<!-- content-hash: ([0-9a-f]+) -->.*|\1|p' "$README" | head -n 1 || true)

# Bump when the region changed, or when there is no usable marker yet
# (a missing or malformed marker would otherwise leave the stamp stale forever)
if [ "$NEW_HASH" != "$OLD_HASH" ]; then
  # Derive day, month and year from one timestamp so they never disagree
  TODAY=$(date -u '+%d %B %y')
  ORD=$(echo "$TODAY" | cut -d' ' -f1 | sed 's/^0//')
  MONTH_NAME=$(echo "$TODAY" | cut -d' ' -f2)
  SHORT_YEAR=$(echo "$TODAY" | cut -d' ' -f3)
  case "$ORD" in
    1|21|31) SUF="st" ;;
    2|22)    SUF="nd" ;;
    3|23)    SUF="rd" ;;
    *)       SUF="th" ;;
  esac
  STAMP="<sub>Last Updated - ${ORD}${SUF}, ${MONTH_NAME} '${SHORT_YEAR}</sub>"
  sed -i "s|${STAMP_LINE}.*</sub>|${STAMP}|" "$README"
  echo "Last Updated -> $STAMP"
fi

# Collapse duplicate markers to exactly one, then write the current hash
if [ "$(grep -c -F '<!-- content-hash' "$README" || true)" -gt 1 ]; then
  awk '/<!-- content-hash/ { if (seen++) next } { print }' "$README" > "${README}.tmp"
  mv "${README}.tmp" "$README"
fi
MARKER="<!-- content-hash: ${NEW_HASH} -->"
if grep -q -F '<!-- content-hash' "$README"; then
  sed -i -E "s|<!-- content-hash[^>]*-->|${MARKER}|" "$README"
else
  sed -i -E "/^${STAMP_LINE}/i ${MARKER}" "$README"
fi
