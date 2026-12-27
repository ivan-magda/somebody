PREFIX ?= $(HOME)/.local
STAGE := .build/Somebody

.PHONY: all build test install package

all: build

build:
	swift build -c release --product somebody
	@mkdir -p "$(STAGE)"
	cp "$$(swift build -c release --show-bin-path)/somebody" "$(STAGE)/"
	./Scripts/build-helper.sh "$(STAGE)/SomebodyHelper.app"
	@rm -rf "$(STAGE)/Assets" "$(STAGE)/skills"
	cp -R Assets skills "$(STAGE)/"
	cp Scripts/install.sh README.md "$(STAGE)/"

test: build
	swift test
	./Scripts/check-cli.sh

install: build
	PREFIX="$(PREFIX)" "$(STAGE)/install.sh"

package: build
	COPYFILE_DISABLE=1 tar -C .build -czf .build/somebody-macos-arm64.tar.gz Somebody
	shasum -a 256 .build/somebody-macos-arm64.tar.gz
