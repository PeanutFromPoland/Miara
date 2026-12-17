import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../api/api_client.dart';
import 'account_models.dart';
import 'account_repository.dart';
import 'recipe_catalog.dart';

class AccountController extends ChangeNotifier {
  AccountController(this.repository, this.sessions, {DateTime Function()? now})
    : _now = now ?? DateTime.now {
    selectedDay = localDay(_now());
    repository.api.addSessionListener(_sessionChanged);
  }

  final AccountRepository repository;
  final SessionStore sessions;
  final DateTime Function() _now;
  ApiClient get api => repository.api;

  AccountIdentity? identity;
  CachedAccount cache = const CachedAccount();
  late String selectedDay;
  String get today => identity?.dayAt(_now()) ?? localDay(_now());
  bool restoring = false;
  bool authenticating = false;
  bool saving = false;
  bool offline = false;
  bool revoked = false;
  String? syncError;
  String? sessionError;
  String? sessionErrorCode;
  String? sessionNotice;
  bool get syncing => _sync != null;
  bool get activeSession => identity != null && api.session != null;
  bool get canResolveConflicts =>
      activeSession &&
      !syncing &&
      !saving &&
      !authenticating &&
      syncError == null &&
      cache.cursor != null;

  Future<SavedRecipeSearch?> recentSearch() async {
    final scope = _scope;
    return activeSession && scope != null
        ? repository.recentSearch(scope)
        : null;
  }

  Future<void> rememberSearch(SavedRecipeSearch result) async {
    final scope = _scope;
    if (activeSession && !authenticating && scope != null) {
      await repository.rememberSearch(scope, result);
    }
  }

  Future<RecipeDetails> recipeDetails(String id) async {
    final scope = _scope;
    final epoch = _epoch;
    void requireSession() {
      if (_disposed || !activeSession || authenticating || _epoch != epoch) {
        throw const _SyncInterrupted();
      }
    }

    requireSession();
    return repository.recipeDetails(scope!, id, requireSession);
  }

  bool _disposed = false;
  bool _foreground = true;
  int _epoch = 0;
  Timer? _timer;
  Future<void>? _sync;
  Future<void> _credentials = Future.value();
  bool _syncAgain = false;

  String? get _scope =>
      identity == null ? null : jsonEncode([api.serverOrigin, identity!.id]);

  Future<void> start() async {
    if (!api.isConfigured || restoring || activeSession) return;
    restoring = true;
    _changed();
    try {
      final saved = await sessions.read(api.sessionStorageKey);
      if (_disposed || saved == null) return;
      final local = await repository.store.load(
        jsonEncode([api.serverOrigin, saved.account.id]),
      );
      if (_disposed) return;
      api.setSession(saved.credentials);
      _setAccount(saved.account, local);
    } catch (_) {
      sessionError = 'Nie udało się odczytać zapisanej sesji lub danych konta.';
    } finally {
      restoring = false;
      _changed();
      unawaited(synchronize());
    }
  }

  Future<void> signIn({
    required String email,
    required String password,
    bool register = false,
    String? existingPassword,
  }) => _authenticate(() async {
    if (api.firebase != null) {
      if (register) {
        sessionNotice = await api.registerFirebase(email, password);
        return null;
      }
      return AccountIdentity.fromJson(
        await api.signInFirebasePassword(
          email,
          password,
          existingPassword: existingPassword,
        ),
      );
    }
    if (register) {
      await api.register(email: email, password: password);
    } else {
      await api.login(email: email, password: password);
    }
    return repository.currentIdentity();
  });

  Future<void> signInGoogle(
    Future<String?> Function() getCredential, {
    bool link = false,
    String? existingPassword,
  }) => _authenticate(() async {
    final credential = await getCredential();
    if (credential == null) return null;
    return AccountIdentity.fromJson(
      await api.signInFirebaseGoogle(
        credential,
        link: link,
        existingPassword: existingPassword,
      ),
    );
  });

  Future<void> resendVerification(String email, String password) =>
      _authenticate(() async {
        await api.resendFirebaseVerification(email, password);
        sessionNotice = 'Wysłano ponownie link weryfikacyjny.';
        return null;
      });

  Future<void> resetPassword(String email) => _authenticate(() async {
    await api.resetFirebasePassword(email);
    sessionNotice = 'Jeśli istnieje konto z tym adresem, otrzymasz link do ustawienia nowego hasła.';
    return null;
  });

  Future<void> _authenticate(Future<AccountIdentity?> Function() action) async {
    if (restoring || authenticating || activeSession) return;
    authenticating = true;
    sessionError = null;
    sessionErrorCode = null;
    sessionNotice = null;
    _changed();
    try {
      final account = await action();
      if (_disposed || account == null) return;
      final local = await repository.store.load(
        jsonEncode([api.serverOrigin, account.id]),
      );
      if (_disposed || api.session == null) return;
      _setAccount(account, local);
      await _persist(account, api.session);
    } catch (error) {
      if (identity == null) api.setSession(null);
      sessionErrorCode = error is ApiException ? error.code : null;
      sessionError = error is ApiException
          ? error.message
          : 'Nie udało się otworzyć danych konta.';
    } finally {
      authenticating = false;
      _changed();
      unawaited(synchronize());
    }
  }

  void _setAccount(AccountIdentity account, CachedAccount local) {
    _epoch++;
    identity = account;
    selectedDay = today;
    cache = local;
    revoked = false;
    offline = false;
    syncError = null;
    _updateTimer();
  }

  void _sessionChanged(ApiSession? session) {
    final account = identity;
    if (_disposed || account == null) return;
    if (session == null && !authenticating) {
      revoked = true;
      _hideAccount();
    }
    unawaited(_persist(account, session));
  }

  Future<void> _persist(AccountIdentity account, ApiSession? session) {
    final origin = api.sessionStorageKey;
    _credentials = _credentials.then((_) async {
      try {
        if (session == null) {
          await sessions.clear(origin);
        } else {
          await sessions.save(origin, StoredSession(account, session));
        }
        sessionError = null;
      } catch (_) {
        sessionError = 'Nie udało się zaktualizować zapisanej sesji.';
      }
      _changed();
    });
    return _credentials;
  }

  Future<void> signOut({required bool discardPending}) async {
    if (!activeSession || authenticating || saving) return;
    if (!discardPending && cache.pending.isNotEmpty) return;
    final scope = _scope!;
    final account = identity!;
    authenticating = true;
    _epoch++;
    _changed();
    try {
      await _sync;
      await api.logout();
      _hideAccount();
      await repository.store.clear(scope);
      await _credentials;
    } catch (error) {
      if (api.session == null) {
        _hideAccount();
        await _persist(account, null);
      }
      sessionError = error is ApiException
          ? error.message
          : 'Nie udało się zakończyć wylogowania.';
    } finally {
      authenticating = false;
      _changed();
    }
  }

  void _hideAccount() {
    _epoch++;
    identity = null;
    cache = const CachedAccount();
    selectedDay = today;
    offline = false;
    syncError = null;
    _updateTimer();
    _changed();
  }

  void setForeground(bool foreground) {
    _foreground = foreground;
    _updateTimer();
    if (foreground) unawaited(synchronize());
  }

  void _updateTimer() {
    _timer?.cancel();
    _timer = _foreground && activeSession && !_disposed
        ? Timer.periodic(const Duration(seconds: 20), (_) => synchronize())
        : null;
  }

  void selectDay(String day) {
    if (day == selectedDay) return;
    selectedDay = day;
    _changed();
    unawaited(synchronize(again: true));
  }

  Future<void> synchronize({bool again = false}) async {
    if (!_canSync || saving) return;
    if (_sync case final ongoing?) {
      _syncAgain |= again;
      return ongoing;
    }
    final scope = _scope!;
    final epoch = _epoch;
    final job = _synchronize(scope, epoch);
    _sync = job;
    _changed();
    try {
      await job;
    } finally {
      _sync = null;
      _changed();
      final repeat = _syncAgain;
      _syncAgain = false;
      if (repeat) unawaited(synchronize());
    }
  }

  bool get _canSync =>
      !_disposed && _foreground && activeSession && !authenticating;

  Future<void> _synchronize(String scope, int epoch) async {
    void requireSession() {
      if (!_canSync || epoch != _epoch) throw const _SyncInterrupted();
    }

    try {
      await repository.synchronize(scope, requireSession);
      requireSession();
      final local = await repository.store.load(scope);
      await repository.fillPlanTitles(
        scope,
        local,
        selectedDay,
        requireSession,
      );
      requireSession();
      offline = false;
      syncError = null;
    } on _SyncInterrupted {
      // The account or foreground state changed during the request.
    } catch (error) {
      if (epoch == _epoch) {
        offline = error is ApiException && isConnectionError(error);
        syncError = error is ApiException
            ? error.message
            : 'Nie udało się zsynchronizować danych.';
      }
    } finally {
      if (!_disposed && epoch == _epoch && activeSession) {
        try {
          await _reload(scope, epoch);
        } catch (_) {
          syncError = 'Nie udało się odczytać danych lokalnych.';
        }
      }
    }
  }

  Future<void> _reload(String scope, int epoch) async {
    final local = await repository.store.load(scope);
    if (_disposed || epoch != _epoch) return;
    cache = local;
    _changed();
  }

  Future<bool> saveProfile(int target, List<String> allergens) {
    final current = cache.profile;
    final profiles = cache.projected(ResourceKind.profile);
    final id = current?.id ?? newOperationId();
    final fields = <String, dynamic>{
      'daily_kcal_target': target,
      'allergens': allergens,
    };
    return _queue(
      kind: ResourceKind.profile,
      id: id,
      version: current?.version,
      body: {
        ...fields,
        if (current?.target != target) 'goal_effective_from': today,
      },
      preview: {if (profiles.isNotEmpty) ...profiles.last, ...fields},
    );
  }

  Future<bool> deleteProfile(ProfileData profile) => _queue(
    kind: ResourceKind.profile,
    id: profile.id,
    version: profile.version,
    body: {'goal_effective_from': today},
    preview: null,
    action: MutationKind.delete,
  );

  Future<bool> addPlan({
    required String recipeId,
    required String title,
    required Nutrition perServing,
    required String day,
    required num servings,
  }) {
    final data = {
      'date': day,
      'recipe_version_id': recipeId,
      'servings': servings,
    };
    return _queue(
      kind: ResourceKind.plan,
      id: newOperationId(),
      body: data,
      preview: {
        ...data,
        'estimate_snapshot': {'estimate_per_serving': perServing.snapshot()},
      },
      recipeId: recipeId,
      recipeTitle: title,
    );
  }

  Future<bool> editPlan(PlannedMeal meal, String day, num servings) {
    final changes = {'date': day, 'servings': servings};
    return _queue(
      kind: ResourceKind.plan,
      id: meal.id,
      version: meal.version,
      body: changes,
      preview: {
        ...changes,
        'recipe_version_id': meal.recipeId,
        'estimate_snapshot': {
          'estimate_per_serving': meal.perServing.snapshot(),
        },
      },
    );
  }

  Future<bool> deletePlan(PlannedMeal meal) => _queue(
    kind: ResourceKind.plan,
    id: meal.id,
    version: meal.version,
    body: const {},
    preview: null,
    action: MutationKind.delete,
  );

  Future<bool> logPlan(PlannedMeal meal, String day, num servings) {
    final body = {
      'date': day,
      'origin': 'plan',
      'plan_entry_id': meal.id,
      'name': cache.recipeTitles[meal.recipeId],
      'quantity': servings,
      'unit': 'porcja',
      'nutrition_snapshot': meal.perServing.times(servings).snapshot(),
    };
    return _queue(
      kind: ResourceKind.diary,
      id: newOperationId(),
      body: body,
      preview: {...body, 'recipe_version_id': meal.recipeId},
      dependency: meal.id,
    );
  }

  /// Klucz lokalnego szkicu odczytu etykiety (ADR-025): tylko pola i korekty,
  /// bez zdjęcia, przypisany do konta i usuwany przy wylogowaniu.
  static const labelDraftKey = 'label_draft';

  Future<Map<String, String>?> labelDraft() async {
    final scope = _scope;
    if (!activeSession || scope == null) return null;
    final draft = await repository.store.catalogItem(scope, labelDraftKey);
    return draft?.map((key, value) => MapEntry(key, '$value'));
  }

  Future<void> saveLabelDraft(Map<String, String> fields) async {
    final scope = _scope;
    if (!activeSession || scope == null) return;
    await repository.store.saveCatalogItem(scope, labelDraftKey, fields);
  }

  Future<void> discardLabelDraft() async {
    final scope = _scope;
    if (scope == null) return;
    await repository.store.deleteCatalogItem(scope, labelDraftKey);
  }

  Future<bool> saveDiary({
    DiaryMeal? meal,
    required String day,
    required String name,
    required Nutrition nutrition,
    num? quantity,
    String? unit,
    String origin = 'manual',
    bool finishLabelDraft = false,
  }) {
    final body = {
      'date': day,
      'name': name,
      'quantity': quantity,
      'unit': unit,
      'nutrition_snapshot': nutrition.snapshot(),
      if (meal == null) 'origin': origin,
    };
    return _queue(
      kind: ResourceKind.diary,
      id: meal?.id ?? newOperationId(),
      version: meal?.version,
      body: body,
      preview: {
        ...body,
        'origin': meal?.origin ?? origin,
        'plan_entry_id': meal?.planEntryId,
        'recipe_version_id': meal?.recipeId,
      },
      finishCatalogItem: finishLabelDraft ? labelDraftKey : null,
    );
  }

  Future<bool> deleteDiary(DiaryMeal meal) => _queue(
    kind: ResourceKind.diary,
    id: meal.id,
    version: meal.version,
    body: const {},
    preview: null,
    action: MutationKind.delete,
  );

  Future<bool> _queue({
    required ResourceKind kind,
    required String id,
    int? version,
    required Json body,
    required Json? preview,
    MutationKind? action,
    String? dependency,
    String? recipeId,
    String? recipeTitle,
    String? finishCatalogItem,
  }) {
    final mutation = PendingMutation(
      id: newOperationId(),
      kind: kind,
      resourceId: id,
      action:
          action ??
          (version == null ? MutationKind.create : MutationKind.update),
      baseVersion: version,
      planDependency: dependency,
      body: {
        ...body,
        if (version == null) 'id': id,
        if (version != null && action != MutationKind.delete)
          'version': version,
      },
      preview: preview == null
          ? null
          : {...preview, 'id': id, 'version': (version ?? 0) + 1},
    );
    return _save(
      (scope) => repository.store.enqueue(
        scope,
        mutation,
        recipeId: recipeId,
        recipeTitle: recipeTitle,
        finishCatalogItem: finishCatalogItem,
      ),
    );
  }

  CachedRecord? _serverVersion(PendingMutation mutation) {
    for (final record in cache.records) {
      if (mutation.kind == ResourceKind.profile &&
          record.kind == ResourceKind.profile &&
          record.data != null) {
        return record;
      }
      if (record.kind == mutation.kind && record.id == mutation.resourceId) {
        if (mutation.kind != ResourceKind.profile) return record;
      }
    }
    return null;
  }

  AccountConflict? conflictDetails(PendingMutation mutation) {
    final related = cache.pending.where(
      (item) =>
          item.kind == mutation.kind && item.resourceId == mutation.resourceId,
    );
    if (related.isEmpty ||
        related.first.id != mutation.id ||
        related.first.conflict == null) {
      return null;
    }
    final remote = _serverVersion(mutation);
    final latest = related.last;
    LocalConflictResolution? keep;
    if (remote?.data != null &&
        remote?.id == mutation.resourceId &&
        mutation.action != MutationKind.create) {
      keep = LocalConflictResolution.replay;
    } else if (mutation.kind == ResourceKind.profile &&
        latest.preview != null) {
      keep = remote?.data == null
          ? LocalConflictResolution.copy
          : LocalConflictResolution.applyToProfile;
    } else if (remote?.data == null &&
        latest.preview != null &&
        (mutation.kind == ResourceKind.plan ||
            mutation.kind == ResourceKind.diary)) {
      final detachedDiary =
          mutation.planDependency != null &&
          !cache
              .projected(ResourceKind.plan)
              .any((record) => record['id'] == mutation.planDependency);
      if (mutation.action != MutationKind.create || detachedDiary) {
        keep = LocalConflictResolution.copy;
      }
    }
    return AccountConflict(
      pending: related.first,
      latest: latest,
      remote: remote,
      keep: keep,
      dependentDiaryCount:
          mutation.kind != ResourceKind.plan || remote?.data != null
          ? 0
          : cache.pending
                .where(
                  (op) =>
                      op.kind == ResourceKind.diary &&
                      op.action == MutationKind.create &&
                      op.planDependency == mutation.resourceId,
                )
                .length,
    );
  }

  Future<bool> resolveConflict(
    AccountConflict shown, {
    required bool keepLocal,
  }) async {
    final current = conflictDetails(shown.pending);
    if (!canResolveConflicts || current == null || !current.matches(shown)) {
      return false;
    }
    final mutation = current.pending;
    if (keepLocal && current.keep == LocalConflictResolution.replay) {
      return _save(
        (scope) => repository.store.rebase(
          scope,
          mutation,
          current.remote!.version,
          newOperationId,
        ),
      );
    }
    PendingMutation? replacement;
    if (keepLocal) {
      if (current.keep == null) return false;
      final preview = current.latest.preview!;
      final applyToProfile =
          current.keep == LocalConflictResolution.applyToProfile;
      final id = applyToProfile ? current.remote!.id : newOperationId();
      final version = applyToProfile ? current.remote!.version : null;
      final body = switch (mutation.kind) {
        ResourceKind.profile => _profileResolutionBody(
          preview,
          id,
          current.remote,
        ),
        ResourceKind.plan => {
          for (final key in ['date', 'recipe_version_id', 'servings'])
            key: preview[key],
          'id': id,
        },
        ResourceKind.diary => standaloneDiaryBody(
          preview,
          id,
          cache.recipeTitles[preview['recipe_version_id']],
        ),
        ResourceKind.goal => throw StateError(
          'Cele są zapisywane przez profil.',
        ),
      };
      replacement = PendingMutation(
        id: newOperationId(),
        kind: mutation.kind,
        resourceId: id,
        action: applyToProfile ? MutationKind.update : MutationKind.create,
        body: body,
        baseVersion: version,
        preview: {
          if (applyToProfile) ...current.remote!.data!,
          if (mutation.kind == ResourceKind.plan) ...preview,
          ...body,
          'id': id,
          'version': (version ?? 0) + 1,
        },
      );
    }
    return _save(
      (scope) => repository.store.replaceConflictingChanges(
        scope,
        mutation,
        replacement: replacement,
        updateDependentDiaries: current.dependentDiaryCount > 0,
        recipeTitles: cache.recipeTitles,
        operationId: newOperationId,
      ),
    );
  }

  Json _profileResolutionBody(Json preview, String id, CachedRecord? remote) {
    final active = remote?.data;
    const profileFields = [
      'daily_kcal_target',
      'allergens',
      'protein_g_target',
      'carbohydrate_g_target',
      'fat_g_target',
      'meals_per_day',
      'preferences',
      'excluded_products',
    ];
    return {
      for (final key in active == null ? profileFields : profileFields.take(2))
        if (preview.containsKey(key)) key: preview[key],
      if (active == null) 'id': id else 'version': remote!.version,
      if (active?['daily_kcal_target'] != preview['daily_kcal_target'])
        'goal_effective_from': today,
    };
  }

  Future<bool> _save(Future<void> Function(String scope) write) async {
    if (!activeSession || saving || authenticating) return false;
    final scope = _scope!;
    final epoch = _epoch;
    saving = true;
    _changed();
    try {
      await write(scope);
      await _reload(scope, epoch);
      return epoch == _epoch;
    } catch (_) {
      syncError = 'Nie udało się zapisać danych na urządzeniu.';
      return false;
    } finally {
      saving = false;
      _changed();
      if (epoch == _epoch) unawaited(synchronize(again: true));
    }
  }

  void _changed() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _timer?.cancel();
    api.removeSessionListener(_sessionChanged);
    super.dispose();
  }
}

class _SyncInterrupted implements Exception {
  const _SyncInterrupted();
}
