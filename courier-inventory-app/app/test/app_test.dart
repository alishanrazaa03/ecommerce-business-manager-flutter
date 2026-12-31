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
}
