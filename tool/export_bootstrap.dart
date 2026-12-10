// Writes firebase/bootstrap.json from the app's own definitions, so the
// Firestore setup can never drift from what the app expects:
//
//   dart run tool/export_bootstrap.dart
import 'dart:convert';
import 'dart:io';

import 'package:gfghub/domain/chapter_setup.dart';
import 'package:gfghub/domain/default_roles.dart';

void main() {
  final out = {
    'orgId': ChapterSetup.orgId,
    'org': ChapterSetup.organization(DateTime.now()).toJson(),
    'domains': [for (final d in ChapterSetup.domains) d.toJson()],
    'roles': [for (final r in DefaultRoles.all) r.toJson()],
  };
  final file = File('firebase/bootstrap.json')
    ..writeAsStringSync('${const JsonEncoder.withIndent('  ').convert(out)}\n');
  stdout.writeln(
    'Wrote ${file.path}: ${ChapterSetup.domains.length} domains, '
    '${DefaultRoles.all.length} roles.',
  );
}
