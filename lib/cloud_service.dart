// Supabase cloud account (email OTP) + per-user data sync.
//
// The Supabase URL and publishable/anon key are supplied at build time:
//   --dart-define=SUPABASE_URL=https://<project>.supabase.co
//   --dart-define=SUPABASE_ANON_KEY=<publishable-or-anon-key>
// The anon/publishable key is safe in a client app only because the
// app_user_data table has Row Level Security: each signed-in user can read
// and write only the row whose user_id equals their own auth uid.
// Courier credentials are never uploaded; they stay on the device.
import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;

class CloudSession {
  final String userId;
  final String email;
  final String name;
  final String accessToken;
  final String refreshToken;
  final DateTime expiresAt;

  const CloudSession({
    required this.userId,
    required this.email,
    required this.name,
    required this.accessToken,
    required this.refreshToken,
    required this.expiresAt,
  });

  bool get isExpired =>
      DateTime.now().isAfter(expiresAt.subtract(const Duration(minutes: 2)));

  Map<String, dynamic> toJson() => {
    'userId': userId,
    'email': email,
    'name': name,
    'accessToken': accessToken,
    'refreshToken': refreshToken,
    'expiresAt': expiresAt.toIso8601String(),
  };

  factory CloudSession.fromJson(Map<String, dynamic> j) => CloudSession(
    userId: j['userId'] as String? ?? '',
    email: j['email'] as String? ?? '',
    name: j['name'] as String? ?? '',
    accessToken: j['accessToken'] as String? ?? '',
    refreshToken: j['refreshToken'] as String? ?? '',
    expiresAt:
        DateTime.tryParse(j['expiresAt'] as String? ?? '') ??
        DateTime.fromMillisecondsSinceEpoch(0),
  );
}

abstract class CloudTokenStore {
  Future<String?> read();
  Future<void> write(String value);
  Future<void> delete();
}

class SecureCloudTokenStore implements CloudTokenStore {
  static const _key = 'ecom_cloud_session';
  final FlutterSecureStorage _storage;
  SecureCloudTokenStore([FlutterSecureStorage? storage])
    : _storage = storage ?? const FlutterSecureStorage();

  @override
  Future<String?> read() => _storage.read(key: _key);
  @override
  Future<void> write(String value) => _storage.write(key: _key, value: value);
  @override
  Future<void> delete() => _storage.delete(key: _key);
}

class MemoryCloudTokenStore implements CloudTokenStore {
  String? value;
  @override
  Future<String?> read() async => value;
  @override
  Future<void> write(String v) async => value = v;
  @override
  Future<void> delete() async => value = null;
}

class CloudException implements Exception {
  final String message;
  const CloudException(this.message);
  @override
  String toString() => message;
}

class SupabaseCloudService {
  final http.Client _client;
  final String url;
  final String anonKey;
  final CloudTokenStore tokenStore;

  SupabaseCloudService({
    http.Client? client,
    String? url,
    String? anonKey,
    CloudTokenStore? tokenStore,
  }) : _client = client ?? http.Client(),
       url =
           (url ??
                   const String.fromEnvironment(
                     'SUPABASE_URL',
                     defaultValue: 'https://etujzghjshalgdfivzsp.supabase.co',
                   ))
               .trim()
               .replaceAll(RegExp(r'/+$'), ''),
       anonKey =
           (anonKey ??
                   const String.fromEnvironment(
                     'SUPABASE_ANON_KEY',
                     defaultValue:
                         'sb_publishable_sv2Z9UdzkqfA39tFyAF_AQ__Ak62c6_',
                   ))
               .trim(),
       tokenStore = tokenStore ?? SecureCloudTokenStore();

  bool get configured => url.isNotEmpty && anonKey.isNotEmpty;

  Map<String, String> _headers([String? accessToken]) => {
    'apikey': anonKey,
    'Authorization': 'Bearer ${accessToken ?? anonKey}',
    'Content-Type': 'application/json',
    'Accept': 'application/json',
  };

  Future<dynamic> _request(
    String method,
    String path, {
    Map<String, dynamic>? body,
    String? accessToken,
    Map<String, String>? extraHeaders,
  }) async {
    if (!configured) {
      throw const CloudException('Cloud account is not configured yet.');
    }
    final uri = Uri.parse('$url$path');
    final headers = {..._headers(accessToken), ...?extraHeaders};
    http.Response response;
    try {
      response = switch (method) {
        'POST' =>
          await _client
              .post(uri, headers: headers, body: jsonEncode(body ?? {}))
              .timeout(const Duration(seconds: 25)),
        _ =>
          await _client
              .get(uri, headers: headers)
              .timeout(const Duration(seconds: 25)),
      };
    } catch (_) {
      throw const CloudException(
        'Cloud server could not be reached. Check internet and try again.',
      );
    }
    dynamic data;
    if (response.body.trim().isNotEmpty) {
      try {
        data = jsonDecode(response.body);
      } catch (_) {
        data = null;
      }
    }
    if (response.statusCode < 200 || response.statusCode >= 300) {
      var message = 'Cloud request failed. Please try again.';
      if (data is Map) {
        message =
            (data['msg'] ??
                    data['message'] ??
                    data['error_description'] ??
                    data['error'] ??
                    message)
                .toString();
      }
      if (message.toLowerCase().contains('token has expired') ||
          message.toLowerCase().contains('invalid token') ||
          message.toLowerCase().contains('otp')) {
        message = 'OTP code is incorrect or expired. Request a new code.';
      }
      throw CloudException(message);
    }
    return data;
  }

  CloudSession _sessionFrom(dynamic data, {String fallbackName = ''}) {
    if (data is! Map) {
      throw const CloudException('Cloud login did not return a session.');
    }
    final map = data.cast<String, dynamic>();
    final user = (map['user'] as Map?)?.cast<String, dynamic>() ?? {};
    final metadata =
        (user['user_metadata'] as Map?)?.cast<String, dynamic>() ?? {};
    final expiresIn = (map['expires_in'] as num?)?.toInt() ?? 3600;
    return CloudSession(
      userId: user['id']?.toString() ?? '',
      email: user['email']?.toString() ?? '',
      name: (metadata['name'] ?? fallbackName).toString(),
      accessToken: map['access_token']?.toString() ?? '',
      refreshToken: map['refresh_token']?.toString() ?? '',
      expiresAt: DateTime.now().add(Duration(seconds: expiresIn)),
    );
  }

  Future<void> sendEmailOtp({
    required String name,
    required String email,
    String businessName = '',
    String phone = '',
    String username = '',
    bool createUser = true,
  }) async {
    await _request(
      'POST',
      '/auth/v1/otp',
      body: {
        'email': email.trim().toLowerCase(),
        'create_user': createUser,
        'data': {
          'name': name.trim(),
          'business_name': businessName.trim(),
          'phone': phone.trim(),
          'username': username.trim().toLowerCase(),
        },
      },
    );
  }

  Future<void> registerWithPassword({
    required String name,
    required String username,
    required String businessName,
    required String phone,
    required String email,
    required String password,
  }) async {
    final data = await _request(
      'POST',
      '/auth/v1/signup',
      body: {
        'email': email.trim().toLowerCase(),
        'password': password,
        'data': {
          'name': name.trim(),
          'username': username.trim().toLowerCase(),
          'business_name': businessName.trim(),
          'phone': phone.trim(),
        },
      },
    );
    if (data is Map) {
      final identities = data['identities'];
      if (identities is List && identities.isEmpty) {
        throw const CloudException(
          'This email is already registered. Please login.',
        );
      }
    }
  }

  Future<CloudSession> checkPassword({
    required String email,
    required String password,
  }) async {
    final data = await _request(
      'POST',
      '/auth/v1/token?grant_type=password',
      body: {'email': email.trim().toLowerCase(), 'password': password},
    );
    return _sessionFrom(data);
  }

  Future<String?> emailForUsername(String username) async {
    final data = await _request(
      'POST',
      '/rest/v1/rpc/get_email_for_username',
      body: {'p_username': username.trim().toLowerCase()},
    );
    if (data is String && data.isNotEmpty) return data;
    return null;
  }

  Future<void> saveProfile(
    CloudSession session, {
    required String username,
    required String name,
    required String businessName,
    required String phone,
  }) async {
    await _request(
      'POST',
      '/rest/v1/user_profiles?on_conflict=user_id',
      accessToken: session.accessToken,
      extraHeaders: const {
        'Prefer': 'resolution=merge-duplicates,return=minimal',
      },
      body: {
        'user_id': session.userId,
        'username': username.trim().toLowerCase(),
        'email': session.email,
        'display_name': name.trim(),
        'business_name': businessName.trim(),
        'phone': phone.trim(),
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      },
    );
  }

  Future<CloudSession> verifyEmailOtp({
    required String name,
    required String email,
    required String code,
  }) async {
    dynamic data;
    try {
      data = await _request(
        'POST',
        '/auth/v1/verify',
        body: {
          'type': 'email',
          'email': email.trim().toLowerCase(),
          'token': code.trim(),
        },
      );
    } on CloudException {
      data = await _request(
        'POST',
        '/auth/v1/verify',
        body: {
          'type': 'signup',
          'email': email.trim().toLowerCase(),
          'token': code.trim(),
        },
      );
    }
    final session = _sessionFrom(data, fallbackName: name);
    await saveSession(session);
    return session;
  }

  Future<bool> isAdmin(CloudSession session) async {
    final data = await _request(
      'POST',
      '/rest/v1/rpc/is_admin',
      accessToken: session.accessToken,
      body: {},
    );
    return data == true;
  }

  Future<List<Map<String, dynamic>>> adminListUsers(
    CloudSession session,
  ) async {
    final data = await _request(
      'POST',
      '/rest/v1/rpc/admin_list_users',
      accessToken: session.accessToken,
      body: {},
    );
    if (data is List) {
      return data
          .whereType<Map>()
          .map((e) => e.cast<String, dynamic>())
          .toList();
    }
    return [];
  }

  Future<void> adminSetSubscription(
    CloudSession session, {
    required String userId,
    required String plan,
    required String status,
    required int days,
  }) async {
    await _request(
      'POST',
      '/rest/v1/rpc/admin_set_subscription',
      accessToken: session.accessToken,
      body: {
        'p_user_id': userId,
        'p_plan': plan,
        'p_status': status,
        'p_days': days,
      },
    );
  }

  Future<Map<String, dynamic>?> mySubscription(CloudSession session) async {
    final data = await _request(
      'GET',
      '/rest/v1/subscriptions?select=plan,status,expires_at&user_id=eq.${session.userId}',
      accessToken: session.accessToken,
    );
    if (data is List && data.isNotEmpty && data.first is Map) {
      return (data.first as Map).cast<String, dynamic>();
    }
    return null;
  }

  Future<void> requestSubscription(CloudSession session, String plan) async {
    await _request(
      'POST',
      '/rest/v1/rpc/request_subscription',
      accessToken: session.accessToken,
      body: {'p_plan': plan},
    );
  }

  Future<void> updatePassword(CloudSession session, String password) async {
    await _request(
      'PUT',
      '/auth/v1/user',
      accessToken: session.accessToken,
      body: {'password': password},
    );
  }

  Future<CloudSession> refresh(CloudSession session) async {
    final data = await _request(
      'POST',
      '/auth/v1/token?grant_type=refresh_token',
      body: {'refresh_token': session.refreshToken},
    );
    final next = _sessionFrom(data, fallbackName: session.name);
    await saveSession(next);
    return next;
  }

  Future<CloudSession?> restoreSession() async {
    try {
      final raw = await tokenStore.read();
      if (raw == null || raw.isEmpty) return null;
      var session = CloudSession.fromJson(
        (jsonDecode(raw) as Map).cast<String, dynamic>(),
      );
      if (session.accessToken.isEmpty || session.userId.isEmpty) return null;
      if (session.isExpired) {
        if (session.refreshToken.isEmpty) return null;
        session = await refresh(session);
      }
      return session;
    } catch (_) {
      try {
        await tokenStore.delete();
      } catch (_) {}
      return null;
    }
  }

  Future<void> saveSession(CloudSession session) =>
      tokenStore.write(jsonEncode(session.toJson()));

  Future<void> logout(CloudSession session) async {
    try {
      await _request(
        'POST',
        '/auth/v1/logout',
        accessToken: session.accessToken,
      );
    } catch (_) {
      // Local sign-out still proceeds if the server is unreachable.
    }
    await tokenStore.delete();
  }

  Future<Map<String, dynamic>?> downloadData(CloudSession session) async {
    final data = await _request(
      'GET',
      '/rest/v1/app_user_data?select=data,updated_at&user_id=eq.${Uri.encodeComponent(session.userId)}',
      accessToken: session.accessToken,
    );
    if (data is List && data.isNotEmpty && data.first is Map) {
      final row = (data.first as Map).cast<String, dynamic>();
      final payload = row['data'];
      if (payload is Map) return payload.cast<String, dynamic>();
    }
    return null;
  }

  Future<void> uploadData(
    CloudSession session,
    Map<String, dynamic> data,
  ) async {
    await _request(
      'POST',
      '/rest/v1/app_user_data?on_conflict=user_id',
      accessToken: session.accessToken,
      extraHeaders: const {
        'Prefer': 'resolution=merge-duplicates,return=minimal',
      },
      body: {
        'user_id': session.userId,
        'email': session.email,
        'display_name': session.name,
        'data': data,
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      },
    );
  }
}
