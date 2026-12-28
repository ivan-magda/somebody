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

DEMO_NAMES := minji vanya six export
DEMO_FILES := $(foreach name,$(DEMO_NAMES),$(addprefix $(name)-,light.avif dark.avif light.jpg dark.jpg))
DEMO_PROFILES := examples/minji.json examples/six-clips.json
README_ASSETS := $(addprefix .github/demos/,$(DEMO_FILES)) $(DEMO_PROFILES)

package: build
	@mkdir -p "$(STAGE)/.github/demos" "$(STAGE)/examples"
	cp $(addprefix .github/demos/,$(DEMO_FILES)) "$(STAGE)/.github/demos/"
	cp $(DEMO_PROFILES) "$(STAGE)/examples/"
	COPYFILE_DISABLE=1 tar --exclude='.DS_Store' -czf "$(ARCHIVE)" -C .build \
		Somebody/somebody Somebody/SomebodyHelper.app Somebody/Assets Somebody/skills \
		Somebody/SimulatorAccess Somebody/install.sh Somebody/README.md Somebody/LICENSE \
		$(addprefix Somebody/,$(README_ASSETS))
	./Scripts/check-package.sh "$(ARCHIVE)"
	shasum -a 256 "$(ARCHIVE)"
