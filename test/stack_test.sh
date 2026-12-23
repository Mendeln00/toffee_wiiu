#!/usr/bin/env bash
# Tests stack.sh with small repositories in a temporary folder. Needs only git.
set -euo pipefail

script=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/stack.sh
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
# HOME as well: Git before 2.32 does not know GIT_CONFIG_GLOBAL and would write to the real settings.
export HOME="$work" GIT_CONFIG_GLOBAL="$work/.gitconfig" GIT_CONFIG_NOSYSTEM=1
git config --global user.name test
git config --global user.email test@localhost
git config --global init.defaultBranch master
# As on Windows, on every system: files that Toffee marks as text get CRLF unless stack.sh prevents it.
git config --global core.autocrlf true
git config --global core.eol crlf
unset GITHUB_ACTIONS

failures=0
check() { # name, expected, actual
    if [[ $2 == "$3" ]]; then echo "ok   $1"; else
        failures=$((failures + 1))
        printf 'FAIL %s\n  expected: %s\n  actual:   %s\n' "$1" "$2" "$3"
    fi
}

toffee="$work/toffee"
export UPSTREAM_URL="$toffee" FORK_URL="$work/fork" STACK_FILE="$work/stack.txt" RESOLUTIONS="$work/resolutions"
mkdir "$RESOLUTIONS"

commit() { # repository, file, text
    printf '%s\n' "$3" > "$1/$2"
    git -C "$1" add "$2"
    git -C "$1" commit --quiet -m "$2: $3"
}
# A branch from v1 with one change.
branch() { # repository, branch, file, text
    git -C "$1" checkout --quiet -B "$2" v1
    commit "$1" "$3" "$4"
    git -C "$1" checkout --quiet master
}
assemble() { # tag, changes to leave out
    local tag=$1
    shift
    rm -rf "$work/build"
    git init --quiet "$work/build"
    (cd "$work/build" && "$script" fetch "$tag" && "$script" assemble "$@") 2> "$work/errors" | paste -sd, -
}

git init --quiet "$toffee"
commit "$toffee" .gitattributes '* text=auto'
commit "$toffee" axes wrong
commit "$toffee" sound old
git -C "$toffee" tag v1
git clone --quiet "$toffee" "$FORK_URL"
branch "$toffee" pr7 picture sharp
git -C "$toffee" update-ref refs/pull/7/head pr7
git -C "$toffee" branch --quiet -D pr7
branch "$FORK_URL" axes-fix axes right
printf '%s\n' '# comment' '' '7   # a pull request' 'axes-fix  tests/axes.cpp  # a branch' > "$STACK_FILE"

check 'merges a pull request and a branch' '7 merged,axes-fix merged' "$(assemble v1)"
check 'both changes are in the result' 'sharp right' "$(cat "$work/build/picture" "$work/build/axes" | paste -sd' ' -)"
check 'the test of the branch has to decide' 'axes-fix tests/axes.cpp' "$(cd "$work/build" && "$script" undecided)"
check 'leaves out a change that is not needed' '7 merged,axes-fix not-needed' "$(assemble v1 axes-fix)"
check 'the left out change is not in the result' 'wrong' "$(cat "$work/build/axes")"
check 'files have the line endings of the stored resolutions' 0 "$(tr -cd '\r' < "$work/build/axes" | wc -c | tr -d ' ')"

first=$(cd "$work/build" && "$script" key)
check 'the key stays while nothing changes' "$first" "$(cd "$work/build" && "$script" fetch v1 && "$script" key)"
git -C "$FORK_URL" checkout --quiet axes-fix
commit "$FORK_URL" note more
git -C "$FORK_URL" checkout --quiet master
if [[ $first != "$(cd "$work/build" && "$script" fetch v1 && "$script" key)" ]]; then moved=new; else moved=same; fi
check 'the key changes with a branch' new "$moved"

git -C "$toffee" merge --quiet --no-ff -m 'Merge pull request 7' refs/pull/7/head
git -C "$toffee" tag v2
check 'a merged pull request falls out' '7 contained,axes-fix merged' "$(assemble v2)"

git -C "$toffee" fetch --quiet "$FORK_URL" axes-fix
git -C "$toffee" merge --quiet --squash FETCH_HEAD > /dev/null 2>&1
git -C "$toffee" commit --quiet -m 'Squashed axes fix'
git -C "$toffee" tag v3
check 'a squashed change falls out' '7 contained,axes-fix contained' "$(assemble v3)"
check 'nothing is left on top of the release' "$(git -C "$toffee" rev-parse v3)" "$(git -C "$work/build" rev-parse HEAD)"

git -C "$toffee" checkout --quiet -B other v1
commit "$toffee" axes 'still wrong'
git -C "$toffee" tag v4
git -C "$toffee" checkout --quiet master
if assemble v4 > /dev/null; then stopped=no; else stopped=yes; fi
check 'stops at a conflict' yes "$stopped"
check 'names the change and the file' 1 "$(grep -c 'axes-fix does not merge .*: axes\.' "$work/errors")"

(
    cd "$work/build"
    echo right > axes
    git add axes
    git commit --quiet --no-edit
    cp -R .git/rr-cache/. "$RESOLUTIONS/"
) > /dev/null 2>&1
check 'uses a stored resolution' '7 merged,axes-fix merged' "$(assemble v4)"
check 'the resolution is in the result' right "$(cat "$work/build/axes")"

git -C "$toffee" checkout --quiet -B documented v1
commit "$toffee" guide.md 'guide by Toffee'
git -C "$toffee" tag v5
git -C "$toffee" checkout --quiet master
branch "$FORK_URL" documented-fix guide.md 'guide by the fork'
echo documented-fix > "$STACK_FILE"
check 'a conflict in the documentation does not stop it' 'documented-fix merged' "$(assemble v5)"

echo no-such-branch > "$STACK_FILE"
if assemble v1 > /dev/null; then stopped=no; else stopped=yes; fi
check 'stops when a change does not exist' 'yes 1' "$stopped $(grep -c 'no-such-branch from stack.txt was not found' "$work/errors")"

if [[ $failures -gt 0 ]]; then echo "$failures check(s) failed"; exit 1; fi
echo 'all stack tests passed'
