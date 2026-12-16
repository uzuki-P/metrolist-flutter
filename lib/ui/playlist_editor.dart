import 'dart:async';
import 'package:flutter/material.dart';
import 'package:metrolist_flutter/models/models.dart';
import 'package:metrolist_flutter/services/backend_ipc.dart';
import 'package:metrolist_flutter/ui/widgets.dart';

Future<void> editPlaylistDetails(
  BuildContext context,
  MetrolistController ctrl,
) async {
  final request = ctrl.requestId;
  final page = ctrl.page!;
  var name = page.title;
  var description = page.description;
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
    ctrl.editPlaylist(name, description);
  }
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
  if (song != null && context.mounted && request == ctrl.requestId) {
    ctrl.insertCandidate(song);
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
