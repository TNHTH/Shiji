#!/bin/zsh
set -eu
cd "${0:A:h}/.."
dir=$(mktemp -d)
trap 'rm -rf "$dir"' EXIT
swiftc -Osize -D OCR_TEST -I Codec Capture.swift Archive.swift Compact.swift Bench/Storage.swift Codec/libturbojpeg.a -o "$dir/test"
"$dir/test" verify
for caseName in still mixed dynamic; do "$dir/test" "$caseName"; done
