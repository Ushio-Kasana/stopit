.PHONY: build release test app run install clean

build:
	swift build

release:
	swift build -c release

test:
	swift test

app:
	./scripts/bundle.sh release

run: app
	open build/STOPit.app

install: app
	mkdir -p "$(HOME)/Applications"
	rm -rf "$(HOME)/Applications/STOPit.app"
	cp -R build/STOPit.app "$(HOME)/Applications/STOPit.app"
	@echo "Installed to $(HOME)/Applications/STOPit.app"

clean:
	rm -rf .build build
