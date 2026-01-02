## Shared Types for License System
## Common data structures used by both server and client

import std/[json, times, tables]

type
  PlanType* = enum
    ptFree = "free"
    ptPremium = "premium_monthly"
    ptEnterprise = "enterprise_monthly"

  LicenseStatus* = enum
    lsActive = "active"
    lsExpired = "expired"
    lsCancelled = "cancelled"
    lsSuspended = "suspended"

  ActivationRequest* = object
    email*: string
    password*: string
    clientId*: string
    deviceFingerprint*: string

  ActivationResponse* = object
    status*: string
    licenseId*: string
    activationKey*: string  # JWT
    planType*: PlanType
    expiresAt*: DateTime
    message*: string
    signature*: string

  ValidationRequest* = object
    activationKey*: string

  ValidationResponse* = object
    status*: string
    premium*: bool
    planType*: PlanType
    userId*: string
    limits*: RateLimits
    features*: Features
    timestamp*: int64
    signature*: string

  RateLimits* = object
    maxRequestsPerHour*: int
    maxRequestsPerDay*: int
    maxMessageLength*: int

  Features* = object
    echo*: bool
    advancedEcho*: bool
    bulkOperation*: bool
    priority*: bool

  EchoRequest* = object
    message*: string

  EchoResponse* = object
    original*: string
    echo*: string
    length*: int
    plan*: string
    timestamp*: DateTime
    premiumFeaturesUsed*: bool
    signature*: string

  ErrorResponse* = object
    error*: string
    code*: string
    details*: JsonNode

# Helper functions
proc getPlanLimits*(plan: PlanType): RateLimits =
  case plan
  of ptFree:
    result = RateLimits(
      maxRequestsPerHour: 10,
      maxRequestsPerDay: 100,
      maxMessageLength: 100
    )
  of ptPremium:
    result = RateLimits(
      maxRequestsPerHour: 1000,
      maxRequestsPerDay: 10000,
      maxMessageLength: 10000
    )
  of ptEnterprise:
    result = RateLimits(
      maxRequestsPerHour: int.high,
      maxRequestsPerDay: int.high,
      maxMessageLength: 1000000
    )

proc getPlanFeatures*(plan: PlanType): Features =
  case plan
  of ptFree:
    result = Features(
      echo: true,
      advancedEcho: false,
      bulkOperation: false,
      priority: false
    )
  of ptPremium:
    result = Features(
      echo: true,
      advancedEcho: true,
      bulkOperation: true,
      priority: false
    )
  of ptEnterprise:
    result = Features(
      echo: true,
      advancedEcho: true,
      bulkOperation: true,
      priority: true
    )

proc toJson*(limits: RateLimits): JsonNode =
  %* {
    "max_requests_per_hour": limits.maxRequestsPerHour,
    "max_requests_per_day": limits.maxRequestsPerDay,
    "max_message_length": limits.maxMessageLength
  }

proc toJson*(features: Features): JsonNode =
  %* {
    "echo": features.echo,
    "advancedEcho": features.advancedEcho,
    "bulkOperation": features.bulkOperation,
    "priority": features.priority
  }
