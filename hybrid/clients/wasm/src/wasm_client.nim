## WebAssembly License Client
## Nim code compiled to WASM for browser-based license management

import std/[json, httpclient, strutils, times, base64]
import jsony

type
  LicenseResponse* = object
    success*: bool
    data*: JsonNode
    error*: JsonNode
    timestamp*: string

  ActivateRequest* = object
    email*: string
    password*: string
    client_id*: string

  ValidationResponse* = object
    valid*: bool
    user_id*: string
    email*: string
    plan*: string
    message*: string

# Global configuration
var apiBaseUrl = "http://localhost:3000"
var activationKey = ""

# Forward declarations for emscripten
when defined(emscripten):
  {.emit: """/*INCLUDESECTION*/
  #include <emscripten.h>
  """.}

# Exported functions for JavaScript

proc setApiUrl*(url: cstring) {.exportc.} =
  ## Set the API Gateway base URL
  apiBaseUrl = $url

proc getApiUrl*(): cstring {.exportc.} =
  ## Get the current API Gateway base URL
  return cstring(apiBaseUrl)

proc setActivationKey*(key: cstring) {.exportc.} =
  ## Store activation key in memory
  activationKey = $key

proc getActivationKey*(): cstring {.exportc.} =
  ## Retrieve stored activation key
  return cstring(activationKey)

proc clearActivationKey*() {.exportc.} =
  ## Clear stored activation key
  activationKey = ""

proc activateLicense*(email: cstring, password: cstring, clientId: cstring): cstring {.exportc.} =
  ## Activate a license and return JSON response
  ## Returns: JSON string with activation result
  try:
    let client = newHttpClient()
    client.headers = newHttpHeaders({"Content-Type": "application/json"})

    let requestBody = %* {
      "email": $email,
      "password": $password,
      "client_id": $clientId
    }

    let response = client.postContent(
      apiBaseUrl & "/api/v1/license/activate",
      $requestBody
    )

    # Parse and store activation key if successful
    let jsonResponse = parseJson(response)
    if jsonResponse{"success"}.getBool(false):
      if jsonResponse.hasKey("data") and jsonResponse["data"].hasKey("activation_key"):
        activationKey = jsonResponse["data"]["activation_key"].getStr()

    return cstring(response)
  except Exception as e:
    let errorJson = %* {
      "success": false,
      "error": {
        "code": "CLIENT_ERROR",
        "message": e.msg
      },
      "timestamp": $now()
    }
    return cstring($errorJson)

proc validateLicense*(key: cstring): cstring {.exportc.} =
  ## Validate a license key and return JSON response
  ## If key is empty, uses stored activation key
  try:
    let tokenToValidate = if ($key).len > 0: $key else: activationKey

    if tokenToValidate.len == 0:
      let errorJson = %* {
        "success": false,
        "error": {
          "code": "NO_KEY",
          "message": "No activation key provided or stored"
        }
      }
      return cstring($errorJson)

    let client = newHttpClient()
    client.headers = newHttpHeaders({
      "Authorization": "Bearer " & tokenToValidate,
      "Content-Type": "application/json"
    })

    let response = client.getContent(apiBaseUrl & "/api/v1/license/validate")
    return cstring(response)
  except Exception as e:
    let errorJson = %* {
      "success": false,
      "error": {
        "code": "CLIENT_ERROR",
        "message": e.msg
      },
      "timestamp": $now()
    }
    return cstring($errorJson)

proc echoService*(message: cstring, key: cstring): cstring {.exportc.} =
  ## Call echo service with a message
  ## Demonstrates plan-based features
  try:
    let tokenToUse = if ($key).len > 0: $key else: activationKey

    if tokenToUse.len == 0:
      let errorJson = %* {
        "success": false,
        "error": {
          "code": "NO_KEY",
          "message": "No activation key provided or stored"
        }
      }
      return cstring($errorJson)

    let client = newHttpClient()
    client.headers = newHttpHeaders({
      "Authorization": "Bearer " & tokenToUse,
      "Content-Type": "application/json"
    })

    let requestBody = %* {
      "message": $message
    }

    let response = client.postContent(
      apiBaseUrl & "/api/v1/service/echo",
      $requestBody
    )

    return cstring(response)
  except Exception as e:
    let errorJson = %* {
      "success": false,
      "error": {
        "code": "CLIENT_ERROR",
        "message": e.msg
      },
      "timestamp": $now()
    }
    return cstring($errorJson)

proc healthCheck*(): cstring {.exportc.} =
  ## Check API Gateway health status
  try:
    let client = newHttpClient()
    let response = client.getContent(apiBaseUrl & "/health")
    return cstring(response)
  except Exception as e:
    let errorJson = %* {
      "success": false,
      "error": {
        "code": "CLIENT_ERROR",
        "message": e.msg
      }
    }
    return cstring($errorJson)

proc getVersion*(): cstring {.exportc.} =
  ## Get WASM client version
  return cstring("1.0.0")

# Main entry point (for emscripten builds)
when isMainModule:
  when defined(emscripten):
    echo "Hybrid License WASM Client v1.0.0 loaded"
  else:
    echo "This module is designed to be compiled to WebAssembly"
    echo "Build with: nim c -d:emscripten -o:license_client.js src/wasm_client.nim"
