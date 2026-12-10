import 'dart:typed_data';

int estimatedRetainedBytes(Object? value, {required int limit}) {
  if (value == null || limit <= 0) return 0;
  if (value is String) return 32 + 2 * value.length;
  if (value is TypedData) return 32 + value.buffer.lengthInBytes;
  if (value is Map) {
    var bytes = 64 + 32 * value.length;
    for (final entry in value.entries) {
      if (bytes >= limit) break;
      bytes += estimatedRetainedBytes(entry.key, limit: limit - bytes);
      bytes += estimatedRetainedBytes(entry.value, limit: limit - bytes);
    }
    return bytes;
  }
  if (value is List) {
    var bytes = 32 + 8 * value.length;
    for (final item in value) {
      if (bytes >= limit) break;
      bytes += estimatedRetainedBytes(item, limit: limit - bytes);
    }
    return bytes;
  }
  return 16;
}
