part of 'widgets.dart';

/// Song menu rows that depend on engine state, in the v14 order. [state] is
/// null while the query runs: the rows keep their place but stay disabled.
List<_MenuEntry> _songStateActions(
  BuildContext context,
  MetrolistController ctrl,
  Song song,
  Map<String, dynamic>? state, {
  required List<_MenuEntry> download,
}) {
  final ready = state != null;
  final pinned = state?['pinned'] == true;
  final inLibrary = state?['inLibrary'] == true;
  final disliked = state?['disliked'] == true;
  final blocked = state?['artistBlocked'] == true;
  final messenger = ScaffoldMessenger.maybeOf(context);

  Future<void> change(String action, {String? done, String? undo}) async {
    final ok = await ctrl.changeSong(song, action);
    if (messenger == null || !messenger.mounted) return;
    if (!ok) {
      messenger.showSnackBar(
        SnackBar(
          content: Text(ctrl.label('error_unknown', 'Something went wrong')),
        ),
      );
    } else if (done != null) {
      messenger.showSnackBar(
        SnackBar(
          content: Text(done),
          // A SnackBar with an action would otherwise stay until dismissed.
          persist: false,
          action: undo == null
              ? null
              : SnackBarAction(label: 'Undo', onPressed: () => change(undo)),
        ),
      );
    }
  }

  return [
    _MenuEntry(
      icon: pinned ? Icons.push_pin_rounded : Icons.push_pin_outlined,
      title: pinned ? 'Unpin from Speed Dial' : 'Pin to Speed Dial',
      enabled: ready,
      onRun: () => change(pinned ? 'unpin' : 'pin'),
    ),
    if (state?['canLibrary'] != false)
      _MenuEntry(
        icon: inLibrary
            ? Icons.library_music_outlined
            : Icons.library_add_outlined,
        title: inLibrary ? 'Remove from library' : 'Add to library',
        enabled: ready,
        onRun: () => change(inLibrary ? 'removeLibrary' : 'addLibrary'),
      ),
    _MenuEntry(
      icon: disliked ? Icons.thumb_down_rounded : Icons.thumb_down_outlined,
      title: disliked ? 'Remove dislike' : 'Dislike song',
      enabled: ready,
      selected: disliked,
      onRun: () => disliked
          ? change('undislike')
          : change('dislike', done: 'Song disliked', undo: 'undislike'),
    ),
    if (!ready || '${state['artistId'] ?? ''}'.isNotEmpty)
      _MenuEntry(
        icon: Icons.block_rounded,
        title: blocked ? 'Unblock artist' : 'Block artist',
        enabled: ready,
        onRun: () => blocked
            ? change('unblockArtist')
            : change(
                'blockArtist',
                done: 'Artist blocked',
                undo: 'unblockArtist',
              ),
      ),
    ...download,
    _MenuEntry(
      icon: Icons.edit_outlined,
      title: 'Edit',
      description: 'Edit the song title and artist',
      enabled: ready,
      onRun: () => showDialog<void>(
        context: context,
        builder: (_) => _EditSongDialog(ctrl: ctrl, song: song, state: state!),
      ),
    ),
  ];
}

class _EditSongDialog extends StatefulWidget {
  const _EditSongDialog({
    required this.ctrl,
    required this.song,
    required this.state,
  });

  final MetrolistController ctrl;
  final Song song;
  final Map<String, dynamic> state;

  @override
  State<_EditSongDialog> createState() => _EditSongDialogState();
}

class _EditSongDialogState extends State<_EditSongDialog> {
  late final _title = TextEditingController(
    text: '${widget.state['title'] ?? widget.song.title}',
  );
  late final _artist = TextEditingController(
    text: '${widget.state['artist'] ?? widget.song.artist}',
  );
  bool _busy = false;
  bool _failed = false;

  @override
  void dispose() {
    _title.dispose();
    _artist.dispose();
    super.dispose();
  }

  bool get _valid =>
      _title.text.trim().isNotEmpty && _artist.text.trim().isNotEmpty;

  Future<void> _submit(String action, [Map<String, dynamic>? payload]) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _failed = false;
    });
    final ok = await widget.ctrl.changeSong(widget.song, action, payload);
    if (!mounted) return;
    if (ok) {
      Navigator.pop(context);
    } else {
      setState(() {
        _busy = false;
        _failed = true;
      });
    }
  }

  void _save() {
    if (!_valid) return;
    _submit('edit', {
      'title': _title.text.trim(),
      'artist': _artist.text.trim(),
    });
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_busy,
    child: AlertDialog(
      title: const Text('Edit song'),
      content: SizedBox(
        width: 360,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: _title,
              autofocus: true,
              enabled: !_busy,
              decoration: const InputDecoration(labelText: 'Title'),
              onChanged: (_) => setState(() {}),
              onSubmitted: (_) => _save(),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _artist,
              enabled: !_busy,
              decoration: const InputDecoration(labelText: 'Artist'),
              onChanged: (_) => setState(() {}),
              onSubmitted: (_) => _save(),
            ),
            if (_failed) ...[
              const SizedBox(height: 8),
              Text(
                widget.ctrl.label('error_unknown', 'Something went wrong'),
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => _submit('resetMetadata'),
          child: const Text('Reset'),
        ),
        TextButton(
          onPressed: _busy ? null : () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        TextButton(
          onPressed: _busy || !_valid ? null : _save,
          child: const Text('Save'),
        ),
      ],
    ),
  );
}
