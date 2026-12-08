import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import '../data/models/bill.dart';
import '../data/models/plan.dart';
import '../data/repositories/transaction_repository.dart';

/// Notifikasi lokal untuk pengingat tagihan dan rencana.
///
/// Dijadwalkan H-1 dan hari-H pukul 09.00 waktu HP. Mode jadwal
/// "inexact" supaya tidak perlu izin alarm presisi di Android 12+;
/// selisih beberapa menit tidak masalah untuk pengingat.
class NotificationService {
  NotificationService._();

  static final _plugin = FlutterLocalNotificationsPlugin();
  static bool _ready = false;
  static bool _permissionAsked = false;

  static const _channelId = 'pengingat_keuangan';
  static const _channelName = 'Pengingat keuangan';
  static const _channelDesc = 'Tagihan dan rencana yang mendekati jatuh tempo';

  static Future<void> init() async {
    try {
      tzdata.initializeTimeZones();
      try {
        final info = await FlutterTimezone.getLocalTimezone();
        tz.setLocalLocation(tz.getLocation(info.identifier));
      } catch (_) {
        // Cadangan untuk pengguna Indonesia kalau plugin zona waktu gagal.
        tz.setLocalLocation(tz.getLocation('Asia/Jakarta'));
      }
      const settings = InitializationSettings(
        android: AndroidInitializationSettings('@mipmap/ic_launcher'),
        iOS: DarwinInitializationSettings(),
      );
      await _plugin.initialize(settings: settings);
      _ready = true;
      await _requestPermission();
    } catch (e) {
      debugPrint('Notifikasi tidak aktif: $e');
    }
  }

  static Future<void> _requestPermission() async {
    if (_permissionAsked || kIsWeb) return;
    _permissionAsked = true;
    try {
      if (Platform.isAndroid) {
        await _plugin
            .resolvePlatformSpecificImplementation<
                AndroidFlutterLocalNotificationsPlugin>()
            ?.requestNotificationsPermission();
      } else if (Platform.isIOS) {
        await _plugin
            .resolvePlatformSpecificImplementation<
                IOSFlutterLocalNotificationsPlugin>()
            ?.requestPermissions(alert: true, badge: true, sound: true);
      }
    } catch (e) {
      debugPrint('Izin notifikasi gagal diminta: $e');
    }
  }

  static NotificationDetails get _details => const NotificationDetails(
        android: AndroidNotificationDetails(
          _channelId,
          _channelName,
          channelDescription: _channelDesc,
          importance: Importance.high,
          priority: Priority.high,
        ),
        iOS: DarwinNotificationDetails(),
      );

  /// Jadwalkan ulang semua pengingat dari data tagihan & rencana.
  /// Aman dipanggil kapan saja; kegagalan tidak mengganggu aplikasi.
  static Future<void> syncFromDb() async {
    if (!_ready) return;
    try {
      await _plugin.cancelAll();
      final repo = TransactionRepository();
      final now = DateTime.now();
      final bills = await repo.listBills();
      final plans = await repo.listPlans();

      for (final bill in bills) {
        if (bill.paid || bill.id == null) continue;
        await _scheduleBill(bill, now);
      }
      for (final plan in plans) {
        if (plan.id == null) continue;
        await _schedulePlan(plan, now);
      }
    } catch (e) {
      debugPrint('Gagal menyinkronkan notifikasi: $e');
    }
  }

  static Future<void> _scheduleBill(Bill bill, DateTime now) async {
    final id = bill.id!;
    final due = DateTime(bill.date.year, bill.date.month, bill.date.day);
    final hMinusOne = due.subtract(const Duration(days: 1));
    final amount = _formatRp(bill.amount);

    await _schedule(
      id: 100000 + id * 2,
      when: hMinusOne,
      now: now,
      title: 'Tagihan besok: ${bill.title}',
      body: '$amount dari dompet ${bill.wallet}. Jangan lupa siapkan dana.',
      payload: 'bill:$id',
    );
    await _schedule(
      id: 100000 + id * 2 + 1,
      when: due,
      now: now,
      title: 'Tagihan jatuh tempo hari ini',
      body: '${bill.title} · $amount · dompet ${bill.wallet}',
      payload: 'bill:$id',
    );
  }

  static Future<void> _schedulePlan(PlanItem plan, DateTime now) async {
    final id = plan.id!;
    final due = DateTime(plan.date.year, plan.date.month, plan.date.day);
    final hMinusOne = due.subtract(const Duration(days: 1));
    final amount = _formatRp(plan.amount);
    final note = plan.note.trim().isEmpty ? '' : ' (${plan.note.trim()})';

    await _schedule(
      id: 500000 + id * 2,
      when: hMinusOne,
      now: now,
      title: 'Besok: ${plan.title}',
      body: 'Rencana $amount$note jatuh tempo besok.',
      payload: 'plan:$id',
    );
    await _schedule(
      id: 500000 + id * 2 + 1,
      when: due,
      now: now,
      title: 'Hari ini: ${plan.title}',
      body: 'Rencana $amount$note sudah waktunya.',
      payload: 'plan:$id',
    );
  }

  static Future<void> _schedule({
    required int id,
    required DateTime when,
    required DateTime now,
    required String title,
    required String body,
    required String payload,
  }) async {
    final at = DateTime(when.year, when.month, when.day, 9);
    if (!at.isAfter(now)) return;
    await _plugin.zonedSchedule(
      id: id,
      scheduledDate: tz.TZDateTime.from(at, tz.local),
      notificationDetails: _details,
      androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      title: title,
      body: body,
      payload: payload,
    );
  }

  static String _formatRp(int value) {
    var digits = value.abs().toString();
    final buf = StringBuffer();
    var count = 0;
    for (var i = digits.length - 1; i >= 0; i--) {
      buf.write(digits[i]);
      count++;
      if (count % 3 == 0 && i != 0) buf.write('.');
    }
    digits = buf.toString().split('').reversed.join();
    return '${value < 0 ? '-' : ''}Rp $digits';
  }
}
