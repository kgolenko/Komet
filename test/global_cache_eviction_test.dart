import 'package:flutter_test/flutter_test.dart';
import 'package:komet/backend/modules/messages.dart';
import 'package:komet/core/cache/info_cache.dart';

void main() {
  test('info cache evicts expired entries before fresh LRU entries', () async {
    final cache = InfoCache<int>(
      ttl: const Duration(minutes: 1),
      capacity: 2,
      fetcher: (id) async => -id,
    );
    cache.putValue(1, 1);
    cache.putValue(
      2,
      2,
      at: DateTime.now().subtract(const Duration(minutes: 2)),
    );
    cache.putValue(3, 3);

    expect(await cache.get(1), 1);
    expect(await cache.get(2), -2);
    expect(cache.peek(3), isNull);
  });

  test('presence keeps recently used entries under its live limit', () {
    addTearDown(PresenceFetch.clear);
    for (var id = 1; id <= 1000; id++) {
      PresenceFetch.apply(id, {'status': 1});
    }
    expect(PresenceFetch.live(1), isNotNull);
    PresenceFetch.apply(1001, {'status': 1});
    expect(PresenceFetch.live(1), isNotNull);
    expect(PresenceFetch.live(2), isNull);
  });

  test(
    'transcription eviction drops expansion state and retains listeners',
    () {
      TranscriptionCache.clear();
      addTearDown(TranscriptionCache.clear);
      var callbacks = 0;
      void listener() => callbacks++;
      TranscriptionCache.listen('synthetic-0', listener);
      addTearDown(() => TranscriptionCache.unlisten('synthetic-0', listener));

      TranscriptionCache.put(
        'synthetic-0',
        TranscriptionResult(status: 1),
        expanded: true,
      );
      for (var index = 1; index <= 500; index++) {
        TranscriptionCache.put(
          'synthetic-$index',
          TranscriptionResult(status: 1),
        );
      }
      expect(TranscriptionCache.get('synthetic-0'), isNull);
      expect(TranscriptionCache.isExpanded('synthetic-0'), isFalse);

      TranscriptionCache.clear();
      TranscriptionCache.put('synthetic-0', TranscriptionResult(status: 1));
      expect(callbacks, 2);
    },
  );
}
