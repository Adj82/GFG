import 'dart:convert';
import 'dart:typed_data';

import 'json.dart';

/// A small file (a receipt photo or PDF, a vault document) kept in Firestore
/// itself, so it works on the free Firebase plan, which has no Cloud Storage.
/// Documents are capped at 1 MiB, so files are kept under [maxBytes]; photos
/// are shrunk before upload.
class StoredFile implements Entity {
  const StoredFile({
    required this.id,
    required this.name,
    required this.mime,
    required this.bytes,
    required this.ownerId,
    required this.createdAt,
  });

  static const maxBytes = 700 * 1024;

  @override
  final String id;
  final String name;
  final String mime;
  final Uint8List bytes;
  final String ownerId;
  final DateTime createdAt;

  int get size => bytes.length;
  bool get isImage => mime.startsWith('image/');
  bool get isPdf => mime == 'application/pdf';

  factory StoredFile.fromJson(Json j) => StoredFile(
    id: j['id'] as String,
    name: j['name'] as String? ?? 'file',
    mime: j['mime'] as String? ?? 'application/octet-stream',
    bytes: base64Decode(j['data'] as String? ?? ''),
    ownerId: j['ownerId'] as String? ?? '',
    createdAt: readDate(j['createdAt']),
  );

  @override
  Json toJson() => {
    'id': id,
    'name': name,
    'mime': mime,
    'size': size,
    'data': base64Encode(bytes),
    'ownerId': ownerId,
    'createdAt': writeDate(createdAt),
  };
}
