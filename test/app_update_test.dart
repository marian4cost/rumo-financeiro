import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rumo_financeiro/app_update.dart';

final _bytes = utf8.encode('APK fictício');

Map<String, dynamic> release(
  String tag, {
  String? url,
  int? size,
  String? digest,
}) => {
  'tag_name': tag,
  'draft': false,
  'prerelease': false,
  'assets': [
    {
      'name': 'rumo-financeiro-$tag.apk',
      'browser_download_url':
          url ??
          'https://github.com/marian4cost/rumo-financeiro/releases/download/$tag/rumo-financeiro-$tag.apk',
      'state': 'uploaded',
      'size': size ?? _bytes.length,
      'digest': digest ?? 'sha256:${sha256.convert(_bytes)}',
    },
  ],
};

void main() {
  test('compara versões numericamente e ignora a versão atual ou anterior', () {
    expect(
      UpdateRelease.fromGitHub(release('v1.2.10'), '1.2.9')?.version,
      '1.2.10',
    );
    expect(UpdateRelease.fromGitHub(release('v1.2.10'), '1.2.10'), isNull);
    expect(UpdateRelease.fromGitHub(release('v1.2.9'), '1.2.10'), isNull);
    expect(
      UpdateRelease.fromGitHub(
        release('v1.2.11')..['prerelease'] = true,
        '1.2.10',
      ),
      isNull,
    );
  });

  test(
    'rejeita outro repositório, tamanho impróprio e metadados sem SHA-256',
    () {
      expect(
        () => UpdateRelease.fromGitHub(
          release('v1.2.1', url: 'https://github.com/outro/app.apk'),
          '1.2.0',
        ),
        throwsFormatException,
      );
      expect(
        () => UpdateRelease.fromGitHub(
          release('v1.2.1', size: UpdateRelease.maxBytes + 1),
          '1.2.0',
        ),
        throwsFormatException,
      );
      expect(
        () => UpdateRelease.fromGitHub(release('v1.2.1', digest: ''), '1.2.0'),
        throwsFormatException,
      );
    },
  );

  test('grava em partes e confirma o tamanho e o hash', () async {
    final temp = await Directory.systemTemp.createTemp('rumo-update-test');
    addTearDown(() => temp.delete(recursive: true));
    final file = File('${temp.path}/update.part');
    final update = UpdateRelease.fromGitHub(release('v1.2.1'), '1.2.0')!;
    final progress = <double>[];
    await AppUpdate.saveVerified(
      Stream.fromIterable([_bytes.take(5).toList(), _bytes.skip(5).toList()]),
      file,
      update,
      progress.add,
    );
    expect(await file.readAsBytes(), _bytes);
    expect(progress, [5 / _bytes.length, 1]);
  });

  test(
    'recusa download incompleto, adulterado e maior que o publicado',
    () async {
      final temp = await Directory.systemTemp.createTemp('rumo-update-invalid');
      addTearDown(() => temp.delete(recursive: true));
      final file = File('${temp.path}/update.part');
      final update = UpdateRelease.fromGitHub(release('v1.2.1'), '1.2.0')!;
      for (final invalid in [
        _bytes.take(5).toList(),
        List.filled(_bytes.length, 0),
        [..._bytes, 0],
      ]) {
        await expectLater(
          AppUpdate.saveVerified(
            Stream.value(invalid),
            file,
            update,
            (_) => {},
          ),
          throwsFormatException,
        );
      }
    },
  );
}
