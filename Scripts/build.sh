#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p .build/cache
flags=(-j 4 -swift-version 5 -module-cache-path .build/cache)
sources=(Sources/{App,Models,Services,Views}/*.swift)
if [[ ${1:-} == test || ${1:-} == benchmark ]]; then
  tests=()
  for f in "${sources[@]}"; do
    [[ "$f" == Sources/App/main.swift ]] || tests+=("$f")
  done
  if [[ $1 == benchmark ]]; then
    swiftc "${flags[@]}" -O -whole-module-optimization "${tests[@]}" Tests/Performance/main.swift -o .build/Performance
    .build/Performance
  else
    swiftc "${flags[@]}" "${tests[@]}" Tests/main.swift -o .build/Tests
    .build/Tests
  fi
  exit
fi
app=.build/DeskList.app
mkdir -p "$app/Contents/MacOS"
cp Resources/Info.plist "$app/Contents/"
swiftc "${flags[@]}" -O -whole-module-optimization "${sources[@]}" -o "$app/Contents/MacOS/DeskList"
codesign --force --sign - "$app"
codesign --verify --strict "$app"
