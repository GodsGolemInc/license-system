/**
 * License System - Hybrid Implementation
 * Shared TypeScript Type Definitions
 *
 * Used by:
 * - API Gateway (JavaScript)
 * - Admin Service (JavaScript)
 * - CLI Client (JavaScript)
 */

// ============================================================
// User Types
// ============================================================

export type UserRole = 'user' | 'admin' | 'superadmin';

export interface User {
  user_id: string;
  email: string;
  password_hash: string;
  created_at: string;
  last_login: string | null;
  is_active: number;  // SQLite boolean (0 or 1)
  role: UserRole;
  updated_at?: string;
  deleted_at?: string | null;
  metadata?: string;  // JSON string
}

export interface UserCreateRequest {
  email: string;
  password: string;
  role?: UserRole;
}

export interface UserUpdateRequest {
  email?: string;
  password?: string;
  is_active?: boolean;
  role?: UserRole;
}

// ============================================================
// Subscription Types
// ============================================================

export type PlanType = 'free' | 'premium_monthly' | 'enterprise_monthly';
export type SubscriptionStatus = 'active' | 'suspended' | 'cancelled' | 'expired';

export interface Subscription {
  subscription_id: string;
  user_id: string;
  plan_type: PlanType;
  status: SubscriptionStatus;
  start_date: string;
  end_date: string | null;
  created_at?: string;
  updated_at?: string;
  cancelled_at?: string | null;
  renewal_date?: string | null;
  auto_renew?: number;  // SQLite boolean
  metadata?: string;  // JSON string
}

export interface SubscriptionCreateRequest {
  user_id: string;
  plan_type: PlanType;
  start_date: string;
  end_date?: string | null;
}

// ============================================================
// License Types
// ============================================================

export interface License {
  license_id: string;
  subscription_id: string;
  client_id: string;
  activation_key: string;  // JWT token
  activated_at: string;
  last_validated: string | null;
  validation_count: number;
  is_active: number;  // SQLite boolean
  device_fingerprint: string | null;
  expires_at?: string | null;
  revoked_at?: string | null;
  revoke_reason?: string | null;
  ip_address?: string | null;
  user_agent?: string | null;
  metadata?: string;  // JSON string
}

export interface LicenseActivateRequest {
  email: string;
  password: string;
  client_id: string;
}

export interface LicenseActivateResponse {
  status: 'activated';
  license_id: string;
  activation_key: string;
  plan_type: PlanType;
  expires_at: string;
  signature?: string;  // ECDSA signature
}

export interface LicenseValidateResponse {
  status: 'valid' | 'invalid' | 'expired';
  premium: boolean;
  plan_type: PlanType;
  limits: PlanLimits;
  features: PlanFeatures;
  signature?: string;
}

// ============================================================
// Plan Types
// ============================================================

export interface PlanLimits {
  maxRequestsPerHour: number;
  maxMessageLength: number;
}

export interface PlanFeatures {
  advancedEcho: boolean;
  bulkOperations: boolean;
  prioritySupport: boolean;
  customIntegrations: boolean;
  analytics: boolean;
  dedicatedSupport?: boolean;
}

export interface PlanFeature {
  id: number;
  plan_type: PlanType;
  feature_key: string;
  feature_value: string;
  description: string | null;
  created_at: string;
  updated_at: string;
}

// ============================================================
// Rate Limit Types
// ============================================================

export interface RateLimit {
  user_id: string;
  endpoint: string;
  request_count: number;
  window_start: string;
  window_end: string;
  ip_address?: string | null;
  reset_at?: string | null;
}

export interface RateLimitCheckResult {
  allowed: boolean;
  current: number;
  limit: number;
  resetAt: string;
}

// ============================================================
// Audit Log Types
// ============================================================

export type AuditAction =
  | 'login'
  | 'logout'
  | 'activate_license'
  | 'validate_license'
  | 'create_user'
  | 'update_user'
  | 'delete_user'
  | 'create_subscription'
  | 'cancel_subscription'
  | 'revoke_license';

export type ResourceType = 'user' | 'license' | 'subscription' | 'session';
export type AuditStatus = 'success' | 'failure';
export type ServiceName = 'api-gateway' | 'auth-service' | 'admin-service';

export interface AuditLog {
  id: number;
  user_id: string | null;
  action: AuditAction;
  resource_type: ResourceType | null;
  resource_id: string | null;
  timestamp: string;
  ip_address: string | null;
  user_agent: string | null;
  service_name: ServiceName | null;
  status: AuditStatus | null;
  details: string | null;  // JSON string
  metadata: string | null;  // JSON string
}

export interface AuditLogCreateRequest {
  user_id?: string;
  action: AuditAction;
  resource_type?: ResourceType;
  resource_id?: string;
  ip_address?: string;
  user_agent?: string;
  service_name: ServiceName;
  status: AuditStatus;
  details?: Record<string, any>;
  metadata?: Record<string, any>;
}

// ============================================================
// Service Health Types
// ============================================================

export interface ServiceHealth {
  id: number;
  service_name: ServiceName;
  status: 'healthy' | 'degraded' | 'unhealthy';
  timestamp: string;
  response_time_ms: number | null;
  memory_usage_mb: number | null;
  cpu_usage_percent: number | null;
  error_count: number;
  metadata: string | null;  // JSON string
}

export interface HealthCheckResponse {
  service: ServiceName;
  status: 'healthy' | 'degraded' | 'unhealthy';
  timestamp: string;
  uptime: number;
  version: string;
  metrics?: {
    responseTime: number;
    memoryUsage: number;
    cpuUsage: number;
    errorCount: number;
  };
}

// ============================================================
// Session Types
// ============================================================

export interface Session {
  session_id: string;
  user_id: string;
  created_at: string;
  expires_at: string;
  ip_address: string | null;
  user_agent: string | null;
  is_active: number;  // SQLite boolean
  last_activity: string;
  metadata: string | null;  // JSON string
}

// ============================================================
// API Key Types
// ============================================================

export interface ApiKey {
  id: number;
  key_id: string;
  key_hash: string;
  service_name: string;
  created_at: string;
  expires_at: string | null;
  is_active: number;  // SQLite boolean
  permissions: string | null;  // JSON string
  metadata: string | null;  // JSON string
}

// ============================================================
// API Response Types
// ============================================================

export interface ApiSuccessResponse<T = any> {
  success: true;
  data: T;
  timestamp: string;
}

export interface ApiErrorResponse {
  success: false;
  error: {
    code: string;
    message: string;
    details?: any;
  };
  timestamp: string;
}

export type ApiResponse<T = any> = ApiSuccessResponse<T> | ApiErrorResponse;

// ============================================================
// Statistics Types
// ============================================================

export interface UserStatistics {
  user_id: string;
  email: string;
  created_at: string;
  last_login: string | null;
  plan_type: PlanType | null;
  license_count: number;
  total_validations: number;
}

export interface SystemStatistics {
  totalUsers: number;
  activeUsers: number;
  totalLicenses: number;
  activeLicenses: number;
  planDistribution: Record<PlanType, number>;
  requestsLastHour: number;
  requestsLastDay: number;
  averageResponseTime: number;
}

// ============================================================
// Configuration Types
// ============================================================

export interface GatewayConfig {
  port: number;
  host: string;
  authServiceUrl: string;
  adminServiceUrl: string;
  serviceSecret: string;
  corsOrigins: string[];
  rateLimit: {
    windowMs: number;
    maxRequests: number;
  };
}

export interface AuthServiceConfig {
  port: number;
  jwtSecret: string;
  dbPath: string;
  privateKeyPath: string;
  publicKeyPath: string;
  serviceSecret: string;
}

export interface AdminServiceConfig {
  port: number;
  dbPath: string;
  adminUsername: string;
  adminPassword: string;
  serviceSecret: string;
}

// ============================================================
// Inter-service Communication Types
// ============================================================

export interface ServiceRequest<T = any> {
  serviceId: string;
  serviceSecret: string;
  timestamp: string;
  data: T;
}

export interface ServiceResponse<T = any> {
  success: boolean;
  data?: T;
  error?: string;
  timestamp: string;
}

// ============================================================
// JWT Payload Types
// ============================================================

export interface JwtPayload {
  userId: string;
  email: string;
  plan: PlanType;
  iat: number;  // Issued at
  exp: number;  // Expiration
}

// ============================================================
// Login Attempt Types
// ============================================================

export interface LoginAttempt {
  id: number;
  email: string;
  ip_address: string;
  attempt_time: string;
  success: number;  // SQLite boolean
  user_agent: string | null;
  failure_reason: string | null;
  geo_location: string | null;
  metadata: string | null;  // JSON string
}

// ============================================================
// Echo Service Types (Demo)
// ============================================================

export interface EchoRequest {
  message: string;
}

export interface EchoResponse {
  echo: string;
  plan: PlanType;
  signature?: string;
}
