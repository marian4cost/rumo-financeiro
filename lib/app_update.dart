import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

class UpdateRelease {
  const UpdateRelease._(this.version, this.download, this.sha, this.bytes);

  final String version;
  final Uri download;
  final String sha;
  final int bytes;

  static const _repository = '/marian4cost/rumo-financeiro';
  static const maxBytes = 256 * 1024 * 1024;

  static List<int>? _version(String value) {
    if (!RegExp(r'^v?(0|[1-9]\d{0,5})\.(0|[1-9]\d{0,5})\.(0|[1-9]\d{0,5})$')
        .hasMatch(value)) {
      return null;
    }
    return value
        .replaceFirst(RegExp('^v'), '')
        .split('.')
        .map(int.parse)
        .toList();
  }

  static UpdateRelease? fromGitHub(Object? document, String installed) {
    if (document is! Map<String, dynamic> || document['tag_name'] is! String) {
      throw const FormatException('Resposta de atualização inválida.');
    }
    final tag = document['tag_name'] as String;
    final offered = _version(tag);
    final current = _version(installed);
    if (offered == null || current == null || !tag.startsWith('v')) {
      throw const FormatException(
        'A versão da atualização não pôde ser verificada.',
      );
    }
    if (document['draft'] == true || document['prerelease'] == true) {
      return null;
    }
    int number(List<int> v) => v[0] * 1000000000000 + v[1] * 1000000 + v[2];
    if (number(offered) <= number(current)) return null;
    final name = 'rumo-financeiro-$tag.apk';
    final href = Uri.https(
      'github.com',
      '$_repository/releases/download/$tag/$name',
    );
    final assets = document['assets'];
    if (assets is List) {
      for (final asset in assets.whereType<Map<String, dynamic>>()) {
        if (asset['name'] != name || asset['state'] != 'uploaded') continue;
        final hash = asset['digest'];
        final size = asset['size'];
        if (asset['browser_download_url'] == href.toString() &&
            hash is String &&
            RegExp(r'^sha256:[a-f0-9]{64}$').hasMatch(hash) &&
            size is int &&
            size > 0 &&
            size <= maxBytes) {
          return UpdateRelease._(
            tag.substring(1),
            href,
            hash.substring(7),
            size,
          );
        }
      }
    }
    throw const FormatException(
      'O APK desta release ainda não está disponível para atualização.',
    );
  }
}

class AppUpdate {
  AppUpdate()
    : _client = HttpClient()..connectionTimeout = const Duration(seconds: 12);

  final HttpClient _client;
  static const _android = MethodChannel('rumo/update');
  static const _trustedHosts = {
    'api.github.com',
    'github.com',
    'release-assets.githubusercontent.com',
    'objects.githubusercontent.com',
    'github-releases.githubusercontent.com',
  };
  static final _latest = Uri.https(
    'api.github.com',
    '/repos/marian4cost/rumo-financeiro/releases/latest',
  );

  Future<String> installedVersion() async =>
      await _android.invokeMethod<String>('version') ??
      (throw const FormatException(
        'O Android não informou a versão instalada.',
      ));

  Future<bool> canInstall() async =>
      await _android.invokeMethod<bool>('allowed') ?? false;
  Future<void> openPermission() => _android.invokeMethod<void>('settings');

  Future<void> install(UpdateRelease release) => _android.invokeMethod<void>(
    'install',
    {'sha256': release.sha, 'version': release.version},
  );

  Future<UpdateRelease?> check(String installed) async {
    final response = await _get(_latest, metadata: true);
    final bytes = <int>[];
    await for (final chunk in response.timeout(const Duration(seconds: 20))) {
      if (bytes.length + chunk.length > 1024 * 1024) {
        throw const FormatException(
          'A resposta de atualização é grande demais.',
        );
      }
      bytes.addAll(chunk);
    }
    return UpdateRelease.fromGitHub(jsonDecode(utf8.decode(bytes)), installed);
  }

  Future<File> download(
    UpdateRelease release,
    void Function(double) progress,
  ) async {
    final base = await getTemporaryDirectory();
    final directory = await Directory(p.join(base.path, 'rumo-updates'))
        .create(recursive: true);
    final apk = File(p.join(directory.path, 'update.apk'));
    if (await apk.exists() && await _matches(apk, release)) {
      progress(1);
      return apk;
    }
    final stage = await directory.createTemp('download-');
    final work = File(p.join(stage.path, 'update.part'));
    try {
      final response = await _get(release.download);
      if (response.contentLength >= 0 &&
          response.contentLength != release.bytes) {
        throw const FormatException(
          'O tamanho do APK recebido é diferente do publicado.',
        );
      }
      await saveVerified(
        response.timeout(const Duration(seconds: 30)),
        work,
        release,
        progress,
      );
      return await work.rename(apk.path);
    } finally {
      await stage.delete(recursive: true);
    }
  }

  /// The APK remains temporary until its exact length and SHA-256 match.
  static Future<void> saveVerified(
    Stream<List<int>> stream,
    File temporary,
    UpdateRelease release,
    void Function(double) progress,
  ) async {
    var count = 0;
    final output = await temporary.open(mode: FileMode.write);
    try {
      await for (final chunk in stream) {
        count += chunk.length;
        if (count > release.bytes) {
          throw const FormatException('O APK ultrapassou o tamanho publicado.');
        }
        await output.writeFrom(chunk);
        progress(count / release.bytes);
      }
    } finally {
      await output.close();
    }
    if (!await _matches(temporary, release)) {
      throw const FormatException(
        'O download está incompleto ou o SHA-256 do APK não confere.',
      );
    }
  }

  static Future<bool> _matches(File file, UpdateRelease release) async =>
      await file.length() == release.bytes &&
      (await sha256.bind(file.openRead()).first).toString() == release.sha;

  Future<HttpClientResponse> _get(Uri uri, {bool metadata = false}) async {
    for (var redirects = 0; redirects <= 5; redirects++) {
      if (uri.scheme != 'https' ||
          uri.port != 443 ||
          uri.userInfo.isNotEmpty ||
          !_trustedHosts.contains(uri.host)) {
        throw const FormatException(
          'O endereço de atualização não pertence ao GitHub.',
        );
      }
      final request = await _client
          .getUrl(uri)
          .timeout(const Duration(seconds: 15));
      request.followRedirects = false;
      request.headers.set(
        HttpHeaders.userAgentHeader,
        'Rumo-Financeiro-Android',
      );
      request.headers.set(
        HttpHeaders.acceptHeader,
        metadata ? 'application/vnd.github+json' : 'application/octet-stream',
      );
      final response = await request.close().timeout(
        const Duration(seconds: 20),
      );
      if (response.statusCode == 200) return response;
      final location = response.headers.value(HttpHeaders.locationHeader);
      if (response.statusCode >= 300 &&
          response.statusCode < 400 &&
          location != null) {
        await response.drain<void>().timeout(const Duration(seconds: 10));
        uri = uri.resolve(location);
        continue;
      }
      throw HttpException('GitHub retornou HTTP ${response.statusCode}.');
    }
    throw const FormatException(
      'O download retornou redirecionamentos demais.',
    );
  }

  void close() => _client.close(force: true);
}
