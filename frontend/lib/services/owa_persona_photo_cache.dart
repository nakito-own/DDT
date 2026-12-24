import 'dart:async';
import 'dart:collection';
import 'dart:typed_data';

import 'ews_api.dart';

/// In-memory photos from OWA GetPersonaPhoto for the current session.
///
/// Requests are queued so a long colleagues list cannot flood the OWA bridge.
class OwaPersonaPhotoCache {
  OwaPersonaPhotoCache._();

  static final instance = OwaPersonaPhotoCache._();
  static const _maxConcurrent = 3;

  final Map<String, Uint8List?> _bytes = {};
  final Map<String, Future<Uint8List?>> _pending = {};
  final Queue<_PhotoJob> _queue = Queue<_PhotoJob>();
  int _active = 0;

  Future<Uint8List?> load({
    required String personId,
    String? email,
    String? adObjectId,
    String size = 'HR96x96',
    EwsApi? api,
  }) {
    final key = '$personId|$size';
    if (_bytes.containsKey(key)) {
      return Future.value(_bytes[key]);
    }
    return _pending.putIfAbsent(key, () {
      final job = _PhotoJob(
        personId: personId,
        email: email,
        adObjectId: adObjectId,
        size: size,
        api: api,
      );
      _queue.add(job);
      _pump();
      return job.completer.future;
    });
  }

  void _pump() {
    while (_active < _maxConcurrent && _queue.isNotEmpty) {
      final job = _queue.removeFirst();
      _active++;
      unawaited(_run(job));
    }
  }

  Future<void> _run(_PhotoJob job) async {
    final key = '${job.personId}|${job.size}';
    try {
      final bytes = await (job.api ?? ewsApi).fetchPersonaPhoto(
        personId: job.personId,
        email: job.email,
        adObjectId: job.adObjectId,
        size: job.size,
      );
      _bytes[key] = bytes;
      if (!job.completer.isCompleted) job.completer.complete(bytes);
    } catch (_) {
      _bytes[key] = null;
      if (!job.completer.isCompleted) job.completer.complete(null);
    } finally {
      _pending.remove(key);
      _active--;
      _pump();
    }
  }

  void clear() {
    _bytes.clear();
    _pending.clear();
    while (_queue.isNotEmpty) {
      final job = _queue.removeFirst();
      if (!job.completer.isCompleted) job.completer.complete(null);
    }
  }
}

class _PhotoJob {
  _PhotoJob({
    required this.personId,
    required this.email,
    required this.adObjectId,
    required this.size,
    required this.api,
  });

  final String personId;
  final String? email;
  final String? adObjectId;
  final String size;
  final EwsApi? api;
  final completer = Completer<Uint8List?>();
}
