#!/bin/bash
# shellcheck disable=SC2016
set -e

# Installed when the latest version cannot be detected, unless --latest asks for it.
FALLBACK_VERSION="1.27.5"

GOROOT="${GOROOT:-$HOME/.go}"
GOPATH="${GOPATH:-$HOME/go}"

DOWNLOAD_URL="https://dl.google.com/go"
VERSION_PATTERN='^[0-9]+\.[0-9]+(\.[0-9]+)?((rc|beta)[0-9]+)?$'

# Working directories, deleted by cleanup.
TEMP_DIRECTORY=""
STAGING_DIRECTORY=""

print_help() {
    echo "Usage: bash goinstall.sh OPTIONS"
    echo -e "\nOPTIONS:"
    echo -e "  --latest\t\tInstall the latest version, and stop if it cannot be detected"
    echo -e "  --version VERSION\tInstall this version instead of the latest one"
    echo -e "  --update\t\tReplace the currently installed version"
    echo -e "  --remove\t\tRemove the currently installed version"
    echo -e "  --help\t\tShow this help"
}

die() {
    printf '%s\n' "$@" >&2
    exit 1
}

# Deletes the working directories, and puts the previous version back when an update stopped halfway.
cleanup() {
    if [ -n "$STAGING_DIRECTORY" ]; then
        if [ -d "$STAGING_DIRECTORY/previous" ] && [ ! -e "$GOROOT" ]; then
            mv "$STAGING_DIRECTORY/previous" "$GOROOT" || return
        fi
        rm -rf "$STAGING_DIRECTORY"
    fi
    if [ -n "$TEMP_DIRECTORY" ]; then
        rm -rf "$TEMP_DIRECTORY"
    fi
}

# Prints the content of a URL, or nothing when it cannot be downloaded.
fetch_text() {
    if hash wget 2>/dev/null; then
        wget -qO- "$1" 2>/dev/null
    else
        curl -fsSL "$1" 2>/dev/null
    fi
}

# Downloads the URL $1 into the file $2.
fetch_file() {
    if hash wget 2>/dev/null; then
        wget "$1" -O "$2"
    else
        curl -fL -o "$2" "$1"
    fi
}

# Prints the latest Go version according to go.dev, or nothing when it cannot be detected.
get_latest_version() {
    local latest_version
    latest_version=$(fetch_text "https://go.dev/VERSION?m=text" | head -n 1 | sed 's/^go//')
    if [[ "$latest_version" =~ $VERSION_PATTERN ]]; then
        echo "$latest_version"
    fi
}

# Prints the SHA-256 published for a package, from the .sha256 file next to it.
# Prints nothing when that file cannot be downloaded or does not hold a SHA-256.
get_published_sha256() {
    local published
    published=$(fetch_text "$DOWNLOAD_URL/$1.sha256" | head -n 1 | tr -d '[:space:]')
    if [[ "$published" =~ ^[0-9a-f]{64}$ ]]; then
        echo "$published"
    fi
}

# Prints the SHA-256 of a file with the first tool found on the system.
# Prints nothing when no tool is found.
sha256_of() {
    if hash sha256sum 2>/dev/null; then
        sha256sum "$1" | cut -d ' ' -f 1
    elif hash shasum 2>/dev/null; then
        shasum -a 256 "$1" | cut -d ' ' -f 1
    elif hash openssl 2>/dev/null; then
        openssl dgst -sha256 "$1" | sed 's/^.*= *//'
    fi
}

# Prints the version installed in GOROOT, or nothing when GOROOT does not hold Go.
installed_version() {
    if [ -f "$GOROOT/VERSION" ]; then
        sed -n '1s/^go\([0-9]\)/\1/p' "$GOROOT/VERSION"
    fi
}

# Prints the platform as named in the Go packages, or nothing when the system is not supported.
detect_platform() {
    local arch
    arch="$(uname -m)"

    case "$arch" in
        x86_64) arch=amd64 ;;
        aarch64 | armv8) arch=arm64 ;;
        armv6* | armv7* | armv8l) arch=armv6l ;;
        i386 | i486 | i586 | i686) arch=386 ;;
        loongarch64) arch=loong64 ;;
    esac

    case "$(uname -s)" in
        Linux) echo "linux-$arch" ;;
        Darwin) echo "darwin-$arch" ;;
    esac
}

# Prints the file that the user's shell reads on startup.
detect_shell_profile() {
    local file

    case "$(basename "${SHELL:-bash}")" in
        zsh)
            echo "${ZDOTDIR:-$HOME}/.zshrc"
            ;;
        fish)
            echo "${XDG_CONFIG_HOME:-$HOME/.config}/fish/config.fish"
            ;;
        bash)
            if [ "$(uname -s)" != "Darwin" ]; then
                echo "$HOME/.bashrc"
                return
            fi
            # Terminals on macOS open login shells, which read only the first of these files.
            for file in .bash_profile .bash_login .profile; do
                if [ -f "$HOME/$file" ]; then
                    echo "$HOME/$file"
                    return
                fi
            done
            echo "$HOME/.bash_profile"
            ;;
        *)
            echo "$HOME/.profile"
            ;;
    esac
}

configure_shell_profile() {
    local profile="$1"

    echo "Configuring shell profile in: $profile"
    mkdir -p "$(dirname "$profile")"
    touch "$profile"

    if grep -Eq '^(export|set( -[a-z]+)*)[[:space:]]+GOROOT[= ]' "$profile"; then
        echo "It already sets GOROOT, so it was left unchanged. Make sure that it points to $GOROOT."
        return
    fi

    if [[ "$profile" == *.fish ]]; then
        {
            echo -e '\n# GoLang'
            echo "set -gx GOROOT '$GOROOT'"
            echo "set -gx GOPATH '$GOPATH'"
            echo 'set -gx PATH $GOPATH/bin $GOROOT/bin $PATH'
        } >> "$profile"
    else
        {
            echo -e '\n# GoLang'
            echo "export GOROOT=\"$GOROOT\""
            echo 'export PATH="$GOROOT/bin:$PATH"'
            echo "export GOPATH=\"$GOPATH\""
            echo 'export PATH="$GOPATH/bin:$PATH"'
        } >> "$profile"
    fi
}

remove_go() {
    if [ ! -e "$GOROOT" ]; then
        echo "Go is not installed in $GOROOT. Nothing to remove."
        return
    fi
    if [ -z "$(installed_version)" ]; then
        die "$GOROOT does not look like a Go installation, so it was not removed." \
            "Check the GOROOT environment variable, or delete that directory yourself."
    fi

    rm -rf "$GOROOT"
    echo "Go removed from $GOROOT."
    echo "The Go variables in your shell profile and the files in $GOPATH were kept."
}

# Downloads a package into the file $2, and stops unless it matches the published checksum.
download_package() {
    local package="$1" file="$2" expected actual

    echo "Downloading $package ..."
    if ! fetch_file "$DOWNLOAD_URL/$package" "$file"; then
        die "Download failed: $DOWNLOAD_URL/$package" \
            "Check that this version exists on https://go.dev/dl/ (since Go 1.21, the first release of a series ends in .0, such as 1.21.0)." \
            "Nothing was installed. Exiting."
    fi

    echo "Verifying checksum..."
    expected=$(get_published_sha256 "$package")
    if [ -z "$expected" ]; then
        die "Could not get the published checksum: $DOWNLOAD_URL/$package.sha256" \
            "Nothing was installed. Exiting."
    fi

    actual=$(sha256_of "$file")
    if [ -z "$actual" ]; then
        die "Could not compute the checksum of the download: sha256sum, shasum or openssl is required." \
            "Nothing was installed. Exiting."
    fi

    if [ "$actual" != "$expected" ]; then
        die "Checksum mismatch for $package!" \
            "  published:  $expected" \
            "  downloaded: $actual" \
            "Nothing was installed. Exiting."
    fi
    echo "Checksum OK: $actual"
}

# Extracts a package next to GOROOT and moves it into place once complete, so that a failure never leaves half an installation.
extract_package() {
    local parent
    parent="$(dirname "$GOROOT")"

    echo "Extracting File..."
    mkdir -p "$parent"
    STAGING_DIRECTORY=$(mktemp -d "$parent/.goinstall.XXXXXX")
    tar -C "$STAGING_DIRECTORY" -xzf "$1"

    if [ -e "$GOROOT" ]; then
        mv "$GOROOT" "$STAGING_DIRECTORY/previous"
    fi
    mv "$STAGING_DIRECTORY/go" "$GOROOT"
}

install_go() {
    local version="$1" update="$2" latest="$3" platform package current profile

    platform=$(detect_platform)
    if [ -z "$platform" ]; then
        die "Your operating system is not supported by the script."
    fi
    if ! hash wget 2>/dev/null && ! hash curl 2>/dev/null; then
        die "wget or curl is required."
    fi

    current=$(installed_version)
    if [ -e "$GOROOT" ]; then
        if [ -z "$current" ]; then
            die "$GOROOT already exists and does not look like a Go installation. Exiting."
        elif [ -z "$update" ]; then
            die "Go $current is already installed in $GOROOT. Use --update to replace it. Exiting."
        fi
    fi

    if [ -z "$version" ]; then
        echo "Detecting latest Go version..."
        version=$(get_latest_version)
        if [ -n "$version" ]; then
            echo "Latest version detected: $version"
        elif [ -n "$current" ]; then
            # The fallback may be older than what is installed.
            die "Could not detect the latest version. Go $current was kept. Exiting."
        elif [ -n "$latest" ]; then
            die "Could not detect the latest version. Nothing was installed. Exiting."
        else
            version="$FALLBACK_VERSION"
            echo "Could not detect latest version, using fallback: $version"
        fi
    fi

    if [ "$version" == "$current" ]; then
        echo "Go $version is already installed in $GOROOT. Nothing to do."
        return
    fi

    trap cleanup EXIT
    TEMP_DIRECTORY=$(mktemp -d)
    package="go$version.$platform.tar.gz"
    download_package "$package" "$TEMP_DIRECTORY/go.tar.gz"
    extract_package "$TEMP_DIRECTORY/go.tar.gz"

    profile=$(detect_shell_profile)
    configure_shell_profile "$profile"
    mkdir -p "$GOPATH/"{src,pkg,bin}

    echo -e "\nGo $version was installed into $GOROOT.\nMake sure to relogin into your shell or run:"
    echo -e "\n\tsource $profile\n\nto update your environment variables."
    echo "Tip: Opening a new terminal window usually just works. :)"
}

main() {
    local version="" update="" latest="" remove=""

    while [ $# -gt 0 ]; do
        case "$1" in
            --help)
                print_help
                return
                ;;
            --remove)
                remove=1
                ;;
            --latest)
                latest=1
                ;;
            --update)
                update=1
                ;;
            --version)
                if [ -z "$2" ]; then
                    die "Please provide a version number for: $1"
                fi
                version="${2#go}"
                if [[ ! "$version" =~ $VERSION_PATTERN ]]; then
                    die "Not a Go version: $2"
                fi
                shift
                ;;
            *)
                die "Unrecognized option: $1"
                ;;
        esac
        shift
    done

    if [ -n "$remove" ]; then
        if [ -n "$version$update$latest" ]; then
            die "--remove cannot be combined with other options."
        fi
        remove_go
    else
        if [ -n "$latest" ] && [ -n "$version" ]; then
            die "--latest cannot be combined with --version."
        fi
        install_go "$version" "$update" "$latest"
    fi
}

# Everything runs from this last line, so a partial download of the script piped into bash does nothing.
main "$@"
