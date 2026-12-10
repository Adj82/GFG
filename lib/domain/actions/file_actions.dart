import 'dart:math';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image/image.dart' as img;

import '../../data/models/models.dart';
import '../../data/providers.dart';
import 'base.dart';

final fileActionsProvider = Provider((ref) => FileActions(ref));

/// Why a file can't be attached.
class FileProblem implements Exception {
  const FileProblem(this.message);
  final String message;
  @override
  String toString() => message;
}

class FileActions extends ActionsBase {
  FileActions(super.ref);

  /// Extensions the pickers offer.
  static const allowed = ['jpg', 'jpeg', 'png', 'webp', 'pdf'];

  static String mimeFor(String name) {
    final ext = name.split('.').last.toLowerCase();
    return switch (ext) {
      'jpg' || 'jpeg' => 'image/jpeg',
      'png' => 'image/png',
      'webp' => 'image/webp',
      'pdf' => 'application/pdf',
      _ => 'application/octet-stream',
    };
  }

  /// Photos are resized to at most 1600 px and saved as JPEG; PDFs must
  /// already be small enough. Throws [FileProblem] with a message to show.
  static ({Uint8List bytes, String name, String mime}) prepare(
    String name,
    Uint8List bytes,
  ) {
    var mime = mimeFor(name);
    if (mime == 'application/octet-stream') {
      throw const FileProblem('Use a photo (JPG, PNG) or a PDF.');
    }
    if (mime.startsWith('image/') && bytes.length > 200 * 1024) {
      final decoded = img.decodeImage(bytes);
      if (decoded == null) {
        throw const FileProblem('That image could not be read.');
      }
      var out = decoded;
      final longest = max(out.width, out.height);
      if (longest > 1600) {
        out = out.width >= out.height
            ? img.copyResize(out, width: 1600)
            : img.copyResize(out, height: 1600);
      }
      bytes = Uint8List.fromList(img.encodeJpg(out, quality: 72));
      if (bytes.length > StoredFile.maxBytes) {
        bytes = Uint8List.fromList(
          img.encodeJpg(
            img.copyResize(out, width: out.width ~/ 2),
            quality: 65,
          ),
        );
      }
      mime = 'image/jpeg';
      final dot = name.lastIndexOf('.');
      name = '${dot > 0 ? name.substring(0, dot) : name}.jpg';
    }
    if (bytes.length > StoredFile.maxBytes) {
      throw const FileProblem(
        'That file is too large (max 700 KB). Compress the PDF, or add a link '
        'to it instead.',
      );
    }
    return (bytes: bytes, name: name, mime: mime);
  }

  /// Saves a file and returns its id.
  Future<String> upload(String name, Uint8List bytes) async {
    final f = prepare(name, bytes);
    final id = newId();
    await ref
        .read(fileRepo)
        .save(
          StoredFile(
            id: id,
            name: f.name,
            mime: f.mime,
            bytes: f.bytes,
            ownerId: myId,
            createdAt: now,
          ),
        );
    return id;
  }

  Future<StoredFile?> fetch(String id) => ref.read(fileRepo).fetch(id);

  Future<void> delete(String id) => ref.read(fileRepo).delete(id);
}
