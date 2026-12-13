import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import '../api/api_client.dart';
import '../theme/app_theme.dart';

/// Sent by the API whenever someone else changes the teacher's agenda.
const _scheduleChanged = 'schedule_changed';

/// Runs in a separate isolate when a push arrives with the app in the
/// background. The system already shows the notification itself, so there is
/// nothing else to do, but Firebase requires the handler to exist.
@pragma('vm:entry-point')
Future<void> _onBackgroundMessage(RemoteMessage message) async {}

/// Push notifications ("Sua agenda foi alterada") through Firebase Cloud
/// Messaging, on Android and iOS only.
///
/// When Firebase isn't configured (no google-services.json, or another
/// platform) every method does nothing, so the rest of the app keeps working.
class NotificationService {
  NotificationService._();

  static final NotificationService instance = NotificationService._();

  /// Agenda icon (android/app/src/main/res/drawable/ic_notification.xml),
  /// the same one the manifest gives Firebase for background notifications.
  static const _icon = 'ic_notification';

  static const _channel = AndroidNotificationChannel(
    'agenda',
    'Agenda',
    description: 'Avisos de alterações na sua agenda',
    importance: Importance.high,
  );

  final _local = FlutterLocalNotificationsPlugin();
  final _agendaChanged = StreamController<void>.broadcast();
  final _opened = StreamController<int?>.broadcast();

  static const _settings = MethodChannel('escola_app/notifications');

  bool _available = false;

  /// The user didn't allow notifications: the app shows how to turn them on.
  final permissionDenied = ValueNotifier<bool>(false);

  /// Firebase Installation ID of this device, where the API sends the pushes.
  String? _token;
  ApiClient? _client;
  StreamSubscription<String>? _registration;

  /// A notification about the agenda arrived (with the app open, or the user
  /// opened the app from one): the agenda must be reloaded.
  Stream<void> get agendaChanged => _agendaChanged.stream;

  /// The user tapped a notification: the agenda tab should be shown, on the
  /// weekday (1 = Monday ... 7 = Sunday) that changed, when the API sent it.
  Stream<int?> get opened => _opened.stream;

  /// Call once, before runApp.
  Future<void> init() async {
    final mobile =
        !kIsWeb &&
        (defaultTargetPlatform == TargetPlatform.android ||
            defaultTargetPlatform == TargetPlatform.iOS);
    if (!mobile) return;

    try {
      await Firebase.initializeApp();
    } catch (error) {
      debugPrint('Notificações desativadas: Firebase não configurado ($error)');
      return;
    }

    FirebaseMessaging.onBackgroundMessage(_onBackgroundMessage);

    await _local.initialize(
      settings: const InitializationSettings(
        android: AndroidInitializationSettings(_icon),
        iOS: DarwinInitializationSettings(
          requestAlertPermission: false,
          requestBadgePermission: false,
          requestSoundPermission: false,
        ),
      ),
      onDidReceiveNotificationResponse: (response) =>
          _handleOpened(int.tryParse(response.payload ?? '')),
    );
    await _local
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >()
        ?.createNotificationChannel(_channel);

    // On iOS the system can show the notification with the app open; on
    // Android it can't, so _onForegroundMessage shows it.
    await FirebaseMessaging.instance
        .setForegroundNotificationPresentationOptions(
          alert: true,
          badge: true,
          sound: true,
        );

    FirebaseMessaging.onMessage.listen(_onForegroundMessage);
    FirebaseMessaging.onMessageOpenedApp.listen((message) {
      if (message.data['type'] == _scheduleChanged) {
        _handleOpened(_weekdayOf(message));
      }
    });

    _available = true;
  }

  /// After login: asks permission to notify and tells the API where to send
  /// this user's notifications.
  Future<void> register(ApiClient client) async {
    if (!_available) return;
    _client = client;
    try {
      final settings = await FirebaseMessaging.instance.requestPermission();
      permissionDenied.value = await _isDenied(settings);

      // Registered even without permission, so turning notifications on later
      // in the settings is enough, without logging in again.
      // onRegistered gives this app instance's Firebase Installation ID once
      // register() completes, and again whenever it changes.
      _registration ??= FirebaseMessaging.instance.onRegistered.listen((id) {
        _token = id;
        _sendToken(id);
      });
      await FirebaseMessaging.instance.register();

      // The app was closed and opened by tapping a notification.
      final initial = await FirebaseMessaging.instance.getInitialMessage();
      if (initial != null && initial.data['type'] == _scheduleChanged) {
        _handleOpened(_weekdayOf(initial));
      }
    } catch (error) {
      debugPrint('Não foi possível registrar as notificações: $error');
    }
  }

  /// Checks the permission again, e.g. when the user comes back from the
  /// settings opened by [openSettings].
  Future<void> refreshPermission() async {
    if (!_available || _client == null) return;
    try {
      final settings = await FirebaseMessaging.instance
          .getNotificationSettings();
      permissionDenied.value = await _isDenied(settings);
    } catch (_) {}
  }

  /// Asks again; when Android no longer shows the dialog (denied twice),
  /// opens the app's notification settings instead.
  Future<void> enable() async {
    if (!_available) return;
    try {
      final settings = await FirebaseMessaging.instance.requestPermission();
      if (!await _isDenied(settings)) {
        permissionDenied.value = false;
        return;
      }
      if (defaultTargetPlatform == TargetPlatform.android) {
        await _settings.invokeMethod<void>('openSettings');
      }
    } catch (error) {
      debugPrint('Não foi possível abrir as configurações: $error');
    }
  }

  /// Before logout, while the session is still valid: stops the API from
  /// sending this user's notifications to this device.
  Future<void> unregister(ApiClient client) async {
    if (!_available) return;
    await _registration?.cancel();
    _registration = null;
    permissionDenied.value = false;
    _client = null;
    final token = _token;
    _token = null;
    if (token == null) return;
    try {
      await client
          .postJson('/devices/unregister', {'token': token})
          .timeout(const Duration(seconds: 3));
    } catch (_) {
      // Logging out must work offline too. The token is moved to whoever
      // logs in next on this device anyway.
    }
  }

  Future<void> _sendToken(String token) async {
    final client = _client;
    if (client == null || client.token == null) return;
    try {
      await client.postJson('/devices/', {
        'token': token,
        'platform': defaultTargetPlatform.name,
      });
    } catch (error) {
      debugPrint('Não foi possível registrar o aparelho: $error');
    }
  }

  void _onForegroundMessage(RemoteMessage message) {
    if (message.data['type'] != _scheduleChanged) return;
    _agendaChanged.add(null);

    final notification = message.notification;
    if (notification == null ||
        defaultTargetPlatform != TargetPlatform.android) {
      return;
    }
    _local.show(
      // Same id as the server's tag: a new change replaces the previous one.
      id: 1,
      title: notification.title,
      body: notification.body,
      notificationDetails: NotificationDetails(
        android: AndroidNotificationDetails(
          _channel.id,
          _channel.name,
          channelDescription: _channel.description,
          importance: Importance.high,
          priority: Priority.high,
          icon: _icon,
          color: AppColors.brand,
          category: AndroidNotificationCategory.event,
          styleInformation: BigTextStyleInformation(notification.body ?? ''),
        ),
      ),
      payload: message.data['weekday'],
    );
  }

  /// On Android Firebase doesn't tell "denied" apart once the system stops
  /// showing the dialog, so the system is asked directly.
  Future<bool> _isDenied(NotificationSettings settings) async {
    final android = _local
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
    if (android != null) {
      return !(await android.areNotificationsEnabled() ?? true);
    }
    return settings.authorizationStatus == AuthorizationStatus.denied;
  }

  static int? _weekdayOf(RemoteMessage message) =>
      int.tryParse(message.data['weekday'] ?? '');

  void _handleOpened(int? weekday) {
    _opened.add(weekday);
    _agendaChanged.add(null);
  }
}
