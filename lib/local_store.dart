import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart';

import 'backup_service.dart';
import 'data.dart';

/// The v1.1 source remains intact. The initialization marker and every migrated
/// row are committed together so a failed or interrupted startup can retry.
class LocalStore {
  LocalStore._(this.database, this._legacy);
  final Database database;
  final File _legacy;
  Future<void> _pending = Future.value();

  static const tables = {
    'transactions': 'budget_transactions',
    'assets': 'assets',
    'operations': 'portfolio_operations',
    'dividends': 'dividends',
    'goals': 'goals',
  };

  static Future<LocalStore> open() async =>
      openAt(await getApplicationSupportDirectory());

  static Future<LocalStore> openAt(
    Directory dir, {
    DatabaseFactory? factory,
  }) async {
    final db = await (factory ?? databaseFactory).openDatabase(
      p.join(dir.path, 'financas.sqlite'),
      options: OpenDatabaseOptions(
        version: 1,
        onCreate: (db, _) async {
          final sql = await rootBundle.loadString(
            'migrations/001_local_ledger.sql',
          );
          for (final statement
              in sql
                  .split(';')
                  .map((s) => s.trim())
                  .where((s) => s.isNotEmpty)) {
            await db.execute(statement);
          }
        },
      ),
    );
    final legacy = File(p.join(dir.path, 'financas-v1.json'));
    final store = LocalStore._(db, legacy);
    try {
      await db.transaction((tx) async {
        if ((await tx.query(
          'ledger_metadata',
          where: 'key = ?',
          whereArgs: ['initialized'],
        )).isNotEmpty) {
          return;
        }
        final data = await legacy.exists()
            ? BackupService.validateLedger(
                jsonDecode(await legacy.readAsString()),
                legacy: true,
              )
            : Ledger.empty();
        await store._write(tx, data.data);
      });
      return store;
    } catch (_) {
      await db.close();
      rethrow;
    }
  }

  Future<Ledger> load() async {
    await _pending;
    return database.transaction((tx) async {
      final data = <String, dynamic>{
        for (final row in await tx.query(
          'ledger_metadata',
          where: 'key != ?',
          whereArgs: ['initialized'],
        ))
          row['key'] as String: jsonDecode(row['value'] as String),
      };
      for (final entry in tables.entries) {
        data[entry.key] = [
          for (final row in await tx.query(entry.value, orderBy: 'ordinal'))
            jsonDecode(row['payload'] as String),
        ];
      }
      return Ledger(data);
    });
  }

  Future<void> save(Ledger ledger) {
    final data = jsonDecode(jsonEncode(ledger.data)) as RowData;
    final next = _pending.then(
      (_) => database.transaction((tx) => _write(tx, data)),
    );
    _pending = next.then<void>((_) {}, onError: (Object _) {});
    return next;
  }

  Future<void> _write(Transaction tx, RowData data) async {
    final batch = tx.batch();
    batch.delete('ledger_metadata');
    batch.insert('ledger_metadata', {'key': 'initialized', 'value': 'true'});
    for (final entry in data.entries.where(
      (entry) => !tables.containsKey(entry.key),
    )) {
      batch.insert('ledger_metadata', {
        'key': entry.key,
        'value': jsonEncode(entry.value),
      });
    }
    for (final entry in tables.entries) {
      batch.delete(entry.value);
      final rows = data[entry.key] as List? ?? [];
      for (var index = 0; index < rows.length; index++) {
        batch.insert(entry.value, {
          'ordinal': index,
          'payload': jsonEncode(rows[index]),
        });
      }
    }
    await batch.commit(noResult: true);
  }

  Future<void> reset() {
    final next = _pending.then((_) async {
      // The old JSON file must not be kept as a second copy after a reset.
      if (await _legacy.exists()) await _legacy.delete();
      await database.execute('PRAGMA secure_delete = ON');
      await database.transaction((tx) => _write(tx, Ledger.empty().data));
    });
    _pending = next.then<void>((_) {}, onError: (Object _) {});
    return next;
  }

  Future<void> close() async {
    await _pending;
    await database.close();
  }
}
