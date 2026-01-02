## TOTP (Time-based One-Time Password) Implementation
## RFC 6238 compliant TOTP for 2FA
## Uses HMAC-SHA1 as per Google Authenticator compatibility

import std/[times, strutils, base64, random, endians]
import nimcrypto/[hmac, sha]

const
  TOTP_DIGITS* = 6
  TOTP_PERIOD* = 30  # seconds
  TOTP_SECRET_LENGTH* = 20  # bytes (160 bits)

# Base32 alphabet (RFC 4648)
const BASE32_ALPHABET = "ABCDEFGHIJKLMNOPQRSTUVWXYZ234567"

proc base32Encode*(data: openArray[byte]): string =
  ## Encode bytes to Base32 (RFC 4648)
  result = ""
  var buffer: uint64 = 0
  var bitsLeft = 0

  for b in data:
    buffer = (buffer shl 8) or uint64(b)
    bitsLeft += 8

    while bitsLeft >= 5:
      bitsLeft -= 5
      let index = int((buffer shr bitsLeft) and 0x1F)
      result.add(BASE32_ALPHABET[index])

  if bitsLeft > 0:
    let index = int((buffer shl (5 - bitsLeft)) and 0x1F)
    result.add(BASE32_ALPHABET[index])

proc base32Decode*(encoded: string): seq[byte] =
  ## Decode Base32 string to bytes
  result = @[]
  var buffer: uint64 = 0
  var bitsLeft = 0

  for c in encoded.toUpperAscii():
    if c == '=':
      continue  # Skip padding

    let index = BASE32_ALPHABET.find(c)
    if index < 0:
      continue  # Skip invalid characters

    buffer = (buffer shl 5) or uint64(index)
    bitsLeft += 5

    if bitsLeft >= 8:
      bitsLeft -= 8
      result.add(byte((buffer shr bitsLeft) and 0xFF))

proc generateTotpSecret*(): string =
  ## Generate a random TOTP secret (Base32 encoded)
  randomize()

  var secretBytes: array[TOTP_SECRET_LENGTH, byte]
  for i in 0..<TOTP_SECRET_LENGTH:
    secretBytes[i] = byte(rand(255))

  result = base32Encode(secretBytes)

proc generateTotp*(secret: string, timeCounter: int64 = 0): string =
  ## Generate TOTP code
  ## If timeCounter is 0, uses current time

  let counter = if timeCounter == 0:
    getTime().toUnix() div TOTP_PERIOD
  else:
    timeCounter

  # Convert counter to big-endian 8-byte array
  var counterBytes: array[8, byte]
  var counterValue = uint64(counter)
  bigEndian64(addr counterBytes[0], addr counterValue)

  # Decode Base32 secret
  let secretBytes = base32Decode(secret)
  if secretBytes.len == 0:
    return "000000"

  # HMAC-SHA1
  var hmacCtx: HMAC[sha1]
  hmacCtx.init(secretBytes)
  hmacCtx.update(counterBytes)
  let hmacResult = hmacCtx.finish()
  let hmacData = hmacResult.data

  # Dynamic truncation (RFC 4226)
  let offset = int(hmacData[19] and 0x0F)
  let code = (
    (int(hmacData[offset] and 0x7F) shl 24) or
    (int(hmacData[offset + 1]) shl 16) or
    (int(hmacData[offset + 2]) shl 8) or
    int(hmacData[offset + 3])
  ) mod 1_000_000

  # Pad to 6 digits
  result = ($code).align(TOTP_DIGITS, '0')

proc verifyTotp*(secret, code: string, window: int = 1): bool =
  ## Verify TOTP code with time window tolerance
  ## window=1 allows ±30 seconds tolerance

  if code.len != TOTP_DIGITS:
    return false

  let currentCounter = getTime().toUnix() div TOTP_PERIOD

  for offset in -window..window:
    let expectedCode = generateTotp(secret, currentCounter + offset)
    if code == expectedCode:
      return true

  return false

proc getTotpUri*(secret, email: string, issuer: string = "LicenseSystem"): string =
  ## Generate otpauth:// URI for QR code generation
  ## Compatible with Google Authenticator, Authy, etc.
  result = "otpauth://totp/" & issuer & ":" & email &
           "?secret=" & secret &
           "&issuer=" & issuer &
           "&algorithm=SHA1" &
           "&digits=" & $TOTP_DIGITS &
           "&period=" & $TOTP_PERIOD

# ===== Testing Helpers =====

when isMainModule:
  # Test TOTP generation
  echo "Testing TOTP implementation..."

  let secret = generateTotpSecret()
  echo "Generated secret: ", secret

  let code = generateTotp(secret)
  echo "Generated code: ", code

  let valid = verifyTotp(secret, code)
  echo "Verification result: ", valid

  let uri = getTotpUri(secret, "test@example.com")
  echo "TOTP URI: ", uri
