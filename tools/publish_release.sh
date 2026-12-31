#!/bin/bash
# INGENIUM  |  Copyright (c) 2026 Yannie D. Forest. All rights reserved.
# NO LICENCE IS GRANTED. See LICENCE.txt.
#
# Puts finished apps on the repository's Releases page, under the one release
# "<app name> (latest build)", replacing the older copies of the same files.
#   tools/publish_release.sh <file> <name on the Releases page> [<file> <name> ...]
# The app's name comes from APP_NAME (the workflows read it from app.json).
set -euo pipefail
if [ $# -lt 2 ] || [ $(($# % 2)) -ne 0 ]; then
  echo "usage: publish_release.sh <file> <name> [<file> <name> ...]" >&2
  exit 2
fi
TAG="latest"
APP="${APP_NAME:-Phaistos}"
# 28 December 2026: its name carries the version and the day of this build, so the newest build is seen as the newest at once (the owner,
# of Ingenium's release, whose name had no version and whose date was its first: "the Ingenium new builds are still not on GitHub").
_VF="${INGENIUM_VERSION:-${INGENIUM_BUILD:-${LARES_BUILD:-}}}"
_V=""; [ -z "$_VF" ] || _V=" $(printf '%s' "$_VF" | cut -d. -f1-2)"
_DAY="$(( 10#$(date -u +%d) )) $(LC_ALL=C date -u +%B) $(date -u +%Y)"
# 29 December 2026: the device is named too, as on the Mac and Windows pages (her rule of that day: "<App> <version or build> for
# <device> (<date>)"); INGENIUM_PLATFORM is set by this repository's one workflow (Fire and Android, or iPhone and iPad).
_FOR=""; [ -z "${INGENIUM_PLATFORM:-}" ] || _FOR=" for $INGENIUM_PLATFORM"
TITLE="$APP$_V$_FOR (latest build, $_DAY)"
NOTES_FILE="$RUNNER_TEMP/notes.md"

# move the tag to this build, then make sure the release exists
git tag -f "$TAG" "$GITHUB_SHA"
if ! git push -f origin "refs/tags/$TAG"; then
  echo "(the tag could not be moved, so the release stays where it is; the files are still replaced)"
  git tag -d "$TAG" > /dev/null 2>&1 || true
fi
if ! gh release view "$TAG" > /dev/null 2>&1; then
  gh release create "$TAG" --title "$TITLE" --notes "Building..." --latest \
    || { git fetch -q origin "refs/tags/$TAG:refs/tags/$TAG" 2>/dev/null || true; gh release view "$TAG" > /dev/null 2>&1; } \
    || { echo "::error::the release '$TAG' could not be made"; exit 1; }
fi
echo "### Published to Releases" >> "$GITHUB_STEP_SUMMARY"
THIS_RUN=""
while [ $# -gt 0 ]; do
  FILE="$1"; NAME="$2"; shift 2
  # 4.13: a file made in the temporary folder under its own name is already in place (cp refuses to copy a file onto itself)
  if [ ! "$FILE" -ef "$RUNNER_TEMP/$NAME" ]; then cp "$FILE" "$RUNNER_TEMP/$NAME"; fi
  ok=0
  for i in 1 2 3 4; do
    if gh release upload "$TAG" "$RUNNER_TEMP/$NAME" --clobber; then ok=1; break; fi
    echo "upload attempt $i failed; trying again"; sleep $((i * 20))
  done
  [ "$ok" = 1 ] || { echo "::error::$NAME could not be uploaded"; exit 1; }
  THIS_RUN="$THIS_RUN$NAME"$'\n'
  URL="https://github.com/${GITHUB_REPOSITORY}/releases/latest/download/${NAME}"
  echo "Published: $URL"
  echo "* [$NAME]($URL)" >> "$GITHUB_STEP_SUMMARY"
done

# each workflow's build number (INGENIUM_BUILD, INGENIUM_PLATFORM), kept for the other workflow too
PREV="$(gh release view "$TAG" --json body --jq .body 2>/dev/null || true)"
BUILDS="$(printf '%s\n' "$PREV" | grep '^\* Build ' | grep -v -F "(${INGENIUM_PLATFORM:-?})" || true)"
if [ -n "${INGENIUM_BUILD:-}" ]; then
  BUILDS="$(printf '%s\n%s\n' "$BUILDS" "* Build **${INGENIUM_BUILD}** (${INGENIUM_PLATFORM:-?}), from \`${GITHUB_SHA:0:7}\`" | sed '/^$/d' | sort)"
fi
# the description lists every file the release now holds (this build's and the other workflow's)
ALL="$( (gh release view "$TAG" --json assets --jq '.assets[].name' 2>/dev/null || true; printf '%s' "$THIS_RUN") | sed '/^$/d' | sort -u)"
{
  echo "$APP, built from \`${GITHUB_SHA:0:7}\` on branch \`${GITHUB_REF_NAME}\`."
  echo
  if [ -n "$BUILDS" ]; then
    echo "The build number each app shows in About:"
    echo
    printf '%s\n' "$BUILDS"
    echo
  fi
  echo "| File | For | How to install |"
  echo "| --- | --- | --- |"
  while IFS= read -r n; do
    [ -n "$n" ] || continue
    case "$n" in
      # 4.13: Phaistos Full, first, so the rows below never take its files for the Master edition's
      *-Full-Mac-Intel.zip) echo "| $n | **Phaistos Full** for Intel Macs$(size_note "$n"): the same Phaistos without the Author Studio and Selling these pages, for the people you give it to. It is Phaistos itself (the same name and data), so on a Mac that has the Master edition it takes its place. | As for the Intel Mac. |" ;;
      *-Full-Mac-Apple-Silicon.zip) echo "| $n | **Phaistos Full** for Macs with Apple silicon$(size_note "$n"): the same Phaistos without the Author Studio and Selling these pages, for the people you give it to. It takes the Master edition's place on a Mac that has it. | As for the Intel Mac. |" ;;
      *-Full-Setup.exe) echo "| $n | **Phaistos Full** for Windows 10 and 11: the same Phaistos without the Author Studio and Selling these pages, for the people you give it to. It installs as Phaistos (the same name and data), so on a PC that has the Master edition it takes its place. | Double-click it, as for ${APP}-Setup.exe. |" ;;
      *-Full-Android-Fire.apk) echo "| $n | **Phaistos Full** for Fire tablets and Android: the same Phaistos without the Author Studio and Selling these pages, for the people you give it to. It installs over the Master edition (the same app and key). | As for ${APP}-Android-Fire.apk. |" ;;
      *-Full-iPhone-iPad-unsigned.ipa) echo "| $n | **Phaistos Full** for iPhone and iPad, unsigned: the same Phaistos without the Author Studio and Selling these pages, for the people you give it to. | As for ${APP}-iPhone-iPad-unsigned.ipa. |" ;;
      *-Android-Fire-no-model.apk) echo "| $n | The same Android app without the built-in model | Optional. Install it over the full app to free the built-in model's space; the models you added stay. |" ;;
      *-Android-Fire.apk) echo "| **$n** | Fire tablets and Android phones and tablets | Open it on the tablet and tap Install (allow \"Apps from Unknown Sources\" once). |" ;;
      *-iPhone-iPad-no-model-unsigned.ipa) echo "| $n | The same iPhone and iPad app without the built-in model | Optional. Install it with the same tool and Apple ID, over the full app. |" ;;
      *-iPhone-iPad-unsigned.ipa) echo "| **$n** | iPhone and iPad | Install from a computer with Sideloadly or AltStore, signing in with your Apple ID. |" ;;
      *) echo "| $n | | |" ;;
    esac
  done <<< "$ALL"
  echo
  echo "Each app works with no connection. The full steps are in INSTALL_MOBILE.md in the repository."
} > "$NOTES_FILE"
gh release edit "$TAG" --title "$TITLE" --notes-file "$NOTES_FILE" --latest

# 28 December 2026: GitHub shows a release under the day it was first published, though its files are replaced at every build, so the
# Releases page and the repository's front page showed a day weeks old. The first build of each day publishes it again (a draft for a
# moment, then published and marked the latest, as before), so the day shown is the newest build's. The links to its files stay the same.
RID="$(gh api "repos/$GITHUB_REPOSITORY/releases/tags/$TAG" --jq .id 2>/dev/null || true)"
PUB="$(gh api "repos/$GITHUB_REPOSITORY/releases/tags/$TAG" --jq .published_at 2>/dev/null || true)"
if [ -n "$RID" ] && [ "${PUB:0:10}" != "$(date -u +%Y-%m-%d)" ]; then
  if gh api -X PATCH "repos/$GITHUB_REPOSITORY/releases/$RID" -F draft=true > /dev/null 2>&1; then
    back=0
    for i in 1 2 3 4 5 6; do
      if gh api -X PATCH "repos/$GITHUB_REPOSITORY/releases/$RID" -F draft=false -f make_latest=true > /dev/null 2>&1; then back=1; break; fi
      echo "the release could not be published again (attempt $i); trying again"; sleep $((i * 5))
    done
    if [ "$back" = 1 ]; then
      echo "* The release \"$TITLE\" is shown under today's date" >> "${GITHUB_STEP_SUMMARY:-/dev/null}"
    else
      echo "::error::The release '$TAG' was left as a draft: on the Releases page, open it and press Publish release"; exit 1
    fi
  fi
fi
