#!/bin/bash
set -e
IMAGE_PATH=$1
mkdir -p Execon.iconset
sips -s format png -z 16 16     "${IMAGE_PATH}" --out Execon.iconset/icon_16x16.png
sips -s format png -z 32 32     "${IMAGE_PATH}" --out Execon.iconset/icon_16x16@2x.png
sips -s format png -z 32 32     "${IMAGE_PATH}" --out Execon.iconset/icon_32x32.png
sips -s format png -z 64 64     "${IMAGE_PATH}" --out Execon.iconset/icon_32x32@2x.png
sips -s format png -z 128 128   "${IMAGE_PATH}" --out Execon.iconset/icon_128x128.png
sips -s format png -z 256 256   "${IMAGE_PATH}" --out Execon.iconset/icon_128x128@2x.png
sips -s format png -z 256 256   "${IMAGE_PATH}" --out Execon.iconset/icon_256x256.png
sips -s format png -z 512 512   "${IMAGE_PATH}" --out Execon.iconset/icon_256x256@2x.png
sips -s format png -z 512 512   "${IMAGE_PATH}" --out Execon.iconset/icon_512x512.png
sips -s format png -z 1024 1024 "${IMAGE_PATH}" --out Execon.iconset/icon_512x512@2x.png
iconutil -c icns Execon.iconset -o AppIcon.icns
rm -r Execon.iconset
echo "AppIcon.icns created."
