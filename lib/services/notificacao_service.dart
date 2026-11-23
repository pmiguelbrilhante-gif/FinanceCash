import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

class NotificacaoService {
  static final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();

  static bool _inicializado = false;
  static String _iconeAtivo = '@drawable/ic_notification';

  static Future<void> inicializar() async {
    if (kIsWeb || _inicializado) return;

    try {
      const androidInit =
          AndroidInitializationSettings('@drawable/ic_notification');
      const iosInit = DarwinInitializationSettings();
      const initSettings =
          InitializationSettings(android: androidInit, iOS: iosInit);

      await _plugin.initialize(initSettings);
      _iconeAtivo = '@drawable/ic_notification';
    } catch (e) {
      debugPrint('Fallback de ícone na notificação: $e');
      const androidFallback =
          AndroidInitializationSettings('@mipmap/ic_launcher');
      const iosInit = DarwinInitializationSettings();
      const initSettings =
          InitializationSettings(android: androidFallback, iOS: iosInit);

      await _plugin.initialize(initSettings);
      _iconeAtivo = '@mipmap/ic_launcher';
    }

    final androidPlugin = _plugin
        .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>();
    await androidPlugin?.requestNotificationsPermission();

    _inicializado = true;
  }

  static Future<void> mostrarAlerta({
    required int id,
    required String titulo,
    required String corpo,
  }) async {
    if (kIsWeb) return;
    if (!_inicializado) await inicializar();

    final androidDetails = AndroidNotificationDetails(
      'financecash_alertas_v2',
      'Alertas e Lançamentos FinanceCash',
      channelDescription:
          'Notificações de lançamentos automáticos e contas próximas do vencimento',
      importance: Importance.max,
      priority: Priority.high,
      icon: _iconeAtivo,
    );

    const iosDetails = DarwinNotificationDetails();

    final details = NotificationDetails(
      android: androidDetails,
      iOS: iosDetails,
    );

    await _plugin.show(id, titulo, corpo, details);
  }
}