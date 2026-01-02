# Package

version       = "0.0.1"
author        = "GodsGolemInc"
description   = "Commercial-grade license authentication server with ECDSA P-256 signatures"
license       = "Apache-2.0"
srcDir        = "src"
bin           = @["main"]
binDir        = "bin"

# Dependencies

requires "nim >= 2.0.0"
requires "jester >= 0.6.0"
requires "jwt >= 0.2.0"
requires "bcrypt >= 0.2.1"
requires "nimcrypto >= 0.6.0"
requires "db_connector"

# Tasks

task build, "Build the license server":
  exec "nim c -d:release -o:bin/license_server src/main.nim"

task dev, "Run in development mode":
  exec "nim c -r src/main.nim"

task test, "Run tests":
  exec "nim c -r tests/test_all.nim"

task clean, "Clean build artifacts":
  exec "rm -rf bin/ nimcache/"
