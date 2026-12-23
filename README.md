# golang-tools-install-script

Bash script to automate installation and removal of single-user Go language tools.

It installs the latest version of Go, unless you ask for [another one](#package-install-a-custom-go-version).

Tested working on:

* :white_check_mark: Ubuntu
* ⚠️ macOS, generally [^1]
* :white_check_mark: Fedora (Workstation)

[^1]: I no longer have the ability to perform automated testing for free. Testers are welcome!

Supported shells:
* Bash, fish, Zsh

## :hammer: Requirements
* `wget` or `curl`
* Bash shell

## :fast_forward: Install

Download and run with `wget` or `curl`.

```shell
wget -q -O - https://raw.githubusercontent.com/salutgeek/golang-tools-install-script/master/goinstall.sh | bash

# or...
curl -fsSL https://raw.githubusercontent.com/salutgeek/golang-tools-install-script/master/goinstall.sh | bash
```

## :new: Install the latest Go version

The script already installs the latest version by default, but falls back to a version written in the script when it cannot detect the latest one. Pass the `--latest` option to stop instead:

```shell
curl -fsSL https://raw.githubusercontent.com/salutgeek/golang-tools-install-script/master/goinstall.sh | bash -s -- --latest
```

If Go is already installed, add `--update` to replace it.

## :package: Install a custom Go version

Pass the `--version` option into the script including the version that you wish to install.

##### Example:

```shell
wget -q -O - https://raw.githubusercontent.com/salutgeek/golang-tools-install-script/master/goinstall.sh | bash -s -- --version 1.18

# or you can also specify the patch version
curl -fsSL https://raw.githubusercontent.com/salutgeek/golang-tools-install-script/master/goinstall.sh | bash -s -- --version 1.23.1
```

Since Go 1.21, the first release of a series ends in `.0`: use `1.21.0`, not `1.21`.

## :arrows_counterclockwise: Update

Pass the `--update` option to replace the installed version with the latest one, or with the one given by `--version`:

```shell
curl -fsSL https://raw.githubusercontent.com/salutgeek/golang-tools-install-script/master/goinstall.sh | bash -s -- --update
```

The previous version is replaced only once the new one is downloaded, verified and extracted.

## :no_entry_sign: Uninstall

Pass the `--remove` option into the script:

```shell
wget -q -O - https://raw.githubusercontent.com/salutgeek/golang-tools-install-script/master/goinstall.sh | bash -s -- --remove

# or...
curl -fsSL https://raw.githubusercontent.com/salutgeek/golang-tools-install-script/master/goinstall.sh | bash -s -- --remove
```

This deletes `$GOROOT`, and only when it holds a Go installation. Your workspace (`$GOPATH`) and the variables in your shell profile are kept.

## :pencil: Notes

By default, the script will create `.go` and `go` folders on your home directory and add the needed variables and `PATH` expansion.

`$HOME/.go is the directory where Go will be installed to.`

`$HOME/go is the default workspace directory.`

Read more about the [workspace](http://golang.org/doc/code.html).

Before extracting anything, the script compares the SHA-256 of the download with the one go.dev publishes next to the package (`<package>.sha256`), and stops when they differ or when no checksum is published. It needs `sha256sum`, `shasum` or `openssl` for that. Go versions before 1.7 have no published checksum, so the script no longer installs them.

In order to install Go into another location, set the environment variables `$GOROOT` and `$GOPATH` before (un)installing:

```shell
export GOROOT=/opt/go
export GOPATH=$HOME/projects/go
```
