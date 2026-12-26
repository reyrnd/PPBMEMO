import 'dart:async';
import 'dart:convert';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:http/http.dart' as http;
import 'package:timezone/data/latest_all.dart' as tz;
import 'package:timezone/timezone.dart' as tz;
import '../core/connectivity/connectivity_cubit.dart';
import '../firebase_options.dart';

/// Handler top-level wajib untuk menerima FCM push notification saat aplikasi di background / terminated.
@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
}

class NotificationService {
  NotificationService._();
  static final NotificationService instance = NotificationService._();

  /// URL mini server Node.js (Vercel / Render / lokal).
  /// Ganti dengan URL hasil deploy server kamu, atau jalankan dengan:
  /// `flutter run --dart-define=NOTIFY_SERVER_URL=https://your-server.vercel.app`
  static const String serverBaseUrl = String.fromEnvironment(
    'NOTIFY_SERVER_URL',
    defaultValue: '',
  );

  /// Optional API secret agar hanya aplikasi MemoSpace yang bisa memanggil server notifikasi.
  static const String serverApiKey = String.fromEnvironment(
    'NOTIFY_API_KEY',
    defaultValue: 'memospace-secret-key',
  );

  static const String _channelId = 'memospace_high_importance';
  static const String _channelName = 'MemoSpace Notifications';
  static const String _channelDesc =
      'Notifikasi memo baru, komentar tim, dan pengingat deadline.';

  final FlutterLocalNotificationsPlugin _localNotifications =
      FlutterLocalNotificationsPlugin();
  final FirebaseMessaging _messaging = FirebaseMessaging.instance;
  final FirebaseFirestore _db = FirebaseFirestore.instance;

  bool _initialized = false;
  StreamSubscription<User?>? _authSub;
  StreamSubscription<String>? _tokenRefreshSub;
  StreamSubscription<RemoteMessage>? _foregroundMsgSub;

  Future<void> init() async {
    if (_initialized) return;
    _initialized = true;

    try {
      tz.initializeTimeZones();
    } catch (_) {}

    await _initLocalNotifications();
    await _initFirebaseMessaging();
  }

  Future<void> _initLocalNotifications() async {
    if (kIsWeb) return;

    const androidInit = AndroidInitializationSettings('@mipmap/ic_launcher');
    const darwinInit = DarwinInitializationSettings(
      requestAlertPermission: true,
      requestBadgePermission: true,
      requestSoundPermission: true,
    );

    const initSettings = InitializationSettings(
      android: androidInit,
      iOS: darwinInit,
      macOS: darwinInit,
    );

    try {
      await _localNotifications.initialize(settings: initSettings);

      const channel = AndroidNotificationChannel(
        _channelId,
        _channelName,
        description: _channelDesc,
        importance: Importance.high,
      );

      final androidPlugin = _localNotifications
          .resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin>();
      await androidPlugin?.createNotificationChannel(channel);
      await androidPlugin?.requestNotificationsPermission();
    } catch (e) {
      debugPrint('Local notification init skipped: $e');
    }
  }

  Future<void> _initFirebaseMessaging() async {
    try {
      await _messaging.requestPermission(
        alert: true,
        badge: true,
        sound: true,
      );

      await _messaging.setForegroundNotificationPresentationOptions(
        alert: true,
        badge: true,
        sound: true,
      );

      // Saat aplikasi sedang terbuka (foreground), tampilkan head-up notification via local notifications
      _foregroundMsgSub = FirebaseMessaging.onMessage.listen((message) {
        final notif = message.notification;
        final title = notif?.title ?? message.data['title']?.toString() ?? 'MemoSpace';
        final body = notif?.body ?? message.data['body']?.toString() ?? '';
        if (body.isNotEmpty) {
          showLocalNotification(
            title: title,
            body: body,
            payload: jsonEncode(message.data),
          );
        }
      });

      // Simpan token FCM setiap kali user login atau token diperbarui
      _authSub = FirebaseAuth.instance.authStateChanges().listen((user) {
        if (user != null) {
          unawaited(syncDeviceToken());
        }
      });

      _tokenRefreshSub = _messaging.onTokenRefresh.listen((newToken) {
        unawaited(_saveTokenToFirestore(newToken));
      });

      if (FirebaseAuth.instance.currentUser != null) {
        unawaited(syncDeviceToken());
      }
    } catch (e) {
      debugPrint('FCM init skipped: $e');
    }
  }

  /// Mengambil FCM device token dan menyimpannya di dokumen `users/{uid}` Firestore.
  Future<void> syncDeviceToken() async {
    try {
      if (kIsWeb) return;
      final token = await _messaging.getToken();
      if (token != null && token.isNotEmpty) {
        await _saveTokenToFirestore(token);
      }
    } catch (e) {
      debugPrint('Failed to sync FCM token: $e');
    }
  }

  Future<void> _saveTokenToFirestore(String token) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;
    try {
      await _db.collection('users').doc(user.uid).set({
        'fcmTokens': FieldValue.arrayUnion([token]),
        'lastTokenUpdatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
    } catch (_) {}
  }

  /// Menampilkan notifikasi lokal secara instan di HP (bekerja offline maupun online).
  Future<void> showLocalNotification({
    required String title,
    required String body,
    String? payload,
  }) async {
    if (kIsWeb) return;
    try {
      const details = NotificationDetails(
        android: AndroidNotificationDetails(
          _channelId,
          _channelName,
          channelDescription: _channelDesc,
          importance: Importance.high,
          priority: Priority.high,
          icon: '@mipmap/ic_launcher',
        ),
        iOS: DarwinNotificationDetails(
          presentAlert: true,
          presentBadge: true,
          presentSound: true,
        ),
      );
      final id = DateTime.now().millisecondsSinceEpoch.remainder(100000);
      await _localNotifications.show(
        id: id,
        title: title,
        body: body,
        notificationDetails: details,
        payload: payload,
      );
    } catch (e) {
      debugPrint('Failed to show local notification: $e');
    }
  }

  /// Menjadwalkan pengingat deadline memo secara lokal (berjalan 100% offline!).
  /// Format `dueDate`: `YYYY-MM-DD`.
  Future<void> scheduleMemoDeadlineReminder({
    required String memoId,
    required String title,
    required String dueDate,
  }) async {
    if (kIsWeb || memoId.isEmpty || dueDate.trim().isEmpty) return;
    final parsed = DateTime.tryParse(dueDate.trim());
    if (parsed == null) return;

    try {
      final now = DateTime.now();
      // Jadwalkan jam 08:00 pagi di hari deadline
      DateTime scheduled = DateTime(parsed.year, parsed.month, parsed.day, 8, 0);
      if (!scheduled.isAfter(now)) {
        // Jika hari ini dan sudah lewat jam 08:00, jadwalkan 1 jam dari sekarang selama masih di hari yang sama
        final fallback = now.add(const Duration(hours: 1));
        if (fallback.year == parsed.year &&
            fallback.month == parsed.month &&
            fallback.day == parsed.day) {
          scheduled = fallback;
        } else {
          return;
        }
      }

      final tzScheduled = tz.TZDateTime.from(scheduled, tz.local);
      final notifId = memoId.hashCode.abs() % 1000000;

      const details = NotificationDetails(
        android: AndroidNotificationDetails(
          _channelId,
          _channelName,
          channelDescription: _channelDesc,
          importance: Importance.high,
          priority: Priority.high,
          icon: '@mipmap/ic_launcher',
        ),
        iOS: DarwinNotificationDetails(),
      );

      await _localNotifications.zonedSchedule(
        id: notifId,
        title: 'Pengingat Deadline Memo',
        body: '"${title.isEmpty ? 'Untitled memo' : title}" jatuh tempo hari ini!',
        scheduledDate: tzScheduled,
        notificationDetails: details,
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        payload: jsonEncode({'type': 'deadline_reminder', 'memoId': memoId}),
      );
    } catch (e) {
      debugPrint('Failed to schedule reminder: $e');
    }
  }

  /// Membatalkan pengingat deadline memo (saat memo dihapus atau selesai).
  Future<void> cancelMemoReminder(String memoId) async {
    if (kIsWeb || memoId.isEmpty) return;
    try {
      final notifId = memoId.hashCode.abs() % 1000000;
      await _localNotifications.cancel(id: notifId);
    } catch (_) {}
  }

  /// Memanggil Mini Web Server (Node.js + Firebase Admin SDK) untuk mengirim
  /// Push Notification FCM ke seluruh anggota workspace lain (meski app mereka ditutup).
  Future<void> notifyWorkspaceMembers({
    required String workspaceId,
    required String title,
    required String body,
    String memoId = '',
    String type = 'memo_created',
  }) async {
    if (serverBaseUrl.trim().isEmpty || workspaceId.isEmpty) return;
    if (!await ConnectivityCubit.checkOnlineNow()) return;

    final currentUser = FirebaseAuth.instance.currentUser;
    if (currentUser == null) return;

    try {
      final wsDoc = await _db.collection('workspaces').doc(workspaceId).get();
      if (!wsDoc.exists) return;

      final memberIds = List<String>.from(wsDoc.data()?['memberIds'] ?? const []);
      final recipientUids =
          memberIds.where((uid) => uid != currentUser.uid).toList();
      if (recipientUids.isEmpty) return;

      final base = serverBaseUrl.endsWith('/')
          ? serverBaseUrl.substring(0, serverBaseUrl.length - 1)
          : serverBaseUrl;

      await http
          .post(
            Uri.parse('$base/api/notify'),
            headers: {
              'Content-Type': 'application/json',
              'x-api-key': serverApiKey,
            },
            body: jsonEncode({
              'recipientUids': recipientUids,
              'title': title,
              'body': body,
              'data': {
                'workspaceId': workspaceId,
                'memoId': memoId,
                'type': type,
              },
            }),
          )
          .timeout(const Duration(seconds: 6));
    } catch (e) {
      debugPrint('Push notification request skipped: $e');
    }
  }

  Future<void> dispose() async {
    await _authSub?.cancel();
    await _tokenRefreshSub?.cancel();
    await _foregroundMsgSub?.cancel();
  }
}
