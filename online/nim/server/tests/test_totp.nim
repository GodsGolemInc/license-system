## BDD Tests for TOTP Module
## Tests Base32 encoding/decoding, TOTP generation and verification
## RFC 6238 compliance testing
## Following t-wada's TDD methodology

import std/[unittest, times, strutils]
import ../src/totp

suite "TOTP Module - Base32 Encoding":
  test "should encode empty bytes to empty string":
    let encoded = base32Encode([])
    check(encoded == "")

  test "should encode single byte":
    let encoded = base32Encode([byte(0x48)])  # 'H'
    check(encoded.len > 0)

  test "should encode known test vector":
    # "Hello" in ASCII = [72, 101, 108, 108, 111]
    let bytes: seq[byte] = @[byte(72), byte(101), byte(108), byte(108), byte(111)]
    let encoded = base32Encode(bytes)
    check(encoded == "JBSWY3DP")

  test "should only use valid Base32 characters":
    let bytes: seq[byte] = @[byte(255), byte(0), byte(128), byte(64)]
    let encoded = base32Encode(bytes)
    for c in encoded:
      check(c in "ABCDEFGHIJKLMNOPQRSTUVWXYZ234567")

suite "TOTP Module - Base32 Decoding":
  test "should decode empty string to empty bytes":
    let decoded = base32Decode("")
    check(decoded.len == 0)

  test "should decode known test vector":
    let decoded = base32Decode("JBSWY3DP")
    check(decoded.len == 5)
    check(decoded[0] == byte(72))   # 'H'
    check(decoded[1] == byte(101))  # 'e'
    check(decoded[2] == byte(108))  # 'l'
    check(decoded[3] == byte(108))  # 'l'
    check(decoded[4] == byte(111))  # 'o'

  test "should handle lowercase input":
    let decoded = base32Decode("jbswy3dp")
    check(decoded.len == 5)

  test "should skip padding characters":
    let decoded = base32Decode("JBSWY3DP====")
    check(decoded.len == 5)

  test "should skip invalid characters":
    let decoded = base32Decode("JBSWY3DP!@#$")
    check(decoded.len == 5)

suite "TOTP Module - Base32 Roundtrip":
  test "should encode and decode to original":
    let original: seq[byte] = @[byte(1), byte(2), byte(3), byte(4), byte(5)]
    let encoded = base32Encode(original)
    let decoded = base32Decode(encoded)
    check(decoded == original)

  test "should handle various byte lengths":
    for length in 1..20:
      var bytes: seq[byte] = @[]
      for i in 0..<length:
        bytes.add(byte(i * 13 mod 256))
      let encoded = base32Encode(bytes)
      let decoded = base32Decode(encoded)
      check(decoded == bytes)

suite "TOTP Module - Secret Generation":
  test "should generate non-empty secret":
    let secret = generateTotpSecret()
    check(secret.len > 0)

  test "should generate Base32 encoded secret":
    let secret = generateTotpSecret()
    for c in secret:
      check(c in "ABCDEFGHIJKLMNOPQRSTUVWXYZ234567")

  test "should generate unique secrets":
    let secret1 = generateTotpSecret()
    let secret2 = generateTotpSecret()
    check(secret1 != secret2)

  test "should decode to correct byte length":
    let secret = generateTotpSecret()
    let decoded = base32Decode(secret)
    check(decoded.len == TOTP_SECRET_LENGTH)

suite "TOTP Module - Code Generation":
  test "should generate 6-digit code":
    let secret = generateTotpSecret()
    let code = generateTotp(secret)
    check(code.len == 6)

  test "should generate numeric code":
    let secret = generateTotpSecret()
    let code = generateTotp(secret)
    for c in code:
      check(c in "0123456789")

  test "should generate consistent code for same counter":
    let secret = generateTotpSecret()
    let counter = getTime().toUnix() div TOTP_PERIOD
    let code1 = generateTotp(secret, counter)
    let code2 = generateTotp(secret, counter)
    check(code1 == code2)

  test "should generate different code for different counter":
    let secret = generateTotpSecret()
    let code1 = generateTotp(secret, 1000)
    let code2 = generateTotp(secret, 1001)
    check(code1 != code2)

  test "should generate different code for different secret":
    let secret1 = generateTotpSecret()
    let secret2 = generateTotpSecret()
    let counter = 12345'i64
    let code1 = generateTotp(secret1, counter)
    let code2 = generateTotp(secret2, counter)
    check(code1 != code2)

  test "should return 000000 for invalid secret":
    let code = generateTotp("")
    check(code == "000000")

  test "should pad code with leading zeros":
    let secret = "AAAAAAAAAAAAAAAA"  # Simple test secret
    let code = generateTotp(secret, 0)
    check(code.len == 6)

suite "TOTP Module - Verification":
  test "should verify current code":
    let secret = generateTotpSecret()
    let code = generateTotp(secret)
    check(verifyTotp(secret, code) == true)

  test "should reject wrong code":
    let secret = generateTotpSecret()
    check(verifyTotp(secret, "000000") == false)

  test "should reject code with wrong length":
    let secret = generateTotpSecret()
    check(verifyTotp(secret, "12345") == false)    # 5 digits
    check(verifyTotp(secret, "1234567") == false)  # 7 digits

  test "should verify code within time window":
    let secret = generateTotpSecret()
    let currentCounter = getTime().toUnix() div TOTP_PERIOD
    let previousCode = generateTotp(secret, currentCounter - 1)
    let nextCode = generateTotp(secret, currentCounter + 1)
    # With window=1, both should be valid
    check(verifyTotp(secret, previousCode, window = 1) == true)
    check(verifyTotp(secret, nextCode, window = 1) == true)

  test "should reject code outside time window":
    let secret = generateTotpSecret()
    let currentCounter = getTime().toUnix() div TOTP_PERIOD
    let farFutureCode = generateTotp(secret, currentCounter + 10)
    check(verifyTotp(secret, farFutureCode, window = 1) == false)

  test "should respect custom window size":
    let secret = generateTotpSecret()
    let currentCounter = getTime().toUnix() div TOTP_PERIOD
    let futureCode = generateTotp(secret, currentCounter + 3)
    check(verifyTotp(secret, futureCode, window = 1) == false)  # Outside window
    check(verifyTotp(secret, futureCode, window = 3) == true)   # Inside window

suite "TOTP Module - URI Generation":
  test "should generate valid otpauth URI":
    let secret = generateTotpSecret()
    let uri = getTotpUri(secret, "test@example.com")
    check(uri.startsWith("otpauth://totp/"))

  test "should include email in URI":
    let secret = generateTotpSecret()
    let uri = getTotpUri(secret, "test@example.com")
    check("test@example.com" in uri)

  test "should include secret in URI":
    let secret = generateTotpSecret()
    let uri = getTotpUri(secret, "test@example.com")
    check(("secret=" & secret) in uri)

  test "should include default issuer":
    let secret = generateTotpSecret()
    let uri = getTotpUri(secret, "test@example.com")
    check("issuer=LicenseSystem" in uri)

  test "should include custom issuer":
    let secret = generateTotpSecret()
    let uri = getTotpUri(secret, "test@example.com", "MyApp")
    check("issuer=MyApp" in uri)
    check("MyApp:test@example.com" in uri)

  test "should specify SHA1 algorithm":
    let secret = generateTotpSecret()
    let uri = getTotpUri(secret, "test@example.com")
    check("algorithm=SHA1" in uri)

  test "should specify 6 digits":
    let secret = generateTotpSecret()
    let uri = getTotpUri(secret, "test@example.com")
    check("digits=6" in uri)

  test "should specify 30 second period":
    let secret = generateTotpSecret()
    let uri = getTotpUri(secret, "test@example.com")
    check("period=30" in uri)

suite "TOTP Module - Constants":
  test "should have 6 digit codes":
    check(TOTP_DIGITS == 6)

  test "should have 30 second period":
    check(TOTP_PERIOD == 30)

  test "should have 20 byte secret length":
    check(TOTP_SECRET_LENGTH == 20)
