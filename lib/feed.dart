import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import 'common.dart';
import 'profile.dart';
import 'push.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});
  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int _tab = 0;
  bool _askPush = false;

  @override
  void initState() {
    super.initState();
    _initPush();
  }

  Future<void> _initPush() async {
    if (!pushSupported) return;
    // Android puede pedir permiso al abrir; en web (iPhone) solo tras un toque.
    if (!kIsWeb || await pushEnabled()) {
      try {
        await enablePush();
      } catch (e) {
        debugPrint('push: $e');
      }
    } else if (mounted) {
      setState(() => _askPush = true);
    }
  }

  Future<void> _tapEnablePush() async {
    try {
      final ok = await enablePush();
      if (mounted) setState(() => _askPush = !ok);
    } catch (e) {
      if (mounted) toast(context, e);
    }
  }

  Future<void> _compose() async {
    final posted = await Navigator.push<bool>(context, MaterialPageRoute(builder: (_) => const ComposeScreen()));
    if (posted == true) refreshFeed.value++;
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: _tab == 0 ? AppBar(title: const Text('I Love My Wife')) : null,
        body: _tab == 0
            ? PostList(
                load: () => db.from('tw_posts').select(postSelect).order('created_at', ascending: false),
                header: _askPush
                    ? MaterialBanner(
                        content: const Text('Activa las notificaciones para enterarte cuando publique.\n'
                            'En iPhone: primero Compartir → «Añadir a pantalla de inicio» y abre I Love My Wife desde ahí.'),
                        actions: [TextButton(onPressed: _tapEnablePush, child: const Text('Activar'))],
                      )
                    : null,
              )
            : ProfileScreen(userId: myId),
        floatingActionButton: _tab == 0
            ? FloatingActionButton(onPressed: _compose, tooltip: 'Nuevo tweet', child: const Icon(Icons.edit))
            : null,
        bottomNavigationBar: NavigationBar(
          selectedIndex: _tab,
          onDestinationSelected: (i) => setState(() => _tab = i),
          destinations: const [
            NavigationDestination(icon: Icon(Icons.home_outlined), selectedIcon: Icon(Icons.home), label: 'Inicio'),
            NavigationDestination(icon: Icon(Icons.person_outline), selectedIcon: Icon(Icons.person), label: 'Perfil'),
          ],
        ),
      );
}

class PostList extends StatefulWidget {
  const PostList({super.key, required this.load, this.header});
  final Future<List<Map<String, dynamic>>> Function() load;
  final Widget? header;
  @override
  State<PostList> createState() => _PostListState();
}

class _PostListState extends State<PostList> {
  late Future<List<Map<String, dynamic>>> _posts = widget.load();
  void _reload() => setState(() => _posts = widget.load());

  @override
  void initState() {
    super.initState();
    refreshFeed.addListener(_reload);
  }

  @override
  void dispose() {
    refreshFeed.removeListener(_reload);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FutureBuilder(
        future: _posts,
        builder: (c, s) {
          final posts = s.data ?? const <Map<String, dynamic>>[];
          return RefreshIndicator(
            onRefresh: () async {
              _reload();
              try {
                await _posts;
              } catch (_) {}
            },
            child: ListView(physics: const AlwaysScrollableScrollPhysics(), children: [
              if (widget.header != null) widget.header!,
              if (s.hasError) Padding(padding: const EdgeInsets.all(16), child: Text('Error: ${s.error}')),
              if (s.connectionState == ConnectionState.waiting && posts.isEmpty)
                const Padding(padding: EdgeInsets.all(32), child: Center(child: CircularProgressIndicator())),
              if (s.connectionState == ConnectionState.done && !s.hasError && posts.isEmpty)
                const Padding(padding: EdgeInsets.all(32), child: Center(child: Text('Todavía no hay nada por aquí'))),
              for (final p in posts) ...[PostTile(p, key: ValueKey(p['id'])), const Divider(height: 1)],
            ]),
          );
        },
      );
}

class PostTile extends StatefulWidget {
  const PostTile(this.post, {super.key, this.tappable = true});
  final Map<String, dynamic> post;
  final bool tappable;
  @override
  State<PostTile> createState() => _PostTileState();
}

class _PostTileState extends State<PostTile> {
  late bool _liked;
  late int _likes;

  @override
  void initState() {
    super.initState();
    _sync();
  }

  @override
  void didUpdateWidget(PostTile old) {
    super.didUpdateWidget(old);
    _sync();
  }

  void _sync() {
    final likes = widget.post['tw_likes'] as List? ?? const [];
    _liked = likes.any((l) => l['user_id'] == myId);
    _likes = likes.length;
  }

  int get _comments {
    final c = widget.post['tw_comments'] as List?;
    return c == null || c.isEmpty ? 0 : c.first['count'] as int;
  }

  Future<void> _toggleLike() async {
    final was = _liked;
    setState(() {
      _liked = !was;
      _likes += was ? -1 : 1;
    });
    try {
      final q = db.from('tw_likes');
      if (was) {
        await q.delete().match({'post_id': widget.post['id'], 'user_id': myId});
      } else {
        await q.insert({'post_id': widget.post['id'], 'user_id': myId});
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _liked = was;
        _likes += was ? 1 : -1;
      });
      toast(context, e);
    }
  }

  Future<void> _delete() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('¿Borrar este tweet?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancelar')),
          TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('Borrar')),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await db.from('tw_posts').delete().eq('id', widget.post['id']);
      final img = widget.post['image_path'] as String?;
      if (img != null) await db.storage.from(bucket).remove([img]);
      refreshFeed.value++;
      if (mounted && !widget.tappable) Navigator.pop(context);
    } catch (e) {
      if (mounted) toast(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.post;
    final author = p['author'] as Map<String, dynamic>?;
    final grey = TextStyle(color: Theme.of(context).colorScheme.outline);
    final body = (p['body'] ?? '') as String;
    final img = p['image_path'] as String?;

    return InkWell(
      onTap: widget.tappable
          ? () => Navigator.push(context, MaterialPageRoute(builder: (_) => PostDetailScreen(p)))
          : null,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 8, 4),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          GestureDetector(
            onTap: () => Navigator.push(
                context, MaterialPageRoute(builder: (_) => ProfileScreen(userId: p['author_id'] as String))),
            child: Avatar(author),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Flexible(
                  child: Text((author?['display_name'] ?? '') as String,
                      style: const TextStyle(fontWeight: FontWeight.bold), overflow: TextOverflow.ellipsis),
                ),
                const SizedBox(width: 4),
                Flexible(
                  child: Text(
                      '@${author?['username'] ?? ''} · ${timeAgo(DateTime.parse(p['created_at'] as String).toLocal())}',
                      style: grey,
                      overflow: TextOverflow.ellipsis),
                ),
                const Spacer(),
                if (p['author_id'] == myId)
                  PopupMenuButton<String>(
                    iconSize: 18,
                    onSelected: (_) => _delete(),
                    itemBuilder: (_) => const [PopupMenuItem(value: 'del', child: Text('Borrar'))],
                  ),
              ]),
              if (body.isNotEmpty) Text(body, style: const TextStyle(fontSize: 15)),
              if (img != null)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxHeight: 420),
                      child: StorageImage(img),
                    ),
                  ),
                ),
              Row(children: [
                TextButton.icon(
                  onPressed: widget.tappable
                      ? () => Navigator.push(context, MaterialPageRoute(builder: (_) => PostDetailScreen(p)))
                      : null,
                  icon: const Icon(Icons.chat_bubble_outline, size: 18),
                  label: Text('$_comments'),
                ),
                TextButton.icon(
                  onPressed: _toggleLike,
                  icon: Icon(_liked ? Icons.favorite : Icons.favorite_border,
                      size: 18, color: _liked ? Colors.pink : null),
                  label: Text('$_likes'),
                ),
              ]),
            ]),
          ),
        ]),
      ),
    );
  }
}

class PostDetailScreen extends StatefulWidget {
  const PostDetailScreen(this.post, {super.key});
  final Map<String, dynamic> post;
  @override
  State<PostDetailScreen> createState() => _PostDetailScreenState();
}

class _PostDetailScreenState extends State<PostDetailScreen> {
  late Future<List<Map<String, dynamic>>> _comments = _load();
  final _text = TextEditingController();
  bool _busy = false;

  Future<List<Map<String, dynamic>>> _load() => db
      .from('tw_comments')
      .select('*, author:tw_profiles!author_id(*)')
      .eq('post_id', widget.post['id'])
      .order('created_at', ascending: true);

  Future<void> _send() async {
    final t = _text.text.trim();
    if (t.isEmpty || _busy) return;
    setState(() => _busy = true);
    try {
      await db.from('tw_comments').insert({'post_id': widget.post['id'], 'author_id': myId, 'body': t});
      _text.clear();
      setState(() => _comments = _load());
      refreshFeed.value++;
    } catch (e) {
      if (mounted) toast(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final grey = TextStyle(fontSize: 13, color: Theme.of(context).colorScheme.outline);
    return Scaffold(
      appBar: AppBar(title: const Text('Tweet')),
      body: Column(children: [
        Expanded(
          child: FutureBuilder(
            future: _comments,
            builder: (c, s) => ListView(children: [
              PostTile(widget.post, tappable: false),
              const Divider(height: 1),
              if (s.hasError) Padding(padding: const EdgeInsets.all(16), child: Text('Error: ${s.error}')),
              for (final cm in s.data ?? const <Map<String, dynamic>>[])
                ListTile(
                  leading: Avatar(cm['author'] as Map<String, dynamic>?, radius: 16),
                  title: Text(
                      '${(cm['author'] as Map?)?['display_name'] ?? ''} · '
                      '${timeAgo(DateTime.parse(cm['created_at'] as String).toLocal())}',
                      style: grey),
                  subtitle: Text(cm['body'] as String,
                      style: TextStyle(fontSize: 15, color: Theme.of(context).colorScheme.onSurface)),
                ),
            ]),
          ),
        ),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.all(8),
            child: Row(children: [
              Expanded(
                child: TextField(
                  controller: _text,
                  maxLength: 500,
                  decoration: const InputDecoration(
                      hintText: 'Escribe un comentario', isDense: true, counterText: '', border: OutlineInputBorder()),
                  onSubmitted: (_) => _send(),
                ),
              ),
              IconButton(icon: const Icon(Icons.send), onPressed: _busy ? null : _send),
            ]),
          ),
        ),
      ]),
    );
  }
}

class ComposeScreen extends StatefulWidget {
  const ComposeScreen({super.key});
  @override
  State<ComposeScreen> createState() => _ComposeScreenState();
}

class _ComposeScreenState extends State<ComposeScreen> {
  final _text = TextEditingController();
  XFile? _img;
  Uint8List? _preview;
  bool _busy = false;

  Future<void> _pick() async {
    final x = await ImagePicker().pickImage(source: ImageSource.gallery, maxWidth: 1600, imageQuality: 85);
    if (x == null) return;
    final bytes = await x.readAsBytes();
    setState(() {
      _img = x;
      _preview = bytes;
    });
  }

  Future<void> _send() async {
    if (_text.text.trim().isEmpty && _img == null) return;
    setState(() => _busy = true);
    try {
      final path = _img == null ? null : await uploadImage(_img!, 'posts');
      await db.from('tw_posts').insert({'author_id': myId, 'body': _text.text.trim(), 'image_path': path});
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      toast(context, e);
      setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Nuevo tweet'), actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: FilledButton(onPressed: _busy ? null : _send, child: const Text('Publicar')),
          ),
        ]),
        body: ListView(padding: const EdgeInsets.all(16), children: [
          if (_busy) const LinearProgressIndicator(),
          TextField(
            controller: _text,
            autofocus: true,
            minLines: 3,
            maxLines: null,
            maxLength: 500,
            decoration: const InputDecoration(hintText: '¿Qué está pasando?', border: InputBorder.none),
          ),
          if (_preview != null)
            Stack(children: [
              ClipRRect(borderRadius: BorderRadius.circular(12), child: Image.memory(_preview!)),
              Positioned(
                top: 4,
                right: 4,
                child: IconButton.filledTonal(
                  icon: const Icon(Icons.close),
                  onPressed: () => setState(() {
                    _img = null;
                    _preview = null;
                  }),
                ),
              ),
            ]),
        ]),
        bottomNavigationBar: SafeArea(
          child: Row(children: [
            IconButton(icon: const Icon(Icons.image_outlined), tooltip: 'Añadir foto', onPressed: _busy ? null : _pick),
          ]),
        ),
      );
}
