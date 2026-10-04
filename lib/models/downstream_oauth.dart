/// Provider OAuth metadata only. Access/refresh tokens stay on the daemon.
class DownstreamOAuth {
  final String status;
  final bool connected;
  final bool hasToken;
  final bool needsLogin;
  final String? expiresAt;
  final String? error;
  final String? provider;
  final String? flow;
  final String? authorizeUrl;
  final String? redirectUri;
  final String? verificationUrl;
  final String? userCode;

  DownstreamOAuth.fromJson(Map<String, dynamic> json)
    : status = json['status'] as String? ?? 'idle',
      connected = json['connected'] as bool? ?? false,
      hasToken = json['has_token'] as bool? ?? false,
      needsLogin = json['needs_login'] as bool? ?? false,
      expiresAt = json['expires_at'] as String?,
      error = json['error'] as String?,
      provider = json['provider'] as String?,
      flow = json['flow'] as String?,
      authorizeUrl = json['authorize_url'] as String?,
      redirectUri = json['redirect_uri'] as String?,
      verificationUrl = json['verification_url'] as String?,
      userCode = json['user_code'] as String?;
}
