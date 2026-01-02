## Auth Service - Authentication Logic
## Business logic for license activation and validation

import std/[strutils, times, options, json]
import ../../shared/types/types
import crypto, database

type
  ActivationResult* = object
    success*: bool
    licenseId*: string
    activationKey*: string
    planType*: PlanType
    expiresAt*: string
    signature*: string
    errorCode*: string
    errorMessage*: string

  ValidationResult* = object
    success*: bool
    status*: LicenseValidationStatus
    premium*: bool
    planType*: PlanType
    limits*: PlanLimits
    features*: PlanFeatures
    signature*: string
    errorCode*: string
    errorMessage*: string

  AuthService* = ref object
    db: Database
    crypto: CryptoService

# Constants
const
  MAX_LOGIN_ATTEMPTS = 5
  LOGIN_ATTEMPT_WINDOW_MINUTES = 15
  LICENSE_VALIDITY_DAYS = 365

# ============================================================
# Constructor
# ============================================================

proc newAuthService*(db: Database, crypto: CryptoService): AuthService =
  ## Create new authentication service
  result = AuthService(
    db: db,
    crypto: crypto
  )

# ============================================================
# Helper Functions
# ============================================================

proc checkLoginAttempts(self: AuthService, email, ipAddress: string): bool =
  ## Check if login attempts exceed threshold
  ## Returns true if allowed, false if rate limited
  let windowStart = now() - initDuration(minutes = LOGIN_ATTEMPT_WINDOW_MINUTES)
  let windowStartStr = windowStart.format("yyyy-MM-dd HH:mm:ss")

  let attempts = self.db.countLoginAttempts(email, ipAddress, windowStartStr)

  return attempts < MAX_LOGIN_ATTEMPTS

proc recordLoginAttempt(self: AuthService, email, ipAddress, userAgent: string, success: bool, failureReason: string = "") =
  ## Record a login attempt
  self.db.recordLoginAttempt(email, ipAddress, userAgent, success, failureReason)

proc getPlanLimits(planType: PlanType): PlanLimits =
  ## Get rate limits for a plan type
  case planType
  of ptFree:
    PlanLimits(
      maxRequestsPerHour: 10,
      maxMessageLength: 100
    )
  of ptPremiumMonthly:
    PlanLimits(
      maxRequestsPerHour: 1000,
      maxMessageLength: 10000
    )
  of ptEnterpriseMonthly:
    PlanLimits(
      maxRequestsPerHour: 10000,
      maxMessageLength: 1000000
    )

proc getPlanFeatures(planType: PlanType): PlanFeatures =
  ## Get features for a plan type
  case planType
  of ptFree:
    PlanFeatures(
      advancedEcho: false,
      bulkOperations: false,
      prioritySupport: false,
      customIntegrations: false,
      analytics: false,
      dedicatedSupport: none(bool)
    )
  of ptPremiumMonthly:
    PlanFeatures(
      advancedEcho: true,
      bulkOperations: true,
      prioritySupport: true,
      customIntegrations: false,
      analytics: true,
      dedicatedSupport: none(bool)
    )
  of ptEnterpriseMonthly:
    PlanFeatures(
      advancedEcho: true,
      bulkOperations: true,
      prioritySupport: true,
      customIntegrations: true,
      analytics: true,
      dedicatedSupport: some(true)
    )

# ============================================================
# Main Authentication Functions
# ============================================================

proc activateLicense*(self: AuthService, email, password, clientId, ipAddress, userAgent: string): ActivationResult =
  ## Activate a license for a user
  ## Returns ActivationResult with success status and license details or error

  # Check rate limiting
  if not self.checkLoginAttempts(email, ipAddress):
    self.recordLoginAttempt(email, ipAddress, userAgent, false, "Rate limit exceeded")
    return ActivationResult(
      success: false,
      errorCode: "RATE_LIMIT_EXCEEDED",
      errorMessage: "Too many login attempts. Please try again in " & $LOGIN_ATTEMPT_WINDOW_MINUTES & " minutes."
    )

  # Authenticate user
  let userOpt = self.db.getUserByEmail(email)

  if userOpt.isNone:
    self.recordLoginAttempt(email, ipAddress, userAgent, false, "User not found")
    return ActivationResult(
      success: false,
      errorCode: "INVALID_CREDENTIALS",
      errorMessage: "Invalid email or password"
    )

  let user = userOpt.get

  # Check if user is active
  if not user.isActive:
    self.recordLoginAttempt(email, ipAddress, userAgent, false, "Account inactive")
    return ActivationResult(
      success: false,
      errorCode: "ACCOUNT_INACTIVE",
      errorMessage: "Account is inactive. Please contact support."
    )

  # Verify password
  if not self.crypto.verifyPassword(password, user.passwordHash):
    self.recordLoginAttempt(email, ipAddress, userAgent, false, "Invalid password")
    return ActivationResult(
      success: false,
      errorCode: "INVALID_CREDENTIALS",
      errorMessage: "Invalid email or password"
    )

  # Get active subscription
  let subscriptionOpt = self.db.getActiveSubscription(user.userId)

  if subscriptionOpt.isNone:
    self.recordLoginAttempt(email, ipAddress, userAgent, false, "No active subscription")
    return ActivationResult(
      success: false,
      errorCode: "NO_SUBSCRIPTION",
      errorMessage: "No active subscription found. Please subscribe to a plan."
    )

  let subscription = subscriptionOpt.get

  # Generate JWT token
  let expiresAt = now() + initDuration(days = LICENSE_VALIDITY_DAYS)
  let expiresAtStr = expiresAt.format("yyyy-MM-dd'T'HH:mm:ss'Z'")

  let token = self.crypto.generateJWT(
    user.userId,
    user.email,
    subscription.planType,
    LICENSE_VALIDITY_DAYS
  )

  # Create or update license
  let licenseId = self.db.createOrUpdateLicense(
    subscription.subscriptionId,
    clientId,
    token,
    ipAddress,
    userAgent,
    expiresAtStr
  )

  # Update last login
  self.db.updateLastLogin(user.userId)

  # Record successful login
  self.recordLoginAttempt(email, ipAddress, userAgent, true)

  # Generate response signature
  let responseData = $(%* {
    "license_id": licenseId,
    "activation_key": token,
    "plan_type": $subscription.planType,
    "expires_at": expiresAtStr
  })
  let signature = self.crypto.signData(responseData)

  # Return success result
  return ActivationResult(
    success: true,
    licenseId: licenseId,
    activationKey: token,
    planType: subscription.planType,
    expiresAt: expiresAtStr,
    signature: signature
  )

proc validateLicense*(self: AuthService, activationKey: string): ValidationResult =
  ## Validate a license activation key (JWT token)
  ## Returns ValidationResult with license status and plan details or error

  # Verify JWT token
  let payloadOpt = self.crypto.verifyJWT(activationKey)

  if payloadOpt.isNone:
    return ValidationResult(
      success: false,
      status: lvsInvalid,
      premium: false,
      planType: ptFree,
      limits: getPlanLimits(ptFree),
      features: getPlanFeatures(ptFree),
      errorCode: "INVALID_TOKEN",
      errorMessage: "Invalid or expired activation key"
    )

  let payload = payloadOpt.get

  # Check if token is expired
  let currentTime = now().toTime.toUnix
  if payload.exp < currentTime:
    return ValidationResult(
      success: false,
      status: lvsExpired,
      premium: false,
      planType: ptFree,
      limits: getPlanLimits(ptFree),
      features: getPlanFeatures(ptFree),
      errorCode: "TOKEN_EXPIRED",
      errorMessage: "Activation key has expired"
    )

  # Get license from database
  let licenseOpt = self.db.getLicenseByActivationKey(activationKey)

  if licenseOpt.isNone:
    return ValidationResult(
      success: false,
      status: lvsInvalid,
      premium: false,
      planType: ptFree,
      limits: getPlanLimits(ptFree),
      features: getPlanFeatures(ptFree),
      errorCode: "LICENSE_NOT_FOUND",
      errorMessage: "License not found in database"
    )

  let license = licenseOpt.get

  # Check if license is active
  if not license.isActive:
    return ValidationResult(
      success: false,
      status: lvsInvalid,
      premium: false,
      planType: ptFree,
      limits: getPlanLimits(ptFree),
      features: getPlanFeatures(ptFree),
      errorCode: "LICENSE_REVOKED",
      errorMessage: "License has been revoked"
    )

  # Update validation timestamp and count
  self.db.updateLicenseValidation(license.licenseId)

  # Determine if premium
  let isPremium = payload.plan != ptFree

  # Get plan limits and features
  let limits = getPlanLimits(payload.plan)
  let features = getPlanFeatures(payload.plan)

  # Generate response signature
  let responseData = $(%* {
    "status": "valid",
    "premium": isPremium,
    "plan_type": $payload.plan
  })
  let signature = self.crypto.signData(responseData)

  # Return success result
  return ValidationResult(
    success: true,
    status: lvsValid,
    premium: isPremium,
    planType: payload.plan,
    limits: limits,
    features: features,
    signature: signature
  )
