#!/bin/bash
# Checks that goinstall.sh only installs a download whose SHA-256 matches the published one.
# It needs no network and touches nothing outside a temporary directory: a fake wget serves a small package, and HOME points to the temporary directory.
set -e

SCRIPT="$(cd "$(dirname "$0")/.." && pwd)/goinstall.sh"
WORK=$(mktemp -d)
trap 'rm -rf "${WORK:?}"' EXIT

# A small package with the layout of a Go release.
mkdir -p "$WORK/fixtures" "$WORK/pkg/go/bin" "$WORK/bin"
echo "go1.99.0" > "$WORK/pkg/go/VERSION"
tar -C "$WORK/pkg" -czf "$WORK/fixtures/go.tar.gz" go

if hash sha256sum 2>/dev/null; then
    GOOD=$(sha256sum "$WORK/fixtures/go.tar.gz" | cut -d ' ' -f 1)
else
    GOOD=$(shasum -a 256 "$WORK/fixtures/go.tar.gz" | cut -d ' ' -f 1)
fi
BAD=$(printf '0%.0s' $(seq 1 64))

# The fake wget answers the two requests of the script: the package, and its .sha256 file when the test provides one.
cat > "$WORK/bin/wget" <<'EOF'
#!/bin/bash
case "$*" in
    *.tar.gz.sha256*)
        [ -f "$FIXTURES/sha256" ] || exit 8
        cat "$FIXTURES/sha256"
        ;;
    *.tar.gz*)
        while [ $# -gt 0 ]; do
            [ "$1" == "-O" ] && out="$2"
            shift
        done
        cp "$FIXTURES/go.tar.gz" "$out"
        ;;
    *)
        exit 8
        ;;
esac
EOF
chmod +x "$WORK/bin/wget"

# Runs the script in a fresh home directory and keeps its output and exit status.
run_install() {
    HOME_DIR="$WORK/home-$1"
    mkdir -p "$HOME_DIR"
    set +e
    OUTPUT=$(env -u GOROOT -u GOPATH HOME="$HOME_DIR" FIXTURES="$WORK/fixtures" PATH="$WORK/bin:$PATH" bash "$SCRIPT" --version 1.99.0 2>&1)
    STATUS=$?
    set -e
}

fail() {
    echo "FAIL: $1"
    echo "$OUTPUT"
    exit 1
}

echo "Testing a download that matches the published checksum"
echo "$GOOD" > "$WORK/fixtures/sha256"
run_install match
[ "$STATUS" -eq 0 ] || fail "the install should succeed"
[ -f "$HOME_DIR/.go/VERSION" ] || fail "Go should be installed"

echo "Testing a download that does not match the published checksum"
echo "$BAD" > "$WORK/fixtures/sha256"
run_install mismatch
[ "$STATUS" -ne 0 ] || fail "the install should fail"
[ ! -e "$HOME_DIR/.go" ] || fail "nothing should be installed"
grep -q "Checksum mismatch" <<< "$OUTPUT" || fail "the output should report the mismatch"

echo "Testing a package without a published checksum"
rm -f "$WORK/fixtures/sha256"
run_install missing
[ "$STATUS" -ne 0 ] || fail "the install should fail"
[ ! -e "$HOME_DIR/.go" ] || fail "nothing should be installed"

echo "Testing a checksum file that does not hold a SHA-256"
echo "<!DOCTYPE html>" > "$WORK/fixtures/sha256"
run_install garbage
[ "$STATUS" -ne 0 ] || fail "the install should fail"
[ ! -e "$HOME_DIR/.go" ] || fail "nothing should be installed"

echo "All checksum tests passed"
