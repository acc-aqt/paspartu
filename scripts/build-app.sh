#!/bin/zsh
# Builds the app without xcodebuild, which needs Xcode's first-launch setup (admin rights).
# Uses the same sources and Config/App.xcconfig as Collage.xcodeproj, and adds new interface texts to the string catalog.
# Usage: scripts/build-app.sh [debug|release]
set -euo pipefail

export DEVELOPER_DIR=${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}
root=${0:A:h:h}
configuration=${1:-debug}
package=$root/build/AppPackage
catalog=$root/Collage/Localizable.xcstrings

setting() { sed -n "s/^$1 = //p" $root/Config/App.xcconfig }
name=$(setting APP_NAME)
icon=$(setting ASSETCATALOG_COMPILER_APPICON_NAME)
identifier=local.${${(L)name}//[^a-z0-9]/-}

mkdir -p $package
ln -sfn $root/Collage $package/Collage
cat > $package/Package.swift <<END
// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "App",
    defaultLocalization: "en",
    platforms: [.macOS(.v26)],
    dependencies: [.package(path: "$root/CollageCore")],
    targets: [
        .executableTarget(
            name: "Collage", dependencies: ["CollageCore"], path: "Collage", exclude: ["Localizable.xcstrings", "$icon.icon"],
            swiftSettings: [.defaultIsolation(MainActor.self)]),
    ]
)
END
swift build --package-path $package --configuration $configuration
binaries=$(swift build --package-path $package --configuration $configuration --show-bin-path)

xcrun xcstringstool sync $catalog --stringsdata $package/.build/out/**/${(C)configuration}/Collage*.build/**/*.stringsdata

app=$root/build/$name.app
rm -rf $app
mkdir -p $app/Contents/MacOS $app/Contents/Resources
cp $binaries/Collage $app/Contents/MacOS/$name
xcrun xcstringstool compile $catalog --output-directory $app/Contents/Resources
xcrun actool $root/Collage/$icon.icon --compile $app/Contents/Resources --app-icon $icon --platform macosx \
    --minimum-deployment-target $(setting MACOSX_DEPLOYMENT_TARGET) --output-partial-info-plist $package/Icon.plist \
    --errors --warnings --output-format human-readable-text
info=$app/Contents/Info.plist
cat > $info <<END
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleName</key><string>$name</string>
    <key>CFBundleDisplayName</key><string>$name</string>
    <key>CFBundleExecutable</key><string>$name</string>
    <key>CFBundleIdentifier</key><string>$identifier</string>
    <key>CFBundlePackageType</key><string>APPL</string>
    <key>CFBundleDevelopmentRegion</key><string>en</string>
    <key>CFBundleShortVersionString</key><string>$(setting MARKETING_VERSION)</string>
    <key>CFBundleVersion</key><string>$(setting CURRENT_PROJECT_VERSION)</string>
    <key>LSMinimumSystemVersion</key><string>$(setting MACOSX_DEPLOYMENT_TARGET)</string>
    <key>LSApplicationCategoryType</key><string>$(setting INFOPLIST_KEY_LSApplicationCategoryType)</string>
    <key>NSPrincipalClass</key><string>NSApplication</string>
</dict>
</plist>
END
sed -e "s/\$(APP_NAME)/$name/g" -e "s/\$(PRODUCT_BUNDLE_IDENTIFIER)/$identifier/g" $root/Config/Info.plist > $package/DocumentType.plist
/usr/libexec/PlistBuddy -c "Merge $package/DocumentType.plist" $info
/usr/libexec/PlistBuddy -c "Merge $package/Icon.plist" $info
codesign --force --sign - $app
echo $app
