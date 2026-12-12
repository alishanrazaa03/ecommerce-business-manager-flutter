// Ecom Audit tests: profit math, local auth, courier API parsing/sync,
// manual report upload, and key widget flows.
import 'dart:convert';

import 'package:ecom_audit/cloud_service.dart';
import 'package:ecom_audit/courier_api.dart';
import 'package:ecom_audit/main.dart';
import 'package:ecom_audit/models.dart';
import 'package:ecom_audit/store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<AppStore> freshStore() async {
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  return AppStore(
    prefs,
    cloud: SupabaseCloudService(
      url: '',
      anonKey: '',
      tokenStore: MemoryCloudTokenStore(),
    ),
  );
}

/// Walk through Splash -> local Sign Up/Login.
Future<void> enterApp(WidgetTester tester) async {
  if (find.text('Get Started').evaluate().isNotEmpty) {
    await tester.tap(find.text('Get Started'));
    await tester.pumpAndSettle();
  }
  if (find.text('Create Account').evaluate().isNotEmpty) {
    final fields = find.byType(TextFormField);
    await tester.enterText(fields.at(0), 'Test User');
    await tester.enterText(fields.at(1), 'test@example.com');
    await tester.enterText(fields.at(2), 'password123');
    await tester.enterText(fields.at(3), 'password123');
    await tester.tap(find.text('Sign Up').first);
    await tester.pumpAndSettle();
  } else if (find.text('Welcome Back').evaluate().isNotEmpty) {
    final fields = find.byType(TextFormField);
    await tester.enterText(fields.at(0), 'test@example.com');
    await tester.enterText(fields.at(1), 'password123');
    await tester.tap(find.text('Login'));
    await tester.pumpAndSettle();
  }
}

void main() {
  group('profit formula', () {
    test(
      'delivered order profit = COD - product cost - packing - charges - tax',
      () async {
        final store = await freshStore();
        store.dateFilterLabel = 'All Time';
        final product = Product(
          id: 'p1',
          name: 'M92 Airsoft',
          sku: 'M92-BLACK',
          purchaseCost: 900,
          packingCost: 50,
          otherExpenses: 0,
          sellingPrice: 2799,
          stock: 10,
        );
        await store.saveProduct(product);
        await store.saveOrder(
          Order(
            id: 'o1',
            orderId: 'ORD-0001',
            customerName: 'Test Buyer',
            city: 'Lahore',
            productId: 'p1',
            productName: 'M92 Airsoft',
            quantity: 1,
            sellingPrice: 2799,
            codAmount: 2799,
            productCost: 950, // snapshot: purchase 900 + packing 50
            packingCost: 50,
            courier: 'TCS',
            status: 'delivered',
            bookingDate: dateKey(DateTime.now()),
            deliveryCharges: 200,
            tax: 150,
          ),
        );
        await store.saveParcel(
          Parcel(
            id: 'pa1',
            cn: 'TCS001',
            consignee: 'Test Buyer',
            city: 'Lahore',
            courier: 'TCS',
            status: 'delivered',
            codAmount: 2799,
            deliveryCharges: 200,
            tax: 150,
            bookingDate: dateKey(DateTime.now()),
          ),
        );
        await store.saveExpense(
          Expense(
            id: 'e1',
            type: 'Meta',
            amount: 300,
            date: dateKey(DateTime.now()),
          ),
        );

        final order = store.orders.first;
        // 2799 - 950 (product) - 50 (packing) - 200 - 150 = 1449
        expect(order.profit, 1449);

        final st = store.stats;
        expect(st.totalBooked, 1);
        expect(st.delivered, 1);
        expect(st.totalCod, 2799);
        expect(st.courierCharges, 200);
        expect(st.tax, 300); // parcel tax 150 + order tax 150
        expect(st.productCost, 950); // product 900 + packing 50, counted once
        expect(st.adExpenses, 300);
        // Net = 2799 - 200 - 0 - 950 - 300(tax) - 300(ads) = 1049
        expect(st.netProfit, 1049);
        expect(st.grossProfit, 1849);
      },
    );

    test('returned order is a loss, never a sale', () async {
      final store = await freshStore();
      store.dateFilterLabel = 'All Time';
      await store.saveOrder(
        Order(
          id: 'o1',
          orderId: 'ORD-0001',
          customerName: 'Buyer',
          city: 'Karachi',
          productName: 'Widget',
          quantity: 1,
          sellingPrice: 3000,
          codAmount: 3000,
          productCost: 900,
          packingCost: 50,
          courier: 'PostEx',
          status: 'returned',
          bookingDate: dateKey(DateTime.now()),
          deliveryCharges: 200,
          tax: 0,
        ),
      );
      final order = store.orders.first;
      expect(order.profit, lessThan(0));
      expect(order.returnedLoss, 250); // 200 delivery + 50 packing
      expect(store.stats.totalCod, 0); // returned COD is not sales
    });

    test('product cost change does not rewrite old orders', () async {
      final store = await freshStore();
      final product = Product(
        id: 'p1',
        name: 'Widget',
        purchaseCost: 900,
        packingCost: 50,
        sellingPrice: 3000,
      );
      await store.saveProduct(product);
      await store.saveOrder(
        Order(
          id: 'o1',
          orderId: 'ORD-0001',
          productName: 'Widget',
          productId: 'p1',
          productCost: 950,
          packingCost: 50,
          codAmount: 3000,
          status: 'delivered',
          bookingDate: dateKey(DateTime.now()),
        ),
      );
      // Raise the product cost afterwards.
      product.purchaseCost = 1500;
      await store.saveProduct(product, costChanged: true);
      expect(store.orders.first.productCost, 950);
      expect(store.products.first.costHistory.length, 2);
    });
  });

  group('payments', () {
    test('duplicate Transaction ID is refused', () async {
      final store = await freshStore();
      final first = await store.savePayment(
        Payment(
          id: 'pay1',
          courier: 'TCS',
          transactionId: 'TX-123',
          amount: 50000,
        ),
      );
      expect(first, isNull);
      final dup = await store.savePayment(
        Payment(
          id: 'pay2',
          courier: 'TCS',
          transactionId: 'TX-123',
          amount: 50000,
        ),
      );
      expect(dup, isNotNull);
      expect(store.payments.length, 1);
    });

    test('COD audit math: expected net and outstanding', () async {
      final store = await freshStore();
      await store.saveParcel(
        Parcel(
          id: 'p1',
          cn: 'A1',
          courier: 'TCS',
          status: 'delivered',
          codAmount: 3000,
          deliveryCharges: 200,
          tax: 0,
          bookingDate: dateKey(DateTime.now()),
        ),
      );
      await store.saveParcel(
        Parcel(
          id: 'p2',
          cn: 'A2',
          courier: 'TCS',
          status: 'delivered',
          codAmount: 3000,
          deliveryCharges: 200,
          tax: 0,
          bookingDate: dateKey(DateTime.now()),
        ),
      );
      await store.savePayment(
        Payment(
          id: 'pay1',
          courier: 'TCS',
          transactionId: 'TX-1',
          amount: 2000,
        ),
      );
      final audit = store.auditFor('TCS');
      expect(audit.expectedCod, 6000);
      expect(audit.deliveryCharges, 400);
      expect(audit.expectedNet, 5600);
      expect(audit.received, 2000);
      expect(audit.outstanding, 3600);
      expect(store.deliveredNotSettled.length, 2);
    });

    test('auto settled parcel payment counts as received', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final store = AppStore(prefs);
      store.parcels = [
        Parcel(
          id: 'p1',
          cn: 'CN1',
          courier: 'TCS',
          bookingDate: '2026-12-01',
          status: 'delivered',
          codAmount: 3000,
          deliveryCharges: 250,
          tax: 50,
          paymentStatus: 'settled',
          settlementAmount: 2700,
        ),
        Parcel(
          id: 'p2',
          cn: 'CN2',
          courier: 'TCS',
          bookingDate: '2026-12-01',
          status: 'delivered',
          codAmount: 2000,
          deliveryCharges: 250,
          tax: 50,
          paymentStatus: 'pending',
        ),
      ];
      final audit = store.auditFor('TCS');
      expect(audit.expectedNet, 4400);
      expect(audit.received, 2700);
      expect(audit.outstanding, 1700);
      expect(store.stats.codReceived, 2700);
      expect(store.stats.codPending, 1700);
    });
  });

  group('CSV import', () {
    test('updates duplicate CNs and normalizes statuses', () async {
      final store = await freshStore();
      const csv =
          'CN,ref,booking_date,consignee,city,status,COD,shipping_charge,tax\n'
          'TCS100,ORD-1,2026-12-01,Ali,Lahore,Delivered,3000,200,50\n'
          'TCS101,ORD-2,2026-12-01,Ahmed,Karachi,Return To Origin,2500,180,40\n'
          'TCS102,ORD-3,2026-12-01,Sara,Islamabad,In Transit,4000,220,60\n';
      final (added, updated) = await store.importParcelsCsv(csv);
      expect(added, 3);
      expect(updated, 0);
      expect(store.parcels[0].status, 'delivered');
      expect(store.parcels[1].status, 'returned');
      expect(store.parcels[2].status, 'in_transit');

      // Re-import updates existing CNs instead of duplicating them.
      final (added2, updated2) = await store.importParcelsCsv(csv);
      expect(added2, 0);
      expect(updated2, 3);
      expect(store.parcels.length, 3);
    });

    test(
      'settlement CSV marks matching parcels Settled, lists unmatched',
      () async {
        final store = await freshStore();
        await store.saveParcel(
          Parcel(
            id: 'p1',
            cn: 'TCS100',
            courier: 'TCS',
            status: 'delivered',
            codAmount: 3000,
            bookingDate: dateKey(DateTime.now()),
          ),
        );
        const csv = 'CN,amount\nTCS100,2800\nTCS999,1000\n';
        final (matched, unmatched) = await store.importSettlementCsv(csv);
        expect(matched, 1);
        expect(unmatched, ['TCS999']);
        expect(store.parcels.first.paymentStatus, 'settled');
      },
    );
  });

  group('local account', () {
    test('signup, logout, wrong password and login', () async {
      final store = await freshStore();
      expect(
        await store.registerAccount(
          name: 'Seller',
          email: 'seller@example.com',
          password: 'secret123',
        ),
        isNull,
      );
      expect(store.isLoggedIn, isTrue);
      await store.logout();
      expect(store.isLoggedIn, isFalse);
      expect(
        await store.loginAccount(
          email: 'seller@example.com',
          password: 'wrong',
        ),
        isNotNull,
      );
      expect(
        await store.loginAccount(
          email: 'seller@example.com',
          password: 'secret123',
        ),
        isNull,
      );
      expect(store.isLoggedIn, isTrue);
    });
  });

  group('courier status mapping', () {
    test('return phrases are never treated as delivered', () {
      expect(normalizeStatus('Out for Delivery'), 'out_for_delivery');
      expect(normalizeStatus('Delivered to Warehouse'), 'returned');
      expect(normalizeStatus('Return - Out For Delivery'), 'returned');
      expect(normalizeStatus('Failed Delivered'), 'returned');
      expect(normalizeStatus('Pending'), 'delivery_attempted');
      expect(normalizeStatus('OK'), 'delivered');
      expect(normalizeStatus('RO'), 'returned');
    });

    test('manual TCS report upload maps charges, tax and payment ref', () async {
      final store = await freshStore();
      const csv =
          'Consginment Number,Customer Reference,Booking Date,Consginee,Destination,Payment Period,Delivery Status,COD Amount,Shipping Chg,WHGST,WHIT,ADDWHIT,BALANCE_PAYABLE\n'
          '123456,ORD-9,11/13/2026,Buyer,LHE,08_Nov_to_14_Nov_2026,Delivered,3000,200,10,20,5,2765\n';
      final (added, updated) = await store.importParcelsCsv(csv);
      expect(added, 1);
      expect(updated, 0);
      expect(store.parcels.first.bookingDate, '2026-11-13');
      expect(store.parcels.first.tax, 35);
      expect(store.parcels.first.settlementAmount, 2765);
      expect(store.parcels.first.settlementReference, '08_Nov_to_14_Nov_2026');
    });

    test('bulk CN paste adds unique CNs only', () async {
      final store = await freshStore();
      final (added, skipped) = await store.addBulkCns(
        'TCS',
        '111\n222,111\n333',
      );
      expect(added, 3);
      expect(skipped, 0);
      final (added2, skipped2) = await store.addBulkCns('TCS', '111\n444');
      expect(added2, 1);
      expect(skipped2, 1);
    });
  });

  group('courier API sync', () {
    test(
      'Leopards account list, tracking, payment, charges and invoices',
      () async {
        final client = MockClient((request) async {
          final path = request.url.path;
          if (path.contains('getBookedPacketLastStatus')) {
            return http.Response(
              jsonEncode({
                'status': 1,
                'packet_list': [
                  {
                    'track_number': 'LEO123',
                    'booking_date': '01/12/26',
                    'booked_packet_collect_amount': '3000',
                    'booked_packet_order_id': 'ORD-1',
                    'destination_city_name': 'Lahore',
                    'consignment_name_eng': 'Buyer',
                    'consignment_phone': '03001234567',
                    'booked_packet_status': 'Delivered',
                  },
                ],
              }),
              200,
            );
          }
          if (path.contains('trackBookedPacket')) {
            return http.Response(
              jsonEncode({
                'status': 1,
                'packet_list': [
                  {
                    'track_number': 'LEO123',
                    'booked_packet_status': 'Delivered',
                    'Tracking Detail': [
                      {'Staus': 'Delivered', 'Activity Date': '03/12/26'},
                    ],
                  },
                ],
              }),
              200,
            );
          }
          if (path.contains('getPaymentDetails')) {
            return http.Response(
              jsonEncode({
                'status': 1,
                'payment_list': [
                  {
                    'booked_packet_cn': 'LEO123',
                    'status': 'Paid',
                    'invoice_cheque_no': 'CHQ-1',
                    'invoice_cheque_date': '2026-12-05',
                  },
                ],
              }),
              200,
            );
          }
          if (path.contains('getShippingCharges')) {
            return http.Response(
              jsonEncode({
                'status': 1,
                'packet_list': [
                  {
                    'booked_packet_cn': 'LEO123',
                    'shipment_charges': '220',
                    'return_charges': '0',
                    'gst_amount': '30',
                  },
                ],
              }),
              200,
            );
          }
          if (path.contains('getInvoices')) {
            return http.Response(
              jsonEncode({
                'status': 1,
                'invoice_list': [
                  {
                    'invoice_cheque_no': 'CHQ-1',
                    'invoice_cheque_date': '2026-12-05',
                    'invoice_cheque_amount': '2750',
                    'payment_method_name': 'Bank Transfer',
                  },
                ],
              }),
              200,
            );
          }
          return http.Response('{}', 404);
        });
        SharedPreferences.setMockInitialValues({});
        final prefs = await SharedPreferences.getInstance();
        final store = AppStore(
          prefs,
          courierApi: CourierApiService(client: client),
        );
        await store.saveConnection(
          CourierConnection(
            courier: 'Leopards',
            apiKey: 'key',
            password: 'pass',
            syncFromDate: dateKey(DateTime.now()),
          ),
        );
        final log = await store.syncCourier('Leopards');
        expect(log.success, isTrue);
        expect(log.imported, 1);
        expect(store.parcels.first.status, 'delivered');
        expect(store.parcels.first.paymentStatus, 'settled');
        expect(store.parcels.first.deliveryCharges, 220);
        expect(store.parcels.first.tax, 30);
        expect(store.payments.length, 1);
        await store.syncCourier('Leopards');
        expect(store.payments.length, 1);
      },
    );

    test('PostEx list import and settled payment status', () async {
      final client = MockClient((request) async {
        if (request.url.path.contains('get-all-order')) {
          return http.Response(
            jsonEncode({
              'dist': [
                {
                  'trackingNumber': 'PEX123',
                  'customerName': 'Buyer',
                  'customerPhone': '03001234567',
                  'cityName': 'Karachi',
                  'invoicePayment': 2500,
                  'transactionFee': 180,
                  'transactionTax': 25,
                  'transactionStatus': 'Delivered',
                  'transactionDate': '2026-12-01',
                  'orderRefNumber': 'ORD-2',
                },
              ],
            }),
            200,
          );
        }
        if (request.url.path.contains('payment-status')) {
          return http.Response(
            jsonEncode({
              'dist': {
                'settle': true,
                'settlementDate': '2026-12-05',
                'cprNumber': 'CPR-1',
              },
            }),
            200,
          );
        }
        return http.Response('{}', 404);
      });
      final service = CourierApiService(client: client);
      final result = await service.fetch(
        CourierConnection(
          courier: 'PostEx',
          apiKey: 'token',
          syncFromDate: dateKey(DateTime.now()),
        ),
        [],
      );
      expect(result.errors, isEmpty);
      expect(result.updates.single.status, 'delivered');
      expect(result.updates.single.settled, isTrue);
      expect(result.updates.single.settlementReference, 'CPR-1');
    });

    test('M&P QSR list and tracking payment details', () async {
      final client = MockClient((request) async {
        if (request.url.path.contains('QSR_Report')) {
          return http.Response(
            jsonEncode([
              {
                'isSuccess': true,
                'Details': [
                  {
                    'consignmentNumber': 'MNP123',
                    'consignee': 'Buyer',
                    'Destination': 'LAHORE',
                    'CODAmount': '3200',
                    'RRStatus': 'D -DELIVERED',
                    'Chequeno': 'CHQ-2',
                  },
                ],
              },
            ]),
            200,
          );
        }
        if (request.url.path.contains('Payment_Report')) {
          return http.Response(jsonEncode([]), 200);
        }
        if (request.url.host.contains('tracking.mulphilog')) {
          return http.Response(
            jsonEncode([
              {
                'isSuccess': true,
                'tracking_Details': [
                  {
                    'ConsignmentNumber': 'MNP123',
                    'OrderId': 'ORD-3',
                    'BookingDate': '01 Dec 2026',
                    'CODAmount': '3200',
                    'ConsigneeName': 'Buyer',
                    'DestinationCity': 'LAHORE',
                    'PaymentDate': '2026-12-05',
                    'AmountPaid': '2950',
                    'InstrumentNumber': 'CHQ-2',
                    'CNTrackingDetail': [
                      {
                        'TrackingStatus': 'Delivered',
                        'TransactionTime': '12/03/2026 10:00:00',
                      },
                    ],
                    'CNTrackingInvDetail': [
                      {'AmountInvoiced': '220'},
                    ],
                  },
                ],
              },
            ]),
            200,
          );
        }
        return http.Response('{}', 404);
      });
      final service = CourierApiService(client: client);
      final result = await service.fetch(
        CourierConnection(
          courier: 'M&P',
          username: 'STORE_123',
          password: 'pass',
          accountNumber: '123',
          locationId: '41',
          syncFromDate: dateKey(DateTime.now()),
        ),
        [],
      );
      expect(result.updates.single.status, 'delivered');
      expect(result.updates.single.settled, isTrue);
      expect(result.updates.single.settlementAmount, 2950);
      expect(result.updates.single.deliveryCharges, 220);
    });

    test(
      'TCS sends normalized ENVIO bearer token on auth, inquiry and payment',
      () async {
        final requests = <http.Request>[];
        final client = MockClient((request) async {
          requests.add(request);
          if (request.url.path.endsWith('/authentication/token')) {
            return http.Response(
              jsonEncode({'accesstoken': 'ecom-access-token'}),
              200,
            );
          }
          if (request.url.path.endsWith('/cnbulkinquiry')) {
            return http.Response(
              jsonEncode([
                {
                  'cnno': 'TCS123',
                  'cnstatus': 'Delivered',
                  'customerno': '12345',
                },
              ]),
              200,
            );
          }
          if (request.url.path.endsWith('/Payment/detail')) {
            return http.Response(jsonEncode([]), 200);
          }
          return http.Response('{}', 404);
        });
        final service = CourierApiService(client: client);
        final result = await service.fetch(
          CourierConnection(
            courier: 'TCS',
            apiKey: '  Bearer   envio token  ',
            username: 'seller-user',
            password: 'seller-password',
            accountNumber: '12345',
            syncFromDate: dateKey(DateTime.now()),
          ),
          [],
        );

        expect(result.errors, isEmpty);
        expect(result.updates.single.cn, 'TCS123');
        expect(requests, hasLength(3));
        expect(
          requests.map((request) => request.url.path),
          containsAll([
            '/ecom/api/authentication/token',
            '/ecom/api/inquiry/cnbulkinquiry',
            '/ecom/api/Payment/detail',
          ]),
        );
        for (final request in requests) {
          expect(request.headers['Authorization'], 'Bearer enviotoken');
        }
        final inquiry = requests.singleWhere(
          (request) => request.url.path.endsWith('/cnbulkinquiry'),
        );
        expect(inquiry.url.queryParameters['accesstoken'], 'ecom-access-token');
      },
    );

    test('TCS history requires an ENVIO bearer token', () async {
      var requestCount = 0;
      final client = MockClient((request) async {
        requestCount++;
        return http.Response('{}', 500);
      });
      final service = CourierApiService(client: client);
      final result = await service.fetch(
        CourierConnection(
          courier: 'TCS',
          username: 'seller-user',
          password: 'seller-password',
          accountNumber: '12345',
          syncFromDate: dateKey(DateTime.now()),
        ),
        [],
      );

      expect(requestCount, 0);
      expect(result.errors.single, contains('ENVIO bearer token is missing'));
      expect(result.errors.single, contains('Get Bearer Token'));
    });

    test('TCS invalid bearer token error is mapped clearly', () async {
      final client = MockClient((request) async {
        return http.Response(
          jsonEncode({
            'message': 'Invalid Bearer token. Mismatch configuration.',
          }),
          401,
        );
      });
      final service = CourierApiService(client: client);
      final result = await service.fetch(
        CourierConnection(
          courier: 'TCS',
          apiKey: 'Bearer rejected-token',
          username: 'seller-user',
          password: 'seller-password',
          accountNumber: '12345',
          syncFromDate: dateKey(DateTime.now()),
        ),
        [],
      );

      expect(result.errors.single, contains('Regenerate/copy the full token'));
      expect(result.errors.single, contains('same TCS account'));
      expect(result.errors.single, isNot(contains('rejected-token')));
      expect(result.errors.single, isNot(contains('seller-password')));
    });
  });

  group('cloud account OTP', () {
    test('email OTP login uploads data without courier credentials', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final requests = <http.Request>[];
      final client = MockClient((request) async {
        requests.add(request);
        if (request.url.path.endsWith('/rest/v1/rpc/get_email_for_username')) {
          return http.Response('null', 200);
        }
        if (request.url.path.endsWith('/auth/v1/signup')) {
          return http.Response('{}', 200);
        }
        if (request.url.path.endsWith('/auth/v1/verify')) {
          return http.Response(
            jsonEncode({
              'access_token': 'access-test',
              'refresh_token': 'refresh-test',
              'expires_in': 3600,
              'user': {
                'id': 'user-123',
                'email': 'seller@example.com',
                'user_metadata': {'name': 'Test Seller'},
              },
            }),
            200,
          );
        }
        if (request.method == 'GET' &&
            request.url.path.endsWith('/rest/v1/app_user_data')) {
          return http.Response('[]', 200);
        }
        if (request.method == 'POST' &&
            request.url.path.endsWith('/rest/v1/user_profiles')) {
          return http.Response('', 201);
        }
        if (request.method == 'POST' &&
            request.url.path.endsWith('/rest/v1/app_user_data')) {
          return http.Response('', 201);
        }
        return http.Response('{}', 404);
      });
      final tokenStore = MemoryCloudTokenStore();
      final store = AppStore(
        prefs,
        cloud: SupabaseCloudService(
          client: client,
          url: 'https://example.supabase.co',
          anonKey: 'anon-test',
          tokenStore: tokenStore,
        ),
      );
      final conn = store.connectionFor('TCS');
      conn.clientId = 'secret-client-id';
      conn.password = 'secret-password';
      await store.saveConnection(conn);

      expect(
        await store.startCloudRegister(
          name: 'Test Seller',
          username: 'testseller',
          businessName: 'Test Store',
          phone: '03001234567',
          email: 'seller@example.com',
          password: 'secret123',
        ),
        isNull,
      );
      expect(
        await store.verifyCloudOtp(
          name: 'Test Seller',
          email: 'seller@example.com',
          code: '123456',
          businessName: 'Test Store',
          phone: '03001234567',
          username: 'testseller',
        ),
        isNull,
      );
      expect(store.isCloudLoggedIn, isTrue);
      expect(store.cloudOtpRequired, isFalse);
      expect(
        prefs.getString('otp_verified_v2_seller@example.com'),
        dateKey(DateTime.now()),
      );
      expect(tokenStore.value, contains('refresh-test'));
      final upload = requests.lastWhere(
        (r) =>
            r.url.path.endsWith('/rest/v1/app_user_data') && r.method == 'POST',
      );
      expect(upload.body, isNot(contains('secret-client-id')));
      expect(upload.body, isNot(contains('secret-password')));
      expect(upload.headers['Authorization'], 'Bearer access-test');
    });

    test('login without register is refused', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final client = MockClient((request) async {
        if (request.url.path.endsWith('/rest/v1/rpc/get_email_for_username')) {
          return http.Response('null', 200);
        }
        if (request.url.path.endsWith('/auth/v1/token')) {
          return http.Response(
            jsonEncode({'msg': 'Invalid login credentials'}),
            400,
          );
        }
        return http.Response('{}', 404);
      });
      final store = AppStore(
        prefs,
        cloud: SupabaseCloudService(
          client: client,
          url: 'https://example.supabase.co',
          anonKey: 'anon-test',
          tokenStore: MemoryCloudTokenStore(),
        ),
      );
      expect(
        await store.startCloudLogin(
          identifier: 'notregistered',
          password: 'secret123',
        ),
        'Username or password is incorrect.',
      );
      expect(
        await store.startCloudLogin(
          identifier: 'nobody@example.com',
          password: 'secret123',
        ),
        'Username/email or password is incorrect.',
      );
      expect(store.isLoggedIn, isFalse);
    });

    test('saved session cannot bypass OTP on a new day', () async {
      // The old key may say today because older builds refreshed it during
      // session restore. It must not satisfy the fixed daily OTP gate.
      SharedPreferences.setMockInitialValues({
        'otp_verified_seller@example.com': dateKey(DateTime.now()),
      });
      final prefs = await SharedPreferences.getInstance();
      final tokenStore = MemoryCloudTokenStore()
        ..value = jsonEncode(
          CloudSession(
            userId: 'user-123',
            email: 'seller@example.com',
            name: 'Test Seller',
            accessToken: 'access-test',
            refreshToken: 'refresh-test',
            expiresAt: DateTime.now().add(const Duration(hours: 1)),
          ).toJson(),
        );
      final requests = <http.Request>[];
      final client = MockClient((request) async {
        requests.add(request);
        if (request.url.path.endsWith('/auth/v1/token')) {
          return http.Response(
            jsonEncode({
              'access_token': 'access-test',
              'refresh_token': 'refresh-test',
              'expires_in': 3600,
              'user': {
                'id': 'user-123',
                'email': 'seller@example.com',
                'user_metadata': {'name': 'Test Seller'},
              },
            }),
            200,
          );
        }
        if (request.url.path.endsWith('/auth/v1/otp')) {
          return http.Response('{}', 200);
        }
        return http.Response('{}', 404);
      });
      final store = AppStore(
        prefs,
        cloud: SupabaseCloudService(
          client: client,
          url: 'https://example.supabase.co',
          anonKey: 'anon-test',
          tokenStore: tokenStore,
        ),
      );

      await store.restoreCloudSession();
      expect(store.isCloudLoggedIn, isFalse);
      expect(store.cloudOtpRequired, isTrue);
      expect(tokenStore.value, isNull);

      expect(
        await store.startCloudLogin(
          identifier: 'seller@example.com',
          password: 'secret123',
        ),
        isNull,
      );
      expect(store.isCloudLoggedIn, isFalse);
      expect(store.cloudOtpRequired, isTrue);
      expect(
        requests.map((request) => request.url.path),
        contains('/auth/v1/otp'),
      );
    });

    test('OTP verified today restores session without asking again', () async {
      SharedPreferences.setMockInitialValues({
        'otp_verified_v2_seller@example.com': dateKey(DateTime.now()),
      });
      final prefs = await SharedPreferences.getInstance();
      final tokenStore = MemoryCloudTokenStore()
        ..value = jsonEncode(
          CloudSession(
            userId: 'user-123',
            email: 'seller@example.com',
            name: 'Test Seller',
            accessToken: 'access-test',
            refreshToken: 'refresh-test',
            expiresAt: DateTime.now().add(const Duration(hours: 1)),
          ).toJson(),
        );
      final client = MockClient((request) async {
        if (request.method == 'GET' &&
            request.url.path.endsWith('/rest/v1/app_user_data')) {
          return http.Response('[]', 200);
        }
        if (request.method == 'POST' &&
            request.url.path.endsWith('/rest/v1/app_user_data')) {
          return http.Response('', 201);
        }
        return http.Response('{}', 404);
      });
      final store = AppStore(
        prefs,
        cloud: SupabaseCloudService(
          client: client,
          url: 'https://example.supabase.co',
          anonKey: 'anon-test',
          tokenStore: tokenStore,
        ),
      );

      await store.restoreCloudSession();
      expect(store.isCloudLoggedIn, isTrue);
      expect(store.cloudOtpRequired, isFalse);
      expect(tokenStore.value, isNotNull);
    });
  });

  group('widget flows', () {
    testWidgets(
      'first run shows splash, login, setup, skip opens empty dashboard',
      (tester) async {
        tester.view.physicalSize = const Size(800, 2600);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);
        final store = await freshStore();
        await tester.pumpWidget(EcomAuditApp(store: store));
        await tester.pumpAndSettle();
        expect(find.text('Get Started'), findsOneWidget);
        expect(find.text('Track • Audit • Grow'), findsOneWidget);
        await tester.tap(find.text('Get Started'));
        await tester.pumpAndSettle();
        expect(find.text('Create Account'), findsOneWidget);
        final fields = find.byType(TextFormField);
        await tester.enterText(fields.at(0), 'Test User');
        await tester.enterText(fields.at(1), 'test@example.com');
        await tester.enterText(fields.at(2), 'password123');
        await tester.enterText(fields.at(3), 'password123');
        await tester.tap(find.text('Sign Up').first);
        await tester.pumpAndSettle();
        expect(find.text('Set up your business'), findsOneWidget);
        await tester.ensureVisible(find.text('Skip for now'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Skip for now'));
        await tester.pumpAndSettle();
        expect(find.text('Choose a section'), findsOneWidget);
        expect(find.text('Dashboard'), findsOneWidget);
      },
    );

    testWidgets('returning user must login with the saved password', (
      tester,
    ) async {
      final store = await freshStore();
      store.settings.setupDone = true;
      await store.registerAccount(
        name: 'Test User',
        email: 'test@example.com',
        password: 'password123',
      );
      await store.logout();
      await tester.pumpWidget(EcomAuditApp(store: store));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Get Started'));
      await tester.pumpAndSettle();
      expect(find.text('Welcome Back'), findsOneWidget);
      final fields = find.byType(TextFormField);
      await tester.enterText(fields.at(0), 'test@example.com');
      await tester.enterText(fields.at(1), 'wrong-password');
      await tester.tap(find.text('Login'));
      await tester.pumpAndSettle();
      expect(find.text('Email or password is incorrect.'), findsOneWidget);
      await tester.enterText(fields.at(1), 'password123');
      await tester.tap(find.text('Login'));
      await tester.pumpAndSettle();
      expect(find.text('Choose a section'), findsOneWidget);
    });

    testWidgets('seeded data shows real dashboard totals', (tester) async {
      final store = await freshStore();
      store.settings.setupDone = true;
      store.dateFilterLabel = 'All Time';
      await store.saveProduct(
        Product(
          id: 'p1',
          name: 'M92 Airsoft',
          purchaseCost: 900,
          packingCost: 50,
          sellingPrice: 2799,
        ),
      );
      await store.saveOrder(
        Order(
          id: 'o1',
          orderId: 'ORD-0001',
          customerName: 'Test Buyer',
          city: 'Lahore',
          productId: 'p1',
          productName: 'M92 Airsoft',
          quantity: 1,
          sellingPrice: 2799,
          codAmount: 2799,
          productCost: 950,
          packingCost: 50,
          courier: 'TCS',
          status: 'delivered',
          bookingDate: dateKey(DateTime.now()),
          deliveryCharges: 200,
          tax: 150,
        ),
      );
      await store.saveParcel(
        Parcel(
          id: 'pa1',
          cn: 'TCS001',
          consignee: 'Test Buyer',
          city: 'Lahore',
          courier: 'TCS',
          status: 'delivered',
          codAmount: 2799,
          deliveryCharges: 200,
          tax: 150,
          bookingDate: dateKey(DateTime.now()),
        ),
      );
      await tester.pumpWidget(EcomAuditApp(store: store));
      await tester.pumpAndSettle();
      await enterApp(tester);
      await tester.tap(find.text('Dashboard'));
      await tester.pumpAndSettle();
      // Dashboard stat cards show the seeded numbers.
      expect(find.text('PKR 2,799'), findsWidgets);
      expect(find.text('1'), findsWidgets);
    });

    testWidgets('bottom nav switches to Orders, Reports and More', (
      tester,
    ) async {
      final store = await freshStore();
      store.settings.setupDone = true;
      await tester.pumpWidget(EcomAuditApp(store: store));
      await tester.pumpAndSettle();
      await enterApp(tester);
      await tester.tap(find.text('Orders').last);
      await tester.pumpAndSettle();
      expect(find.text('No orders yet'), findsOneWidget);
      await tester.tap(find.byIcon(Icons.assessment));
      await tester.pumpAndSettle();
      expect(find.text('Daily Sales'), findsOneWidget);
      await tester.tap(find.text('More'));
      await tester.pumpAndSettle();
      expect(find.text('Inventory Management'), findsOneWidget);
      await tester.drag(find.byType(ListView), const Offset(0, -500));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Courier History'));
      await tester.pumpAndSettle();
      expect(find.text('No parcels yet'), findsOneWidget);
    });
  });
}
