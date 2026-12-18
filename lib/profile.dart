import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'common.dart';
import 'feed.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key, required this.userId});
  final String userId;
  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  late Future<Map<String, dynamic>?> _profile = _load();
  Future<Map<String, dynamic>?> _load() => db.from('tw_profiles').select().eq('id', widget.userId).maybeSingle();
  bool get _isMe => widget.userId == myId;

  Future<void> _edit(Map<String, dynamic> p) async {
    final saved =
        await Navigator.push<bool>(context, MaterialPageRoute(builder: (_) => ProfileEditScreen(profile: p)));
    if (saved == true) {
      setState(() => _profile = _load());
      refreshFeed.value++;
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Perfil'), actions: [
          if (_isMe) IconButton(icon: const Icon(Icons.logout), tooltip: 'Cerrar sesión', onPressed: db.auth.signOut),
        ]),
        body: PostList(
          load: () =>
              db.from('tw_posts').select(postSelect).eq('author_id', widget.userId).order('created_at', ascending: false),
          header: FutureBuilder(
            future: _profile,
            builder: (c, s) {
              final p = s.data;
              if (p == null) return const SizedBox(height: 120);
              final bio = (p['bio'] ?? '') as String;
              return Padding(
                padding: const EdgeInsets.all(16),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    Avatar(p, radius: 40),
                    const Spacer(),
                    if (_isMe) OutlinedButton(onPressed: () => _edit(p), child: const Text('Editar perfil')),
                  ]),
                  const SizedBox(height: 12),
                  Text(p['display_name'] as String,
                      style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.bold)),
                  Text('@${p['username']}', style: TextStyle(color: Theme.of(context).colorScheme.outline)),
                  if (bio.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 8), child: Text(bio)),
                ]),
              );
            },
          ),
        ),
      );
}

class ProfileEditScreen extends StatefulWidget {
  const ProfileEditScreen({super.key, this.profile, this.onSaved});
  final Map<String, dynamic>? profile;

  /// Primer perfil (desde Gate): avisa en vez de cerrar la pantalla.
  final VoidCallback? onSaved;
  @override
  State<ProfileEditScreen> createState() => _ProfileEditScreenState();
}

class _ProfileEditScreenState extends State<ProfileEditScreen> {
  late final _user = TextEditingController(text: widget.profile?['username'] as String?);
  late final _name = TextEditingController(text: widget.profile?['display_name'] as String?);
  late final _bio = TextEditingController(text: widget.profile?['bio'] as String?);
  XFile? _avatar;
  Uint8List? _avatarBytes;
  bool _busy = false;

  Future<void> _pick() async {
    final x = await ImagePicker().pickImage(source: ImageSource.gallery, maxWidth: 600, imageQuality: 85);
    if (x == null) return;
    final b = await x.readAsBytes();
    setState(() {
      _avatar = x;
      _avatarBytes = b;
    });
  }

  Future<void> _save() async {
    final username = _user.text.trim().toLowerCase();
    final name = _name.text.trim();
    if (!RegExp(r'^[a-z0-9_]{3,20}$').hasMatch(username)) {
      return toast(context, 'Usuario: de 3 a 20 letras, números o _');
    }
    if (name.isEmpty) return toast(context, 'Pon un nombre');
    setState(() => _busy = true);
    try {
      var path = widget.profile?['avatar_path'] as String?;
      if (_avatar != null) path = await uploadImage(_avatar!, 'avatars');
      await db.from('tw_profiles').upsert({
        'id': myId,
        'username': username,
        'display_name': name,
        'bio': _bio.text.trim(),
        'avatar_path': path,
      });
      if (!mounted) return;
      if (widget.onSaved != null) {
        widget.onSaved!();
      } else {
        Navigator.pop(context, true);
      }
    } on PostgrestException catch (e) {
      if (mounted) toast(context, e.code == '23505' ? 'Ese nombre de usuario ya existe' : e.message);
    } catch (e) {
      if (mounted) toast(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(widget.profile == null ? 'Crea tu perfil' : 'Editar perfil'), actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: FilledButton(onPressed: _busy ? null : _save, child: const Text('Guardar')),
          ),
        ]),
        body: ListView(padding: const EdgeInsets.all(16), children: [
          if (_busy) const LinearProgressIndicator(),
          Center(
            child: GestureDetector(
              onTap: _busy ? null : _pick,
              child: Column(children: [
                _avatarBytes != null
                    ? CircleAvatar(radius: 48, backgroundImage: MemoryImage(_avatarBytes!))
                    : Avatar(widget.profile, radius: 48),
                const SizedBox(height: 8),
                const Text('Cambiar foto'),
              ]),
            ),
          ),
          const SizedBox(height: 16),
          TextField(
              controller: _name,
              maxLength: 50,
              decoration: const InputDecoration(labelText: 'Nombre')),
          TextField(
              controller: _user,
              maxLength: 20,
              decoration: const InputDecoration(labelText: 'Usuario', prefixText: '@')),
          TextField(
              controller: _bio,
              maxLength: 160,
              maxLines: 3,
              decoration: const InputDecoration(labelText: 'Biografía')),
        ]),
      );
}
