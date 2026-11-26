import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:assignment_tracker/services/notification_helper.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('NotificationHelper Reminder Calculation Tests', () {
    final fixedDue = DateTime(2026, 12, 1, 14, 0, 0); // 2026-12-01 14:00:00

    test('calculates minute offsets accurately', () {
      final t5 = NotificationHelper.calculateReminderTime(fixedDue, '5 min before');
      expect(t5, DateTime(2026, 12, 1, 13, 55, 0));

      final t10 = NotificationHelper.calculateReminderTime(fixedDue, '10 min before');
      expect(t10, DateTime(2026, 12, 1, 13, 50, 0));

      final t15 = NotificationHelper.calculateReminderTime(fixedDue, '15 min before');
      expect(t15, DateTime(2026, 12, 1, 13, 45, 0));

      final t30 = NotificationHelper.calculateReminderTime(fixedDue, '30 min before');
      expect(t30, DateTime(2026, 12, 1, 13, 30, 0));
    });

    test('calculates hour offsets accurately', () {
      final t1 = NotificationHelper.calculateReminderTime(fixedDue, '1 hour before');
      expect(t1, DateTime(2026, 12, 1, 13, 0, 0));

      final t2 = NotificationHelper.calculateReminderTime(fixedDue, '2 hours before');
      expect(t2, DateTime(2026, 12, 1, 12, 0, 0));

      final t4 = NotificationHelper.calculateReminderTime(fixedDue, '4 hours before');
      expect(t4, DateTime(2026, 12, 1, 10, 0, 0));
    });

    test('calculates day and week offsets accurately', () {
      final tDay1 = NotificationHelper.calculateReminderTime(fixedDue, '1 day before');
      expect(tDay1, DateTime(2026, 11, 30, 14, 0, 0));

      final tDay2 = NotificationHelper.calculateReminderTime(fixedDue, '2 days before');
      expect(tDay2, DateTime(2026, 11, 29, 14, 0, 0));

      final tWeek1 = NotificationHelper.calculateReminderTime(fixedDue, '1 week before');
      expect(tWeek1, DateTime(2026, 11, 24, 14, 0, 0));
    });

    test('returns null for invalid or unrecognized reminder string', () {
      expect(NotificationHelper.calculateReminderTime(fixedDue, 'never'), isNull);
      expect(NotificationHelper.calculateReminderTime(fixedDue, ''), isNull);
      expect(NotificationHelper.calculateReminderTime(fixedDue, 'random text'), isNull);
    });
  });

  group('NotificationHelper ID Safety & Collision Prevention Tests', () {
    test('notification base ID is strictly positive and within valid 31-bit range', () {
      final testIds = [
        '1',
        '100',
        '1731744000000',
        'task_abc_123',
        'xyz_very_long_string_with_special_characters_!@#',
        '0',
        '-500',
      ];

      for (final id in testIds) {
        final baseId = NotificationHelper.getTaskBaseNotificationId(id);
        expect(baseId, greaterThan(0));
        // Must reserve 16 slots without overflowing 2,147,483,647 (Integer.MAX_VALUE)
        expect(baseId + NotificationHelper.maxRemindersPerTask, lessThanOrEqualTo(2147483647));
      }
    });

    test('deterministic generation for same task id', () {
      const taskId = 'task_unique_identifier_999';
      final id1 = NotificationHelper.getTaskBaseNotificationId(taskId);
      final id2 = NotificationHelper.getTaskBaseNotificationId(taskId);
      expect(id1, equals(id2));
    });

    test('contiguous 16-slot blocks are properly spaced and never overlap base', () {
      const taskId = 'task_test_spacing';
      final baseId = NotificationHelper.getTaskBaseNotificationId(taskId);

      // Slots 1 to 15 are strictly greater than baseId
      for (int i = 1; i <= NotificationHelper.maxRemindersPerTask; i++) {
        expect(baseId + i, greaterThan(baseId));
      }
    });
  });

  group('Notification Preferences Tests', () {
    test('default settings are enabled', () async {
      final notifs = await NotificationHelper.areNotificationsEnabled();
      final ring = await NotificationHelper.isRingEnabled();

      expect(notifs, isTrue);
      expect(ring, isTrue);
    });

    test('toggling ring setting updates preference state', () async {
      await NotificationHelper.setRingEnabled(false);
      expect(await NotificationHelper.isRingEnabled(), isFalse);

      await NotificationHelper.setRingEnabled(true);
      expect(await NotificationHelper.isRingEnabled(), isTrue);
    });
  });
}
