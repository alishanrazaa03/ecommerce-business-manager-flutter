import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

/// Courier tracking API settings, entered by the user in-app only.
/// Nothing is hardcoded. Stored on-device in SharedPreferences.
class TrackingSettings {
  String tcsClientId = '';
  String leopardsApiKey = '';
  String leopardsApiPassword = '';
  String postexToken = '';

  bool get hasAny =>
      tcsClientId.isNotEmpty ||
      (leopardsApiKey.isNotEmpty && leopardsApiPassword.isNotEmpty) ||
      postexToken.isNotEmpty;

  Future<void> load() async {
    final p = await SharedPreferences.getInstance();
    tcsClientId = p.getString('tcsClientId') ?? '';
    leopardsApiKey = p.getString('leopardsApiKey') ?? '';
    leopardsApiPassword = p.getString('leopardsApiPassword') ?? '';
    postexToken = p.getString('postexToken') ?? '';
  }

  Future<void> save() async {
    final p = await SharedPreferences.getInstance();
    await p.setString('tcsClientId', tcsClientId);
    await p.setString('leopardsApiKey', leopardsApiKey);
    await p.setString('leopardsApiPassword', leopardsApiPassword);
    await p.setString('postexToken', postexToken);
  }
}

/// Maps a free-text courier status to Delivered / Returned / null (still pending).
String? mapStatusText(String text) {
  final t = text.toLowerCase();
  if (t.contains('delivered') && !t.contains('undelivered')) return 'Delivered';
  if (t.contains('return') || t.contains('rts') || t.contains('returned')) {
    return 'Returned';
  }
  return null;
}

/// Best-effort tracking lookup. Returns 'Delivered', 'Returned', or null.
/// Throws with a readable message on network/auth failure.
/// NOTE: none of these integrations is live-proven yet; see PROJECT_SPEC.md.
Future<String?> fetchTrackingStatus(
    String courier, String consignment, TrackingSettings s) async {
  switch (courier) {
    case 'TCS':
      if (s.tcsClientId.isEmpty) return null;
      final uri = Uri.parse(
          'https://api.tcscourier.com/production/track/v1/shipments/detail?consignmentNo=${Uri.encodeComponent(consignment)}');
      final res = await http
          .get(uri, headers: {'X-IBM-Client-Id': s.tcsClientId})
          .timeout(const Duration(seconds: 20));
      if (res.statusCode != 200) {
        throw Exception('TCS API error ${res.statusCode}');
      }
      return mapStatusText(res.body);
    case 'Leopards':
      if (s.leopardsApiKey.isEmpty || s.leopardsApiPassword.isEmpty) {
        return null;
      }
      final res = await http.post(
        Uri.parse(
            'https://merchantapi.leopardscourier.com/api/trackBookedPacket/format/json/'),
        body: {
          'api_key': s.leopardsApiKey,
          'api_password': s.leopardsApiPassword,
          'track_numbers': consignment,
        },
      ).timeout(const Duration(seconds: 20));
      if (res.statusCode != 200) {
        throw Exception('Leopards API error ${res.statusCode}');
      }
      final decoded = jsonDecode(res.body);
      return mapStatusText(jsonEncode(decoded));
    case 'PostEx':
      if (s.postexToken.isEmpty) return null;
      final uri = Uri.parse(
          'https://api.postex.pk/services/integration/api/order/v1/track-order/${Uri.encodeComponent(consignment)}');
      final res = await http
          .get(uri, headers: {'token': s.postexToken})
          .timeout(const Duration(seconds: 20));
      if (res.statusCode != 200) {
        throw Exception('PostEx API error ${res.statusCode}');
      }
      return mapStatusText(res.body);
    default:
      return null;
  }
}
