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

  bool hasFor(String courier) => switch (courier) {
        'TCS' => tcsClientId.isNotEmpty,
        'Leopards' =>
          leopardsApiKey.isNotEmpty && leopardsApiPassword.isNotEmpty,
        'PostEx' => postexToken.isNotEmpty,
        _ => false,
      };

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

/// Customer + status detail fetched from a courier API. No amounts, ever.
class ParcelDetails {
  ParcelDetails({
    this.customerName = '',
    this.phone = '',
    this.city = '',
    this.address = '',
    this.rawStatus = '',
    this.status,
    this.history = const [],
  });
  final String customerName;
  final String phone;
  final String city;
  final String address;
  final String rawStatus;

  /// 'Delivered' / 'Returned' / null (still pending).
  final String? status;
  final List<String> history;

  bool get hasCustomer =>
      customerName.isNotEmpty || phone.isNotEmpty || city.isNotEmpty;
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

// Field-name lists reused from the Ecom Audit courier adapter
// (ecommerce-business-manager/flutter-app/lib/courier_api.dart _updateFromMap),
// minus every amount/COD field: this app shows counts and customer detail only.
const _nameKeys = [
  'customerName', 'consigneeName', 'consignment_name_eng', 'consignee',
  'receiverName', 'consignee name', 'customer name', 'receiver', 'name',
  'consigneeNameEng', 'Consignee', 'CustomerName', 'ConsigneeName',
];
const _phoneKeys = [
  'customerPhone', 'consigneePhone', 'consignment_phone', 'consigneePhoneNo',
  'phone', 'contactNo', 'ContactNo', 'consignee phone', 'customer phone',
  'mobile', 'mobileNo', 'cell', 'contact', 'phoneNo', 'ConsigneePhone',
  'CustomerPhone',
];
const _cityKeys = [
  'cityName', 'destinationCity', 'destination_city_name', 'destinationCityName',
  'Destination', 'destination', 'city', 'DestinationCity',
];
const _addressKeys = [
  'consignment_address', 'customerAddress', 'consigneeAddress', 'address',
  'DeliveryAddress', 'Address', 'destinationAddress',
];
const _statusKeys = [
  'transactionStatus', 'currentStatus', 'statusName', 'shipmentStatus',
  'trackingStatus', 'parcelStatus', 'booked_packet_status', 'OperationDesc',
  'ProcessDescForPortal', 'RRStatus', 'cnstatus', 'status', 'event', 'state',
];

/// All maps inside a decoded JSON value, depth-first (Ecom Audit pattern).
List<Map<String, dynamic>> candidateMaps(dynamic v) {
  final out = <Map<String, dynamic>>[];
  void walk(dynamic x) {
    if (x is Map) {
      out.add(x.map((k, val) => MapEntry(k.toString(), val)));
      for (final val in x.values) {
        walk(val);
      }
    } else if (x is List) {
      for (final e in x) {
        walk(e);
      }
    }
  }

  walk(v);
  return out;
}

String _pick(List<Map<String, dynamic>> maps, List<String> keys) {
  for (final m in maps) {
    for (final k in keys) {
      final v = m[k];
      if (v != null && v.toString().trim().isNotEmpty) {
        return v.toString().trim();
      }
    }
  }
  return '';
}

/// Extracts customer detail + status from any courier JSON response shape.
ParcelDetails parseParcelDetails(dynamic decoded) {
  final maps = candidateMaps(decoded);
  final rawStatus = _pick(maps, _statusKeys);
  final history = <String>[];
  for (final m in maps) {
    final s = _pick([m], _statusKeys);
    if (s.isNotEmpty && (history.isEmpty || history.last != s)) {
      history.add(s);
    }
  }
  return ParcelDetails(
    customerName: _pick(maps, _nameKeys),
    phone: _pick(maps, _phoneKeys),
    city: _pick(maps, _cityKeys),
    address: _pick(maps, _addressKeys),
    rawStatus: rawStatus,
    status: mapStatusText(rawStatus.isEmpty ? history.join(' ') : rawStatus),
    history: history,
  );
}

/// Best-effort parcel detail lookup (customer name/phone/city + status).
/// Returns null when no credentials are saved for that courier.
/// Throws with a readable message on network/auth failure.
/// NOTE: TCS/Leopards/PostEx fetch is UNPROVEN until tested live with the
/// user's own approved credentials; see PROJECT_SPEC.md.
Future<ParcelDetails?> fetchParcelDetails(
    String courier, String consignment, TrackingSettings s) async {
  if (!s.hasFor(courier)) return null;
  switch (courier) {
    case 'TCS':
      // Same endpoint/header as Ecom Audit _fetchTcs.
      final uri = Uri.https('api.tcscourier.com',
          '/production/track/v1/shipments/detail',
          {'consignmentNo': consignment.trim()});
      final res = await http
          .get(uri, headers: {'X-IBM-Client-Id': s.tcsClientId})
          .timeout(const Duration(seconds: 20));
      if (res.statusCode != 200) {
        throw Exception('TCS API error ${res.statusCode}');
      }
      return parseParcelDetails(jsonDecode(res.body));
    case 'Leopards':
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
      return parseParcelDetails(jsonDecode(res.body));
    case 'PostEx':
      final uri = Uri.parse(
          'https://api.postex.pk/services/integration/api/order/v1/track-order/${Uri.encodeComponent(consignment)}');
      final res = await http
          .get(uri, headers: {'token': s.postexToken})
          .timeout(const Duration(seconds: 20));
      if (res.statusCode != 200) {
        throw Exception('PostEx API error ${res.statusCode}');
      }
      return parseParcelDetails(jsonDecode(res.body));
    default:
      return null;
  }
}

/// Status-only wrapper kept for sync.
Future<String?> fetchTrackingStatus(
    String courier, String consignment, TrackingSettings s) async {
  final d = await fetchParcelDetails(courier, consignment, s);
  return d?.status;
}
