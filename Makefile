APP = .build/Mac Touch Monitor.app
SWIFT = swiftc -swift-version 5 -module-cache-path .build/cache -target $(shell uname -m)-apple-macosx13.0
CORE = Sources/Swipe.swift Sources/ScrollMotion.swift Sources/TouchProfile.swift Sources/HIDReportParser.swift Sources/DisplayMapper.swift Sources/TouchStateMachine.swift Sources/GestureRecognizer.swift
.PHONY: app install test
app:
	mkdir -p "$(APP)"/Contents/MacOS
	$(SWIFT) -O Sources/*.swift -o "$(APP)"/Contents/MacOS/MacTouchMonitor
	cp Info.plist "$(APP)"/Contents/
	codesign --force --sign - "$(APP)"
	codesign --verify --strict "$(APP)"
install: app
	mkdir -p "$(HOME)/Applications"
	ditto "$(APP)" "$(HOME)/Applications/Mac Touch Monitor.app"
test:
	mkdir -p .build
	$(SWIFT) $(CORE) Tests/main.swift -o .build/check
	.build/check
