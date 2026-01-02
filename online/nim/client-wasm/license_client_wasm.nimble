# Package

version       = "1.0.0"
author        = "GodsGolemInc"
description   = "License client compiled to WebAssembly for browser extensions"
license       = "MIT"
srcDir        = "src"

# Dependencies

requires "nim >= 2.0.0"
requires "nimcrypto >= 0.6.0"

# Tasks

task wasm, "Build WebAssembly module":
  exec "nim js -d:release -d:danger --opt:size -o:browser-extension/wasm/license_client.js src/license_client.nim"

task test, "Run tests (native)":
  exec "nim c -r src/license_client.nim"

task clean, "Clean build artifacts":
  exec "rm -rf browser-extension/wasm/*.js browser-extension/wasm/*.wasm nimcache/"

task package, "Package browser extension":
  exec "cd browser-extension && zip -r ../license-system-extension.zip *"
