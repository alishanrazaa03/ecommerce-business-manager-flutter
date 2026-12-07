// Live courier integrations. Credentials stay on the device and are sent
// only to the courier selected by the seller. Responses are normalized into
// CourierParcelUpdate objects so the store can update parcels/orders safely.
import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import 'models.dart';

class CourierParcelUpdate {
  final String cn;
  final String rawStatus;
  final String status;
  final String consignee;
  final String phone;
  final String address;
  final String city;
  final String orderRef;
  final String bookingDate;
  final String? deliveryDate;
  final String? returnDate;
  final double codAmount;
  final double deliveryCharges;
  final double returnCharges;
  final double tax;
  final bool? settled;
  final List<String> history;
  final double settlementAmount;
  final String? settlementDate;
  final String settlementReference;

  const CourierParcelUpdate({
    required this.cn,
    required this.rawStatus,
    required this.status,
    this.consignee = '',
    this.phone = '',
    this.address = '',
    this.city = '',
    this.orderRef = '',
    this.bookingDate = '',
    this.deliveryDate,
    this.returnDate,
    this.codAmount = 0,
    this.deliveryCharges = 0,
    this.returnCharges = 0,
    this.tax = 0,
    this.settled,
    this.history = const [],
    this.settlementAmount = 0,
    this.settlementDate,
    this.settlementReference = '',
  });

  CourierParcelUpdate copyWith({
    bool? settled,
    double? settlementAmount,
    String? settlementDate,
    String? settlementReference,
  }) => CourierParcelUpdate(
    cn: cn,
    rawStatus: rawStatus,
    status: status,
    consignee: consignee,
    phone: phone,
    city: city,
    orderRef: orderRef,
    bookingDate: bookingDate,
    deliveryDate: deliveryDate,
    returnDate: returnDate,
    codAmount: codAmount,
    deliveryCharges: deliveryCharges,
    returnCharges: returnCharges,
    tax: tax,
    settled: settled ?? this.settled,
    history: history,
    settlementAmount: settlementAmount ?? this.settlementAmount,
    settlementDate: settlementDate ?? this.settlementDate,
    settlementReference: settlementReference ?? this.settlementReference,
  );

  CourierParcelUpdate merge(CourierParcelUpdate other) => CourierParcelUpdate(
    cn: cn,
    rawStatus: other.rawStatus.isNotEmpty ? other.rawStatus : rawStatus,
    status: other.rawStatus.isNotEmpty ? other.status : status,
    consignee: other.consignee.isNotEmpty ? other.consignee : consignee,
    phone: other.phone.isNotEmpty ? other.phone : phone,
    city: other.city.isNotEmpty ? other.city : city,
    orderRef: other.orderRef.isNotEmpty ? other.orderRef : orderRef,
    bookingDate: other.bookingDate.isNotEmpty ? other.bookingDate : bookingDate,
    deliveryDate: other.deliveryDate ?? deliveryDate,
    returnDate: other.returnDate ?? returnDate,
    codAmount: other.codAmount > 0 ? other.codAmount : codAmount,
    deliveryCharges: other.deliveryCharges > 0
        ? other.deliveryCharges
        : deliveryCharges,
    returnCharges: other.returnCharges > 0
        ? other.returnCharges
        : returnCharges,
    tax: other.tax > 0 ? other.tax : tax,
    settled: other.settled ?? settled,
    history: other.history.isNotEmpty ? other.history : history,
    settlementAmount: other.settlementAmount != 0
        ? other.settlementAmount
        : settlementAmount,
    settlementDate: other.settlementDate ?? settlementDate,
    settlementReference: other.settlementReference.isNotEmpty
        ? other.settlementReference
        : settlementReference,
  );
}

class CourierPaymentUpdate {
  final String reference;
  final String date;
  final double amount;
  final String method;
  final String note;
  const CourierPaymentUpdate({
    required this.reference,
    required this.date,
    required this.amount,
    this.method = 'Bank Transfer',
    this.note = '',
  });
}

class CourierFetchResult {
  final List<CourierParcelUpdate> updates;
  final List<String> errors;
  final int checked;
  final List<CourierPaymentUpdate> payments;

  const CourierFetchResult({
    this.updates = const [],
    this.errors = const [],
    this.checked = 0,
    this.payments = const [],
  });
}

class CourierApiException implements Exception {
  final String message;
  const CourierApiException(this.message);
  @override
  String toString() => message;
}

class _Response {
  final int statusCode;
  final String body;
  const _Response(this.statusCode, this.body);
}

class CourierApiService {
  final http.Client _client;
  final Duration timeout;

  CourierApiService({
    http.Client? client,
    this.timeout = const Duration(seconds: 25),
  }) : _client = client ?? http.Client();

  Future<String> testConnection(
    CourierConnection conn, {
    String? sampleCn,
  }) async {
    if (!conn.hasRequiredCredentials) {
      throw CourierApiException(conn.credentialHint);
    }
    switch (conn.courier) {
      case 'PostEx':
        final uri = Uri.parse(
          'https://api.postex.pk/services/integration/api/order/v2/get-operational-city',
        );
        final r = await _get(uri, {'token': conn.apiKey.trim()}, conn);
        _ensureOk(r, conn, 'PostEx');
        return 'OK — PostEx token accepted by the live API.';
      case 'Leopards':
        final uri = Uri.https(
          'merchantapi.leopardscourier.com',
          '/api/getAllCities/format/json/',
          {'api_key': conn.apiKey.trim(), 'api_password': conn.password.trim()},
        );
        final r = await _get(uri, const {}, conn);
        _ensureOk(r, conn, 'Leopards');
        final data = _decode(r.body);
        if (data is Map && (data['status'] == false || data['status'] == 0)) {
          throw CourierApiException(
            _safeMessage(
              data['error']?.toString() ?? 'Leopards rejected the credentials.',
              conn,
            ),
          );
        }
        return 'OK — Leopards API key and password accepted by the live API.';
      case 'TCS':
        final hasEcom =
            conn.username.trim().isNotEmpty &&
            conn.password.trim().isNotEmpty &&
            conn.accountNumber.trim().isNotEmpty;
        if (hasEcom && (sampleCn == null || sampleCn.trim().isEmpty)) {
          final result = await fetch(conn, const []);
          if (result.errors.isNotEmpty && result.updates.isEmpty) {
            throw CourierApiException(result.errors.first);
          }
          return 'OK — TCS ENVIO account history fetched (${result.updates.length} parcel(s) found).';
        }
        if (sampleCn == null || sampleCn.trim().isEmpty) {
          return 'TCS details saved. For full account history fill ENVIO bearer token, username, password and account/customer number, then Sync Now.';
        }
        final result = await fetch(conn, [
          _sampleParcel(conn.courier, sampleCn),
        ]);
        if (result.errors.isNotEmpty) {
          throw CourierApiException(result.errors.first);
        }
        return 'OK — TCS returned live tracking for $sampleCn.';
      case 'M&P':
      case 'Call Courier':
      case 'Pakistan Post':
        if (sampleCn == null || sampleCn.trim().isEmpty) {
          return 'OK — ${conn.courier} tracking is ready. Add a parcel/CN, then Sync Now.';
        }
        final result = await fetch(conn, [
          _sampleParcel(conn.courier, sampleCn),
        ]);
        if (result.errors.isNotEmpty) {
          throw CourierApiException(result.errors.first);
        }
        return 'OK — ${conn.courier} returned live tracking for $sampleCn.';
      case 'Trax':
        if (conn.trackingEndpoint.trim().isEmpty) {
          final uri = Uri.parse('https://sonic.pk/api/cities');
          final r = await _get(uri, {
            'Authorization': conn.apiKey.trim(),
          }, conn);
          _ensureOk(r, conn, 'Trax');
          final data = _decode(r.body);
          if (data is Map && data['status'] != null && data['status'] != 0) {
            throw CourierApiException(
              _safeMessage(
                data['message']?.toString() ?? 'Trax rejected the API key.',
                conn,
              ),
            );
          }
          return 'OK — Trax/Sonic API key accepted by the live API.';
        }
        if (sampleCn == null || sampleCn.trim().isEmpty) {
          return 'Endpoint saved. Add a parcel/CN, then Sync Now to validate it live.';
        }
        final traxResult = await fetch(conn, [
          _sampleParcel(conn.courier, sampleCn),
        ]);
        if (traxResult.errors.isNotEmpty) {
          throw CourierApiException(traxResult.errors.first);
        }
        return 'OK — Trax returned live tracking for $sampleCn.';
      default:
        if (sampleCn == null || sampleCn.trim().isEmpty) {
          return 'Endpoint saved. Add a parcel/CN, then Sync Now to validate it live.';
        }
        final result = await fetch(conn, [
          _sampleParcel(conn.courier, sampleCn),
        ]);
        if (result.errors.isNotEmpty) {
          throw CourierApiException(result.errors.first);
        }
        return 'OK — ${conn.courier} endpoint returned live tracking for $sampleCn.';
    }
  }

  Parcel _sampleParcel(String courier, String cn) => Parcel(
    id: 'sample',
    cn: cn.trim(),
    courier: courier,
    bookingDate: dateKey(DateTime.now()),
  );

  Future<CourierFetchResult> fetch(
    CourierConnection conn,
    List<Parcel> parcels,
  ) async {
    if (!conn.hasRequiredCredentials) {
      throw CourierApiException(conn.credentialHint);
    }
    switch (conn.courier) {
      case 'TCS':
        return _fetchTcsAll(conn, parcels);
      case 'PostEx':
        return _fetchPostEx(conn, parcels);
      case 'Leopards':
        return _fetchLeopards(conn, parcels);
      case 'M&P':
        return _fetchMnpAll(conn, parcels);
      case 'Call Courier':
        return _fetchEach(conn, parcels, _fetchCallCourier);
      case 'Pakistan Post':
        return _fetchEach(conn, parcels, _fetchPakistanPost);
      case 'Trax':
        return _fetchEach(conn, parcels, _fetchTrax);
      default:
        return _fetchEach(conn, parcels, _fetchCustom);
    }
  }

  Future<CourierFetchResult> _fetchEach(
    CourierConnection conn,
    List<Parcel> parcels,
    Future<CourierParcelUpdate> Function(CourierConnection, Parcel) fn,
  ) async {
    final updates = <CourierParcelUpdate>[];
    final errors = <String>[];
    for (final parcel in parcels) {
      if (parcel.cn.trim().isEmpty) continue;
      try {
        updates.add(await fn(conn, parcel));
      } catch (e) {
        errors.add('${parcel.cn}: ${_errorText(e, conn)}');
      }
    }
    return CourierFetchResult(
      updates: updates,
      errors: errors,
      checked: parcels.length,
    );
  }

  Future<CourierParcelUpdate> _fetchTcs(
    CourierConnection conn,
    Parcel parcel,
  ) async {
    if (conn.trackingEndpoint.trim().isNotEmpty) {
      return _fetchCustom(
        conn,
        parcel,
        extraHeaders: {'X-IBM-Client-Id': conn.clientId.trim()},
      );
    }
    final uri = Uri.https(
      'api.tcscourier.com',
      '/production/track/v1/shipments/detail',
      {'consignmentNo': parcel.cn.trim()},
    );
    final r = await _get(uri, {'X-IBM-Client-Id': conn.clientId.trim()}, conn);
    _ensureOk(r, conn, 'TCS');
    return _updateFromDynamic(_decode(r.body), parcel);
  }

  Future<CourierFetchResult> _fetchPostEx(
    CourierConnection conn,
    List<Parcel> parcels,
  ) async {
    final headers = {'token': conn.apiKey.trim()};
    final byCn = <String, CourierParcelUpdate>{};
    final errors = <String>[];
    final range = _syncRange(conn, parcels);
    final from = range.$1;
    final today = range.$2;

    // PostEx list endpoint imports parcels booked outside the app too.
    var chunkStart = DateTime(from.year, from.month, from.day);
    while (!chunkStart.isAfter(today)) {
      var chunkEnd = chunkStart.add(const Duration(days: 89));
      if (chunkEnd.isAfter(today)) chunkEnd = today;
      final uri = Uri.https(
        'api.postex.pk',
        '/services/integration/api/order/v1/get-all-order',
        {
          'orderStatusId': '0',
          'orderStatusID': '0',
          'startDate': dateKey(chunkStart),
          'endDate': dateKey(chunkEnd),
          'fromDate': dateKey(chunkStart),
          'toDate': dateKey(chunkEnd),
        },
      );
      try {
        final r = await _get(uri, headers, conn);
        _ensureOk(r, conn, 'PostEx');
        for (final map in _candidateMaps(_decode(r.body))) {
          final cn = _string(map, const [
            'trackingNumber',
            'tracking_number',
            'cn',
            'consignmentNumber',
          ]);
          if (cn.isEmpty) continue;
          final update = _updateFromMap(map, cn: cn);
          byCn[cn.toLowerCase()] = update;
        }
      } catch (e) {
        errors.add(
          'PostEx order list ${dateKey(chunkStart)}: ${_errorText(e, conn)}',
        );
      }
      chunkStart = chunkEnd.add(const Duration(days: 1));
    }

    // Track known parcels that were outside the list range.
    for (final parcel in parcels) {
      if (byCn.containsKey(parcel.cn.toLowerCase())) continue;
      try {
        final uri = Uri.parse(
          'https://api.postex.pk/services/integration/api/order/v1/track-order/${Uri.encodeComponent(parcel.cn.trim())}',
        );
        final r = await _get(uri, headers, conn);
        _ensureOk(r, conn, 'PostEx');
        final update = _updateFromDynamic(_decode(r.body), parcel);
        byCn[parcel.cn.toLowerCase()] = update;
      } catch (e) {
        errors.add('${parcel.cn}: ${_errorText(e, conn)}');
      }
    }

    // Payment status is separate: delivered never automatically means paid.
    final updates = <CourierParcelUpdate>[];
    for (final update in byCn.values) {
      var next = update;
      if (update.status == 'delivered') {
        try {
          final uri = Uri.parse(
            'https://api.postex.pk/services/integration/api/order/v1/payment-status/${Uri.encodeComponent(update.cn)}',
          );
          final r = await _get(uri, headers, conn);
          if (r.statusCode >= 200 && r.statusCode < 300) {
            final maps = _candidateMaps(_decode(r.body));
            for (final map in maps) {
              final settle = _bool(map, const [
                'settle',
                'settled',
                'isSettled',
              ]);
              if (settle != null) {
                next = next.copyWith(
                  settled: settle,
                  settlementDate: _dateString(map, const [
                    'settlementDate',
                    'upfrontPaymentDate',
                    'reservePaymentDate',
                  ]),
                  settlementReference: _string(map, const [
                    'cprNumber',
                    'upfrontCprNumber',
                    'reserveCprNumber',
                    'settlementReference',
                  ]),
                );
                break;
              }
            }
          }
        } catch (_) {
          // Tracking still succeeds if payment-status is unavailable.
        }
      }
      updates.add(next);
    }

    return CourierFetchResult(
      updates: updates,
      errors: errors,
      checked: parcels.length > updates.length
          ? parcels.length
          : updates.length,
    );
  }

  Future<CourierFetchResult> _fetchLeopards(
    CourierConnection conn,
    List<Parcel> parcels,
  ) async {
    final byCn = <String, CourierParcelUpdate>{};
    final errors = <String>[];
    final payments = <CourierPaymentUpdate>[];
    void add(CourierParcelUpdate update) {
      final key = update.cn.toLowerCase();
      byCn[key] = byCn.containsKey(key) ? byCn[key]!.merge(update) : update;
    }

    Map<String, String> creds([Map<String, String> extra = const {}]) => {
      'api_key': conn.apiKey.trim(),
      'api_password': conn.password.trim(),
      ...extra,
    };

    // Account parcel list by booking-date range.
    final range = _syncRange(conn, parcels);
    var start = range.$1;
    while (!start.isAfter(range.$2)) {
      var end = start.add(const Duration(days: 30));
      if (end.isAfter(range.$2)) end = range.$2;
      try {
        final uri = Uri.https(
          'merchantapi.leopardscourier.com',
          '/api/getBookedPacketLastStatus/format/json/',
          creds({'from_date': dateKey(start), 'to_date': dateKey(end)}),
        );
        final r = await _get(uri, const {}, conn);
        _ensureOk(r, conn, 'Leopards');
        final data = _decode(r.body);
        _ensureLeopardsOk(data, conn);
        for (final map in _candidateMaps(data)) {
          final cn = _string(map, const ['track_number', 'tracking_number']);
          if (cn.isEmpty) continue;
          try {
            add(_updateFromMap(map, cn: cn));
          } catch (_) {
            // A list row without status is still imported; tracking below fills it.
            add(
              CourierParcelUpdate(
                cn: cn,
                rawStatus: '',
                status: 'booked',
                consignee: _string(map, const ['consignment_name_eng']),
                phone: _string(map, const ['consignment_phone']),
                address: _string(map, const ['consignment_address']),
                city: _string(map, const ['destination_city_name']),
                orderRef: _string(map, const ['booked_packet_order_id']),
                bookingDate: _dateString(map, const ['booking_date']) ?? '',
                codAmount: _amount(map, const ['booked_packet_collect_amount']),
              ),
            );
          }
        }
      } catch (e) {
        final message = _errorText(e, conn);
        // Empty historical months are normal during full-history sync.
        if (!message.toLowerCase().contains('no booked packet')) {
          errors.add('Leopards parcel list ${dateKey(start)}: $message');
        }
      }
      start = end.add(const Duration(days: 1));
    }

    final cns = <String>{
      ...parcels.map((p) => p.cn.trim()).where((e) => e.isNotEmpty),
      ...byCn.values.map((u) => u.cn),
    }.toList();

    for (var i = 0; i < cns.length; i += 50) {
      final chunk = cns.skip(i).take(50).toList();
      final joined = chunk.join(',');
      // Full tracking history.
      try {
        final uri = Uri.https(
          'merchantapi.leopardscourier.com',
          '/api/trackBookedPacket/format/json/',
          creds({'track_numbers': joined}),
        );
        final r = await _get(uri, const {}, conn);
        _ensureOk(r, conn, 'Leopards');
        final data = _decode(r.body);
        _ensureLeopardsOk(data, conn);
        for (final map in _candidateMaps(data)) {
          final cn = _string(map, const ['track_number', 'tracking_number']);
          if (cn.isEmpty) continue;
          try {
            add(_updateFromMap(map, cn: cn));
          } catch (_) {}
        }
      } catch (e) {
        errors.add('Leopards tracking: ${_errorText(e, conn)}');
      }
      // Payment status / cheque.
      try {
        final uri = Uri.https(
          'merchantapi.leopardscourier.com',
          '/api/getPaymentDetails/format/json/',
          creds({'cn_numbers': joined}),
        );
        final r = await _get(uri, const {}, conn);
        _ensureOk(r, conn, 'Leopards payment');
        final data = _decode(r.body);
        _ensureLeopardsOk(data, conn);
        for (final map in _candidateMaps(data)) {
          final cn = _string(map, const [
            'booked_packet_cn',
            'track_number',
            'cn_number',
            'cn',
          ]);
          final existing = byCn[cn.toLowerCase()];
          if (existing == null) continue;
          add(
            existing.copyWith(
              settled: _paymentSettled(map) ?? existing.settled,
              settlementAmount: _amount(map, const [
                'invoice_cheque_amount',
                'payment_amount',
                'paid_amount',
                'amount_paid',
                'net_amount',
                'settlement_amount',
              ]),
              settlementDate: _dateString(map, const ['invoice_cheque_date']),
              settlementReference: _string(map, const ['invoice_cheque_no']),
            ),
          );
        }
      } catch (e) {
        errors.add('Leopards payment: ${_errorText(e, conn)}');
      }
      // Shipping / return / tax charges.
      try {
        final uri = Uri.https(
          'merchantapi.leopardscourier.com',
          '/api/getShippingCharges/format/json/',
          creds({'cn_numbers': joined}),
        );
        final r = await _get(uri, const {}, conn);
        _ensureOk(r, conn, 'Leopards charges');
        final data = _decode(r.body);
        _ensureLeopardsOk(data, conn);
        for (final map in _candidateMaps(data)) {
          final cn = _string(map, const [
            'booked_packet_cn',
            'track_number',
            'cn_number',
            'cn',
          ]);
          final existing = byCn[cn.toLowerCase()];
          if (existing == null) continue;
          add(
            existing.merge(
              CourierParcelUpdate(
                cn: existing.cn,
                rawStatus: '',
                status: existing.status,
                codAmount: _amount(map, const ['booked_packet_collect_amount']),
                deliveryCharges: _amount(map, const [
                  'shipment_charges',
                  'net_charges',
                  'billed_charges',
                ]),
                returnCharges: _amount(map, const ['return_charges']),
                tax: _amount(map, const ['gst_amount', 'gst']),
                settlementDate: _dateString(map, const ['invoice_cheque_date']),
                settlementReference: _string(map, const ['invoice_cheque_no']),
              ),
            ),
          );
        }
      } catch (e) {
        errors.add('Leopards charges: ${_errorText(e, conn)}');
      }
    }

    // Invoice/cheque payment batches.
    try {
      final uri = Uri.https(
        'merchantapi.leopardscourier.com',
        '/api/getInvoices/format/json/',
        creds(),
      );
      final r = await _get(uri, const {}, conn);
      _ensureOk(r, conn, 'Leopards invoices');
      final data = _decode(r.body);
      _ensureLeopardsOk(data, conn);
      for (final map in _candidateMaps(data)) {
        final ref = _string(map, const ['invoice_cheque_no']);
        final amount = _amount(map, const ['invoice_cheque_amount']);
        if (ref.isEmpty || amount == 0) continue;
        payments.add(
          CourierPaymentUpdate(
            reference: ref,
            date:
                _dateString(map, const ['invoice_cheque_date']) ??
                dateKey(DateTime.now()),
            amount: amount,
            method: _string(map, const ['payment_method_name']).isEmpty
                ? 'Bank Transfer'
                : _string(map, const ['payment_method_name']),
            note: 'Fetched from Leopards invoices',
          ),
        );
      }
    } catch (e) {
      errors.add('Leopards invoices: ${_errorText(e, conn)}');
    }

    return CourierFetchResult(
      updates: byCn.values.toList(),
      errors: errors,
      checked: cns.length,
      payments: payments,
    );
  }

  void _ensureLeopardsOk(dynamic data, CourierConnection conn) {
    if (data is Map && (data['status'] == 0 || data['status'] == false)) {
      throw CourierApiException(
        _safeMessage(
          data['error']?.toString() ?? 'Leopards API rejected the request.',
          conn,
        ),
      );
    }
  }

  Future<CourierParcelUpdate> _fetchMnp(
    CourierConnection conn,
    Parcel parcel,
  ) async {
    final uri = Uri.https('tracking.mulphilog.com.pk', '/api/CNTracking', {
      'consignment': parcel.cn.trim(),
      'id': '4',
    });
    final r = await _get(uri, const {}, conn);
    _ensureOk(r, conn, 'M&P');
    final data = _decode(r.body);
    final maps = _candidateMaps(data);
    Map<String, dynamic>? detail;
    for (final map in maps) {
      if (_string(map, const [
        'ConsignmentNumber',
        'consignmentNumber',
      ]).isNotEmpty) {
        detail = map;
        break;
      }
    }
    if (detail == null) {
      throw const CourierApiException('M&P did not return this CN.');
    }
    final history = _historyFromMap(detail);
    final raw =
        _latestHistoryStatus(detail) ??
        _string(detail, const ['TrackingStatus', 'status']);
    final status = normalizeStatus(raw);
    final paymentDate = _dateString(detail, const ['PaymentDate']);
    final amountPaid = _amount(detail, const ['AmountPaid']);
    return CourierParcelUpdate(
      cn: parcel.cn,
      rawStatus: raw.isEmpty ? statusLabels[status]! : raw,
      status: status,
      consignee: _string(detail, const ['ConsigneeName']),
      phone: _string(detail, const ['ContactNo']),
      address: _string(detail, const ['DeliveryAddress', 'Address']),
      city: _string(detail, const ['DestinationCity']),
      orderRef: _string(detail, const ['OrderId', 'OrderID']),
      bookingDate: _dateString(detail, const ['BookingDate']) ?? '',
      deliveryDate: status == 'delivered'
          ? _dateString(detail, const ['HandOverDate'])
          : null,
      returnDate: status == 'returned'
          ? _dateString(detail, const ['RRDate'])
          : null,
      codAmount: _amount(detail, const ['CODAmount']),
      deliveryCharges: _mnpInvoiceAmount(detail),
      settled: paymentDate != null || amountPaid > 0 ? true : null,
      history: history,
      settlementAmount: amountPaid,
      settlementDate: paymentDate,
      settlementReference: _string(detail, const [
        'InstrumentNumber',
        'PaymentID',
        'Chequeno',
      ]),
    );
  }

  double _mnpInvoiceAmount(Map<String, dynamic> detail) {
    final invoices = _value(detail, const ['CNTrackingInvDetail']);
    if (invoices is List) {
      var total = 0.0;
      for (final item in invoices) {
        if (item is Map) {
          total += _amount(
            item.map((k, v) => MapEntry(k.toString(), v)),
            const ['AmountInvoiced'],
          );
        }
      }
      return total;
    }
    return 0;
  }

  Future<CourierParcelUpdate> _fetchCallCourier(
    CourierConnection conn,
    Parcel parcel,
  ) async {
    final uri = Uri.https(
      'cod.callcourier.com.pk',
      '/api/CallCourier/GetTackingHistory',
      {'cn': parcel.cn.trim()},
    );
    final r = await _get(uri, const {}, conn);
    _ensureOk(r, conn, 'Call Courier');
    return _updateFromDynamic(_decode(r.body), parcel);
  }

  Future<CourierParcelUpdate> _fetchPakistanPost(
    CourierConnection conn,
    Parcel parcel,
  ) async {
    final uri = Uri.https('ep.gov.pk', '/emtts/EPTrack_Live.aspx', {
      'ArticleIDz': parcel.cn.trim(),
    });
    final r = await _get(uri, const {}, conn);
    _ensureOk(r, conn, 'Pakistan Post');
    final text = _stripHtml(r.body);
    final lower = text.toLowerCase();
    if (lower.contains('no record') ||
        lower.contains('not found') ||
        lower.contains('invalid')) {
      throw const CourierApiException(
        'Pakistan Post did not find this article/CN.',
      );
    }
    String raw = '';
    for (final phrase in const [
      'return to origin',
      'returned',
      'out for delivery',
      'delivery attempted',
      'delivered',
      'in transit',
      'booked',
      'received',
    ]) {
      if (lower.contains(phrase)) {
        raw = phrase;
        break;
      }
    }
    if (raw.isEmpty) {
      throw const CourierApiException(
        'Pakistan Post page returned no readable status.',
      );
    }
    final status = normalizeStatus(raw);
    return CourierParcelUpdate(
      cn: parcel.cn,
      rawStatus: raw,
      status: status,
      history: [raw],
    );
  }

  Future<CourierParcelUpdate> _fetchCustom(
    CourierConnection conn,
    Parcel parcel, {
    Map<String, String> extraHeaders = const {},
  }) async {
    var endpoint = conn.trackingEndpoint.trim();
    if (endpoint.isEmpty) throw CourierApiException(conn.credentialHint);
    final encodedCn = Uri.encodeComponent(parcel.cn.trim());
    endpoint = endpoint
        .replaceAll('{cn}', encodedCn)
        .replaceAll('{trackingNumber}', encodedCn)
        .replaceAll('{tracking_number}', encodedCn)
        .replaceAll('{consignmentNo}', encodedCn);
    if (!endpoint.contains(encodedCn)) {
      final separator = endpoint.contains('?') ? '&' : '?';
      endpoint = '$endpoint${separator}cn=$encodedCn';
    }
    final uri = Uri.tryParse(endpoint);
    if (uri == null || !uri.hasScheme) {
      throw const CourierApiException(
        'Tracking endpoint must be a full https:// URL with {cn}.',
      );
    }
    final headers = <String, String>{...extraHeaders};
    if (conn.username.trim().isNotEmpty && conn.password.trim().isNotEmpty) {
      headers['Authorization'] =
          'Basic ${base64Encode(utf8.encode('${conn.username.trim()}:${conn.password.trim()}'))}';
    } else if (conn.apiKey.trim().isNotEmpty) {
      final header = conn.authHeaderName.trim();
      if (header.isNotEmpty) {
        headers[header] = conn.apiKey.trim();
      } else {
        headers['Authorization'] = 'Bearer ${conn.apiKey.trim()}';
      }
    }
    final r = await _get(uri, headers, conn);
    _ensureOk(r, conn, conn.courier);
    return _updateFromDynamic(_decode(r.body), parcel);
  }

  Future<CourierFetchResult> _fetchTcsAll(
    CourierConnection conn,
    List<Parcel> parcels,
  ) async {
    final byCn = <String, CourierParcelUpdate>{};
    final errors = <String>[];
    void add(CourierParcelUpdate update) {
      final key = update.cn.toLowerCase();
      byCn[key] = byCn.containsKey(key) ? byCn[key]!.merge(update) : update;
    }

    // TCS eCom account list + payment range, when those credentials are saved.
    if (conn.username.trim().isNotEmpty &&
        conn.password.trim().isNotEmpty &&
        conn.accountNumber.trim().isNotEmpty) {
      try {
        final envioToken = _normalizeBearerToken(conn.apiKey);
        if (envioToken.isEmpty) {
          throw const CourierApiException(
            'TCS ENVIO bearer token is missing. Copy the full token from ENVIO Get Bearer Token and save it before syncing TCS history.',
          );
        }
        final envioHeaders = {'Authorization': 'Bearer $envioToken'};
        final authUri = Uri.https(
          'ociconnect.tcscourier.com',
          '/ecom/api/authentication/token',
          {'username': conn.username.trim(), 'password': conn.password.trim()},
        );
        final auth = await _get(authUri, envioHeaders, conn);
        _ensureOk(auth, conn, 'TCS eCom');
        final authData = _decode(auth.body);
        _throwIfTcsBearerRejected(authData);
        var accessToken = '';
        if (authData is Map) {
          accessToken = _string(authData.cast<String, dynamic>(), const [
            'accesstoken',
            'accessToken',
            'token',
          ]);
        }
        if (accessToken.isEmpty) {
          throw const CourierApiException(
            'TCS eCom did not return an access token.',
          );
        }
        final range = _syncRange(conn, parcels);
        var start = range.$1;
        while (!start.isAfter(range.$2)) {
          var end = start.add(const Duration(days: 30));
          if (end.isAfter(range.$2)) end = range.$2;
          for (final path in const [
            '/ecom/api/inquiry/cnbulkinquiry',
            '/ecom/api/Payment/detail',
          ]) {
            final uri = Uri.https('ociconnect.tcscourier.com', path, {
              'customerno': conn.accountNumber.trim(),
              'fromdate': dateKey(start),
              'todate': dateKey(end),
              'accesstoken': accessToken,
            });
            final r = await _get(uri, envioHeaders, conn);
            _ensureOk(r, conn, 'TCS eCom');
            final responseData = _decode(r.body);
            _throwIfTcsBearerRejected(responseData);
            for (final map in _candidateMaps(responseData)) {
              final cn = _string(map, const [
                'cnno',
                'cn by courier',
                'consignmentNumber',
                'cn',
              ]);
              if (cn.isEmpty) continue;
              try {
                add(_updateFromMap(map, cn: cn));
              } catch (_) {
                // Payment-only rows may not carry a parcel status.
                add(
                  CourierParcelUpdate(
                    cn: cn,
                    rawStatus: '',
                    status: 'in_transit',
                    settled: _paymentSettled(map),
                    settlementAmount: _amount(map, const ['amount paid']),
                    settlementDate: _dateString(map, const ['payment date']),
                    deliveryCharges: _amount(map, const ['delivery charges']),
                    tax: _amount(map, const ['sales tax', 'whit']),
                  ),
                );
              }
            }
          }
          start = end.add(const Duration(days: 1));
        }
      } catch (e) {
        errors.add('TCS eCom list/payment: ${_errorText(e, conn)}');
      }
    }

    // Developer Portal tracking + COD payment details for known/imported CNs.
    final known = <String, Parcel>{
      for (final p in parcels) p.cn.toLowerCase(): p,
      for (final u in byCn.values)
        u.cn.toLowerCase(): Parcel(
          id: 'sync-${u.cn}',
          cn: u.cn,
          courier: 'TCS',
          bookingDate: u.bookingDate.isEmpty
              ? dateKey(DateTime.now())
              : u.bookingDate,
        ),
    };
    if (conn.clientId.trim().isNotEmpty || conn.trackingEndpoint.isNotEmpty) {
      for (final parcel in known.values) {
        try {
          add(await _fetchTcs(conn, parcel));
        } catch (e) {
          errors.add('${parcel.cn}: ${_errorText(e, conn)}');
        }
        if (conn.clientId.trim().isNotEmpty &&
            conn.trackingEndpoint.trim().isEmpty) {
          try {
            final uri = Uri.https(
              'api.tcscourier.com',
              '/production/v1/cod/payment-details',
              {'consignmentNumber': parcel.cn.trim()},
            );
            final r = await _get(uri, {
              'X-IBM-Client-Id': conn.clientId.trim(),
            }, conn);
            if (r.statusCode >= 200 && r.statusCode < 300) {
              for (final map in _candidateMaps(_decode(r.body))) {
                final cn = _string(map, const [
                  'consignmentNumber',
                  'cnno',
                  'cn by courier',
                  'cn',
                ]);
                if (cn.isNotEmpty &&
                    cn.toLowerCase() != parcel.cn.toLowerCase()) {
                  continue;
                }
                final existing = byCn[parcel.cn.toLowerCase()];
                if (existing == null) continue;
                add(
                  existing.copyWith(
                    settled: _paymentSettled(map) ?? existing.settled,
                    settlementAmount: _amount(map, const [
                      'amount paid',
                      'balancePayable',
                      'BALANCE_PAYABLE',
                      'balance payable',
                    ]),
                    settlementDate: _dateString(map, const [
                      'payment date',
                      'paymentDate',
                      'ADVANCE_PAYMENT_DATE',
                    ]),
                    settlementReference: _string(map, const [
                      'payment period',
                      'Payment Period',
                      'invoiceNumber',
                    ]),
                  ),
                );
                break;
              }
            }
          } catch (_) {
            // Tracking result remains valid if COD details are unavailable.
          }
        }
      }
    }
    return CourierFetchResult(
      updates: byCn.values.toList(),
      errors: errors,
      checked: known.length,
    );
  }

  Future<CourierFetchResult> _fetchMnpAll(
    CourierConnection conn,
    List<Parcel> parcels,
  ) async {
    final byCn = <String, CourierParcelUpdate>{};
    final errors = <String>[];
    final payments = <CourierPaymentUpdate>[];
    void add(CourierParcelUpdate update) {
      final key = update.cn.toLowerCase();
      byCn[key] = byCn.containsKey(key) ? byCn[key]!.merge(update) : update;
    }

    if (conn.locationId.trim().isNotEmpty) {
      final range = _syncRange(conn, parcels);
      var month = DateTime(range.$1.year, range.$1.month);
      final lastMonth = DateTime(range.$2.year, range.$2.month);
      while (!month.isAfter(lastMonth)) {
        try {
          final r = await _postJson(
            Uri.parse('https://mnpcourier.com/mycodapi/api/Reports/QSR_Report'),
            {
              'UserName': conn.username.trim(),
              'Password': conn.password.trim(),
              'MonthNumber': month.month,
              'year': month.year,
              'locationID': conn.locationId.trim(),
            },
            conn,
          );
          _ensureOk(r, conn, 'M&P QSR report');
          for (final map in _candidateMaps(_decode(r.body))) {
            final cn = _string(map, const ['consignmentNumber']);
            if (cn.isEmpty) continue;
            try {
              add(_updateFromMap(map, cn: cn));
            } catch (_) {
              add(
                CourierParcelUpdate(
                  cn: cn,
                  rawStatus: _string(map, const ['RRStatus']),
                  status: normalizeStatus(_string(map, const ['RRStatus'])),
                  consignee: _string(map, const ['consignee']),
                  city: _string(map, const ['Destination']),
                  orderRef: _string(map, const ['orderRefNo']),
                  codAmount: _amount(map, const ['CODAmount']),
                  deliveryDate: _dateString(map, const ['deliveryDate']),
                  settled: _realReference(_string(map, const ['Chequeno']))
                      ? true
                      : null,
                  settlementReference: _string(map, const ['Chequeno']),
                ),
              );
            }
          }
        } catch (e) {
          errors.add(
            'M&P parcel list ${month.year}-${month.month}: ${_errorText(e, conn)}',
          );
        }
        month = DateTime(month.year, month.month + 1);
      }

      var start = range.$1;
      while (!start.isAfter(range.$2)) {
        var end = start.add(const Duration(days: 30));
        if (end.isAfter(range.$2)) end = range.$2;
        try {
          final r = await _postJson(
            Uri.parse(
              'https://mnpcourier.com/mycodapi/api/Reports/Payment_Report',
            ),
            {
              'UserName': conn.username.trim(),
              'Password': conn.password.trim(),
              'dateFrom': '${dateKey(start)}T00:00:00Z',
              'dateTo': '${dateKey(end)}T23:59:59Z',
              'locationID': conn.locationId.trim(),
            },
            conn,
          );
          _ensureOk(r, conn, 'M&P payment report');
          for (final map in _candidateMaps(_decode(r.body))) {
            final ref = _string(map, const ['InstrumentNumber', 'PaymentID']);
            final amount = _amount(map, const ['NetPayable']);
            if (ref.isEmpty || amount == 0) continue;
            payments.add(
              CourierPaymentUpdate(
                reference: ref,
                date:
                    _dateString(map, const ['PaidOn']) ??
                    dateKey(DateTime.now()),
                amount: amount,
                method: _string(map, const ['InstrumentMode']).isEmpty
                    ? 'Bank Transfer'
                    : _string(map, const ['InstrumentMode']),
                note: 'Fetched from M&P payment report',
              ),
            );
          }
        } catch (e) {
          errors.add(
            'M&P payment report ${dateKey(start)}: ${_errorText(e, conn)}',
          );
        }
        start = end.add(const Duration(days: 1));
      }
    }

    final known = <String, Parcel>{
      for (final p in parcels) p.cn.toLowerCase(): p,
      for (final u in byCn.values)
        u.cn.toLowerCase(): Parcel(
          id: 'sync-${u.cn}',
          cn: u.cn,
          courier: 'M&P',
          bookingDate: u.bookingDate.isEmpty
              ? dateKey(DateTime.now())
              : u.bookingDate,
        ),
    };
    for (final parcel in known.values) {
      try {
        add(await _fetchMnp(conn, parcel));
      } catch (e) {
        errors.add('${parcel.cn}: ${_errorText(e, conn)}');
      }
    }
    return CourierFetchResult(
      updates: byCn.values.toList(),
      errors: errors,
      checked: known.length,
      payments: payments,
    );
  }

  Future<CourierParcelUpdate> _fetchTrax(
    CourierConnection conn,
    Parcel parcel,
  ) async {
    if (conn.trackingEndpoint.trim().isNotEmpty) {
      return _fetchCustom(conn, parcel);
    }
    final uri = Uri.https('sonic.pk', '/api/shipment/track', {
      'tracking_number': parcel.cn.trim(),
      'type': '0',
    });
    final r = await _get(uri, {'Authorization': conn.apiKey.trim()}, conn);
    _ensureOk(r, conn, 'Trax');
    final data = _decode(r.body);
    if (data is Map && data['status'] != null && data['status'] != 0) {
      throw CourierApiException(
        _safeMessage(
          data['message']?.toString() ?? 'Trax tracking failed.',
          conn,
        ),
      );
    }
    return _updateFromDynamic(data, parcel);
  }

  /// Full-history range for account-list couriers.
  ///
  /// First sync: from the seller's chosen start date, otherwise the earliest
  /// known parcel, otherwise 10 years back, chunked by each courier adapter.
  /// Later syncs: only the recent window is listed again (known parcels are
  /// still tracked individually), unless the seller moves the start date
  /// before the earliest parcel already in the app, which forces a backfill.
  (DateTime, DateTime) _syncRange(
    CourierConnection conn,
    List<Parcel> parcels,
  ) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final chosen = DateTime.tryParse(conn.syncFromDate.trim());
    final earliest = _earliestParcelDate(parcels);
    var from = chosen ?? earliest ?? today.subtract(const Duration(days: 3650));
    from = DateTime(from.year, from.month, from.day);

    final lastSync = DateTime.tryParse(conn.lastSyncAt ?? '');
    final needsBackfill =
        chosen != null &&
        (earliest == null ||
            DateTime(
              chosen.year,
              chosen.month,
              chosen.day,
            ).isBefore(earliest.subtract(const Duration(days: 31))));
    if (lastSync != null && !needsBackfill) {
      final recent = DateTime(
        lastSync.year,
        lastSync.month,
        lastSync.day,
      ).subtract(const Duration(days: 30));
      if (recent.isAfter(from)) from = recent;
    }
    if (from.isAfter(today)) from = today;
    // Include today/yesterday shipments even when courier todate is midnight.
    return (from, today.add(const Duration(days: 1)));
  }

  bool _realReference(String value) {
    final v = value.trim();
    return v.isNotEmpty && !RegExp(r'^\*+$').hasMatch(v);
  }

  bool? _paymentSettled(Map<String, dynamic> map) {
    final direct = _bool(map, const ['settle', 'settled', 'isSettled']);
    if (direct != null) return direct;
    final status = _string(map, const [
      'payment status',
      'paymentStatus',
      'pay_status_name',
      'status',
    ]).toLowerCase();
    if (status == 'y' ||
        status.contains('paid') && !status.contains('unpaid') ||
        status.contains('settled')) {
      return true;
    }
    if (status == 'n' ||
        status.contains('unpaid') ||
        status.contains('pending')) {
      return false;
    }
    return null;
  }

  Future<_Response> _get(
    Uri uri,
    Map<String, String> headers,
    CourierConnection conn,
  ) async {
    try {
      final response = await _client
          .get(
            uri,
            headers: {
              'Accept': 'application/json, text/html;q=0.9, */*;q=0.8',
              'User-Agent': 'EcomAudit/1.1',
              ...headers,
            },
          )
          .timeout(timeout);
      return _Response(response.statusCode, response.body);
    } on TimeoutException {
      throw CourierApiException('${conn.courier} API timed out. Try again.');
    } catch (e) {
      if (e is CourierApiException) rethrow;
      throw CourierApiException(
        '${conn.courier} API could not be reached. Check internet and credentials.',
      );
    }
  }

  Future<_Response> _postJson(
    Uri uri,
    Map<String, dynamic> body,
    CourierConnection conn,
  ) async {
    try {
      final response = await _client
          .post(
            uri,
            headers: {
              'Accept': 'application/json',
              'Content-Type': 'application/json',
              'User-Agent': 'EcomAudit/1.1',
            },
            body: jsonEncode(body),
          )
          .timeout(timeout);
      return _Response(response.statusCode, response.body);
    } on TimeoutException {
      throw CourierApiException('${conn.courier} API timed out. Try again.');
    } catch (e) {
      if (e is CourierApiException) rethrow;
      throw CourierApiException(
        '${conn.courier} API could not be reached. Check internet and credentials.',
      );
    }
  }

  static const _tcsBearerRejectedMessage =
      'TCS bearer token was rejected. Regenerate/copy the full token from ENVIO Get Bearer Token, and make sure the ENVIO username, password and customer number belong to the same TCS account.';

  String _normalizeBearerToken(String token) => token
      .trim()
      .replaceFirst(RegExp(r'^Bearer\s+', caseSensitive: false), '')
      .replaceAll(RegExp(r'\s+'), '');

  void _throwIfTcsBearerRejected(dynamic data) {
    var detail = '';
    if (data is Map) {
      detail = _string(data.cast<String, dynamic>(), const [
        'message',
        'statusMessage',
        'error',
        'errorMessage',
        'detail',
      ]);
    } else if (data is String) {
      detail = data;
    }
    final lowerDetail = detail.toLowerCase();
    if (lowerDetail.contains('invalid bearer token') ||
        lowerDetail.contains('mismatch configuration')) {
      throw const CourierApiException(_tcsBearerRejectedMessage);
    }
  }

  void _ensureOk(_Response r, CourierConnection conn, String name) {
    if (r.statusCode >= 200 && r.statusCode < 300) return;
    final data = _decode(r.body);
    var detail = '';
    if (data is Map) {
      detail = _string(data.cast<String, dynamic>(), const [
        'message',
        'statusMessage',
        'error',
        'errorMessage',
        'detail',
      ]);
    } else if (data is String) {
      detail = data;
    }
    final lowerDetail = detail.toLowerCase();
    if (name.toLowerCase().startsWith('tcs') &&
        (lowerDetail.contains('invalid bearer token') ||
            lowerDetail.contains('mismatch configuration'))) {
      throw const CourierApiException(_tcsBearerRejectedMessage);
    }
    detail = _safeMessage(detail, conn);
    throw CourierApiException(
      '$name API error ${r.statusCode}${detail.isEmpty ? '' : ': $detail'}',
    );
  }

  dynamic _decode(String body) {
    final trimmed = body.trim();
    if (trimmed.isEmpty) return null;
    try {
      return jsonDecode(trimmed);
    } catch (_) {
      return trimmed;
    }
  }

  CourierParcelUpdate _updateFromDynamic(dynamic data, Parcel parcel) {
    if (data is String) {
      final raw = _statusFromText(data);
      if (raw.isEmpty) {
        throw const CourierApiException('Courier returned no readable status.');
      }
      final status = normalizeStatus(raw);
      return CourierParcelUpdate(
        cn: parcel.cn,
        rawStatus: raw,
        status: status,
        history: [raw],
      );
    }
    final maps = _candidateMaps(data);
    if (maps.isEmpty) {
      throw const CourierApiException('Courier returned no tracking data.');
    }
    final callEvents = maps
        .where((m) => _string(m, const ['OperationDesc']).isNotEmpty)
        .toList();
    if (callEvents.isNotEmpty) {
      callEvents.sort((a, b) {
        final da = _parseDate(_string(a, const ['TransactionDate']));
        final db = _parseDate(_string(b, const ['TransactionDate']));
        if (da == null || db == null) return 0;
        return da.compareTo(db);
      });
      final latest = callEvents.last;
      final raw = _string(latest, const ['OperationDesc']);
      final status = normalizeStatus(raw);
      return CourierParcelUpdate(
        cn: parcel.cn,
        rawStatus: raw,
        status: status,
        consignee: _string(latest, const ['ConsigneeName']),
        phone: _string(latest, const ['ContactNo']),
        address: _string(latest, const ['ConsigneeAddress']),
        city: _string(latest, const ['ConsigneeCity', 'DestBranch']),
        bookingDate:
            _dateString(callEvents.first, const ['TransactionDate']) ?? '',
        deliveryDate: status == 'delivered'
            ? _dateString(latest, const ['TransactionDate'])
            : null,
        returnDate: status == 'returned'
            ? _dateString(latest, const ['TransactionDate'])
            : null,
        codAmount: _amount(latest, const ['codAmount']),
        history: callEvents
            .map(
              (e) =>
                  '${_string(e, const ['TransactionDate'])} — ${_string(e, const ['OperationDesc'])}',
            )
            .toList(),
      );
    }
    Map<String, dynamic> best = maps.first;
    for (final map in maps) {
      final cn = _string(map, const [
        'trackingNumber',
        'tracking_number',
        'track_number',
        'consignmentNo',
        'consignmentNumber',
        'cn',
      ]);
      if (cn.toLowerCase() == parcel.cn.toLowerCase()) {
        best = map;
        break;
      }
    }
    return _updateFromMap(best, cn: parcel.cn);
  }

  CourierParcelUpdate _updateFromMap(
    Map<String, dynamic> map, {
    required String cn,
  }) {
    final history = _historyFromMap(map);
    var raw = _latestHistoryStatus(map) ?? '';
    if (raw.isEmpty) {
      raw = _string(map, const [
        'transactionStatus',
        'currentStatus',
        'statusName',
        'shipmentStatus',
        'trackingStatus',
        'parcelStatus',
        'booked_packet_status',
        'OperationDesc',
        'ProcessDescForPortal',
        'RRStatus',
        'cnstatus',
        'cn status',
        'status',
        'event',
        'state',
      ]);
    }
    if (raw.isEmpty && history.isNotEmpty) raw = history.last;
    if (raw.isEmpty) {
      throw const CourierApiException('Courier returned no readable status.');
    }
    final status = _statusFromCodeOrText(raw);
    return CourierParcelUpdate(
      cn: cn,
      rawStatus: raw,
      status: status,
      consignee: _string(map, const [
        'customerName',
        'consigneeName',
        'consignee_name_eng',
        'consignee',
        'receiverName',
        'consignee name',
        'customer name',
        'receiver',
        'name',
        'consigneeNameEng',
        'Consignee',
        'CustomerName',
      ]),
      phone: _string(map, const [
        'customerPhone',
        'consigneePhone',
        'consignment_phone',
        'consigneePhoneNo',
        'phone',
        'contactNo',
        'ContactNo',
        'consignee phone',
        'customer phone',
        'mobile',
        'mobileNo',
        'cell',
        'contact',
        'phoneNo',
        'ConsigneePhone',
        'CustomerPhone',
      ]),
      city: _string(map, const [
        'cityName',
        'destinationCity',
        'destination_city_name',
        'destinationCityName',
        'Destination',
        'destination',
        'city',
      ]),
      orderRef: _string(map, const [
        'orderRefNumber',
        'orderRef',
        'orderId',
        'order_id',
        'booked_packet_order_id',
        'orderRefNo',
        'customer reference',
        'reference',
        'order reference',
        'orderReference',
        'referenceNo',
        'refNo',
        'customerRef',
        'remarks',
        'remark',
        'description',
        'product',
        'productName',
        'item',
        'source',
        'channel',
      ]),
      bookingDate:
          _dateString(map, const [
            'transactionDate',
            'bookingDate',
            'bookedDate',
            'createdAt',
            'orderPickupDate',
          ]) ??
          '',
      deliveryDate: status == 'delivered'
          ? _dateString(map, const [
              'orderDeliveryDate',
              'deliveryDate',
              'deliveredAt',
              'handOverDate',
            ])
          : null,
      returnDate: status == 'returned'
          ? _dateString(map, const ['returnDate', 'returnedAt', 'rrDate'])
          : null,
      codAmount: _amount(map, const [
        'invoicePayment',
        'codAmount',
        'CODAmount',
        'collectAmount',
        'booked_packet_collect_amount',
        'amount',
      ]),
      deliveryCharges: _amount(map, const [
        'transactionFee',
        'deliveryCharges',
        'delivery charges',
        'shippingCharges',
        'shipping chg',
        'shipment_charges',
        'courierCharges',
        'freight',
        'charges',
      ]),
      returnCharges: _amount(map, const [
        'reversalFee',
        'returnCharges',
        'return_charges',
        'returnFee',
        'return charges',
        'return charge',
        'rto charges',
        'rtoCharges',
        'reversal charges',
        'returnAmount',
        'return amount',
      ]),
      tax:
          _amount(map, const ['transactionTax', 'tax', 'gst_amount', 'gst']) +
          _amount(map, const ['sales tax', 'salesTax']) +
          _amount(map, const ['fuel tax', 'fuelTax', 'fuel surcharge']) +
          _amount(map, const ['cod tax', 'codTax', 'whit', 'withholding tax']),
      settled: _paymentSettled(map),
      history: history,
      settlementAmount: _amount(map, const [
        'amount paid',
        'balancePayable',
        'BALANCE_PAYABLE',
        'balance payable',
        'AmountPaid',
        'netPayable',
      ]),
      settlementDate: _dateString(map, const [
        'payment date',
        'paymentDate',
        'invoice_cheque_date',
        'settlementDate',
        'PaidOn',
      ]),
      settlementReference: _string(map, const [
        'invoice_cheque_no',
        'Chequeno',
        'InstrumentNumber',
        'PaymentID',
        'payment period',
        'Payment Period',
      ]),
    );
  }

  String _statusFromCodeOrText(String raw) {
    switch (raw.trim()) {
      case '0001':
        return 'booked';
      case '0002':
      case '0006':
      case '0007':
        return 'returned';
      case '0003':
        return 'in_transit';
      case '0004':
        return 'out_for_delivery';
      case '0005':
        return 'delivered';
      case '0008':
      case '0013':
        return 'delivery_attempted';
      default:
        return normalizeStatus(raw);
    }
  }

  List<Map<String, dynamic>> _candidateMaps(dynamic data) {
    final out = <Map<String, dynamic>>[];
    void visit(dynamic value) {
      if (value is Map) {
        final map = value.map((k, v) => MapEntry(k.toString(), v));
        // Prefer nested trackingResponse/dist objects, but keep parents too.
        for (final key in const [
          'trackingResponse',
          'dist',
          'data',
          'result',
          'packet_list',
          'payment_list',
          'Details',
          'detail',
          'tracking_Details',
        ]) {
          if (map.containsKey(key)) visit(map[key]);
        }
        out.add(map);
        for (final entry in map.entries) {
          if (entry.value is List) {
            for (final item in entry.value as List) {
              if (item is Map) visit(item);
            }
          }
        }
      } else if (value is List) {
        for (final item in value) {
          visit(item);
        }
      }
    }

    visit(data);
    return out;
  }

  List<String> _historyFromMap(Map<String, dynamic> map) {
    final events = _historyEvents(map);
    return events
        .map((e) {
          final when = e.$2;
          final where = e.$3;
          return [
            if (when.isNotEmpty) when,
            e.$1,
            if (where.isNotEmpty) '($where)',
          ].join(' — ');
        })
        .take(30)
        .toList();
  }

  String? _latestHistoryStatus(Map<String, dynamic> map) {
    final events = _historyEvents(map);
    if (events.isEmpty) return null;
    var best = events.last;
    DateTime? bestDate = _parseDate(best.$2);
    for (final event in events) {
      final d = _parseDate(event.$2);
      if (d != null && (bestDate == null || d.isAfter(bestDate))) {
        best = event;
        bestDate = d;
      }
    }
    return best.$1;
  }

  List<(String, String, String)> _historyEvents(Map<String, dynamic> map) {
    for (final key in const [
      'transactionStatusHistory',
      'CNTrackingDetail',
      'trackingHistory',
      'tracking_history',
      'history',
      'events',
      'trackingDetails',
      'Tracking Detail',
      'tracking_history',
      'details',
    ]) {
      final value = _value(map, [key]);
      if (value is List) {
        final events = <(String, String, String)>[];
        for (final item in value) {
          if (item is Map) {
            final m = item.map((k, v) => MapEntry(k.toString(), v));
            final status = _string(m, const [
              'transactionStatusMessage',
              'TrackingStatus',
              'trackingStatus',
              'statusName',
              'status',
              'Staus',
              'event',
              'description',
              'TrackingNarration',
            ]);
            if (status.isEmpty) continue;
            events.add((
              status,
              _string(m, const [
                'TransactionTime',
                'transactionTime',
                'dateTime',
                'date',
                'Activity Date',
                'date_time',
                'time',
                'createdAt',
              ]),
              _string(m, const ['Location', 'location', 'city', 'branch']),
            ));
          } else if (item != null && item.toString().trim().isNotEmpty) {
            events.add((item.toString().trim(), '', ''));
          }
        }
        if (events.isNotEmpty) return events;
      }
    }
    return const [];
  }

  dynamic _value(Map<String, dynamic> map, List<String> keys) {
    String norm(String s) =>
        s.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');
    final wanted = keys.map(norm).toSet();
    for (final entry in map.entries) {
      if (wanted.contains(norm(entry.key))) return entry.value;
    }
    return null;
  }

  String _string(Map<String, dynamic> map, List<String> keys) {
    final v = _value(map, keys);
    if (v == null || v is Map || v is List) return '';
    return v.toString().trim();
  }

  double _amount(Map<String, dynamic> map, List<String> keys) {
    final v = _value(map, keys);
    if (v == null) return 0;
    return toDouble(v);
  }

  bool? _bool(Map<String, dynamic> map, List<String> keys) {
    final v = _value(map, keys);
    if (v is bool) return v;
    if (v == null) return null;
    final s = v.toString().trim().toLowerCase();
    if (s == 'true' || s == 'yes' || s == '1' || s == 'settled') return true;
    if (s == 'false' || s == 'no' || s == '0' || s == 'pending') return false;
    return null;
  }

  String? _dateString(Map<String, dynamic> map, List<String> keys) {
    final raw = _string(map, keys);
    if (raw.isEmpty) return null;
    final d = _parseDate(raw);
    return d == null ? null : dateKey(d);
  }

  DateTime? _parseDate(String raw) {
    final s = raw.trim();
    if (s.isEmpty) return null;
    final iso = DateTime.tryParse(s.replaceAll('/', '-'));
    if (iso != null) return iso;
    final numeric = RegExp(r'(\d{1,2})[-/](\d{1,2})[-/](\d{2,4})')
        .firstMatch(s);
    if (numeric != null) {
      var year = int.parse(numeric.group(3)!);
      if (year < 100) year += 2000;
      return DateTime(
        year,
        int.parse(numeric.group(2)!),
        int.parse(numeric.group(1)!),
      );
    }
    const months = {
      'jan': 1,
      'feb': 2,
      'mar': 3,
      'apr': 4,
      'may': 5,
      'jun': 6,
      'jul': 7,
      'aug': 8,
      'sep': 9,
      'oct': 10,
      'nov': 11,
      'dec': 12,
    };
    final named = RegExp(r'(\d{1,2})[ -]([A-Za-z]{3,9})[ -](\d{4})')
        .firstMatch(s);
    if (named != null) {
      final month = months[named.group(2)!.substring(0, 3).toLowerCase()];
      if (month != null) {
        return DateTime(
          int.parse(named.group(3)!),
          month,
          int.parse(named.group(1)!),
        );
      }
    }
    return null;
  }

  DateTime? _earliestParcelDate(List<Parcel> parcels) {
    DateTime? earliest;
    for (final p in parcels) {
      final d = DateTime.tryParse(p.bookingDate);
      if (d != null && (earliest == null || d.isBefore(earliest))) {
        earliest = d;
      }
    }
    return earliest;
  }

  String _statusFromText(String text) {
    final lower = text.toLowerCase();
    for (final phrase in const [
      'return to origin',
      'out for return',
      'returned',
      'out for delivery',
      'delivery attempted',
      'attempt made',
      'delivered',
      'picked up',
      'in transit',
      'booked',
    ]) {
      if (lower.contains(phrase)) return phrase;
    }
    return '';
  }

  String _stripHtml(String html) => html
      .replaceAll(
        RegExp(r'<script[\s\S]*?</script>', caseSensitive: false),
        ' ',
      )
      .replaceAll(RegExp(r'<style[\s\S]*?</style>', caseSensitive: false), ' ')
      .replaceAll(RegExp(r'<[^>]+>'), ' ')
      .replaceAll('&nbsp;', ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();

  String _errorText(Object e, CourierConnection conn) {
    if (e is CourierApiException) return _safeMessage(e.message, conn);
    return _safeMessage(e.toString(), conn);
  }

  String _safeMessage(String message, CourierConnection conn) {
    var out = message.trim();
    for (final secret in [
      conn.apiKey,
      _normalizeBearerToken(conn.apiKey),
      conn.apiSecret,
      conn.clientId,
      conn.password,
    ]) {
      if (secret.trim().isNotEmpty) {
        out = out.replaceAll(secret.trim(), '[hidden]');
      }
    }
    out = out.replaceAll(RegExp(r'https?://\S+'), '[courier API]');
    if (out.length > 220) out = '${out.substring(0, 220)}…';
    return out;
  }
}
