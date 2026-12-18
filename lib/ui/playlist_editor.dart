import 'dart:async';
import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:metrolist_flutter/models/models.dart';
import 'package:metrolist_flutter/services/backend_ipc.dart';
import 'package:metrolist_flutter/ui/widgets.dart';

/// Returns the chosen image path, or null when cancelled. Replaced in tests.
Future<String?> Function() pickCoverImage = () async => (await openFile(
  acceptedTypeGroups: const [
    XTypeGroup(label: 'Images', extensions: ['jpg', 'jpeg', 'png']),
  ],
  confirmButtonText: 'Use cover',
))?.path;

/// A song's artwork as a local image path the backend can copy, or null for
/// remote art, which the file-based cover command cannot take.
String? localArtworkPath(String art) {
  final value = art.trim();
  if (value.isEmpty) return null;
  final uri = Uri.tryParse(value);
  if (uri != null && uri.scheme == 'file') {
    if (uri.host.isNotEmpty || uri.hasQuery || uri.hasFragment) return null;
    try {
      final path = uri.toFilePath();
      return RegExp(r'\.(jpe?g|png)$', caseSensitive: false).hasMatch(path)
          ? path
          : null;
    } on UnsupportedError {
      return null;
    }
  }
  final windows = RegExp(r'^[A-Za-z]:[\\/]').hasMatch(value);
  if (value.startsWith('/') || windows) {
    return RegExp(r'\.(jpe?g|png)$', caseSensitive: false).hasMatch(value)
        ? value
        : null;
  }
  return null;
}

String? _artworkSource(String art) {
  final uri = Uri.tryParse(art);
  if (uri != null &&
      uri.scheme == 'https' &&
      uri.port == 443 &&
      uri.userInfo.isEmpty &&
      (uri.host.endsWith('.ytimg.com') ||
          uri.host.endsWith('.googleusercontent.com') ||
          uri.host.endsWith('.ggpht.com'))) {
    return art;
  }
  return localArtworkPath(art);
}

List<Song> artworkCoverChoices(List<Song> songs) {
  final seen = <String>{};
  return [
    for (final song in songs)
      if (_artworkSource(song.art) case final path? when seen.add(path)) song,
  ];
}

Future<void> editPlaylistDetails(
  BuildContext context,
  MetrolistController ctrl,
) async {
  final request = ctrl.requestId;
  final page = ctrl.page!;
  final choices = artworkCoverChoices(ctrl.songs);
  var name = page.title;
  var description = page.description;
  // Null keeps the cover, an empty path clears it.
  String? cover;
  String? coverError;
  final save = await showDialog<bool>(
    context: context,
    builder: (dialog) => StatefulBuilder(
      builder: (context, update) => AlertDialog(
        title: const Text('Edit playlist'),
        content: SizedBox(
          width: 400,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextFormField(
                  initialValue: name,
                  autofocus: true,
                  decoration: const InputDecoration(labelText: 'Name'),
                  onChanged: (value) => update(() => name = value),
                ),
                TextFormField(
                  initialValue: description,
                  minLines: 2,
                  maxLines: 6,
                  decoration: const InputDecoration(labelText: 'Description'),
                  onChanged: (value) => description = value,
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    OutlinedButton.icon(
                      onPressed: () async {
                        try {
                          final path = await pickCoverImage();
                          if (path != null && context.mounted) {
                            update(() {
                              cover = path;
                              coverError = null;
                            });
                          }
                        } catch (_) {
                          if (context.mounted) {
                            update(
                              () => coverError =
                                  'Could not open the file picker.',
                            );
                          }
                        }
                      },
                      icon: const Icon(Icons.image_outlined),
                      label: const Text('Choose cover'),
                    ),
                    if (choices.isNotEmpty)
                      OutlinedButton.icon(
                        onPressed: () async {
                          final song = await showDialog<Song>(
                            context: context,
                            builder: (_) => _ArtworkCoverPicker(songs: choices),
                          );
                          final path = song == null
                              ? null
                              : _artworkSource(song.art);
                          if (path != null && context.mounted) {
                            update(() {
                              cover = path;
                              coverError = null;
                            });
                          }
                        },
                        icon: const Icon(Icons.photo_library_outlined),
                        label: const Text('Use song artwork'),
                      ),
                    TextButton(
                      onPressed: () => update(() {
                        cover = '';
                        coverError = null;
                      }),
                      child: const Text('Remove cover'),
                    ),
                  ],
                ),
                if (coverError != null || cover != null)
                  Text(
                    coverError ??
                        (cover!.isEmpty
                            ? 'Cover will be removed'
                            : cover!.split(RegExp(r'[/\\]')).last),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: name.trim().isEmpty
                ? null
                : () => Navigator.pop(dialog, true),
            child: const Text('Save'),
          ),
        ],
      ),
    ),
  );
  if (save == true && context.mounted && request == ctrl.requestId) {
    ctrl.editPlaylist(name, description, cover: cover);
  }
}

class _ArtworkCoverPicker extends StatelessWidget {
  const _ArtworkCoverPicker({required this.songs});
  final List<Song> songs;

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Choose song artwork'),
    content: SizedBox(
      width: 420,
      height: 360,
      child: ListView.builder(
        itemCount: songs.length,
        itemBuilder: (context, index) {
          final song = songs[index];
          return ListTile(
            leading: MetrolistArtwork(url: song.art, size: 44),
            title: Text(
              song.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            subtitle: Text(
              song.artist,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            onTap: () => Navigator.pop(context, song),
          );
        },
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
    ],
  );
}

Future<void> addPlaylistSong(
  BuildContext context,
  MetrolistController ctrl,
) async {
  final request = ctrl.requestId;
  final song = await showDialog<Song>(
    context: context,
    builder: (_) => _Picker(ctrl: ctrl),
  );
  if (song == null || !context.mounted || request != ctrl.requestId) return;
  if (!ctrl.songs.any((s) => s.id == song.id)) {
    ctrl.insertCandidate(song);
    return;
  }
  final again = await showDialog<bool>(
    context: context,
    builder: (dialog) => AlertDialog(
      title: const Text('Add duplicate?'),
      content: Text('"${song.title}" is already in this playlist.'),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialog, false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(dialog, true),
          child: const Text('Add anyway'),
        ),
      ],
    ),
  );
  if (again == true && context.mounted && request == ctrl.requestId) {
    ctrl.insertCandidate(song, allowDuplicate: true);
  }
}

class _Picker extends StatefulWidget {
  const _Picker({required this.ctrl});
  final MetrolistController ctrl;
  @override
  State<_Picker> createState() => _PickerState();
}

class _PickerState extends State<_Picker> {
  Timer? _timer;
  int _generation = 0;
  List<Song>? _choices;
  bool _library = true;
  @override
  void initState() {
    super.initState();
    _load('', 0);
  }

  Future<void> _load(String text, int generation) async {
    final choices = await widget.ctrl.playlistCandidates(text);
    if (mounted && generation == _generation) {
      setState(() => _choices = choices);
    }
  }

  void _changed(String text) {
    _timer?.cancel();
    final generation = ++_generation;
    setState(() {
      _choices = null;
      _library = text.trim().isEmpty;
    });
    _timer = Timer(
      const Duration(milliseconds: 300),
      () => _load(text, generation),
    );
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final choices = _choices;
    return AlertDialog(
      title: const Text('Add song'),
      content: SizedBox(
        width: 480,
        height: 420,
        child: Column(
          children: [
            TextField(
              autofocus: true,
              onChanged: _changed,
              decoration: const InputDecoration(
                hintText: 'Search songs',
                prefixIcon: Icon(Icons.search_rounded),
              ),
            ),
            const SizedBox(height: 10),
            Expanded(
              child: choices == null
                  ? const Center(child: CircularProgressIndicator())
                  : choices.isEmpty
                  ? Center(
                      child: Text(
                        _library
                            ? 'Search for a song to add'
                            : 'No matching songs available',
                      ),
                    )
                  : ListView.builder(
                      itemCount: choices.length,
                      itemBuilder: (context, index) {
                        final song = choices[index];
                        return ListTile(
                          leading: MetrolistArtwork(url: song.art, size: 44),
                          title: Text(
                            song.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          subtitle: Text(
                            song.artist,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          trailing: const Icon(Icons.add),
                          onTap: () => Navigator.pop(context, song),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
      ],
    );
  }
}

class PlaylistSuggestions extends StatefulWidget {
  const PlaylistSuggestions({super.key, required this.ctrl});
  final MetrolistController ctrl;

  @override
  State<PlaylistSuggestions> createState() => _PlaylistSuggestionsState();
}

class _PlaylistSuggestionsState extends State<PlaylistSuggestions> {
  int? _request;
  Future<List<Song>>? _items;

  @override
  Widget build(BuildContext context) {
    final c = widget.ctrl;
    if (c.hidePlaylistRecommendations || c.editablePlaylist == null) {
      _request = null;
      return const SizedBox.shrink();
    }
    if (_request != c.requestId) {
      _request = c.requestId;
      _items = c.playlistRecommendations();
    }
    return FutureBuilder<List<Song>>(
      future: _items,
      builder: (context, snapshot) {
        final items = snapshot.data;
        if (snapshot.connectionState != ConnectionState.done ||
            items == null ||
            items.isEmpty) {
          return const SizedBox.shrink();
        }
        return ExpansionTile(
          title: const Text('Suggestions'),
          children: [
            for (final song in items)
              ListTile(
                leading: MetrolistArtwork(url: song.art, size: 40),
                title: Text(
                  song.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                subtitle: Text(
                  song.artist,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                onTap: () => c.send('suggestionPlay ${song.id}'),
                trailing: IconButton(
                  tooltip: 'Add to playlist',
                  icon: const Icon(Icons.add),
                  onPressed: () => c.insertRecommendation(song),
                ),
              ),
          ],
        );
      },
    );
  }
}
