import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../api/api_client.dart';
import 'account_models.dart';
import 'account_store.dart';
import 'recipe_catalog.dart';

class StoredSession {
  const StoredSession(this.account, this.credentials);
  final AccountIdentity account;
  final ApiSession credentials;
}

abstract interface class SessionStore {
  Future<StoredSession?> read(String origin);
  Future<void> save(String origin, StoredSession session);
  Future<void> clear(String origin);
}

class SecureSessionStore implements SessionStore {
  const SecureSessionStore([this._storage = const FlutterSecureStorage()]);
  final FlutterSecureStorage _storage;

  String _key(String origin) =>
      'miara.session.${base64Url.encode(utf8.encode(origin))}';

  @override
  Future<StoredSession?> read(String origin) async {
    final content = await _storage.read(key: _key(origin));
    if (content == null) return null;
    final json = jsonDecode(content) as Json;
    return StoredSession(
      AccountIdentity.fromJson(json['account'] as Json),
      ApiSession.fromJson(json['session'] as Json),
    );
  }

  @override
  Future<void> save(String origin, StoredSession session) => _storage.write(
    key: _key(origin),
    value: jsonEncode({
      'account': session.account.toJson(),
      'session': session.credentials.toJson(),
    }),
  );

  @override
  Future<void> clear(String origin) => _storage.delete(key: _key(origin));
}

class AccountRepository {
  const AccountRepository(this.api, this.store);
  final ApiClient api;
  final AccountStore store;

  Future<AccountIdentity> currentIdentity() async =>
      AccountIdentity.fromJson(await api.getMe());

  Future<void> rememberSearch(String scope, SavedRecipeSearch result) =>
      store.saveCatalogItem(scope, 'latest-search', result.toJson());

  Future<SavedRecipeSearch?> recentSearch(String scope) async {
    final saved = await store.catalogItem(scope, 'latest-search');
    return saved == null ? null : SavedRecipeSearch.fromJson(saved);
  }

  Future<RecipeDetails> recipeDetails(
    String scope,
    String id,
    void Function() requireSession,
  ) async {
    final key = 'recipe:$id';
    try {
      final responses = await Future.wait([
        api.getRecipe(id),
        api.getRecipeEstimate(id),
      ]);
      requireSession();
      final details = RecipeDetails.fromJson(responses.first, responses.last);
      await store.saveCatalogItem(scope, key, {
        'recipe': responses.first,
        'estimate': responses.last,
      });
      requireSession();
      await store.saveRecipeMetadata(
        scope,
        id,
        responses.first['title'] as String?,
        RecipeDetails.ingredientNames(responses.first),
      );
      return details;
    } on ApiException catch (error) {
      if (!isConnectionError(error)) rethrow;
      requireSession();
      final cached = await store.catalogItem(scope, key);
      if (cached == null) rethrow;
      return RecipeDetails.fromJson(
        cached['recipe'] as Json,
        cached['estimate'] as Json,
        fromDevice: true,
      );
    }
  }

  Future<void> synchronize(String scope, void Function() requireSession) async {
    final previous = await store.load(scope);
    await _pull(scope, previous.cursor, const {}, requireSession);
    final cache = await store.load(scope);
    final confirmed = <String>{};
    final conflicts = <String, String>{};
    final blocked = <(ResourceKind, String?)>{};
    for (final op in cache.pending) {
      final resource = (op.kind, op.resourceId);
      requireSession();
      try {
        final applied = await _alreadyApplied(op);
        requireSession();
        if (!applied) {
          if (op.conflict != null) {
            blocked.add(resource);
            continue;
          }
          if (blocked.contains(resource) ||
              blocked.contains((ResourceKind.plan, op.planDependency))) {
            blocked.add(resource);
            continue;
          }
          await _send(op);
        }
        requireSession();
        confirmed.add(op.id);
      } on ApiException catch (error) {
        if (!const {400, 404, 409, 422}.contains(error.statusCode)) rethrow;
        requireSession();
        conflicts[op.id] = error.message;
        blocked.add(resource);
      }
    }
    if (confirmed.isNotEmpty || conflicts.isNotEmpty) {
      await _pull(
        scope,
        cache.cursor,
        confirmed,
        requireSession,
        conflicts: conflicts,
      );
    }
  }

  Future<void> _pull(
    String scope,
    String? cursor,
    Set<String> confirmed,
    void Function() requireSession, {
    Map<String, String> conflicts = const {},
  }) async {
    final requestedCursor = cursor;
    final seen = <String>{};
    final records = <CachedRecord>[];
    try {
      while (true) {
        requireSession();
        if (cursor != null && !seen.add(cursor)) {
          throw const FormatException(
            'Serwer powtórzył kursor synchronizacji.',
          );
        }
        final page = await api.getSyncChanges(cursor: cursor);
        requireSession();
        final expected = requestedCursor == null ? 'snapshot' : 'delta';
        if (page['mode'] != expected) {
          throw const FormatException('Nieprawidłowy tryb synchronizacji.');
        }
        for (final item in page['items'] as List) {
          records.add(
            CachedRecord.fromChange(Map<String, dynamic>.from(item as Map)),
          );
        }
        cursor = page['next_cursor'] as String?;
        if (cursor == null) {
          final checkpoint = page['sync_cursor'] as String?;
          if (checkpoint == null || checkpoint.isEmpty) {
            throw const FormatException(
              'Ostatnia strona nie zawiera kursora synchronizacji.',
            );
          }
          await store.applySync(
            scope,
            records: records,
            cursor: checkpoint,
            snapshot: requestedCursor == null,
            confirmed: confirmed,
            conflicts: conflicts,
          );
          return;
        }
      }
    } on ApiException catch (error) {
      if (requestedCursor != null && error.code == 'SYNC_CURSOR_EXPIRED') {
        return _pull(
          scope,
          null,
          confirmed,
          requireSession,
          conflicts: conflicts,
        );
      }
      rethrow;
    }
  }

  Future<bool> _alreadyApplied(PendingMutation op) async {
    try {
      final receipt = await api.getOperationReceipt(op.id);
      if (receipt['operation_id'] != op.id ||
          (receipt['resource_id'] != null &&
              receipt['resource_id'] != op.resourceId) ||
          (receipt['resource_type'] != null &&
              receipt['resource_type'] != op.kind.wireName)) {
        throw const FormatException('Potwierdzenie dotyczy innego zapisu.');
      }
      return true;
    } on ApiException catch (error) {
      if (error.statusCode == 404) return false;
      rethrow;
    }
  }

  Future<void> _send(PendingMutation op) {
    final collection = switch (op.kind) {
      ResourceKind.profile => '/v1/profile',
      ResourceKind.plan => '/v1/plan/entries',
      ResourceKind.diary => '/v1/diary/entries',
      ResourceKind.goal => throw StateError('Cele są zapisywane przez profil.'),
    };
    final method = switch (op.action) {
      MutationKind.create => 'POST',
      MutationKind.update => 'PATCH',
      MutationKind.delete => 'DELETE',
    };
    final path =
        op.action == MutationKind.create || op.kind == ResourceKind.profile
        ? collection
        : '$collection/${Uri.encodeComponent(op.resourceId)}';
    return api.writeAccountResource(
      method: method,
      path: path,
      operationId: op.id,
      body: op.body,
      deleteVersion: op.action == MutationKind.delete ? op.baseVersion : null,
      expectedProfileId:
          op.kind == ResourceKind.profile && op.action != MutationKind.create
          ? op.resourceId
          : null,
    );
  }

  Future<void> fillPlanTitles(
    String scope,
    CachedAccount cache,
    String day,
    void Function() requireSession,
  ) async {
    final missing = cache.planFor(day).map((meal) => meal.recipeId).toSet()
      ..removeAll(cache.recipeIngredients.keys);
    for (final id in missing) {
      requireSession();
      try {
        final recipe = await api.getRecipe(id);
        requireSession();
        await store.saveRecipeMetadata(
          scope,
          id,
          recipe['title'] as String?,
          RecipeDetails.ingredientNames(recipe),
        );
      } on ApiException catch (error) {
        if (error.statusCode != 404) rethrow;
      }
    }
  }
}

bool isConnectionError(ApiException error) =>
    error.statusCode >= 500 ||
    const {
      'NETWORK_UNAVAILABLE',
      'REQUEST_TIMEOUT',
      'HTTP_TRANSPORT_ERROR',
    }.contains(error.code);
