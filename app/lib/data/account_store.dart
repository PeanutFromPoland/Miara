import 'dart:convert';

import 'package:sqflite/sqflite.dart';

import 'account_models.dart';

class AccountStore {
  AccountStore({DatabaseFactory? factory, this.path})
    : _factoryOverride = factory;

  final DatabaseFactory? _factoryOverride;
  final String? path;
  Future<Database>? _database;

  Future<Database> _open() => _database ??= _openDatabase();

  Future<Database> _openDatabase() async {
    final factory = _factoryOverride ?? databaseFactory;
    final location =
        path ?? '${await factory.getDatabasesPath()}/miara-account.db';
    return factory.openDatabase(
      location,
      options: OpenDatabaseOptions(
        version: 2,
        onCreate: (db, _) async {
          for (final sql in [..._schema, ..._recipeSchema]) {
            await db.execute(sql);
          }
        },
        onUpgrade: (db, oldVersion, _) async {
          if (oldVersion < 2) {
            for (final sql in _recipeSchema) {
              await db.execute(sql);
            }
          }
        },
      ),
    );
  }

  Future<CachedAccount> load(String scope) async {
    final db = await _open();
    return db.transaction((tx) async {
      final records = await tx.query(
        'account_resource',
        where: 'scope = ?',
        whereArgs: [scope],
      );
      final pending = await tx.query(
        'account_outbox',
        where: 'scope = ?',
        whereArgs: [scope],
        orderBy: 'position',
      );
      final titles = await tx.query(
        'recipe_title',
        where: 'scope = ?',
        whereArgs: [scope],
      );
      final ingredientRows = await tx.query(
        'catalog_cache',
        where: 'scope = ? AND key LIKE ?',
        whereArgs: [scope, 'ingredients:%'],
      );
      final checkpoints = await tx.query(
        'account_checkpoint',
        where: 'scope = ?',
        whereArgs: [scope],
      );
      final checkpoint = checkpoints.isEmpty ? null : checkpoints.single;
      return CachedAccount(
        records: records.map(_record).toList(),
        pending: pending.map(_mutation).toList(),
        recipeTitles: {
          for (final row in titles) row['id'] as String: row['title'] as String,
        },
        recipeIngredients: {
          for (final row in ingredientRows)
            (row['key'] as String).substring('ingredients:'.length):
                (_json(row['payload'])!['names'] as List).cast<String>(),
        },
        cursor: checkpoint?['cursor'] as String?,
        syncedAt: DateTime.tryParse(checkpoint?['synced_at'] as String? ?? ''),
      );
    });
  }

  Future<void> enqueue(
    String scope,
    PendingMutation mutation, {
    String? recipeId,
    String? recipeTitle,
    String? finishCatalogItem,
  }) async {
    final db = await _open();
    await db.transaction((tx) async {
      await tx.insert('account_outbox', _outboxValues(scope, mutation));
      // Zatwierdzenie wpisu i zakończenie szkicu w jednej transakcji (ADR-025).
      if (finishCatalogItem != null) {
        await tx.delete(
          'catalog_cache',
          where: 'scope = ? AND key = ?',
          whereArgs: [scope, finishCatalogItem],
        );
      }
      if (recipeId != null && recipeTitle != null) {
        await _title(tx, scope, recipeId, recipeTitle);
      }
    });
  }

  Future<void> applySync(
    String scope, {
    required List<CachedRecord> records,
    required String cursor,
    required bool snapshot,
    Set<String> confirmed = const {},
    Map<String, String> conflicts = const {},
  }) async {
    final db = await _open();
    await db.transaction((tx) async {
      if (snapshot) {
        await tx.delete(
          'account_resource',
          where: 'scope = ?',
          whereArgs: [scope],
        );
      }
      for (final record in records) {
        final values = {
          'version': record.version,
          'payload': record.data == null ? null : jsonEncode(record.data),
        };
        final updated = await tx.update(
          'account_resource',
          values,
          where: 'scope = ? AND kind = ? AND id = ? AND version <= ?',
          whereArgs: [scope, record.kind.wireName, record.id, record.version],
        );
        if (updated == 0) {
          await tx.insert('account_resource', {
            'scope': scope,
            'kind': record.kind.wireName,
            'id': record.id,
            ...values,
          }, conflictAlgorithm: ConflictAlgorithm.ignore);
        }
      }
      for (final id in confirmed) {
        await tx.delete(
          'account_outbox',
          where: 'scope = ? AND operation = ?',
          whereArgs: [scope, id],
        );
      }
      for (final conflict in conflicts.entries) {
        await tx.update(
          'account_outbox',
          {'conflict': conflict.value},
          where: 'scope = ? AND operation = ?',
          whereArgs: [scope, conflict.key],
        );
      }
      await tx.insert('account_checkpoint', {
        'scope': scope,
        'cursor': cursor,
        'synced_at': DateTime.now().toUtc().toIso8601String(),
      }, conflictAlgorithm: ConflictAlgorithm.replace);
    });
  }

  Future<void> replaceConflictingChanges(
    String scope,
    PendingMutation conflict, {
    PendingMutation? replacement,
    required bool updateDependentDiaries,
    required Map<String, String> recipeTitles,
    required String Function() operationId,
  }) async {
    final db = await _open();
    await db.transaction((tx) async {
      final rows = await tx.query(
        'account_outbox',
        where: 'scope = ?',
        whereArgs: [scope],
        orderBy: 'position',
      );
      final pending = rows.map(_mutation).toList();
      final sameResource = pending.where(
        (op) =>
            op.kind == conflict.kind && op.resourceId == conflict.resourceId,
      );
      if (sameResource.isEmpty ||
          sameResource.first.id != conflict.id ||
          sameResource.first.conflict == null) {
        throw StateError(
          'Konflikt czeka na potwierdzenie wcześniejszych operacji.',
        );
      }
      final diaryIds = <String>{
        if (updateDependentDiaries)
          for (final op in pending)
            if (op.kind == ResourceKind.diary &&
                op.action == MutationKind.create &&
                op.planDependency == conflict.resourceId)
              op.resourceId,
      };
      await tx.delete(
        'account_outbox',
        where: 'scope = ? AND kind = ? AND resource_id = ?',
        whereArgs: [scope, conflict.kind.wireName, conflict.resourceId],
      );
      if (replacement != null) {
        await tx.insert('account_outbox', _outboxValues(scope, replacement));
      }
      final planId = replacement?.resourceId;
      for (final op in pending) {
        if (op.kind != ResourceKind.diary ||
            !diaryIds.contains(op.resourceId)) {
          continue;
        }
        final create = op.action == MutationKind.create;
        final preview = op.preview;
        final body = create
            ? planId == null
                  ? standaloneDiaryBody(
                      op.body,
                      op.resourceId,
                      recipeTitles[preview?['recipe_version_id']],
                    )
                  : {...op.body, 'plan_entry_id': planId}
            : op.body;
        final revised = PendingMutation(
          id: create ? operationId() : op.id,
          kind: op.kind,
          resourceId: op.resourceId,
          action: op.action,
          body: body,
          baseVersion: op.baseVersion,
          planDependency: create ? planId : op.planDependency,
          preview: preview == null
              ? null
              : {
                  ...preview,
                  'origin': planId == null ? 'manual' : 'plan',
                  'plan_entry_id': planId,
                  if (planId == null) 'recipe_version_id': null,
                  if (create) 'name': body['name'],
                },
        );
        // Move the entire diary sequence after the replacement plan create.
        await tx.delete(
          'account_outbox',
          where: 'scope = ? AND operation = ?',
          whereArgs: [scope, op.id],
        );
        await tx.insert('account_outbox', _outboxValues(scope, revised));
      }
    });
  }

  Future<void> rebase(
    String scope,
    PendingMutation conflict,
    int currentVersion,
    String Function() operationId,
  ) async {
    final db = await _open();
    await db.transaction((tx) async {
      final rows = await tx.query(
        'account_outbox',
        where: 'scope = ? AND kind = ? AND resource_id = ?',
        whereArgs: [scope, conflict.kind.wireName, conflict.resourceId],
        orderBy: 'position',
      );
      if (rows.isEmpty ||
          rows.first['operation'] != conflict.id ||
          rows.first['conflict'] == null) {
        throw StateError(
          'Konflikt czeka na potwierdzenie wcześniejszych operacji.',
        );
      }
      var version = currentVersion;
      for (final row in rows) {
        final mutation = _mutation(row);
        if (mutation.action == MutationKind.create) {
          throw StateError('Nie można ponowić utworzenia istniejącego wpisu.');
        }
        final preview = mutation.preview;
        await tx.update(
          'account_outbox',
          {
            'operation': operationId(),
            'base_version': version,
            'body': jsonEncode(
              mutation.action == MutationKind.update
                  ? {...mutation.body, 'version': version}
                  : mutation.body,
            ),
            'preview': preview == null
                ? null
                : jsonEncode({...preview, 'version': version + 1}),
            'conflict': null,
          },
          where: 'position = ? AND scope = ?',
          whereArgs: [row['position'], scope],
        );
        version++;
      }
    });
  }

  Future<void> saveRecipeTitle(String scope, String id, String title) async =>
      _title(await _open(), scope, id, title);

  Future<void> saveRecipeMetadata(
    String scope,
    String id,
    String? title,
    List<String> ingredients,
  ) async {
    final db = await _open();
    await db.transaction((tx) async {
      if (title != null && title.isNotEmpty) {
        await _title(tx, scope, id, title);
      }
      await tx.insert('catalog_cache', {
        'scope': scope,
        'key': 'ingredients:$id',
        'payload': jsonEncode({'names': ingredients}),
      }, conflictAlgorithm: ConflictAlgorithm.replace);
    });
  }

  Future<void> saveCatalogItem(String scope, String key, Json value) async {
    await (await _open()).insert('catalog_cache', {
      'scope': scope,
      'key': key,
      'payload': jsonEncode(value),
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<Json?> catalogItem(String scope, String key) async {
    final rows = await (await _open()).query(
      'catalog_cache',
      columns: ['payload'],
      where: 'scope = ? AND key = ?',
      whereArgs: [scope, key],
    );
    return rows.isEmpty ? null : _json(rows.single['payload']);
  }

  Future<void> deleteCatalogItem(String scope, String key) async {
    await (await _open()).delete(
      'catalog_cache',
      where: 'scope = ? AND key = ?',
      whereArgs: [scope, key],
    );
  }

  static Future<void> _title(
    DatabaseExecutor db,
    String scope,
    String id,
    String title,
  ) async {
    await db.insert('recipe_title', {
      'scope': scope,
      'id': id,
      'title': title,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<void> clear(String scope) async {
    final db = await _open();
    await db.transaction((tx) async {
      for (final table in [
        'account_resource',
        'account_outbox',
        'account_checkpoint',
        'recipe_title',
        'catalog_cache',
      ]) {
        await tx.delete(table, where: 'scope = ?', whereArgs: [scope]);
      }
    });
  }

  Future<void> close() async {
    final database = _database;
    _database = null;
    if (database != null) await (await database).close();
  }

  static CachedRecord _record(Map<String, Object?> row) => CachedRecord(
    ResourceKind.fromWire(row['kind'] as String),
    row['id'] as String,
    row['version'] as int,
    _json(row['payload']),
  );

  static PendingMutation _mutation(Map<String, Object?> row) => PendingMutation(
    id: row['operation'] as String,
    kind: ResourceKind.fromWire(row['kind'] as String),
    resourceId: row['resource_id'] as String,
    action: MutationKind.values.byName(row['action'] as String),
    baseVersion: row['base_version'] as int?,
    planDependency: row['dependency'] as String?,
    body: _json(row['body'])!,
    preview: _json(row['preview']),
    conflict: row['conflict'] as String?,
  );

  static Map<String, Object?> _outboxValues(String scope, PendingMutation op) =>
      {
        'scope': scope,
        'operation': op.id,
        'kind': op.kind.wireName,
        'resource_id': op.resourceId,
        'action': op.action.name,
        'base_version': op.baseVersion,
        'dependency': op.planDependency,
        'body': jsonEncode(op.body),
        'preview': op.preview == null ? null : jsonEncode(op.preview),
        'conflict': op.conflict,
      };

  static Json? _json(Object? value) => value == null
      ? null
      : Map<String, dynamic>.from(jsonDecode(value as String) as Map);

  static const _schema = [
    '''CREATE TABLE account_resource (
      scope TEXT NOT NULL, kind TEXT NOT NULL, id TEXT NOT NULL, version INTEGER NOT NULL,
      payload TEXT, PRIMARY KEY(scope, kind, id)
    )''',
    '''CREATE TABLE account_outbox (
      position INTEGER PRIMARY KEY AUTOINCREMENT, scope TEXT NOT NULL, operation TEXT NOT NULL,
      kind TEXT NOT NULL, resource_id TEXT NOT NULL, action TEXT NOT NULL, base_version INTEGER,
      dependency TEXT, body TEXT NOT NULL, preview TEXT, conflict TEXT, UNIQUE(scope, operation)
    )''',
    'CREATE INDEX account_outbox_scope ON account_outbox(scope, position)',
    'CREATE TABLE account_checkpoint (scope TEXT PRIMARY KEY, cursor TEXT NOT NULL, synced_at TEXT NOT NULL)',
    'CREATE TABLE recipe_title (scope TEXT NOT NULL, id TEXT NOT NULL, title TEXT NOT NULL, PRIMARY KEY(scope, id))',
  ];

  static const _recipeSchema = [
    '''CREATE TABLE catalog_cache (
      scope TEXT NOT NULL, key TEXT NOT NULL, payload TEXT NOT NULL, PRIMARY KEY(scope, key)
    )''',
  ];
}
