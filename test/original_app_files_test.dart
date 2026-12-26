import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:qunleashed/services/archive/storage.dart';
import 'package:qunleashed/services/storage/documents_root.dart';

import 'documents_root_fakes.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // qUnleashed can be installed beside this app, and where file names have no
  // case its files are in `Documents/qunleashed`. The migration of old folders
  // copies what it finds and then deletes it.
  test('the archive leaves qUnleashed\'s files alone', () async {
    final docs = await Directory.systemTemp.createTemp('qu_original_app_');
    addTearDown(() => docs.delete(recursive: true));
    useStubPathProvider(StubPathProvider(documents: docs.path));
    debugUseDocumentsRoot(docs);
    addTearDown(() => debugUseDocumentsRoot(null));

    final kept = [
      for (final app in ['qunleashed', 'qUnleashed'])
        File('${docs.path}/$app/archive/flipper/nfc/card.nfc'),
    ];
    for (final file in kept) {
      await file.create(recursive: true);
    }

    await ArchiveStorage().migrateLegacyFolders('Dolphin');

    for (final file in kept) {
      expect(file.existsSync(), isTrue, reason: file.path);
    }
  });
}
