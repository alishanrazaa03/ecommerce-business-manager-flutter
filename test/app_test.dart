// Ecom Audit tests: profit math, duplicate Transaction ID refusal,
// CSV import (duplicate-CN skip + status normalization), and the key
// widget flows (splash -> login -> setup -> dashboard empty state ->
// data shows totals).
import 'package:ecom_audit/main.dart';
import 'package:ecom_audit/models.dart';
import 'package:ecom_audit/store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<AppStore> freshStore() async {
  SharedPreferences.setMockInitialValues({});
  return AppStore.create();
}

/// Walk through Splash -> Login with demo credentials.
Future<void> enterApp(WidgetTester tester) async {
  await tester.tap(find.text('Get Started'));
  await tester.pumpAndSettle();
  await tester.enterText(
      find.byType(TextFormField).first, 'test@example.com');
  await tester.enterText(find.byType(TextFormField).last, 'password123');
  await tester.tap(find.text('Login'));
  await tester.pumpAndSettle();
}

void main() {
  group('profit formula', () {
    test('delivered order profit = COD - product cost - packing - charges - tax',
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
      await store.saveOrder(Order(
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
      ));
      await store.saveParcel(Parcel(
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
      ));
      await store.saveExpense(Expense(
        id: 'e1',
        type: 'Meta',
        amount: 300,
        date: dateKey(DateTime.now()),
      ));

      final order = store.orders.first;
      // 2799 - 950 (product) - 50 (packing) - 200 - 150 = 1449
      expect(order.profit, 1449);

      final st = store.stats;
      expect(st.totalBooked, 1);
      expect(st.delivered, 1);
      expect(st.totalCod, 2799);
      expect(st.courierCharges, 200);
      expect(st.tax, 300); // parcel tax 150 + order tax 150
      expect(st.productCost, 1000); // 950 + 50 packing
      expect(st.adExpenses, 300);
      // Net = 2799 - 200 - 0 - 1000 - 300(tax) - 300(ads) = 999
      expect(st.netProfit, 999);
      expect(st.grossProfit, 1799);
    });

    test('returned order is a loss, never a sale', () async {
      final store = await freshStore();
      store.dateFilterLabel = 'All Time';
      await store.saveOrder(Order(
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
      ));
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
      await store.saveOrder(Order(
        id: 'o1',
        orderId: 'ORD-0001',
        productName: 'Widget',
        productId: 'p1',
        productCost: 950,
        packingCost: 50,
        codAmount: 3000,
        status: 'delivered',
        bookingDate: dateKey(DateTime.now()),
      ));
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
      final first = await store.savePayment(Payment(
        id: 'pay1',
        courier: 'TCS',
        transactionId: 'TX-123',
        amount: 50000,
      ));
      expect(first, isNull);
      final dup = await store.savePayment(Payment(
        id: 'pay2',
        courier: 'TCS',
        transactionId: 'TX-123',
        amount: 50000,
      ));
      expect(dup, isNotNull);
      expect(store.payments.length, 1);
    });

    test('COD audit math: expected net and outstanding', () async {
      final store = await freshStore();
      await store.saveParcel(Parcel(
        id: 'p1',
        cn: 'A1',
        courier: 'TCS',
        status: 'delivered',
        codAmount: 3000,
        deliveryCharges: 200,
        tax: 0,
        bookingDate: dateKey(DateTime.now()),
      ));
      await store.saveParcel(Parcel(
        id: 'p2',
        cn: 'A2',
        courier: 'TCS',
        status: 'delivered',
        codAmount: 3000,
        deliveryCharges: 200,
        tax: 0,
        bookingDate: dateKey(DateTime.now()),
      ));
      await store.savePayment(Payment(
        id: 'pay1',
        courier: 'TCS',
        transactionId: 'TX-1',
        amount: 2000,
      ));
      final audit = store.auditFor('TCS');
      expect(audit.expectedCod, 6000);
      expect(audit.deliveryCharges, 400);
      expect(audit.expectedNet, 5600);
      expect(audit.received, 2000);
      expect(audit.outstanding, 3600);
      expect(store.deliveredNotSettled.length, 2);
    });
  });

  group('CSV import', () {
    test('skips duplicate CNs and normalizes statuses', () async {
      final store = await freshStore();
      const csv = 'CN,ref,booking_date,consignee,city,status,COD,shipping_charge,tax\n'
          'TCS100,ORD-1,2026-12-01,Ali,Lahore,Delivered,3000,200,50\n'
          'TCS101,ORD-2,2026-12-01,Ahmed,Karachi,Return To Origin,2500,180,40\n'
          'TCS102,ORD-3,2026-12-01,Sara,Islamabad,In Transit,4000,220,60\n';
      final (added, skipped) = await store.importParcelsCsv(csv);
      expect(added, 3);
      expect(skipped, 0);
      expect(store.parcels[0].status, 'delivered');
      expect(store.parcels[1].status, 'returned');
      expect(store.parcels[2].status, 'in_transit');

      // Re-import the same file: all duplicates skipped.
      final (added2, skipped2) = await store.importParcelsCsv(csv);
      expect(added2, 0);
      expect(skipped2, 3);
      expect(store.parcels.length, 3);
    });

    test('settlement CSV marks matching parcels Settled, lists unmatched',
        () async {
      final store = await freshStore();
      await store.saveParcel(Parcel(
        id: 'p1',
        cn: 'TCS100',
        courier: 'TCS',
        status: 'delivered',
        codAmount: 3000,
        bookingDate: dateKey(DateTime.now()),
      ));
      const csv = 'CN,amount\nTCS100,2800\nTCS999,1000\n';
      final (matched, unmatched) = await store.importSettlementCsv(csv);
      expect(matched, 1);
      expect(unmatched, ['TCS999']);
      expect(store.parcels.first.paymentStatus, 'settled');
    });
  });

  group('widget flows', () {
    testWidgets('first run shows splash, login, setup, skip opens empty dashboard',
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
      expect(find.text('Welcome Back'), findsOneWidget);
      expect(find.text('Continue with Google'), findsOneWidget);
      await tester.enterText(
          find.byType(TextFormField).first, 'test@example.com');
      await tester.enterText(find.byType(TextFormField).last, 'password123');
      await tester.tap(find.text('Login'));
      await tester.pumpAndSettle();
      expect(find.text('Set up your business'), findsOneWidget);
      await tester.ensureVisible(find.text('Skip for now'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Skip for now'));
      await tester.pumpAndSettle();
      expect(find.text('Ecom Audit Dashboard'), findsOneWidget);
      expect(find.text('No data yet'), findsOneWidget);
    });

    testWidgets('continue with google goes to dashboard for returning user',
        (tester) async {
      final store = await freshStore();
      store.settings.setupDone = true;
      await tester.pumpWidget(EcomAuditApp(store: store));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Get Started'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Continue with Google'));
      await tester.pumpAndSettle();
      expect(find.text('Ecom Audit Dashboard'), findsOneWidget);
    });

    testWidgets('sign up link goes to dashboard for returning user',
        (tester) async {
      final store = await freshStore();
      store.settings.setupDone = true;
      await tester.pumpWidget(EcomAuditApp(store: store));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Get Started'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Sign Up'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Sign Up'));
      await tester.pumpAndSettle();
      expect(find.text('Ecom Audit Dashboard'), findsOneWidget);
    });

    testWidgets('seeded data shows real dashboard totals',
        (tester) async {
      final store = await freshStore();
      store.settings.setupDone = true;
      store.dateFilterLabel = 'All Time';
      await store.saveProduct(Product(
        id: 'p1',
        name: 'M92 Airsoft',
        purchaseCost: 900,
        packingCost: 50,
        sellingPrice: 2799,
      ));
      await store.saveOrder(Order(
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
      ));
      await store.saveParcel(Parcel(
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
      ));
      await tester.pumpWidget(EcomAuditApp(store: store));
      await tester.pumpAndSettle();
      await enterApp(tester);
      // Dashboard stat cards show the seeded numbers.
      expect(find.text('PKR 2,799'), findsWidgets);
      expect(find.text('1'), findsWidgets);
    });

    testWidgets('bottom nav switches to Orders, Reports and More',
        (tester) async {
      final store = await freshStore();
      store.settings.setupDone = true;
      await tester.pumpWidget(EcomAuditApp(store: store));
      await tester.pumpAndSettle();
      await enterApp(tester);
      await tester.tap(find.text('Orders'));
      await tester.pumpAndSettle();
      expect(find.text('No orders yet'), findsOneWidget);
      await tester.tap(find.byIcon(Icons.assessment));
      await tester.pumpAndSettle();
      expect(find.text('Daily Sales'), findsOneWidget);
      await tester.tap(find.text('More'));
      await tester.pumpAndSettle();
      expect(find.text('Courier History'), findsOneWidget);
      await tester.tap(find.text('Courier History'));
      await tester.pumpAndSettle();
      expect(find.text('No parcels yet'), findsOneWidget);
    });
  });
}
