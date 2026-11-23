import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:notification_listener_service/notification_listener_service.dart';
import 'package:notification_listener_service/notification_event.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'parser.dart';
import 'storage.dart';
import 'notificacao_service.dart';

class AutoTrackerService {
  static StreamSubscription<ServiceNotificationEvent>? _sub;
  static const VoidCallback? onNovaTransacao = null;
  static final List<VoidCallback> _listeners = [];

  static void addListener(VoidCallback cb) => _listeners.add(cb);
  static void removeListener(VoidCallback cb) => _listeners.remove(cb);

  static Future<void> iniciar() async {
    if (kIsWeb) return;
    try {
      final granted = await NotificationListenerService.isPermissionGranted();
      if (!granted) return;

      await _sub?.cancel();
      _sub = NotificationListenerService.notificationsStream.listen((event) async {
        if (event.hasRemoved == true) return;

        final pkg = (event.packageName ?? '').toLowerCase();
        final titulo = event.title?.trim() ?? '';
        final corpo = event.content?.trim() ?? '';
        if (titulo.isEmpty && corpo.isEmpty) return;

        // ignora notificações do próprio app
        if (pkg.contains('financecash') ||
            pkg.contains('financeiro') ||
            titulo.toLowerCase().contains('lançamento automático') ||
            corpo.toLowerCase().contains('vence em') ||
            corpo.toLowerCase().contains('vence hoje')) {
          return;
        }

        const bancosConhecidos = [
          'nubank', 'nu.production', 'inter', 'itau', 'bradesco',
          'santander', 'caixa', 'bb.android', 'picpay', 'mercadopago',
          'c6bank', 'btg', 'neon', 'pagbank', 'willbank', 'xp', 'rico',
          'sicredi', 'sicoob', 'banrisul', 'next', 'iti', 'ame'
        ];
        if (!bancosConhecidos.any((b) => pkg.contains(b))) return;

        final prefs = await SharedPreferences.getInstance();
        final assinatura = '$pkg|$titulo|$corpo';
        final ultimaSalva = prefs.getString('ultima_notif_assinatura') ?? '';
        final ultimaHoraMs = prefs.getInt('ultima_notif_ms') ?? 0;
        final agoraMs = DateTime.now().millisecondsSinceEpoch;

        if (ultimaSalva == assinatura && (agoraMs - ultimaHoraMs) < 30000) {
          return;
        }
        await prefs.setString('ultima_notif_assinatura', assinatura);
        await prefs.setInt('ultima_notif_ms', agoraMs);

        final tx = await parseNotificacao(titulo, corpo);
        if (tx != null && tx.value > 0) {
          final uid = Storage.currentUid ?? 'visitante';
          final atuais = await Storage.loadTransactions(uid);
          await Storage.saveTransactions([tx, ...atuais], uid);

          await NotificacaoService.mostrarAlerta(
            id: agoraMs ~/ 1000,
            titulo: 'Lançamento automático (${tx.type == 'receita' ? 'Entrada' : 'Saída'})',
            corpo: '${tx.description} • R\$ ${tx.value.toStringAsFixed(2).replaceAll('.', ',')} (${tx.category})',
          );

          for (final cb in List<VoidCallback>.from(_listeners)) {
            cb();
          }
        }
      });
    } catch (e) {
      debugPrint('Erro no AutoTrackerService: $e');
    }
  }
}