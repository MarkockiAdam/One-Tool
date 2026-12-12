# Short commands for working on One Tool on your Mac.  Type `make help` to see them.
# Every build goes into ./build inside the repo, so everything stays on the same drive (your SSD).

APP      := build/Build/Products/Release/One Tool.app
DEBUGAPP := build/Build/Products/Debug/One Tool.app

.PHONY: help setup project open build run test smoke release reset clean

help:
	@echo "make setup    First time only: checks Xcode, installs XcodeGen, makes the Xcode project"
	@echo "make open     Open the project in Xcode (then press ⌘R)"
	@echo "make build    Build the app (Release, Apple silicon + Intel) and show only errors"
	@echo "make run      Build a Debug copy and open it"
	@echo "make test     Run the engine tests"
	@echo "make smoke    Run the automatic UI test (31 cases, takes ~6 min)"
	@echo "make release  Build, sign, make the .dmg and publish it to the website"
	@echo "make reset    Wipe One Tool's settings so you can test like a brand-new user"
	@echo "make clean    Delete build files"

setup:
	@scripts/setup.sh

project:
	@xcodegen generate --quiet

open: project
	@open OneTool.xcodeproj

build: project
	@scripts/fetch-yt-dlp.sh
	@set -o pipefail; xcodebuild -project OneTool.xcodeproj -scheme OneTool -configuration Release \
	  -derivedDataPath build -destination 'generic/platform=macOS' build 2>&1 \
	  | tee build.log | grep -E "error:|BUILD (SUCCEEDED|FAILED)" | sort -u
	@echo "Full log: build.log"

run: project
	@scripts/fetch-yt-dlp.sh
	@set -o pipefail; xcodebuild -project OneTool.xcodeproj -scheme OneTool -configuration Debug \
	  -derivedDataPath build -destination 'platform=macOS' build 2>&1 \
	  | tee build.log | grep -E "error:|BUILD (SUCCEEDED|FAILED)" | sort -u
	@open "$(DEBUGAPP)"

test:
	@cd Packages/OneToolKit && swift test

smoke: build
	@scripts/smoke-test.sh "$(APP)"

release:
	@scripts/release.sh

reset:
	@scripts/reset-to-fresh.sh

clean:
	@rm -rf build smoke build.log dist
