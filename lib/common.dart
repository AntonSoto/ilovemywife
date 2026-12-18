import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

final db = Supabase.instance.client;
const bucket = 'tw-media';
String get myId => db.auth.currentUser!.id;

/// Cualquier pantalla que cambie tweets/likes/comentarios lo incrementa para que las listas se recarguen.
final refreshFeed = ValueNotifier(0);

const postSelect = '*, author:tw_profiles!author_id(*), tw_likes(user_id), tw_comments(count)';

String timeAgo(DateTime t, [DateTime? now]) {
  final d = (now ?? DateTime.now()).difference(t);
  if (d.inMinutes < 1) return 'ahora';
  if (d.inHours < 1) return '${d.inMinutes} min';
  if (d.inDays < 1) return '${d.inHours} h';
  if (d.inDays < 7) return '${d.inDays} d';
  return '${t.day}/${t.month}/${t.year}';
}

void toast(BuildContext context, Object e) {
  final msg = e is AuthException
      ? e.message
      : e is PostgrestException
          ? e.message
          : e is StorageException
              ? e.message
              : '$e';
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
}

Future<String> uploadImage(XFile f, String folder) async {
  final bytes = await f.readAsBytes();
  final ext = f.name.contains('.') ? f.name.split('.').last.toLowerCase() : 'jpg';
  final path = '$folder/$myId/${DateTime.now().millisecondsSinceEpoch}.$ext';
  await db.storage.from(bucket).uploadBinary(path, bytes,
      fileOptions: FileOptions(contentType: f.mimeType ?? 'image/${ext == 'jpg' ? 'jpeg' : ext}'));
  return path;
}

// shortcut: URLs firmadas de 7 días cacheadas en memoria; si la app queda abierta más tiempo, reiníciala.
final _urls = <String, Future<String>>{};
Future<String> signedUrl(String path) =>
    _urls.putIfAbsent(path, () => db.storage.from(bucket).createSignedUrl(path, 60 * 60 * 24 * 7));

class StorageImage extends StatelessWidget {
  const StorageImage(this.path, {super.key, this.fit = BoxFit.cover});
  final String path;
  final BoxFit fit;

  @override
  Widget build(BuildContext context) => FutureBuilder<String>(
        future: signedUrl(path),
        builder: (c, s) => s.hasData
            ? Image.network(s.data!, fit: fit, width: double.infinity)
            : const SizedBox(height: 200, child: ColoredBox(color: Colors.black12)),
      );
}

class Avatar extends StatelessWidget {
  const Avatar(this.profile, {super.key, this.radius = 20});
  final Map<String, dynamic>? profile;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final path = profile?['avatar_path'] as String?;
    final name = (profile?['display_name'] ?? '') as String;
    return CircleAvatar(
      radius: radius,
      child: path == null
          ? Text(name.isEmpty ? '?' : name[0].toUpperCase())
          : ClipOval(child: SizedBox.expand(child: StorageImage(path))),
    );
  }
}
