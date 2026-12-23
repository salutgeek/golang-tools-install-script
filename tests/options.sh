#!/bin/bash
# Checks the options of goinstall.sh, and that it never deletes or breaks what is already there.
# It needs no network and touches nothing outside a temporary directory: a fake wget serves a small package, and HOME points to the temporary directory.
set -e

SCRIPT="${SCRIPT:-$(cd "$(dirname "$0")/.." && pwd)/goinstall.sh}"
WORK=$(mktemp -d)
trap 'rm -rf "${WORK:?}"' EXIT
mkdir -p "$WORK/bin"

# The fake wget serves a package that holds the version found in its URL. The latest version is 1.99.0.
# BROKEN=1 serves a package that matches its checksum but cannot be extracted, OFFLINE=1 fails to detect the latest version.
cat > "$WORK/bin/wget" <<'EOF'
#!/bin/bash
package="$WORK/package.tar.gz"
case "$*" in
    *VERSION*)
        [ -z "$OFFLINE" ] || exit 4
        echo "go1.99.0"
        ;;
    *.tar.gz.sha256*)
        if hash sha256sum 2>/dev/null; then sha256sum "$package"; else shasum -a 256 "$package"; fi | cut -d ' ' -f 1
        ;;
    *.tar.gz*)
        version=$(sed -E 's|.*/go([0-9.]+)\.[a-z]+-.*|\1|' <<< "$*")
        while [ $# -gt 0 ]; do
            [ "$1" == "-O" ] && out="$2"
            shift
        done
        rm -rf "$WORK/pkg"
        mkdir -p "$WORK/pkg/go/bin"
        echo "go$version" > "$WORK/pkg/go/VERSION"
        tar -C "$WORK/pkg" -czf "$package" go
        [ -z "$BROKEN" ] || echo "not a package" > "$package"
        cp "$package" "$out"
        ;;
esac
EOF
chmod +x "$WORK/bin/wget"

# Starts a test in a fresh home directory.
new_home() {
    echo "Testing $1"
    HOME_DIR=$(mktemp -d "$WORK/home.XXXXXX")
    ROOT="$HOME_DIR/.go"
}

# Runs the script with extra environment variables and options, and keeps its output and exit status.
run() {
    local vars=()
    while [[ "$1" == *=* ]]; do
        vars+=("$1")
        shift
    done
    set +e
    OUTPUT=$(env -u GOPATH -u ZDOTDIR -u XDG_CONFIG_HOME WORK="$WORK" HOME="$HOME_DIR" GOROOT="$ROOT" SHELL=/bin/zsh PATH="$WORK/bin:$PATH" "${vars[@]}" bash "$SCRIPT" "$@" 2>&1)
    STATUS=$?
    set -e
}

fail() {
    echo "FAIL: $1"
    echo "$OUTPUT"
    exit 1
}

succeeds() { [ "$STATUS" -eq 0 ] || fail "the script should succeed"; }
fails() { [ "$STATUS" -ne 0 ] || fail "the script should fail"; }
has_version() { [ "$(cat "$ROOT/VERSION" 2>/dev/null)" == "go$1" ] || fail "Go $1 should be installed"; }
has_nothing() { [ ! -e "$ROOT" ] || fail "nothing should be installed"; }
is_clean() { [ -z "$(find "$(dirname "$ROOT")" -maxdepth 1 -name '.goinstall.*')" ] || fail "no working directory should be left"; }

new_home "the latest version"
run; succeeds; has_version 1.99.0; is_clean

new_home "the fallback version when it is asked for"
FALLBACK=$(sed -n 's/^FALLBACK_VERSION="\(.*\)"/\1/p' "$SCRIPT")
run --version "$FALLBACK"; succeeds; has_version "$FALLBACK"

new_home "--latest"
run OFFLINE=1 --latest; fails; has_nothing
run --latest --version 1.98.0; fails; has_nothing
run --latest; succeeds; has_version 1.99.0
run --update --version 1.98.0; succeeds; has_version 1.98.0
run --latest; fails; has_version 1.98.0
run --latest --update; succeeds; has_version 1.99.0

new_home "the fallback version when the latest one cannot be detected"
run OFFLINE=1; succeeds; has_version "$FALLBACK"

new_home "--version without a valid version"
run --version; fails; has_nothing
run --version latest; fails; has_nothing

new_home "an unknown option"
run --version 1.98.0 --nope; fails; has_nothing

new_home "an install over an existing one"
run --version 1.98.0; succeeds
run; fails; has_version 1.98.0

new_home "--update"
run --version 1.98.0; succeeds
run --update; succeeds; has_version 1.99.0; is_clean
[ "$(grep -c '^export GOROOT=' "$HOME_DIR/.zshrc")" -eq 1 ] || fail "the profile should be configured once"
run --update; succeeds; has_version 1.99.0
run --update --version 1.97.0; succeeds; has_version 1.97.0
run OFFLINE=1 --update; fails; has_version 1.97.0

new_home "a package that cannot be extracted"
run BROKEN=1; fails; has_nothing; is_clean
run --version 1.98.0; succeeds
run BROKEN=1 --update; fails; has_version 1.98.0; is_clean

new_home "an update that stops while replacing the previous version"
run --version 1.98.0; succeeds
cat > "$WORK/bin/mv" <<'EOF'
#!/bin/bash
[[ "$1" == */go ]] && exit 1
exec /bin/mv "$@"
EOF
chmod +x "$WORK/bin/mv"
run --update; rm "$WORK/bin/mv"
fails; has_version 1.98.0; is_clean

new_home "--remove"
run; succeeds
run --remove; succeeds; has_nothing
run --remove; succeeds

new_home "--remove and --update on a directory that is not Go"
mkdir "$ROOT"; touch "$ROOT/precious"
run --remove; fails
run --update; fails
[ -f "$ROOT/precious" ] || fail "the directory should be kept"

new_home "a path with spaces"
ROOT="$HOME_DIR/my tools/go"
run; succeeds; has_version 1.99.0; is_clean
[ "$(env -u GOROOT HOME="$HOME_DIR" bash -c '. "$HOME/.zshrc"; echo "$GOROOT"')" == "$ROOT" ] || fail "the profile should set GOROOT"

new_home "fish"
run SHELL=/usr/bin/fish; succeeds
grep -q "^set -gx GOROOT '$ROOT'" "$HOME_DIR/.config/fish/config.fish" || fail "the variables should be exported"

new_home "a shell without a specific profile"
run SHELL=/bin/dash; succeeds
grep -q "^export GOROOT=" "$HOME_DIR/.profile" || fail ".profile should be configured"

new_home "a script cut off while downloading"
head -c "$(($(wc -c < "$SCRIPT") - 10))" "$SCRIPT" > "$WORK/partial.sh"
SCRIPT="$WORK/partial.sh" run; has_nothing

echo "All option tests passed"
