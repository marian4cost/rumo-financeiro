import 'package:flutter/services.dart';

class LocalDocuments {
  static const _channel = MethodChannel('rumo/documents');

  static Future<({String name, Uint8List bytes})?> open() async {
    final result = await _channel.invokeMapMethod<String, dynamic>('open');
    if (result == null) return null;
    return (
      name: result['name'] as String,
      bytes: result['bytes'] as Uint8List,
    );
  }

  static Future<bool> save(String name, String mime, Uint8List bytes) async =>
      await _channel.invokeMethod<bool>('save', {
        'name': name,
        'mime': mime,
        'bytes': bytes,
      }) ??
      false;
}
