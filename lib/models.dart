// Data models for Ecom Audit. All models serialize to JSON so the whole
// store can persist with SharedPreferences (works on Android and web).
import 'dart:convert';

String uid() => DateTime.now().microsecondsSinceEpoch.toString();

/// Canonical couriers supported by the app.
const List<String> couriers = [
  'TCS',
  'PostEx',
  'Leopards',
  'M&P',
  'Trax',
  'Call Courier',
  'Pakistan Post',
  'Other',
];

/// Canonical parcel/order statuses.
const List<String> parcelStatuses = [
  'booked',
  'picked_up',
  'in_transit',
  'out_for_delivery',
  'delivered',
  'delivery_attempted',
  'returned',
  'return_in_transit',
  'cancelled',
  'lost',
  'damaged',
];

const Map<String, String> statusLabels = {
  'booked': 'Booked',
  'picked_up': 'Picked Up',
  'in_transit': 'In Transit',
  'out_for_delivery': 'Out for Delivery',
  'delivered': 'Delivered',
  'delivery_attempted': 'Delivery Attempted',
  'returned': 'Returned',
  'return_in_transit': 'Returned',
  'cancelled': 'Cancelled',
  'lost': 'Lost',
  'damaged': 'Damaged',
};

/// Normalizes a raw status string (e.g. from TCS or a CSV) to a canonical one.
String normalizeStatus(String raw) {
  final s = raw.trim().toLowerCase().replaceAll('_', ' ');
  if (s.isEmpty) return 'booked';
  if (s == 'ok') return 'delivered';
  if (s == 'ro' || s == 'rs') return 'returned';
  if (s == 'rt') return 'returned';
  if (s == 'cn') return 'cancelled';
  if (s == 'od') return 'out_for_delivery';
  if (s.contains('delivered to warehouse') ||
      s.contains('delivered to vendor') ||
      s.contains('return to sender') ||
      s.contains('returned to shipper')) {
    return 'returned';
  }
  if (s.contains('out for return') ||
      s.contains('return in transit') ||
      s.contains('return - in transit') ||
      s.contains('return – in transit') ||
      s.contains('return - out for delivery') ||
      s.contains('return – out for delivery') ||
      s.contains('failed delivered') ||
      s.contains('being return') ||
      s.contains('ready for return') ||
      s.contains('unsuccessful return attempt') ||
      s.contains('en-route to') && s.contains('return')) {
    return 'returned';
  }
  if (s.contains('return to origin') ||
      s.contains('return to shipper') ||
      s.contains('return to vendor') ||
      s.contains('returned to origin') ||
      s.contains('rto delivered') ||
      s == 'returned' ||
      s.contains('returned')) {
    return 'returned';
  }
  if (s.contains('return') || s.contains('rto')) {
    return 'returned';
  }
  if (s.contains('out for delivery') ||
      s.contains('package on route') ||
      s.contains('package on root') ||
      s.contains('assign to courier') ||
      s.contains('assigned to courier')) {
    return 'out_for_delivery';
  }
  if (s == 'pending' ||
      s.contains('attempt') ||
      s.contains('delivery under review') ||
      s.contains('hold for advice') ||
      s.contains('undelivered')) {
    return 'delivery_attempted';
  }
  if (s == 'delivered' ||
      s.contains('delivered') ||
      s.contains('delivery successful') ||
      s.contains('handed over')) {
    return 'delivered';
  }
  if (s.contains('cancel')) return 'cancelled';
  if (s.contains('lost')) return 'lost';
  if (s.contains('damage')) return 'damaged';
  if (s.contains('picked') || s.contains('pickup')) return 'picked_up';
  if (s.contains('booked') ||
      s.contains('merchant warehouse') ||
      s.contains('unbooked')) {
    return 'booked';
  }
  if (s.contains('transit') ||
      s.contains('warehouse') ||
      s.contains('route') ||
      s.contains('arrived') ||
      s.contains('departed') ||
      s.contains('in process')) {
    return 'in_transit';
  }
  return 'in_transit';
}

double toDouble(dynamic v) {
  if (v == null) return 0;
  if (v is num) return v.toDouble();
  return double.tryParse(v.toString().replaceAll(',', '').trim()) ?? 0;
}

DateTime parseDate(String? s) {
  if (s == null || s.isEmpty) return DateTime.now();
  return DateTime.tryParse(s) ?? DateTime.now();
}

String dateKey(DateTime d) =>
    '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

class CostHistoryEntry {
  final String date;
  final double cost;
  final String note;
  CostHistoryEntry({required this.date, required this.cost, this.note = ''});
  Map<String, dynamic> toJson() => {'date': date, 'cost': cost, 'note': note};
  factory CostHistoryEntry.fromJson(Map<String, dynamic> j) => CostHistoryEntry(
    date: j['date'] as String? ?? '',
    cost: toDouble(j['cost']),
    note: j['note'] as String? ?? '',
  );
}

class Product {
  final String id;
  String name;
  String sku;
  double purchaseCost;
  double packingCost;
  double otherExpenses;
  double sellingPrice;
  String alternateSellingPrices;
  int stock;
  List<CostHistoryEntry> costHistory;

  Product({
    required this.id,
    required this.name,
    this.sku = '',
    this.purchaseCost = 0,
    this.packingCost = 0,
    this.otherExpenses = 0,
    this.sellingPrice = 0,
    this.alternateSellingPrices = '',
    this.stock = 0,
    List<CostHistoryEntry>? costHistory,
  }) : costHistory = costHistory ?? [];

  double get totalCost => purchaseCost + packingCost + otherExpenses;
  List<double> get allSellingPrices => [
    sellingPrice,
    ...alternateSellingPrices
        .split(RegExp(r'[,/ ]+'))
        .map((e) => double.tryParse(e.trim()) ?? 0)
        .where((e) => e > 0),
  ];

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'sku': sku,
    'purchaseCost': purchaseCost,
    'packingCost': packingCost,
    'otherExpenses': otherExpenses,
    'sellingPrice': sellingPrice,
    'alternateSellingPrices': alternateSellingPrices,
    'stock': stock,
    'costHistory': costHistory.map((e) => e.toJson()).toList(),
  };

  factory Product.fromJson(Map<String, dynamic> j) => Product(
    id: j['id'] as String? ?? uid(),
    name: j['name'] as String? ?? '',
    sku: j['sku'] as String? ?? '',
    purchaseCost: toDouble(j['purchaseCost']),
    packingCost: toDouble(j['packingCost']),
    otherExpenses: toDouble(j['otherExpenses']),
    sellingPrice: toDouble(j['sellingPrice']),
    alternateSellingPrices: j['alternateSellingPrices'] as String? ?? '',
    stock: (j['stock'] as num?)?.toInt() ?? 0,
    costHistory: (j['costHistory'] as List? ?? [])
        .map((e) => CostHistoryEntry.fromJson(e as Map<String, dynamic>))
        .toList(),
  );
}

class Order {
  final String id;
  String orderId;
  String customerName;
  String customerPhone;
  String city;
  String productId;
  String productName;
  int quantity;
  double sellingPrice;
  double codAmount;
  double productCost; // snapshot at order time — never changes later
  double packingCost;
  String courier;
  String trackingNumber;
  String status; // booked/in_transit/delivered/returned/cancelled
  String paymentStatus; // pending/settled
  String bookingDate; // yyyy-MM-dd
  double deliveryCharges;
  double tax;

  Order({
    required this.id,
    required this.orderId,
    this.customerName = '',
    this.customerPhone = '',
    this.city = '',
    this.productId = '',
    this.productName = '',
    this.quantity = 1,
    this.sellingPrice = 0,
    this.codAmount = 0,
    this.productCost = 0,
    this.packingCost = 0,
    this.courier = 'TCS',
    this.trackingNumber = '',
    this.status = 'booked',
    this.paymentStatus = 'pending',
    String? bookingDate,
    this.deliveryCharges = 0,
    this.tax = 0,
  }) : bookingDate = bookingDate ?? dateKey(DateTime.now());

  /// Profit for this order. Delivered: COD - costs. Returned: loss of
  /// return charges + packing (packing wasted) + product cost exposure is
  /// reported separately by the caller.
  double get profit {
    if (status == 'returned') {
      return -(deliveryCharges + tax);
    }
    if (status == 'delivered') {
      return codAmount -
          (productCost * quantity) -
          (packingCost * quantity) -
          deliveryCharges -
          tax;
    }
    return 0;
  }

  double get returnedLoss => (deliveryCharges) + tax + (packingCost * quantity);

  Map<String, dynamic> toJson() => {
    'id': id,
    'orderId': orderId,
    'customerName': customerName,
    'customerPhone': customerPhone,
    'city': city,
    'productId': productId,
    'productName': productName,
    'quantity': quantity,
    'sellingPrice': sellingPrice,
    'codAmount': codAmount,
    'productCost': productCost,
    'packingCost': packingCost,
    'courier': courier,
    'trackingNumber': trackingNumber,
    'status': status,
    'paymentStatus': paymentStatus,
    'bookingDate': bookingDate,
    'deliveryCharges': deliveryCharges,
    'tax': tax,
  };

  factory Order.fromJson(Map<String, dynamic> j) => Order(
    id: j['id'] as String? ?? uid(),
    orderId: j['orderId'] as String? ?? '',
    customerName: j['customerName'] as String? ?? '',
    customerPhone: j['customerPhone'] as String? ?? '',
    city: j['city'] as String? ?? '',
    productId: j['productId'] as String? ?? '',
    productName: j['productName'] as String? ?? '',
    quantity: (j['quantity'] as num?)?.toInt() ?? 1,
    sellingPrice: toDouble(j['sellingPrice']),
    codAmount: toDouble(j['codAmount']),
    productCost: toDouble(j['productCost']),
    packingCost: toDouble(j['packingCost']),
    courier: j['courier'] as String? ?? 'TCS',
    trackingNumber: j['trackingNumber'] as String? ?? '',
    status: j['status'] as String? ?? 'booked',
    paymentStatus: j['paymentStatus'] as String? ?? 'pending',
    bookingDate: j['bookingDate'] as String? ?? '',
    deliveryCharges: toDouble(j['deliveryCharges']),
    tax: toDouble(j['tax']),
  );
}

class Parcel {
  final String id;
  String cn;
  String orderRef;
  String bookingDate;
  String consignee;
  String phone;
  String address;
  String city;
  String courier;
  String status;
  double codAmount;
  double deliveryCharges;
  double returnCharges;
  double tax;
  String? deliveryDate;
  String? returnDate;
  String paymentStatus; // pending/settled
  double estimatedCharges;
  double actualCharges;
  String rawStatus;
  String? lastSyncedAt;
  List<String> trackingHistory;
  double settlementAmount;
  String? settlementDate;
  String settlementReference;
  String productId;
  String productName;
  int productQuantity;
  double productCost;
  double packingCost;
  bool inventoryReceived;
  String? inventoryReceivedDate;
  bool inventoryGiven;
  String? inventoryGivenDate;

  Parcel({
    required this.id,
    required this.cn,
    this.orderRef = '',
    String? bookingDate,
    this.consignee = '',
    this.phone = '',
    this.address = '',
    this.city = '',
    this.courier = 'TCS',
    this.status = 'booked',
    this.codAmount = 0,
    this.deliveryCharges = 0,
    this.returnCharges = 0,
    this.tax = 0,
    this.deliveryDate,
    this.returnDate,
    this.paymentStatus = 'pending',
    this.estimatedCharges = 0,
    this.actualCharges = 0,
    this.rawStatus = '',
    this.lastSyncedAt,
    List<String>? trackingHistory,
    this.settlementAmount = 0,
    this.settlementDate,
    this.settlementReference = '',
    this.productId = '',
    this.productName = '',
    this.productQuantity = 1,
    this.productCost = 0,
    this.packingCost = 0,
    this.inventoryReceived = false,
    this.inventoryReceivedDate,
    this.inventoryGiven = false,
    this.inventoryGivenDate,
  }) : trackingHistory = trackingHistory ?? [],
       bookingDate = bookingDate ?? dateKey(DateTime.now());

  double get netCodReceivable => codAmount - deliveryCharges - tax;

  Map<String, dynamic> toJson() => {
    'id': id,
    'cn': cn,
    'orderRef': orderRef,
    'bookingDate': bookingDate,
    'consignee': consignee,
    'phone': phone,
    'address': address,
    'city': city,
    'courier': courier,
    'status': status,
    'codAmount': codAmount,
    'deliveryCharges': deliveryCharges,
    'returnCharges': returnCharges,
    'tax': tax,
    'deliveryDate': deliveryDate,
    'returnDate': returnDate,
    'paymentStatus': paymentStatus,
    'estimatedCharges': estimatedCharges,
    'actualCharges': actualCharges,
    'rawStatus': rawStatus,
    'lastSyncedAt': lastSyncedAt,
    'trackingHistory': trackingHistory,
    'settlementAmount': settlementAmount,
    'settlementDate': settlementDate,
    'settlementReference': settlementReference,
    'productId': productId,
    'productName': productName,
    'productQuantity': productQuantity,
    'productCost': productCost,
    'packingCost': packingCost,
    'inventoryReceived': inventoryReceived,
    'inventoryReceivedDate': inventoryReceivedDate,
    'inventoryGiven': inventoryGiven,
    'inventoryGivenDate': inventoryGivenDate,
  };

  factory Parcel.fromJson(Map<String, dynamic> j) => Parcel(
    id: j['id'] as String? ?? uid(),
    cn: j['cn'] as String? ?? '',
    orderRef: j['orderRef'] as String? ?? '',
    bookingDate: j['bookingDate'] as String? ?? '',
    consignee: j['consignee'] as String? ?? '',
    phone: j['phone'] as String? ?? '',
    address: j['address'] as String? ?? '',
    city: j['city'] as String? ?? '',
    courier: j['courier'] as String? ?? 'TCS',
    status: j['status'] as String? ?? 'booked',
    codAmount: toDouble(j['codAmount']),
    deliveryCharges: toDouble(j['deliveryCharges']),
    returnCharges: toDouble(j['returnCharges']),
    tax: toDouble(j['tax']),
    deliveryDate: j['deliveryDate'] as String?,
    returnDate: j['returnDate'] as String?,
    paymentStatus: j['paymentStatus'] as String? ?? 'pending',
    estimatedCharges: toDouble(j['estimatedCharges']),
    actualCharges: toDouble(j['actualCharges']),
    rawStatus: j['rawStatus'] as String? ?? '',
    lastSyncedAt: j['lastSyncedAt'] as String?,
    trackingHistory: (j['trackingHistory'] as List? ?? [])
        .map((e) => e.toString())
        .toList(),
    settlementAmount: toDouble(j['settlementAmount']),
    settlementDate: j['settlementDate'] as String?,
    settlementReference: j['settlementReference'] as String? ?? '',
    productId: j['productId'] as String? ?? '',
    productName: j['productName'] as String? ?? '',
    productQuantity: (j['productQuantity'] as num?)?.toInt() ?? 1,
    productCost: toDouble(j['productCost']),
    packingCost: toDouble(j['packingCost']),
    inventoryReceived: j['inventoryReceived'] as bool? ?? false,
    inventoryReceivedDate: j['inventoryReceivedDate'] as String?,
    inventoryGiven: j['inventoryGiven'] as bool? ?? false,
    inventoryGivenDate: j['inventoryGivenDate'] as String?,
  );
}

class Payment {
  final String id;
  String date;
  String courier;
  String transactionId;
  double amount;
  String bankRef;
  String method; // Bank Transfer / Cash / Cheque
  String bankAccountId;
  String note;

  Payment({
    required this.id,
    String? date,
    this.courier = 'TCS',
    this.transactionId = '',
    this.amount = 0,
    this.bankRef = '',
    this.method = 'Bank Transfer',
    this.bankAccountId = '',
    this.note = '',
  }) : date = date ?? dateKey(DateTime.now());

  Map<String, dynamic> toJson() => {
    'id': id,
    'date': date,
    'courier': courier,
    'transactionId': transactionId,
    'amount': amount,
    'bankRef': bankRef,
    'method': method,
    'bankAccountId': bankAccountId,
    'note': note,
  };

  factory Payment.fromJson(Map<String, dynamic> j) => Payment(
    id: j['id'] as String? ?? uid(),
    date: j['date'] as String? ?? '',
    courier: j['courier'] as String? ?? 'TCS',
    transactionId: j['transactionId'] as String? ?? '',
    amount: toDouble(j['amount']),
    bankRef: j['bankRef'] as String? ?? '',
    method: j['method'] as String? ?? 'Bank Transfer',
    bankAccountId: j['bankAccountId'] as String? ?? '',
    note: j['note'] as String? ?? '',
  );
}

class BankAccount {
  final String id;
  String bankName;
  String title;
  String accountNumber;
  String iban;

  BankAccount({
    required this.id,
    this.bankName = '',
    this.title = '',
    this.accountNumber = '',
    this.iban = '',
  });

  Map<String, dynamic> toJson() => {
    'id': id,
    'bankName': bankName,
    'title': title,
    'accountNumber': accountNumber,
    'iban': iban,
  };

  factory BankAccount.fromJson(Map<String, dynamic> j) => BankAccount(
    id: j['id'] as String? ?? uid(),
    bankName: j['bankName'] as String? ?? '',
    title: j['title'] as String? ?? '',
    accountNumber: j['accountNumber'] as String? ?? '',
    iban: j['iban'] as String? ?? '',
  );
}

class Expense {
  final String id;
  String date;
  String type; // Meta, Instagram, TikTok, Google, Influencer, Other
  double amount;
  String note;

  Expense({
    required this.id,
    String? date,
    this.type = 'Meta',
    this.amount = 0,
    this.note = '',
  }) : date = date ?? dateKey(DateTime.now());

  Map<String, dynamic> toJson() => {
    'id': id,
    'date': date,
    'type': type,
    'amount': amount,
    'note': note,
  };

  factory Expense.fromJson(Map<String, dynamic> j) => Expense(
    id: j['id'] as String? ?? uid(),
    date: j['date'] as String? ?? '',
    type: j['type'] as String? ?? 'Meta',
    amount: toDouble(j['amount']),
    note: j['note'] as String? ?? '',
  );
}

class Adjustment {
  final String id;
  String date;
  String courier;
  double amount;
  String reason;

  Adjustment({
    required this.id,
    String? date,
    this.courier = 'TCS',
    this.amount = 0,
    required this.reason,
  }) : date = date ?? dateKey(DateTime.now());

  Map<String, dynamic> toJson() => {
    'id': id,
    'date': date,
    'courier': courier,
    'amount': amount,
    'reason': reason,
  };

  factory Adjustment.fromJson(Map<String, dynamic> j) => Adjustment(
    id: j['id'] as String? ?? uid(),
    date: j['date'] as String? ?? '',
    courier: j['courier'] as String? ?? 'TCS',
    amount: toDouble(j['amount']),
    reason: j['reason'] as String? ?? '',
  );
}

class AuditEntry {
  final String id;
  String timestamp;
  String action;
  String detail;

  AuditEntry({
    required this.id,
    required this.timestamp,
    required this.action,
    this.detail = '',
  });

  Map<String, dynamic> toJson() => {
    'id': id,
    'timestamp': timestamp,
    'action': action,
    'detail': detail,
  };

  factory AuditEntry.fromJson(Map<String, dynamic> j) => AuditEntry(
    id: j['id'] as String? ?? uid(),
    timestamp: j['timestamp'] as String? ?? '',
    action: j['action'] as String? ?? '',
    detail: j['detail'] as String? ?? '',
  );
}

class CourierRate {
  double withinCityDelivery;
  double withinCityReturn;
  double punjabDelivery;
  double otherProvinceDelivery;
  double weightBased;
  double extraWeight;
  double fuelSurchargePct;
  double codFee;
  double taxPct;
  double otherCharges;

  CourierRate({
    this.withinCityDelivery = 0,
    this.withinCityReturn = 0,
    this.punjabDelivery = 0,
    this.otherProvinceDelivery = 0,
    this.weightBased = 0,
    this.extraWeight = 0,
    this.fuelSurchargePct = 0,
    this.codFee = 0,
    this.taxPct = 0,
    this.otherCharges = 0,
  });

  Map<String, dynamic> toJson() => {
    'withinCityDelivery': withinCityDelivery,
    'withinCityReturn': withinCityReturn,
    'punjabDelivery': punjabDelivery,
    'otherProvinceDelivery': otherProvinceDelivery,
    'weightBased': weightBased,
    'extraWeight': extraWeight,
    'fuelSurchargePct': fuelSurchargePct,
    'codFee': codFee,
    'taxPct': taxPct,
    'otherCharges': otherCharges,
  };

  factory CourierRate.fromJson(Map<String, dynamic> j) => CourierRate(
    withinCityDelivery: toDouble(j['withinCityDelivery']),
    withinCityReturn: toDouble(j['withinCityReturn']),
    punjabDelivery: toDouble(j['punjabDelivery']),
    otherProvinceDelivery: toDouble(j['otherProvinceDelivery']),
    weightBased: toDouble(j['weightBased']),
    extraWeight: toDouble(j['extraWeight']),
    fuelSurchargePct: toDouble(j['fuelSurchargePct']),
    codFee: toDouble(j['codFee']),
    taxPct: toDouble(j['taxPct']),
    otherCharges: toDouble(j['otherCharges']),
  );
}

class CourierConnection {
  String courier;
  String apiKey;
  String apiSecret;
  String clientId;
  String accountNumber;
  String username;
  String password;
  bool connected;
  String apiBaseUrl;
  String trackingEndpoint;
  String authHeaderName;
  String syncFromDate;
  String locationId;
  bool autoSync;
  String? lastSyncAt;
  String lastSyncMessage;

  CourierConnection({
    required this.courier,
    this.apiKey = '',
    this.apiSecret = '',
    this.clientId = '',
    this.accountNumber = '',
    this.username = '',
    this.password = '',
    this.connected = false,
    this.apiBaseUrl = '',
    this.trackingEndpoint = '',
    this.authHeaderName = '',
    this.syncFromDate = '',
    this.locationId = '',
    this.autoSync = true,
    this.lastSyncAt,
    this.lastSyncMessage = '',
  });

  bool get hasRequiredCredentials {
    switch (courier) {
      case 'TCS':
        return clientId.trim().isNotEmpty ||
            (username.trim().isNotEmpty &&
                password.trim().isNotEmpty &&
                accountNumber.trim().isNotEmpty);
      case 'PostEx':
        return apiKey.trim().isNotEmpty;
      case 'Leopards':
        return apiKey.trim().isNotEmpty && password.trim().isNotEmpty;
      case 'M&P':
        return username.trim().isNotEmpty &&
            password.trim().isNotEmpty &&
            accountNumber.trim().isNotEmpty;
      case 'Call Courier':
      case 'Pakistan Post':
        return true;
      case 'Trax':
        return apiKey.trim().isNotEmpty || trackingEndpoint.trim().isNotEmpty;
      case 'Other':
        return trackingEndpoint.trim().isNotEmpty;
      default:
        return apiKey.trim().isNotEmpty ||
            clientId.trim().isNotEmpty ||
            username.trim().isNotEmpty;
    }
  }

  String get credentialHint {
    switch (courier) {
      case 'TCS':
        return 'For full TCS history fill ENVIO bearer token + ENVIO username + ENVIO password + account/customer number.';
      case 'PostEx':
        return 'PostEx merchant API token required.';
      case 'Leopards':
        return 'Leopards API key and API password required.';
      case 'M&P':
        return 'M&P API username, API password and account number required.';
      case 'Call Courier':
        return 'Tracking works by CN; account number is optional.';
      case 'Pakistan Post':
        return 'Tracking works by article/CN number; no API key needed.';
      case 'Trax':
        return 'Trax/Sonic API key required (from sonic.pk profile).';
      default:
        return 'Enter a tracking API endpoint. Use {cn} where the tracking number belongs.';
    }
  }

  Map<String, dynamic> toJson() => {
    'courier': courier,
    'apiKey': apiKey,
    'apiSecret': apiSecret,
    'clientId': clientId,
    'accountNumber': accountNumber,
    'username': username,
    'password': password,
    'connected': connected,
    'apiBaseUrl': apiBaseUrl,
    'trackingEndpoint': trackingEndpoint,
    'authHeaderName': authHeaderName,
    'syncFromDate': syncFromDate,
    'locationId': locationId,
    'autoSync': autoSync,
    'lastSyncAt': lastSyncAt,
    'lastSyncMessage': lastSyncMessage,
  };

  factory CourierConnection.fromJson(Map<String, dynamic> j) =>
      CourierConnection(
        courier: j['courier'] as String? ?? '',
        apiKey: j['apiKey'] as String? ?? '',
        apiSecret: j['apiSecret'] as String? ?? '',
        clientId: j['clientId'] as String? ?? '',
        accountNumber: j['accountNumber'] as String? ?? '',
        username: j['username'] as String? ?? '',
        password: j['password'] as String? ?? '',
        connected: j['connected'] as bool? ?? false,
        apiBaseUrl: j['apiBaseUrl'] as String? ?? '',
        trackingEndpoint: j['trackingEndpoint'] as String? ?? '',
        authHeaderName: j['authHeaderName'] as String? ?? '',
        syncFromDate: j['syncFromDate'] as String? ?? '',
        locationId: j['locationId'] as String? ?? '',
        autoSync: j['autoSync'] as bool? ?? true,
        lastSyncAt: j['lastSyncAt'] as String?,
        lastSyncMessage: j['lastSyncMessage'] as String? ?? '',
      );
}

class SyncLog {
  final String id;
  String timestamp;
  String courier;
  String trigger;
  bool success;
  int checked;
  int updated;
  int imported;
  int failed;
  String message;

  SyncLog({
    required this.id,
    required this.timestamp,
    required this.courier,
    this.trigger = 'manual',
    this.success = true,
    this.checked = 0,
    this.updated = 0,
    this.imported = 0,
    this.failed = 0,
    this.message = '',
  });

  Map<String, dynamic> toJson() => {
    'id': id,
    'timestamp': timestamp,
    'courier': courier,
    'trigger': trigger,
    'success': success,
    'checked': checked,
    'updated': updated,
    'imported': imported,
    'failed': failed,
    'message': message,
  };

  factory SyncLog.fromJson(Map<String, dynamic> j) => SyncLog(
    id: j['id'] as String? ?? uid(),
    timestamp: j['timestamp'] as String? ?? '',
    courier: j['courier'] as String? ?? '',
    trigger: j['trigger'] as String? ?? 'manual',
    success: j['success'] as bool? ?? true,
    checked: (j['checked'] as num?)?.toInt() ?? 0,
    updated: (j['updated'] as num?)?.toInt() ?? 0,
    imported: (j['imported'] as num?)?.toInt() ?? 0,
    failed: (j['failed'] as num?)?.toInt() ?? 0,
    message: j['message'] as String? ?? '',
  );
}

class AuthAccount {
  String name;
  String email;
  String salt;
  String passwordHash;
  String createdAt;

  AuthAccount({
    required this.name,
    required this.email,
    required this.salt,
    required this.passwordHash,
    required this.createdAt,
  });

  Map<String, dynamic> toJson() => {
    'name': name,
    'email': email,
    'salt': salt,
    'passwordHash': passwordHash,
    'createdAt': createdAt,
  };

  factory AuthAccount.fromJson(Map<String, dynamic> j) => AuthAccount(
    name: j['name'] as String? ?? '',
    email: j['email'] as String? ?? '',
    salt: j['salt'] as String? ?? '',
    passwordHash: j['passwordHash'] as String? ?? '',
    createdAt: j['createdAt'] as String? ?? '',
  );
}

class AppSettings {
  String businessName;
  String username;
  String ownerName;
  String email;
  String phone;
  String city;
  String currency;
  double defaultPackingCost;
  bool darkMode;
  bool setupDone;
  Map<String, bool> notifications;
  Map<String, CourierRate> courierRates;

  AppSettings({
    this.businessName = '',
    this.username = '',
    this.ownerName = '',
    this.email = '',
    this.phone = '',
    this.city = '',
    this.currency = 'PKR',
    this.defaultPackingCost = 0,
    this.darkMode = true,
    this.setupDone = false,
    Map<String, bool>? notifications,
    Map<String, CourierRate>? courierRates,
  }) : notifications =
           notifications ??
           {
             'payment_received': true,
             'cod_delayed': true,
             'parcel_delivered': true,
             'parcel_returned': true,
             'shipment_delayed': true,
             'deduction': true,
             'payment_mismatch': true,
             'outstanding': true,
             'api_error': true,
           },
       courierRates = courierRates ?? {};

  Map<String, dynamic> toJson() => {
    'businessName': businessName,
    'username': username,
    'ownerName': ownerName,
    'email': email,
    'phone': phone,
    'city': city,
    'currency': currency,
    'defaultPackingCost': defaultPackingCost,
    'darkMode': darkMode,
    'setupDone': setupDone,
    'notifications': notifications,
    'courierRates': courierRates.map((k, v) => MapEntry(k, v.toJson())),
  };

  factory AppSettings.fromJson(Map<String, dynamic> j) => AppSettings(
    businessName: j['businessName'] as String? ?? '',
    username: j['username'] as String? ?? '',
    ownerName: j['ownerName'] as String? ?? '',
    email: j['email'] as String? ?? '',
    phone: j['phone'] as String? ?? '',
    city: j['city'] as String? ?? '',
    currency: j['currency'] as String? ?? 'PKR',
    defaultPackingCost: toDouble(j['defaultPackingCost']),
    darkMode: j['darkMode'] as bool? ?? true,
    setupDone: j['setupDone'] as bool? ?? false,
    notifications: (j['notifications'] as Map<String, dynamic>?)?.map(
      (k, v) => MapEntry(k, v as bool? ?? true),
    ),
    courierRates:
        (j['courierRates'] as Map<String, dynamic>?)?.map(
          (k, v) =>
              MapEntry(k, CourierRate.fromJson(v as Map<String, dynamic>)),
        ) ??
        {},
  );
}

/// Minimal CSV parser: handles quoted fields and commas inside quotes.
List<List<String>> parseCsv(String text) {
  final rows = <List<String>>[];
  var current = <String>[];
  final buf = StringBuffer();
  var inQuotes = false;
  for (var i = 0; i < text.length; i++) {
    final ch = text[i];
    if (inQuotes) {
      if (ch == '"') {
        if (i + 1 < text.length && text[i + 1] == '"') {
          buf.write('"');
          i++;
        } else {
          inQuotes = false;
        }
      } else {
        buf.write(ch);
      }
    } else if (ch == '"') {
      inQuotes = true;
    } else if (ch == ',') {
      current.add(buf.toString().trim());
      buf.clear();
    } else if (ch == '\n' || ch == '\r') {
      if (ch == '\r' && i + 1 < text.length && text[i + 1] == '\n') i++;
      current.add(buf.toString().trim());
      buf.clear();
      if (current.any((c) => c.isNotEmpty)) rows.add(current);
      current = <String>[];
    } else {
      buf.write(ch);
    }
  }
  if (buf.isNotEmpty || current.isNotEmpty) {
    current.add(buf.toString().trim());
    if (current.any((c) => c.isNotEmpty)) rows.add(current);
  }
  return rows;
}

String toCsv(List<List<String>> rows) {
  String esc(String s) {
    if (s.contains(',') || s.contains('"') || s.contains('\n')) {
      return '"${s.replaceAll('"', '""')}"';
    }
    return s;
  }

  return rows.map((r) => r.map(esc).join(',')).join('\n');
}

String jsonEncodeList(List<Map<String, dynamic>> items) => jsonEncode(items);
