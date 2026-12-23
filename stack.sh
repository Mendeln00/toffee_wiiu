#!/usr/bin/env bash
# Puts the changes of stack.txt on top of a Toffee release. Run it inside a git repository, which may
# be empty.
#
#   stack.sh fetch <tag>              get the release (refs/stack/base) and each change (refs/stack/<change>)
#   stack.sh undecided                "<change> <test>" for each change whose test has to decide
#   stack.sh key                      a hash over everything that goes into a build
#   stack.sh assemble [<change>...]   merge the changes on a detached HEAD, without the named ones, and
#                                     print "<change> merged|contained|not-needed" for each
set -euo pipefail

here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
upstream=${UPSTREAM_URL:-https://github.com/Gavwalsh15/toffee_wiiu.git}
fork=${FORK_URL:-https://github.com/Mendeln00/toffee_wiiu.git}
stack=${STACK_FILE:-$here/stack.txt}
resolutions=${RESOLUTIONS:-$here/resolutions}

die() {
    echo "${GITHUB_ACTIONS:+::error::}$*" >&2
    exit 1
}

# "<change> <test>" per line, the test may be missing.
changes() { sed 's/#.*//' "$stack" | awk 'NF { print $1, $2 }'; }

contained() { git merge-base --is-ancestor "refs/stack/$1" refs/stack/base; }

fetch() {
    local change source
    git fetch --quiet --no-tags "$upstream" "+refs/tags/$1:refs/tags/$1" || die "Toffee has no tag $1."
    git update-ref refs/stack/base "$(git rev-parse "refs/tags/$1^{commit}")"
    while read -r change _ <&3; do
        # A pull request keeps its head at Toffee even after its branch is deleted.
        if [[ $change =~ ^[0-9]+$ ]]; then source=("$upstream" "refs/pull/$change/head"); else source=("$fork" "refs/heads/$change"); fi
        git fetch --quiet --no-tags "${source[0]}" "+${source[1]}:refs/stack/$change" ||
            die "$change from stack.txt was not found (${source[1]} in ${source[0]})."
    done 3< <(changes)
}

undecided() {
    local change test
    while read -r change test <&3; do
        if [[ -n $test ]] && ! contained "$change"; then echo "$change $test"; fi
    done 3< <(changes)
}

key() {
    local change
    {
        git rev-parse refs/stack/base
        while read -r change _ <&3; do echo "$change $(git rev-parse "refs/stack/$change")"; done 3< <(changes)
        git -C "$here" ls-files --stage -- . ':!README.md'
    } | sha256sum | cut -c1-16
}

assemble() {
    local change before
    mkdir -p "$(git rev-parse --git-path rr-cache)"
    cp -R "$resolutions/." "$(git rev-parse --git-path rr-cache)/"
    # The documentation is not part of the programs, so a conflict there must not stop a build.
    echo '*.md merge=union' > "$(git rev-parse --git-path info/attributes)"
    # Stored resolutions only fit files with the same line endings, on Windows too.
    git config core.autocrlf false
    git config core.eol lf
    git config rerere.enabled true
    git config rerere.autoupdate true
    git checkout --quiet --detach refs/stack/base
    while read -r change _ <&3; do
        if [[ " $* " == *" $change "* ]]; then echo "$change not-needed"; continue; fi
        if contained "$change"; then echo "$change contained"; continue; fi
        before=$(git rev-parse HEAD)
        if ! git merge --quiet --no-ff -m "Merge $change" "refs/stack/$change" >&2; then
            # A stored resolution leaves the merge open but without unmerged files.
            if [[ -n $(git ls-files --unmerged) ]] || ! git rev-parse --quiet --verify MERGE_HEAD > /dev/null; then
                die "$change does not merge on top of the changes before it: $(git diff --name-only --diff-filter=U | paste -sd' '). See README.md, \"When it stops\"."
            fi
            git commit --quiet --no-edit >&2
        fi
        # The release can contain a change without its commits, for example squashed.
        if git diff --quiet "$before" HEAD; then
            git reset --quiet --hard "$before"
            echo "$change contained"
        else
            echo "$change merged"
        fi
    done 3< <(changes)
}

command=${1:-}
[[ $command =~ ^(fetch|undecided|key|assemble)$ ]] || die "Usage: stack.sh fetch <tag> | undecided | key | assemble [<change>...]"
shift
"$command" "$@"
