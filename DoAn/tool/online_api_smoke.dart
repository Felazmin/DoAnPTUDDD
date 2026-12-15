import 'dart:io';
import 'package:test_do_an/online/online_api.dart';
import 'package:uuid/uuid.dart';

Future<void> main() async {
  final customer = OnlineApi(
    baseUrl: 'http://localhost:5006',
    allowInsecureHttp: true,
  );
  final owner = OnlineApi(
    baseUrl: 'http://localhost:5006',
    allowInsecureHttp: true,
  );
  try {
    await customer.login('demo@nvh.vn', 'Demo1234');
    await owner.login('owner@nvh.demo', 'Demo1234');
    final venues = await customer.venues();
    final now = DateTime.now().toUtc().add(const Duration(hours: 7));
    final date = now
        .add(const Duration(days: 28))
        .toIso8601String()
        .substring(0, 10);
    final courts = await customer.availability(venues.first.id, date);
    final court = courts.firstWhere((c) => c.slots.values.any((v) => v));
    final start = court.slots.entries.firstWhere((e) => e.value).key;
    final input = <String, Object?>{
      'requestId': const Uuid().v4(),
      'courtId': court.id,
      'date': date,
      'startHour': start,
      'hours': 1,
      'contactName': 'Kiểm thử Flutter API',
      'contactPhone': '0901234567',
      'expectedHourlyPrice': court.price,
    };
    final created = await customer.create(input);
    final replay = await customer.create(input);
    if (created.id != replay.id) throw StateError('Idempotency failed');
    final seen = (await owner.bookings()).firstWhere((b) => b.id == created.id);
    await owner.recordReceipt(seen);
    final updated = (await customer.bookings()).firstWhere(
      (b) => b.id == created.id,
    );
    if (!updated.paid) throw StateError('Payment sync failed');
    stdout.writeln(
      'PASS: Flutter client -> SQL Server: booking, replay without duplicate, owner sees booking, receipt, customer sees paid.',
    );
  } finally {
    customer.close();
    owner.close();
  }
}
