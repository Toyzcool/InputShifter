APP_NAME = InputShifter
APP_DIR = $(APP_NAME).app
MACOS_DIR = $(APP_DIR)/Contents/MacOS
RESOURCES_DIR = $(APP_DIR)/Contents/Resources

SWIFT_SOURCES = InputShifterApp.swift DDCWrapper.swift
OBJC_SOURCES = DDC/i2c.m DDC/ioregistry.m
C_SOURCES = DDC/DDC.c

SWIFT_FLAGS = -import-objc-header DDC/Bridging-Header.h
FRAMEWORKS = -framework Cocoa -framework SwiftUI -framework Carbon -framework IOKit -framework ApplicationServices -F /System/Library/PrivateFrameworks -framework CoreDisplay

all: $(APP_DIR)

$(APP_DIR): $(SWIFT_SOURCES) $(OBJC_SOURCES) $(C_SOURCES)
	mkdir -p $(MACOS_DIR)
	mkdir -p $(RESOURCES_DIR)
	
	clang -c $(OBJC_SOURCES) $(C_SOURCES) -fmodules -Wno-deprecated-declarations -arch arm64 -mmacosx-version-min=12.0
	swiftc $(SWIFT_SOURCES) i2c.o ioregistry.o DDC.o $(SWIFT_FLAGS) $(FRAMEWORKS) -target arm64-apple-macos12.0 -o InputShifter_arm64

	clang -c $(OBJC_SOURCES) $(C_SOURCES) -fmodules -Wno-deprecated-declarations -arch x86_64 -mmacosx-version-min=12.0
	swiftc $(SWIFT_SOURCES) i2c.o ioregistry.o DDC.o $(SWIFT_FLAGS) $(FRAMEWORKS) -target x86_64-apple-macos12.0 -o InputShifter_x86_64
	
	lipo -create -output $(MACOS_DIR)/$(APP_NAME) InputShifter_arm64 InputShifter_x86_64
	
	cp /tmp/AppIcon.icns $(RESOURCES_DIR)/AppIcon.icns
	
	echo '<?xml version="1.0" encoding="UTF-8"?>' > $(APP_DIR)/Contents/Info.plist
	echo '<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">' >> $(APP_DIR)/Contents/Info.plist
	echo '<plist version="1.0">' >> $(APP_DIR)/Contents/Info.plist
	echo '<dict>' >> $(APP_DIR)/Contents/Info.plist
	echo '	<key>CFBundleExecutable</key>' >> $(APP_DIR)/Contents/Info.plist
	echo '	<string>$(APP_NAME)</string>' >> $(APP_DIR)/Contents/Info.plist
	echo '	<key>CFBundleIconFile</key>' >> $(APP_DIR)/Contents/Info.plist
	echo '	<string>AppIcon</string>' >> $(APP_DIR)/Contents/Info.plist
	echo '	<key>CFBundleIdentifier</key>' >> $(APP_DIR)/Contents/Info.plist
	echo '	<string>com.toyz.$(APP_NAME)</string>' >> $(APP_DIR)/Contents/Info.plist
	echo '	<key>CFBundleName</key>' >> $(APP_DIR)/Contents/Info.plist
	echo '	<string>$(APP_NAME)</string>' >> $(APP_DIR)/Contents/Info.plist
	echo '	<key>CFBundlePackageType</key>' >> $(APP_DIR)/Contents/Info.plist
	echo '	<string>APPL</string>' >> $(APP_DIR)/Contents/Info.plist
	echo '	<key>CFBundleShortVersionString</key>' >> $(APP_DIR)/Contents/Info.plist
	echo '	<string>1.0</string>' >> $(APP_DIR)/Contents/Info.plist
	echo '	<key>LSUIElement</key>' >> $(APP_DIR)/Contents/Info.plist
	echo '	<true/>' >> $(APP_DIR)/Contents/Info.plist
	echo '	<key>LSMinimumSystemVersion</key>' >> $(APP_DIR)/Contents/Info.plist
	echo '	<string>12.0</string>' >> $(APP_DIR)/Contents/Info.plist
	echo '	<key>NSAppleEventsUsageDescription</key>' >> $(APP_DIR)/Contents/Info.plist
	echo '	<string>InputShifter needs to control System Events to register itself as a login item on macOS 12.</string>' >> $(APP_DIR)/Contents/Info.plist
	echo '</dict>' >> $(APP_DIR)/Contents/Info.plist
	echo '</plist>' >> $(APP_DIR)/Contents/Info.plist
	
	rm -f *.o InputShifter_arm64 InputShifter_x86_64

clean:
	rm -rf $(APP_DIR) *.o InputShifter_arm64 InputShifter_x86_64
