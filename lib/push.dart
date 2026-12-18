import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';

import 'common.dart';

final pushSupported = kIsWeb || defaultTargetPlatform == TargetPlatform.android;
FirebaseMessaging get _fm => FirebaseMessaging.instance;
bool _listening = false;

Future<bool> pushEnabled() async {
  try {
    return (await _fm.getNotificationSettings()).authorizationStatus == AuthorizationStatus.authorized;
  } catch (_) {
    return false; // Safari sin instalar como app no tiene API de notificaciones
  }
}

/// En web hay que llamarla desde un toque del usuario (iOS lo exige).
Future<bool> enablePush() async {
  final s = await _fm.requestPermission();
  if (s.authorizationStatus != AuthorizationStatus.authorized) return false;
  final token = await _fm.getToken(vapidKey: kIsWeb ? const String.fromEnvironment('FB_VAPID_KEY') : null);
  if (token != null) await _save(token);
  if (!_listening) {
    _listening = true;
    _fm.onTokenRefresh.listen(_save);
    FirebaseMessaging.onMessage.listen((_) => refreshFeed.value++); // app abierta: solo refrescar
  }
  return true;
}

Future<void> _save(String token) async {
  await db.from('tw_push_tokens').upsert({
    'token': token,
    'user_id': myId,
    'platform': kIsWeb ? 'web' : 'android',
    'updated_at': DateTime.now().toUtc().toIso8601String(),
  });
}
