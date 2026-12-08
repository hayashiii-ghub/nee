.PHONY: build check run install engine

build:
	swift build

check:
	swift test
	bash -n script/build_and_run.sh
	bash -n script/fetch_engine.sh

run:
	./script/build_and_run.sh run

install:
	./script/build_and_run.sh install

engine:
	./script/fetch_engine.sh
