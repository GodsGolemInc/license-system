## BDD Tests for Types Module
## Tests plan types, rate limits, features, and JSON conversion
## Following t-wada's TDD methodology

import std/[unittest, json]
import ../../shared/types

suite "Types Module - PlanType enum":
  test "should define free plan":
    check($ptFree == "free")

  test "should define premium plan":
    check($ptPremium == "premium_monthly")

  test "should define enterprise plan":
    check($ptEnterprise == "enterprise_monthly")

suite "Types Module - LicenseStatus enum":
  test "should define active status":
    check($lsActive == "active")

  test "should define expired status":
    check($lsExpired == "expired")

  test "should define cancelled status":
    check($lsCancelled == "cancelled")

  test "should define suspended status":
    check($lsSuspended == "suspended")

suite "Types Module - getPlanLimits for Free plan":
  test "should return 10 requests per hour":
    let limits = getPlanLimits(ptFree)
    check(limits.maxRequestsPerHour == 10)

  test "should return 100 requests per day":
    let limits = getPlanLimits(ptFree)
    check(limits.maxRequestsPerDay == 100)

  test "should return 100 character message length":
    let limits = getPlanLimits(ptFree)
    check(limits.maxMessageLength == 100)

suite "Types Module - getPlanLimits for Premium plan":
  test "should return 1000 requests per hour":
    let limits = getPlanLimits(ptPremium)
    check(limits.maxRequestsPerHour == 1000)

  test "should return 10000 requests per day":
    let limits = getPlanLimits(ptPremium)
    check(limits.maxRequestsPerDay == 10000)

  test "should return 10000 character message length":
    let limits = getPlanLimits(ptPremium)
    check(limits.maxMessageLength == 10000)

suite "Types Module - getPlanLimits for Enterprise plan":
  test "should return unlimited requests per hour":
    let limits = getPlanLimits(ptEnterprise)
    check(limits.maxRequestsPerHour == int.high)

  test "should return unlimited requests per day":
    let limits = getPlanLimits(ptEnterprise)
    check(limits.maxRequestsPerDay == int.high)

  test "should return 1000000 character message length":
    let limits = getPlanLimits(ptEnterprise)
    check(limits.maxMessageLength == 1000000)

suite "Types Module - getPlanFeatures for Free plan":
  test "should enable basic echo":
    let features = getPlanFeatures(ptFree)
    check(features.echo == true)

  test "should disable advanced echo":
    let features = getPlanFeatures(ptFree)
    check(features.advancedEcho == false)

  test "should disable bulk operation":
    let features = getPlanFeatures(ptFree)
    check(features.bulkOperation == false)

  test "should disable priority":
    let features = getPlanFeatures(ptFree)
    check(features.priority == false)

suite "Types Module - getPlanFeatures for Premium plan":
  test "should enable basic echo":
    let features = getPlanFeatures(ptPremium)
    check(features.echo == true)

  test "should enable advanced echo":
    let features = getPlanFeatures(ptPremium)
    check(features.advancedEcho == true)

  test "should enable bulk operation":
    let features = getPlanFeatures(ptPremium)
    check(features.bulkOperation == true)

  test "should disable priority":
    let features = getPlanFeatures(ptPremium)
    check(features.priority == false)

suite "Types Module - getPlanFeatures for Enterprise plan":
  test "should enable all features including priority":
    let features = getPlanFeatures(ptEnterprise)
    check(features.echo == true)
    check(features.advancedEcho == true)
    check(features.bulkOperation == true)
    check(features.priority == true)

suite "Types Module - RateLimits toJson":
  test "should convert to valid JSON":
    let limits = RateLimits(
      maxRequestsPerHour: 100,
      maxRequestsPerDay: 1000,
      maxMessageLength: 500
    )
    let jsonNode = limits.toJson()
    check(jsonNode["max_requests_per_hour"].getInt() == 100)
    check(jsonNode["max_requests_per_day"].getInt() == 1000)
    check(jsonNode["max_message_length"].getInt() == 500)

  test "should include all required fields":
    let limits = getPlanLimits(ptFree)
    let jsonNode = limits.toJson()
    check(jsonNode.hasKey("max_requests_per_hour"))
    check(jsonNode.hasKey("max_requests_per_day"))
    check(jsonNode.hasKey("max_message_length"))

suite "Types Module - Features toJson":
  test "should convert boolean features to JSON":
    let features = Features(
      echo: true,
      advancedEcho: false,
      bulkOperation: true,
      priority: false
    )
    let jsonNode = features.toJson()
    check(jsonNode["echo"].getBool() == true)
    check(jsonNode["advancedEcho"].getBool() == false)
    check(jsonNode["bulkOperation"].getBool() == true)
    check(jsonNode["priority"].getBool() == false)

  test "should include all feature flags":
    let features = getPlanFeatures(ptEnterprise)
    let jsonNode = features.toJson()
    check(jsonNode.hasKey("echo"))
    check(jsonNode.hasKey("advancedEcho"))
    check(jsonNode.hasKey("bulkOperation"))
    check(jsonNode.hasKey("priority"))
