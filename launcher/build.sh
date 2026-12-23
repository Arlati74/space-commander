#!/bin/sh
# Builds ../build/SpaceCommanderLauncher.exe on any system with Go.
# Extra arguments go to "go build".
set -e
cd "$(dirname "$0")"
version=$(sed -n 's/^const version = "\(.*\)"$/\1/p' app.go)
go run github.com/tc-hib/go-winres@v0.3.3 simply --arch amd64 --icon art/icon.png --manifest gui \
	--product-name "Space Commander" --file-description "Space Commander Launcher" \
	--product-version "$version" --file-version "$version" --original-filename SpaceCommanderLauncher.exe
mkdir -p ../build
GOOS=windows GOARCH=amd64 CGO_ENABLED=0 go build -trimpath -o ../build/SpaceCommanderLauncher.exe "$@" -ldflags "-s -w -H windowsgui $LDFLAGS"
rm -f rsrc_windows_*.syso
