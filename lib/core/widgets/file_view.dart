import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:printing/printing.dart';

import '../../domain/actions/file_actions.dart';
import 'basics.dart';

/// Opens a stored file: photos in a viewer, PDFs with the system PDF viewer
/// (a download on the web).
Future<void> openStoredFile(
  BuildContext context,
  WidgetRef ref,
  String id,
) async {
  final f = await ref.read(fileActionsProvider).fetch(id);
  if (!context.mounted) return;
  if (f == null) {
    Toast.show(context, 'That file is no longer available.', error: true);
    return;
  }
  if (f.isPdf) {
    await Printing.sharePdf(bytes: f.bytes, filename: f.name);
    return;
  }
  if (!f.isImage) {
    Toast.show(context, 'This file type can’t be shown here.', error: true);
    return;
  }
  await showDialog<void>(
    context: context,
    builder: (c) => Dialog(
      insetPadding: const EdgeInsets.all(16),
      clipBehavior: Clip.antiAlias,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ListTile(
            title: Text(f.name, maxLines: 1, overflow: TextOverflow.ellipsis),
            trailing: IconButton(
              tooltip: 'Close',
              icon: const Icon(Icons.close_rounded),
              onPressed: () => Navigator.pop(c),
            ),
          ),
          SizedBox(
            width: double.infinity,
            height: MediaQuery.sizeOf(c).height * 0.72,
            child: InteractiveViewer(
              maxScale: 5,
              child: Image.memory(f.bytes, fit: BoxFit.contain),
            ),
          ),
        ],
      ),
    ),
  );
}
