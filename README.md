# golang-tools-install-script

Bash script to automate installation and removal of single-user Go language tools.

Feel free to change the variables on the beginning to match whatever version of Go you need.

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
curl https://raw.githubusercontent.com/salutgeek/golang-tools-install-script/master/goinstall.sh | bash
```

## :package: Install a custom Go version

Pass the `--version` option into the script including the version that you wish to install.

##### Example:

```shell
wget -q -O - https://raw.githubusercontent.com/salutgeek/golang-tools-install-script/master/goinstall.sh | bash -s -- --version 1.18

# or you can also specify the patch version
curl -L https://raw.githubusercontent.com/salutgeek/golang-tools-install-script/master/goinstall.sh | bash -s -- --version 1.23.1
```

## :no_entry_sign: Uninstall

Pass the `--remove` option into the script:

```shell
wget -q -O - https://raw.githubusercontent.com/salutgeek/golang-tools-install-script/master/goinstall.sh | bash -s -- --remove

# or...
curl -L https://raw.githubusercontent.com/salutgeek/golang-tools-install-script/master/goinstall.sh | bash -s -- --remove
```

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
