## License Client for WebAssembly
## Browser extension compatible implementation

import std/[json, strutils, times, asyncdispatch, httpclient, base64]
when defined(js) or defined(wasm):
  import std/[jsffi, dom]

type
  LicenseClient* = ref object
    serverUrl*: string
    activationKey*: string
    publicKey*: string
    licenseData*: JsonNode

# ===== WebAssembly/JavaScript Interop =====

when defined(js):
  proc alert*(msg: cstring) {.importjs: "alert(@)".}
  proc consoleLog*(msg: cstring) {.importjs: "console.log(@)".}
  proc localStorage*(): JsObject {.importjs: "window.localStorage".}
  proc getItem*(storage: JsObject, key: cstring): cstring {.importjs: "#.getItem(@)".}
  proc setItem*(storage: JsObject, key, value: cstring) {.importjs: "#.setItem(@, @)".}
  proc removeItem*(storage: JsObject, key: cstring) {.importjs: "#.removeItem(@)".}

  proc fetch*(url: cstring, options: JsObject): Future[JsObject] {.importjs: "fetch(@, @)".}
  proc json*(response: JsObject): Future[JsObject] {.importjs: "#.json()".}
  proc text*(response: JsObject): Future[cstring] {.importjs: "#.text()".}

# ===== License Management =====

proc newLicenseClient*(serverUrl: string): LicenseClient =
  ## Create new license client
  result = LicenseClient(
    serverUrl: serverUrl,
    publicKey: ""  # Will be loaded from server or bundled
  )

  # Try to load saved license
  when defined(js):
    let storage = localStorage()
    let saved = storage.getItem("license_data")
    if not saved.isNil and $saved != "":
      try:
        result.licenseData = parseJson($saved)
        result.activationKey = result.licenseData["activation_key"].getStr()
      except:
        discard

proc saveToLocalStorage(self: LicenseClient) =
  ## Save license to browser localStorage
  when defined(js):
    let storage = localStorage()
    if not self.licenseData.isNil:
      storage.setItem("license_data", cstring($self.licenseData))

proc clearLocalStorage(self: LicenseClient) =
  ## Clear saved license
  when defined(js):
    let storage = localStorage()
    storage.removeItem("license_data")

proc activateLicense*(self: LicenseClient, email, password: string): Future[JsonNode] {.async.} =
  ## Activate license with email and password
  when defined(js):
    let requestBody = %*{
      "email": email,
      "password": password,
      "client_id": "browser-extension-001",
      "device_fingerprint": "browser-" & $now().toTime().toUnix()
    }

    let options = newJsObject()
    options.`method` = cstring"POST"
    options.headers = newJsObject()
    options.headers.`Content-Type` = cstring"application/json"
    options.body = cstring($requestBody)

    let response = await fetch(cstring(self.serverUrl & "/api/v1/license/activate"), options)
    let data = await response.json()

    result = parseJson($data)

    # Verify signature
    if not self.verifySignature(result):
      raise newException(ValueError, "Signature verification failed")

    # Save license data
    self.licenseData = result
    self.activationKey = result["activation_key"].getStr()
    self.saveToLocalStorage()

  else:
    # Non-JS/WASM environment (for testing)
    var client = newHttpClient()
    let body = $(%*{
      "email": email,
      "password": password,
      "client_id": "nim-client-001"
    })

    let response = await client.postContent(
      self.serverUrl & "/api/v1/license/activate",
      body,
      contentType = "application/json"
    )

    result = parseJson(response)

proc validateLicense*(self: LicenseClient): Future[JsonNode] {.async.} =
  ## Validate current license
  if self.activationKey == "":
    raise newException(ValueError, "No activation key found")

  when defined(js):
    let options = newJsObject()
    options.`method` = cstring"GET"
    options.headers = newJsObject()
    options.headers.`X-Activation-Key` = cstring(self.activationKey)

    let response = await fetch(cstring(self.serverUrl & "/api/v1/license/validate"), options)
    let data = await response.json()

    result = parseJson($data)

    # Verify signature
    if not self.verifySignature(result):
      raise newException(ValueError, "Signature verification failed")

  else:
    var client = newHttpClient()
    client.headers = newHttpHeaders({"X-Activation-Key": self.activationKey})

    let response = await client.getContent(self.serverUrl & "/api/v1/license/validate")
    result = parseJson(response)

proc useEchoService*(self: LicenseClient, message: string): Future[JsonNode] {.async.} =
  ## Use echo service
  when defined(js):
    let requestBody = %*{"message": message}

    let options = newJsObject()
    options.`method` = cstring"POST"
    options.headers = newJsObject()
    options.headers.`Content-Type` = cstring"application/json"
    if self.activationKey != "":
      options.headers.`X-Activation-Key` = cstring(self.activationKey)
    options.body = cstring($requestBody)

    let response = await fetch(cstring(self.serverUrl & "/api/v1/service/echo"), options)
    let data = await response.json()

    result = parseJson($data)

    # Verify signature
    if not self.verifySignature(result):
      raise newException(ValueError, "Signature verification failed")

  else:
    var client = newHttpClient()
    if self.activationKey != "":
      client.headers = newHttpHeaders({"X-Activation-Key": self.activationKey})

    let body = $(%*{"message": message})
    let response = await client.postContent(
      self.serverUrl & "/api/v1/service/echo",
      body,
      contentType = "application/json"
    )

    result = parseJson(response)

proc verifySignature*(self: LicenseClient, data: JsonNode): bool =
  ## Verify ECDSA signature on response
  ## For now, simplified verification

  if not data.hasKey("signature"):
    return false

  let signature = data["signature"].getStr()

  # TODO: Implement actual ECDSA P-256 signature verification
  # This requires:
  # 1. Extract signature from response
  # 2. Remove signature field from data
  # 3. Canonicalize data (sort JSON keys)
  # 4. Hash with SHA256
  # 5. Verify with public key using ECDSA

  # For now, accept all signatures (UNSAFE - for demo only)
  result = true

proc deactivateLicense*(self: LicenseClient) =
  ## Deactivate and clear license
  self.activationKey = ""
  self.licenseData = nil
  self.clearLocalStorage()

# ===== Browser Extension Exports =====

when defined(js):
  # Export functions to JavaScript
  {.emit: """
  window.LicenseClient = {
    activate: function(serverUrl, email, password) {
      var client = `newLicenseClient`(serverUrl);
      return `activateLicense`(client, email, password);
    },
    validate: function(serverUrl, activationKey) {
      var client = `newLicenseClient`(serverUrl);
      client.activationKey = activationKey;
      return `validateLicense`(client);
    },
    echo: function(serverUrl, activationKey, message) {
      var client = `newLicenseClient`(serverUrl);
      client.activationKey = activationKey;
      return `useEchoService`(client, message);
    }
  };
  """.}

# ===== Testing Entry Point =====

when isMainModule and not defined(js):
  import os

  proc test() {.async.} =
    let client = newLicenseClient("http://localhost:3000")

    echo "Testing License Client..."

    # Test activation
    echo "\n1. Activating license..."
    try:
      let result = await client.activateLicense("premium@example.com", "password123")
      echo "✅ Activation successful:"
      echo result.pretty()
    except Exception as e:
      echo "❌ Activation failed: ", e.msg

    # Test validation
    echo "\n2. Validating license..."
    try:
      let result = await client.validateLicense()
      echo "✅ Validation successful:"
      echo result.pretty()
    except Exception as e:
      echo "❌ Validation failed: ", e.msg

    # Test echo service
    echo "\n3. Using echo service..."
    try:
      let result = await client.useEchoService("Hello from Nim client!")
      echo "✅ Echo successful:"
      echo result.pretty()
    except Exception as e:
      echo "❌ Echo failed: ", e.msg

  waitFor test()
