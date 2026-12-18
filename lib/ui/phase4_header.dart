import 'package:flutter/material.dart';
import 'package:metrolist_flutter/services/backend_ipc.dart';
import 'package:metrolist_flutter/ui/widgets.dart';

/// Actions for a loaded album or artist, keyed by its canonical browse ID.
class Phase4Header extends StatefulWidget {
  const Phase4Header({super.key, required this.ctrl});
  final MetrolistController ctrl;

  @override
  State<Phase4Header> createState() => _Phase4HeaderState();
}

class _Phase4HeaderState extends State<Phase4Header> {
  bool pending = false;

  Future<void> toggle(String id, bool desired) async {
    final ctrl = widget.ctrl;
    final request = ctrl.requestId;
    setState(() => pending = true);
    final ok = await ctrl.saveCollection(id, desired);
    if (!mounted) return;
    setState(() => pending = false);
    if (!ok && request == ctrl.requestId) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Could not update library. Please try again.'),
        ),
      );
    }
  }

  Future<void> choose(
    String title,
    List<Map<String, dynamic>> items,
    String kind,
  ) async {
    final ctrl = widget.ctrl;
    final request = ctrl.requestId;
    final selected = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (dialog) => SimpleDialog(
        title: Text(title),
        children: [
          for (final item in items)
            ListTile(
              leading: kind == 'album'
                  ? MetrolistArtwork(url: item['art'] ?? '', size: 48)
                  : const Icon(Icons.person_outline_rounded),
              title: Text(item['title']),
              subtitle: (item['year'] ?? '').isEmpty
                  ? null
                  : Text(item['year']),
              onTap: () => Navigator.pop(dialog, item),
            ),
        ],
      ),
    );
    if (mounted && selected != null && request == ctrl.requestId) {
      ctrl.open('$kind ${selected['id']}', selected['title']);
    }
  }

  @override
  Widget build(BuildContext context) {
    final ctrl = widget.ctrl;
    final page = ctrl.page;
    if (ctrl.route.startsWith('remote ') &&
        page?.details['editableRemoteId'] is String) {
      return FilledButton.tonalIcon(
        onPressed: ctrl.openingRemote ? null : ctrl.openEditableRemote,
        icon: const Icon(Icons.edit_outlined),
        label: Text(ctrl.openingRemote ? 'Opening…' : 'Edit playlist'),
      );
    }
    final id = page?.details['id'];
    if (ctrl.route.startsWith('remote ') && id is String && id.isNotEmpty) {
      final saved = page!.details['saved'] == true;
      return FilledButton.tonalIcon(
        onPressed: pending ? null : () => toggle(id, !saved),
        icon: Icon(saved ? Icons.bookmark : Icons.bookmark_outline),
        label: Text(saved ? 'Remove bookmark' : 'Bookmark'),
      );
    }
    final album = ctrl.route.startsWith('album ');
    if (page == null ||
        id is! String ||
        id.isEmpty ||
        (!album && !ctrl.route.startsWith('artist '))) {
      return const SizedBox.shrink();
    }
    final saved = page.details['saved'] == true;
    final about = (page.details['about'] as String? ?? '').trim();
    List<Map<String, dynamic>> entries(String key) =>
        (page.details[key] as List? ?? const [])
            .whereType<Map<String, dynamic>>()
            .toList();
    final artists = entries('artists');
    final versions = entries('versions');
    final photos = (page.details['photos'] as List? ?? const [])
        .whereType<String>()
        .toList();
    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          FilledButton.tonalIcon(
            onPressed: pending ? null : () => toggle(id, !saved),
            icon: Icon(
              album
                  ? (saved
                        ? Icons.favorite_rounded
                        : Icons.favorite_outline_rounded)
                  : (saved
                        ? Icons.check_rounded
                        : Icons.person_add_alt_rounded),
              size: 18,
            ),
            label: Text(
              album
                  ? (saved ? 'Favorited' : 'Favorite')
                  : (saved ? 'Subscribed' : 'Subscribe'),
            ),
          ),
          if (!album)
            FilledButton.tonalIcon(
              onPressed: () =>
                  ctrl.send('collection ${ctrl.requestId} play mix $id'),
              icon: const Icon(Icons.sensors_rounded, size: 18),
              label: const Text('Mix'),
            ),
          if (artists.isNotEmpty)
            TextButton(
              onPressed: () => artists.length == 1
                  ? ctrl.open(
                      'artist ${artists.first['id']}',
                      artists.first['title'],
                    )
                  : choose('Artists', artists, 'artist'),
              child: Text(
                artists.length == 1 ? artists.first['title'] : 'Artists',
                overflow: TextOverflow.ellipsis,
              ),
            ),
          if (versions.isNotEmpty)
            TextButton(
              onPressed: () => choose('Other versions', versions, 'album'),
              child: const Text('Other versions'),
            ),
          if (photos.isNotEmpty)
            TextButton(
              onPressed: () => showDialog<void>(
                context: context,
                builder: (dialog) {
                  var index = 0;
                  return StatefulBuilder(
                    builder: (context, update) => AlertDialog(
                      title: Text(page.title),
                      content: SizedBox(
                        width: 580,
                        height: 380,
                        child: InteractiveViewer(
                          key: ValueKey(index),
                          child: Image.network(
                            photos[index],
                            fit: BoxFit.contain,
                            errorBuilder: (_, _, _) =>
                                const Icon(Icons.broken_image_outlined),
                          ),
                        ),
                      ),
                      actions: [
                        if (photos.length > 1) ...[
                          IconButton(
                            tooltip: 'Previous photo',
                            onPressed: index > 0
                                ? () => update(() => index--)
                                : null,
                            icon: const Icon(Icons.chevron_left),
                          ),
                          IconButton(
                            tooltip: 'Next photo',
                            onPressed: index < photos.length - 1
                                ? () => update(() => index++)
                                : null,
                            icon: const Icon(Icons.chevron_right),
                          ),
                        ],
                        TextButton(
                          onPressed: () => Navigator.pop(dialog),
                          child: const Text('Close'),
                        ),
                      ],
                    ),
                  );
                },
              ),
              child: const Text('Photos'),
            ),
          if (about.isNotEmpty)
            TextButton(
              onPressed: () => showDialog<void>(
                context: context,
                builder: (dialog) => AlertDialog(
                  title: Text(page.title),
                  content: SizedBox(
                    width: 480,
                    child: SingleChildScrollView(child: SelectableText(about)),
                  ),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.pop(dialog),
                      child: const Text('Close'),
                    ),
                  ],
                ),
              ),
              child: const Text('About'),
            ),
        ],
      ),
    );
  }
}
