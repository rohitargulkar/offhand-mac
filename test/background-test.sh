#!/bin/zsh
# Tests one decision of lib/background.swift: may a text be typed key by key, after the first way of entering it? Only if it is certain that the
# first one did nothing. Otherwise it would be there twice. It touches no app and needs no permission. (Finding 21 of the review of 26 December 2026.)
# Whether clicks and text arrive in a real window behind others: background-live-test.sh, which only you can run.
emulate -R zsh
F=${0:A:h:h} tools=/Library/Developer/CommandLineTools
T=$(mktemp -d "${TMPDIR:-/tmp}/offhand background check.XXXXXX") || exit 1; trap 'rm -rf "$T"' EXIT
cat > "$T/check.swift" <<'SWIFT'
@main struct Check { static func main() {
  var bad = 0
  func check(_ what: String, _ ok: Bool) { print((ok ? "ok    " : "FAIL  ") + what); if !ok { bad += 1 } }
  check("macOS says no, and the field is as before: typing is safe", nothingHappened(false, "milk", "bread", "bread") && nothingHappened(false, "milk", nil, nil))
  check("macOS says yes, but a field that can be read hasn't changed: that app only says so", nothingHappened(true, "milk", "bread", "bread") && nothingHappened(true, "milk", "", ""))
  check("macOS says yes, and the field can't be read: nobody knows, so nothing is typed again", !nothingHappened(true, "milk", nil, nil) && !nothingHappened(true, "milk", "bread", nil))
  check("the same words were selected and replaced: it looks as before, so nobody knows", !nothingHappened(true, "milk", "bread, milk", "bread, milk"))
  check("something has changed: never again", !nothingHappened(true, "milk", "bread", "bread m") && !nothingHappened(false, "milk", "bread", "bread m"))
  check("it has arrived if the field has changed and holds the text", hasArrived("milk", "bread", "bread, milk") && !hasArrived("milk", "milk", "milk") && !hasArrived("milk", nil, nil) && hasArrived("milk", nil, "milk"))
  print(bad == 0 ? "PASS: 6 checks" : "FAIL")
} }
SWIFT
$tools/usr/bin/swiftc -sdk $tools/SDKs/MacOSX.sdk -parse-as-library -D FIXTURE "$F/lib/background.swift" "$T/check.swift" -o "$T/check" 2> "$T/errors" || { grep error "$T/errors"; print FAIL; exit 1; }
"$T/check" | tee "$T/out"; grep -q '^PASS' "$T/out"
