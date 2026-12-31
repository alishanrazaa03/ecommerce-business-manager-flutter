import 'package:courier_inventory/main.dart';
import 'package:courier_inventory/tracking.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('detectCourier guesses', () {
    expect(detectCourier('30123456789'), 'TCS');
    expect(detectCourier('PX123456789'), 'PostEx');
    expect(detectCourier('LCS1234567'), 'Leopards');
    expect(detectCourier('KI12345678'), 'Leopards');
    expect(detectCourier('hello'), 'Other');
  });

  test('countsFor counts only, today given/returns', () {
    final now = DateTime.now();
    final parcels = [
      Parcel(id: '1', courier: 'TCS', status: 'Pending', givenAt: now, statusAt: now),
      Parcel(id: '2', courier: 'TCS', status: 'Delivered', givenAt: now, statusAt: now),
      Parcel(id: '3', courier: 'PostEx', status: 'Returned', givenAt: now, statusAt: now),
    ];
    final tcs = countsFor(parcels, 'TCS');
    expect(tcs.given, 2);
    expect(tcs.pending, 1);
    expect(tcs.delivered, 1);
    expect(tcs.returns, 0);
    final total = countsFor(parcels, null);
    expect(total.given, 3);
    expect(total.returns, 1);
  });

  test('date ranges and status mapping', () {
    final old = DateTime.now().subtract(const Duration(days: 40));
    final parcels = [
      Parcel(id: '9', courier: 'TCS', status: 'Pending', givenAt: old, statusAt: old),
    ];
    expect(countsFor(parcels, 'TCS', DateRange.today).given, 0);
    expect(countsFor(parcels, 'TCS', DateRange.all).given, 1);
    expect(countsFor(parcels, 'TCS', DateRange.all).pending, 1);
    expect(mapStatusText('Parcel Delivered'), 'Delivered');
    expect(mapStatusText('Undelivered'), null);
    expect(mapStatusText('Returned to shipper'), 'Returned');
    expect(mapStatusText('In transit'), null);
  });

  test('parseParcelDetails extracts customer, no amounts', () {
    final d = parseParcelDetails({
      'data': {
        'consigneeName': 'Test Customer',
        'consigneePhone': '03001234567',
        'destinationCity': 'Lahore',
        'currentStatus': 'In Transit',
        'codAmount': 9999,
      }
    });
    expect(d.customerName, 'Test Customer');
    expect(d.phone, '03001234567');
    expect(d.city, 'Lahore');
    expect(d.status, null);
    final delivered = parseParcelDetails([
      {'consignment_name_eng': 'A', 'consignment_phone': '1',
       'destination_city_name': 'Karachi', 'status': 'Delivered'}
    ]);
    expect(delivered.status, 'Delivered');
    expect(delivered.city, 'Karachi');
  });

  test('last7DaysGiven from real data', () {
    final now = DateTime.now();
    final parcels = [
      Parcel(id: '1', courier: 'TCS', status: 'Pending', givenAt: now, statusAt: now),
      Parcel(id: '2', courier: 'TCS', status: 'Pending',
          givenAt: now.subtract(const Duration(days: 1)), statusAt: now),
    ];
    final v = last7DaysGiven(parcels);
    expect(v.length, 7);
    expect(v.last, 1);
    expect(v[5], 1);
  });
}
