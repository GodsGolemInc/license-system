# Auth Service for License System (Hybrid Implementation)

version       = "1.0.0"
author        = "Gods & Golem, Inc."
description   = "High-performance authentication service for license system"
license       = "Proprietary"
srcDir        = "src"
bin           = @["auth_service"]
binDir        = "bin"

# Dependencies
requires "nim >= 2.0.0"
requires "jester >= 0.6.0"
requires "bcrypt >= 0.2.1"
requires "jwt >= 0.2.0"
requires "db_connector"

# Tasks
task build, "Build the auth service":
  exec "nim c -d:release --outdir:bin src/main.nim"
  mvFile "bin/main", "bin/auth_service"

task dev, "Build for development (with debug info)":
  exec "nim c -d:debug --outdir:bin src/main.nim"
  mvFile "bin/main", "bin/auth_service"

task run, "Run the auth service":
  exec "JWT_SECRET=dev-secret-minimum-32-chars ./bin/auth_service"

task clean, "Clean build artifacts":
  rmDir "bin"
  mkDir "bin"

task test, "Run tests":
  exec "nim c -r tests/test_auth.nim"
