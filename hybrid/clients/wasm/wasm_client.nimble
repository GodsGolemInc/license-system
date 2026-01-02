# Package

version       = "1.0.0"
author        = "GodsGolemInc"
description   = "WebAssembly client for Hybrid License System"
license       = "MIT"
srcDir        = "src"
bin           = @["wasm_client"]

# Dependencies

requires "nim >= 2.0.0"
requires "jester >= 0.6.0"
requires "jsony >= 1.1.5"

# Tasks

task build, "Build WebAssembly module":
  exec "nim c -d:emscripten -o:dist/license_client.js src/wasm_client.nim"

task buildOptimized, "Build optimized WebAssembly module":
  exec "nim c -d:emscripten -d:release -d:danger --opt:size -o:dist/license_client.js src/wasm_client.nim"

task clean, "Clean build artifacts":
  exec "rm -rf dist/*.js dist/*.wasm dist/*.html"

task demo, "Build and serve demo":
  exec "nimble buildOptimized"
  echo "Open dist/demo.html in a web browser"
