PREFIX ?= $(HOME)/.local
override STAGE := .build/Somebody
SOURCES := Package.swift Sources Tests Helper SimulatorAccess
ARCHIVE := .build/somebody-macos-arm64.tar.gz

.PHONY: all build check format lint test install package

all: build

build:
	swift build -c release --product somebody
	@rm -rf "$(STAGE)/SomebodyHelper.app" "$(STAGE)/SimulatorAccess" "$(STAGE)/Assets" "$(STAGE)/skills"
	@mkdir -p "$(STAGE)"
	xcrun strip -x -o "$(STAGE)/somebody" "$$(swift build -c release --show-bin-path)/somebody"
	./Scripts/build-helper.sh "$(STAGE)/SomebodyHelper.app"
	./Scripts/build-access.sh "$(STAGE)/SimulatorAccess"
	cp -R Assets skills "$(STAGE)/"
	cp Scripts/install.sh README.md LICENSE "$(STAGE)/"

check: lint test

format:
	swift format --in-place --recursive $(SOURCES)

lint:
	swift format lint --strict --recursive $(SOURCES)
	swiftlint --strict --quiet

test: build
	swift test
	./Scripts/check-cli.sh

install: build
	PREFIX="$(PREFIX)" "$(STAGE)/install.sh"

README_IMAGES := vanya-library.png vanya-appointment.png vanya-reminders.png six-clips.png export.png

package: build
	@mkdir -p "$(STAGE)/.github/images"
	cp $(addprefix .github/images/,$(README_IMAGES)) "$(STAGE)/.github/images/"
	COPYFILE_DISABLE=1 tar --exclude='.DS_Store' -czf "$(ARCHIVE)" -C .build \
		Somebody/somebody Somebody/SomebodyHelper.app Somebody/Assets Somebody/skills \
		Somebody/SimulatorAccess Somebody/install.sh Somebody/README.md Somebody/LICENSE \
		$(addprefix Somebody/.github/images/,$(README_IMAGES))
	./Scripts/check-package.sh "$(ARCHIVE)"
	shasum -a 256 "$(ARCHIVE)"
