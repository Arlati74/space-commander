#!/bin/sh
# Builds ../build/SpaceCommanderLauncher.exe on any system with Go.
# Extra arguments go to "go build". The same commit gives the same file.
#
# The symbols stay in on purpose, though the file is larger with them. Microsoft
# Defender is known to take Go programs built with -s -w for malware:
# https://groups.google.com/g/golang-nuts/c/Au1FbtTZzbk
set -e
cd "$(dirname "$0")"
version=$(sed -n 's/^const version = "\(.*\)"$/\1/p' app.go)
go run github.com/tc-hib/go-winres@v0.3.3 make --arch amd64 --product-version "$version" --file-version "$version"
mkdir -p ../build
GOOS=windows GOARCH=amd64 CGO_ENABLED=0 go build -trimpath -o ../build/SpaceCommanderLauncher.exe "$@" -ldflags "-H windowsgui $LDFLAGS"
rm -f rsrc_windows_*.syso
