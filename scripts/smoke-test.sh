#!/bin/bash
# Launches the real app with sample files, lets it run tools automatically, screenshots each screen,
# and checks the expected output files exist. Usage: scripts/smoke-test.sh "path/to/One Tool.app"
set -u
APP="$1"
BIN="$APP/Contents/MacOS/One Tool"
OUT="${SMOKE_OUT:-smoke}"
FILES="$PWD/$OUT/files"
SHOTS="$PWD/$OUT/screenshots"
# Start empty, so a file from an older run can't count as a pass.
if [ "$OUT" = smoke ]; then
  rm -rf smoke
elif [ -n "$(ls -A "$OUT" 2>/dev/null)" ]; then
  echo "$OUT is not empty. Choose an empty folder for SMOKE_OUT."; exit 1
fi
mkdir -p "$OUT/shots" "$FILES" "$SHOTS"
swift scripts/make-fixtures.swift "$FILES" "$SHOTS" || exit 1
# Keep the app away from the runner's real Desktop and Application Support.
EXTRA=(-OneToolScreenshotFolder "$SHOTS" -OneToolScreenshotIndex "$PWD/$OUT/index.json")
failures=0

run_case() {
  local name="$1" tool="$2" inputs="$3" autorun="$4" expect="$5" wait="${6:-9}" quick="${7:-}"
  local more=()
  [ -n "$quick" ] && more=(-OneToolQuickAction "$quick")
  pkill -x "One Tool" 2>/dev/null; sleep 1
  "$BIN" -OneToolOpenTool "$tool" -OneToolPreloadFiles "$inputs" -OneToolAutoRun "$autorun" \
         -ApplePersistenceIgnoreState YES "${EXTRA[@]}" ${more[@]+"${more[@]}"} > "$OUT/$name.log" 2>&1 &
  local pid=$!
  local pattern=""
  if [ -n "$expect" ]; then pattern="$expect"; [[ "$pattern" == /* ]] || pattern="$FILES/$expect"; fi
  sleep "$wait"
  # Reading text can be slow on a busy Mac. Give a missing file up to 30 more seconds.
  local extra=0
  while [ -n "$pattern" ] && [ "$extra" -lt 30 ] && kill -0 "$pid" 2>/dev/null && ! compgen -G "$pattern" >/dev/null; do
    sleep 1; extra=$((extra+1))
  done
  if ! kill -0 "$pid" 2>/dev/null; then
    echo "::error::$name — app quit or crashed"; cat "$OUT/$name.log"; failures=$((failures+1))
  fi
  screencapture -x "$OUT/shots/$name.png" 2>/dev/null || echo "screencapture unavailable"
  kill "$pid" 2>/dev/null; wait "$pid" 2>/dev/null
  if [ -n "$expect" ]; then
    if compgen -G "$pattern" >/dev/null; then echo "✅ $name produced: $(basename "$(compgen -G "$pattern" | head -1)")"
    else echo "::error::$name — expected output '$expect' not found"; ls -la "$FILES"; failures=$((failures+1)); fi
  else
    echo "✅ $name opened"
  fi
}

run_case "01-home"            ""              ""                                   NO  ""
run_case "02-compress-images" imageCompress   "$FILES/photo1.jpg|$FILES/photo2.png" YES "photo1-compressed.jpg"
run_case "03-convert-image"   imageConvert    "$FILES/photo2.png"                  YES "photo2.jpg"
run_case "04-crop-editor"     imageCrop       "$FILES/photo1.jpg"                  NO  ""
run_case "05-merge-pdf"       pdfMerge        "$FILES/doc.pdf|$FILES/photo2.png"   YES "Merged.pdf"
run_case "06-split-pdf"       pdfSplit        "$FILES/doc.pdf"                     YES "doc (split)"
run_case "07-zip"             zip             "$FILES/photo2.png|$FILES/doc.pdf"   YES "Archive.zip"
run_case "08-unzip"           unzip           "$FILES/Archive.zip"                 YES "Archive"
run_case "09-images-to-pdf"   imagesToPDF     "$FILES/photo1.jpg|$FILES/photo2.png" YES "Images.pdf"
run_case "10-pdf-to-images"   pdfToImages     "$FILES/doc.pdf"                     YES "doc (images)"
run_case "11-split-file"      splitFile       ""                                   NO  ""
run_case "12-screenshot-library" screenshotLibrary ""                              YES "$SHOTS/Quarterly Report*.png"
run_case "13-markup-redact"   markup          "$FILES/receipt.png"                 YES "receipt-markup.png"
run_case "14-copy-text"       copyText        "$FILES/receipt.png"                 YES ""
run_case "15-clean-desktop"   cleanDesktop    ""                                   NO  ""
run_case "16-fit-to-size"     fitToSize       "$FILES/photo1.jpg"                  YES "photo1-small.jpg"
run_case "17-pdf-numbers"     pdfStamp        "$FILES/doc.pdf"                     YES "doc-stamped.pdf"
run_case "18-pdf-rotate"      pdfRotate       "$FILES/doc.pdf"                     YES "doc-rotated.pdf"
run_case "19-pdf-lock"        pdfProtect      "$FILES/doc.pdf"                     YES "doc-locked.pdf"
run_case "20-pdf-unlock"      pdfUnlock       "$FILES/doc-locked.pdf"              YES "doc-locked-unlocked.pdf"
run_case "21-pdf-to-text"     pdfToText       "$FILES/doc-stamped.pdf"             YES "doc-stamped.txt" 25
run_case "22-read-qr"         qrRead          "$FILES/qr.png"                      YES ""
run_case "23-make-qr"         qrMake          ""                                   YES ""
run_case "24-checksum"        checksum        "$FILES/doc.pdf"                     YES ""
# Home: drop a file, pick "Under 1 MB" — the one-click path most people will use.
run_case "25-home-quick-action" ""            "$FILES/photo2.png"                  YES "photo2-small.jpg" 12 underOneMB
run_case "26-pdf-organize"    pdfOrganize     "$FILES/doc.pdf"                     YES "doc-organized.pdf"
run_case "27-pdf-sign"        pdfSign         "$FILES/doc.pdf"                     YES "doc-signed.pdf"
run_case "28-pdf-redact"      pdfRedact       "$FILES/doc.pdf"                     YES "doc-redacted.pdf"
run_case "29-join-images"     imageJoin       "$FILES/photo1.jpg|$FILES/photo2.png" YES "Joined.png"
run_case "30-find-duplicates" findDuplicates  "$FILES"                             YES ""
# Last, because it changes a file's name.
run_case "31-batch-rename"    batchRename     "$FILES/photo1-small.jpg"            YES "Renamed 01.jpg"

echo "Output folder:"; ls -la "$FILES"
if [ "$failures" -gt 0 ]; then echo "$failures smoke check(s) failed"; exit 1; fi
echo "All smoke checks passed"
