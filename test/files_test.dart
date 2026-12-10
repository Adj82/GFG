import 'dart:math';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:gfghub/data/models/models.dart';
import 'package:gfghub/domain/actions/file_actions.dart';
import 'package:image/image.dart' as img;

void main() {
  test('a large phone photo is shrunk to fit one document', () {
    final photo = img.Image(width: 3000, height: 4000);
    final noise = Random(1);
    for (final p in photo) {
      p
        ..r = noise.nextInt(256)
        ..g = noise.nextInt(256)
        ..b = noise.nextInt(256);
    }
    final raw = Uint8List.fromList(img.encodePng(photo));
    expect(raw.length, greaterThan(StoredFile.maxBytes));

    final out = FileActions.prepare('IMG_2041.PNG', raw);
    expect(out.mime, 'image/jpeg');
    expect(out.name, 'IMG_2041.jpg');
    expect(out.bytes.length, lessThanOrEqualTo(StoredFile.maxBytes));
    final back = img.decodeJpg(out.bytes)!;
    expect(back.height, lessThanOrEqualTo(1600));
  });

  test('small files pass through; big PDFs and other types are refused', () {
    final pdf = Uint8List.fromList(List.filled(1000, 1));
    final ok = FileActions.prepare('bill.pdf', pdf);
    expect(ok.mime, 'application/pdf');
    expect(ok.bytes, pdf);

    expect(
      () => FileActions.prepare('deck.pdf', Uint8List(StoredFile.maxBytes + 1)),
      throwsA(isA<FileProblem>()),
    );
    expect(
      () => FileActions.prepare('notes.docx', pdf),
      throwsA(isA<FileProblem>()),
    );
  });

  test('stored files round-trip through JSON', () {
    final f = StoredFile(
      id: 'f1',
      name: 'a.png',
      mime: 'image/png',
      bytes: Uint8List.fromList([1, 2, 3]),
      ownerId: 'u',
      createdAt: DateTime(2026),
    );
    final back = StoredFile.fromJson(f.toJson());
    expect(back.bytes, [1, 2, 3]);
    expect(f.toJson()['size'], 3);
    expect(back.isImage, isTrue);
  });
}
