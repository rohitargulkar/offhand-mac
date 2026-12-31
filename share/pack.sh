#!/bin/zsh
# Makes the zip file that you give to other people. It takes only what is committed, only what Offhand needs to run, and stops if something private is in it.
#   share/pack.sh [FOLDER]        writes Offhand-<version>.zip into FOLDER (usual: ~/Offhand to share)
emulate -R zsh; setopt null_glob extended_glob
F=${0:A:h:h} TO=${1:-$HOME/Offhand to share} GIT=/Library/Developer/CommandLineTools/usr/bin/git
say() { print -r -- "$*"; }; stop() { say "NOT made: $*"; exit 1; }
cd "$F" || exit 1
[[ -z $($GIT status --porcelain) ]] || stop "there are changes that aren't committed yet."
version="$($GIT log -1 --format=%cd --date=format:%Y.%m.%d) ($($GIT rev-parse --short HEAD))"; name="Offhand-${version%% *}"
W=$(mktemp -d "${TMPDIR:-/tmp}/offhand-pack.XXXXXX") || exit 1; trap 'rm -rf -- "${W:?}"' EXIT; P=$W/Offhand; mkdir "$P" || exit 1
wanted=(offhand install.sh uninstall.sh lib README.md THIRD-PARTY.md docs/interface.md docs/how-it-works.md docs/hand.svg); [[ -f LICENSE ]] && wanted+=(LICENSE)
$GIT archive HEAD $wanted "share/START HERE.txt" | /usr/bin/tar -x -C "$P" || stop "the files couldn't be copied."
mv "$P/share/START HERE.txt" "$P/" && rmdir "$P/share" || stop "START HERE.txt is missing."
print -r -- "$version" > "$P/VERSION"
# Names, mail addresses, paths and keys of whoever makes this file have no business in it.
me=("${USER}" "${HOME}" ${(f)"$($GIT log --format='%an%n%ae' | sort -u)"}); me+=(${(s: :)${(j: :)${me:#*@*}}}); me=(${(u)${(M)me:#????*}})
for w in $me; do found=$(grep -rIi -F -- "$w" "$P" | grep -vi "github\.com/$w/" | cut -d: -f1 | sort -u | head -5); [[ -z $found ]] || stop "\"$w\" is in: ${found//$P\//}"; done
found=$(grep -rIE -l -- '/Users/[a-z]|sk-(ant|proj)-[A-Za-z0-9_-]{8}|gh[pousr]_[A-Za-z0-9]{20}|-----BEGIN [A-Z ]*PRIVATE KEY|[A-Za-z0-9._%+-]+@(gmail|icloud|outlook|yahoo|hotmail|[a-z.]*\.edu)' "$P" | head -5); [[ -z $found ]] || stop "something private seems to be in: ${found//$P\//}"
for f in "$P"/{offhand,install.sh,uninstall.sh} "$P"/lib/*.zsh; do /bin/zsh -n "$f" 2>/dev/null || stop "${f:t} has an error."; done
mkdir -p "$TO" || exit 1; zip=$TO/$name.zip
(cd "$W" && /usr/bin/zip -qry -X "$W/out.zip" Offhand) && mv -f "$W/out.zip" "$zip" || stop "the zip file couldn't be written."
say "Made: $zip"; say "$(/usr/bin/unzip -l "$zip" | tail -1 | awk '{print $2}') files, $(( $(/usr/bin/stat -f %z "$zip") / 1024 )) KB, version $version"
