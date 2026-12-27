#!/bin/zsh
# Builds Pawnter.app and exports the artwork as SVG. Needs only Apple's Command Line Tools.
set -e
cd "${0:A:h}"
swift build -c release
bin=.build/release/Pawnter
app=Pawnter.app
mkdir -p $app/Contents/MacOS $app/Contents/Resources
mkdir -p art
"$bin" --export-art art &
"$bin" --sheet art/overview.png &
"$bin" --icon .build/Pawnter.iconset &
wait
iconutil -c icns .build/Pawnter.iconset -o $app/Contents/Resources/Pawnter.icns
cp Info.plist $app/Contents/Info.plist
cp "$bin" $app/Contents/MacOS/Pawnter
codesign --force --sign - $app
echo "Built $PWD/$app"
