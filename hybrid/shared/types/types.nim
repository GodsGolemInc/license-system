## License System - Hybrid Implementation
## Shared Nim Type Definitions
##
## Used by:
## - Auth Service (Nim)
## - WASM Client (Nim)

import std/[json, times, options]

# ============================================================
# User Types
# ============================================================

type
  UserRole* = enum
    urUser = "user"
    urAdmin = "admin"
    urSuperAdmin = "superadmin"

  User* = object
    userId*: string
    email*: string
    passwordHash*: string
    createdAt*: string
    lastLogin*: Option[string]
    isActive*: bool
    role*: UserRole
    updatedAt*: Option[string]
    deletedAt*: Option[string]
    metadata*: Option[JsonNode]

  UserCreateRequest* = object
    email*: string
    password*: string
    role*: Option[UserRole]

  UserUpdateRequest* = object
    email*: Option[string]
    password*: Option[string]
    isActive*: Option[bool]
    role*: Option[UserRole]

# ============================================================
# Subscription Types
# ============================================================

type
  PlanType* = enum
    ptFree = "free"
    ptPremiumMonthly = "premium_monthly"
    ptEnterpriseMonthly = "enterprise_monthly"

  SubscriptionStatus* = enum
    ssActive = "active"
    ssSuspended = "suspended"
    ssCancelled = "cancelled"
    ssExpired = "expired"

  Subscription* = object
    subscriptionId*: string
    userId*: string
    planType*: PlanType
    status*: SubscriptionStatus
    startDate*: string
    endDate*: Option[string]
    createdAt*: Option[string]
    updatedAt*: Option[string]
    cancelledAt*: Option[string]
    renewalDate*: Option[string]
    autoRenew*: bool
    metadata*: Option[JsonNode]

  SubscriptionCreateRequest* = object
    userId*: string
    planType*: PlanType
    startDate*: string
    endDate*: Option[string]

# ============================================================
# License Types
# ============================================================

type
  License* = object
    licenseId*: string
    subscriptionId*: string
    clientId*: string
    activationKey*: string  # JWT token
    activatedAt*: string
    lastValidated*: Option[string]
    validationCount*: int
    isActive*: bool
    deviceFingerprint*: Option[string]
    expiresAt*: Option[string]
    revokedAt*: Option[string]
    revokeReason*: Option[string]
    ipAddress*: Option[string]
    userAgent*: Option[string]
    metadata*: Option[JsonNode]

  LicenseActivateRequest* = object
    email*: string
    password*: string
    clientId*: string

  LicenseActivateResponse* = object
    status*: string  # "activated"
    licenseId*: string
    activationKey*: string
    planType*: PlanType
    expiresAt*: string
    signature*: Option[string]  # ECDSA signature

  LicenseValidationStatus* = enum
    lvsValid = "valid"
    lvsInvalid = "invalid"
    lvsExpired = "expired"

  LicenseValidateResponse* = object
    status*: LicenseValidationStatus
    premium*: bool
    planType*: PlanType
    limits*: PlanLimits
    features*: PlanFeatures
    signature*: Option[string]

# ============================================================
# Plan Types
# ============================================================

type
  PlanLimits* = object
    maxRequestsPerHour*: int
    maxMessageLength*: int

  PlanFeatures* = object
    advancedEcho*: bool
    bulkOperations*: bool
    prioritySupport*: bool
    customIntegrations*: bool
    analytics*: bool
    dedicatedSupport*: Option[bool]

  PlanFeature* = object
    id*: int
    planType*: PlanType
    featureKey*: string
    featureValue*: string
    description*: Option[string]
    createdAt*: string
    updatedAt*: string

# ============================================================
# Rate Limit Types
# ============================================================

type
  RateLimit* = object
    userId*: string
    endpoint*: string
    requestCount*: int
    windowStart*: string
    windowEnd*: string
    ipAddress*: Option[string]
    resetAt*: Option[string]

  RateLimitCheckResult* = object
    allowed*: bool
    current*: int
    limit*: int
    resetAt*: string

# ============================================================
# Audit Log Types
# ============================================================

type
  AuditAction* = enum
    aaLogin = "login"
    aaLogout = "logout"
    aaActivateLicense = "activate_license"
    aaValidateLicense = "validate_license"
    aaCreateUser = "create_user"
    aaUpdateUser = "update_user"
    aaDeleteUser = "delete_user"
    aaCreateSubscription = "create_subscription"
    aaCancelSubscription = "cancel_subscription"
    aaRevokeLicense = "revoke_license"

  ResourceType* = enum
    rtUser = "user"
    rtLicense = "license"
    rtSubscription = "subscription"
    rtSession = "session"

  AuditStatus* = enum
    asSuccess = "success"
    asFailure = "failure"

  ServiceName* = enum
    snApiGateway = "api-gateway"
    snAuthService = "auth-service"
    snAdminService = "admin-service"

  AuditLog* = object
    id*: int
    userId*: Option[string]
    action*: AuditAction
    resourceType*: Option[ResourceType]
    resourceId*: Option[string]
    timestamp*: string
    ipAddress*: Option[string]
    userAgent*: Option[string]
    serviceName*: Option[ServiceName]
    status*: Option[AuditStatus]
    details*: Option[JsonNode]
    metadata*: Option[JsonNode]

  AuditLogCreateRequest* = object
    userId*: Option[string]
    action*: AuditAction
    resourceType*: Option[ResourceType]
    resourceId*: Option[string]
    ipAddress*: Option[string]
    userAgent*: Option[string]
    serviceName*: ServiceName
    status*: AuditStatus
    details*: Option[JsonNode]
    metadata*: Option[JsonNode]

# ============================================================
# Service Health Types
# ============================================================

type
  ServiceHealthStatus* = enum
    shsHealthy = "healthy"
    shsDegraded = "degraded"
    shsUnhealthy = "unhealthy"

  ServiceHealth* = object
    id*: int
    serviceName*: ServiceName
    status*: ServiceHealthStatus
    timestamp*: string
    responseTimeMs*: Option[int]
    memoryUsageMb*: Option[int]
    cpuUsagePercent*: Option[float]
    errorCount*: int
    metadata*: Option[JsonNode]

  HealthCheckResponse* = object
    service*: ServiceName
    status*: ServiceHealthStatus
    timestamp*: string
    uptime*: int64
    version*: string
    metrics*: Option[HealthMetrics]

  HealthMetrics* = object
    responseTime*: int
    memoryUsage*: int
    cpuUsage*: float
    errorCount*: int

# ============================================================
# Session Types
# ============================================================

type
  Session* = object
    sessionId*: string
    userId*: string
    createdAt*: string
    expiresAt*: string
    ipAddress*: Option[string]
    userAgent*: Option[string]
    isActive*: bool
    lastActivity*: string
    metadata*: Option[JsonNode]

# ============================================================
# API Key Types
# ============================================================

type
  ApiKey* = object
    id*: int
    keyId*: string
    keyHash*: string
    serviceName*: string
    createdAt*: string
    expiresAt*: Option[string]
    isActive*: bool
    permissions*: Option[seq[string]]
    metadata*: Option[JsonNode]

# ============================================================
# API Response Types
# ============================================================

type
  ApiError* = object
    code*: string
    message*: string
    details*: Option[JsonNode]

  ApiSuccessResponse*[T] = object
    success*: bool  # always true
    data*: T
    timestamp*: string

  ApiErrorResponse* = object
    success*: bool  # always false
    error*: ApiError
    timestamp*: string

# ============================================================
# Statistics Types
# ============================================================

type
  UserStatistics* = object
    userId*: string
    email*: string
    createdAt*: string
    lastLogin*: Option[string]
    planType*: Option[PlanType]
    licenseCount*: int
    totalValidations*: int

  SystemStatistics* = object
    totalUsers*: int
    activeUsers*: int
    totalLicenses*: int
    activeLicenses*: int
    planDistribution*: JsonNode  # map of PlanType to count
    requestsLastHour*: int
    requestsLastDay*: int
    averageResponseTime*: float

# ============================================================
# Configuration Types
# ============================================================

type
  AuthServiceConfig* = object
    port*: int
    jwtSecret*: string
    dbPath*: string
    privateKeyPath*: string
    publicKeyPath*: string
    serviceSecret*: string

# ============================================================
# Inter-service Communication Types
# ============================================================

type
  ServiceRequest*[T] = object
    serviceId*: string
    serviceSecret*: string
    timestamp*: string
    data*: T

  ServiceResponse*[T] = object
    success*: bool
    data*: Option[T]
    error*: Option[string]
    timestamp*: string

# ============================================================
# JWT Payload Types
# ============================================================

type
  JwtPayload* = object
    userId*: string
    email*: string
    plan*: PlanType
    iat*: int64  # Issued at
    exp*: int64  # Expiration

# ============================================================
# Login Attempt Types
# ============================================================

type
  LoginAttempt* = object
    id*: int
    email*: string
    ipAddress*: string
    attemptTime*: string
    success*: bool
    userAgent*: Option[string]
    failureReason*: Option[string]
    geoLocation*: Option[string]
    metadata*: Option[JsonNode]

# ============================================================
# Echo Service Types (Demo)
# ============================================================

type
  EchoRequest* = object
    message*: string

  EchoResponse* = object
    echo*: string
    plan*: PlanType
    signature*: Option[string]

# ============================================================
# Utility Functions
# ============================================================

proc toPlanType*(s: string): PlanType =
  ## Convert string to PlanType enum
  case s
  of "free": ptFree
  of "premium_monthly": ptPremiumMonthly
  of "enterprise_monthly": ptEnterpriseMonthly
  else: raise newException(ValueError, "Invalid plan type: " & s)

proc `$`*(pt: PlanType): string =
  ## Convert PlanType to string
  case pt
  of ptFree: "free"
  of ptPremiumMonthly: "premium_monthly"
  of ptEnterpriseMonthly: "enterprise_monthly"

proc toUserRole*(s: string): UserRole =
  ## Convert string to UserRole enum
  case s
  of "user": urUser
  of "admin": urAdmin
  of "superadmin": urSuperAdmin
  else: raise newException(ValueError, "Invalid user role: " & s)

proc `$`*(ur: UserRole): string =
  ## Convert UserRole to string
  case ur
  of urUser: "user"
  of urAdmin: "admin"
  of urSuperAdmin: "superadmin"

proc toSubscriptionStatus*(s: string): SubscriptionStatus =
  ## Convert string to SubscriptionStatus enum
  case s
  of "active": ssActive
  of "suspended": ssSuspended
  of "cancelled": ssCancelled
  of "expired": ssExpired
  else: raise newException(ValueError, "Invalid subscription status: " & s)

proc `$`*(ss: SubscriptionStatus): string =
  ## Convert SubscriptionStatus to string
  case ss
  of ssActive: "active"
  of ssSuspended: "suspended"
  of ssCancelled: "cancelled"
  of ssExpired: "expired"
