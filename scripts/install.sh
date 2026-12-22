#!/bin/zsh
# Makes a release build and puts it into /Applications.
# Replaces only an earlier version of this app, never while it is running, and only once the new one is complete.
set -euo pipefail

root=${0:A:h:h}
built=$root/build/$(sed -n 's/^APP_NAME = //p' $root/Config/App.xcconfig).app
name=${built:t:r}
target=/Applications/$name.app
register=/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister

fail() { print -u2 "Not installed: $1"; exit 1 }
identifier() { /usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' $1/Contents/Info.plist 2>/dev/null || true }

check_not_running() {
    local running=(${(f)"$(ps -axo comm=)"})
    (( ! ${running[(Ie)$target/Contents/MacOS/$name]} )) || fail "$name is running. Quit it and try again."
}

check_target() {
    [[ -e $target || -L $target ]] || return 0
    [[ ! -L $target && $(identifier $target) == $(identifier $built) ]] || fail "$target is a different app."
    check_not_running
}

check_not_running
$root/scripts/build-app.sh release

staging=$(mktemp -d /Applications/.$name-install.XXXXXX)
clean_up() {
    [[ -e $target || ! -e $staging/old.app ]] || mv $staging/old.app $target
    rm -rf $staging
}
trap clean_up EXIT
trap 'exit 1' INT TERM HUP
cp -R $built $staging/$name.app
codesign --verify --deep --strict $staging/$name.app

check_target
[[ ! -e $target ]] || mv $target $staging/old.app
mv $staging/$name.app $target

# Projects should open with the installed app, not with the build.
$register -u $built 2>/dev/null || true
$register -f $target
echo "Installed $target"
