.PHONY: build check run install package engine

VERSION ?=

build:
	swift build

check:
	swift test
	bash -n script/build_and_run.sh
	bash -n script/engine_version.sh
	bash -n script/fetch_engine.sh
	@# The settings panel sources are mirrored by hand from cc: and ato?. No repository depends on
	@# another, so this only compares the copies when a cc: checkout sits beside this one.
	@if [ -d ../cc/Sources/CC/Shared ] && ! diff -r Sources/Nee/Shared ../cc/Sources/CC/Shared; then \
		echo "Sources/Nee/Shared differs from cc:'s Sources/CC/Shared. Apply the change to every copy." >&2; \
		exit 1; \
	fi

run:
	./script/build_and_run.sh run

install:
	./script/build_and_run.sh install

package:
	NEE_VERSION="$(VERSION)" ./script/build_and_run.sh package

engine:
	./script/fetch_engine.sh
