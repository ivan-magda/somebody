PREFIX ?= $(HOME)/.local
override STAGE := .build/Somebody
ARCHIVE := .build/somebody-macos-arm64.tar.gz

.PHONY: all build test install package

all: build

build:
	swift build -c release --product somebody
	@rm -rf "$(STAGE)/SomebodyHelper.app" "$(STAGE)/SimulatorAccess" "$(STAGE)/Assets" "$(STAGE)/skills"
	@mkdir -p "$(STAGE)"
	cp "$$(swift build -c release --show-bin-path)/somebody" "$(STAGE)/"
	./Scripts/build-helper.sh "$(STAGE)/SomebodyHelper.app"
	./Scripts/build-access.sh "$(STAGE)/SimulatorAccess"
	cp -R Assets skills "$(STAGE)/"
	cp Scripts/install.sh README.md "$(STAGE)/"

test: build
	swift test
	./Scripts/check-cli.sh

install: build
	PREFIX="$(PREFIX)" "$(STAGE)/install.sh"

package: build
	COPYFILE_DISABLE=1 tar --exclude='.DS_Store' -czf "$(ARCHIVE)" -C .build \
		Somebody/somebody Somebody/SomebodyHelper.app Somebody/Assets Somebody/skills \
		Somebody/SimulatorAccess Somebody/install.sh Somebody/README.md
	./Scripts/check-package.sh "$(ARCHIVE)"
	shasum -a 256 "$(ARCHIVE)"
