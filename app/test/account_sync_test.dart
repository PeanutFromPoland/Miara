import 'dart:convert';
import 'dart:io';

import 'package:app/api/api_client.dart';
import 'package:app/data/account_controller.dart';
import 'package:app/data/account_models.dart';
import 'package:app/data/account_repository.dart';
import 'package:app/data/account_store.dart';
import 'package:app/data/recipe_catalog.dart';
import 'package:app/label/label_reading.dart';
import 'package:app/label/label_scanner.dart';
import 'package:app/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  sqfliteFfiInit();
  late Directory directory;
  late AccountStore store;
  final day = '2026-11-30';
  final sample = Nutrition({Nutrient.kcal: 120, Nutrient.fat: 0});

  setUp(() async {
    directory = await Directory.systemTemp.createTemp('miara-client-test-');
    store = _open(directory);
  });

  tearDown(() async {
    await store.close();
    await directory.delete(recursive: true);
  });

  test(
    'outbox survives restart and uses receipt after lost response',
    () async {
      final api = _SyncApi();
      addTearDown(api.close);
      var repository = AccountRepository(api, store);
      final body = _diary('meal', day, sample);
      final op = _create(ResourceKind.diary, body);
      await store.enqueue('A', op);
      api.loseResponse = true;

      await expectLater(
        repository.synchronize('A', () {}),
        throwsA(isA<ApiException>()),
      );
      expect((await store.load('A')).pending.single.id, op.id);
      expect((await store.load('B')).diaryFor(day), isEmpty);
      await store.close();
      store = _open(directory);
      repository = AccountRepository(api, store);
      expect(
        (await store.load('A')).diaryFor(day).single.nutrition[Nutrient.kcal],
        120,
      );
      await repository.synchronize('A', () {});

      final restored = await store.load('A');
      expect(restored.pending, isEmpty);
      expect(
        restored.records.where((record) => record.kind == ResourceKind.diary),
        hasLength(1),
      );
      expect(api.attempted, [op.id]);
      expect(restored.diaryFor(day).single.nutrition[Nutrient.fat], 0);
    },
  );

  test('plan conflict blocks a dependent diary insert and sends an independent meal', () async {
    final api = _SyncApi();
    addTearDown(api.close);
    final repository = AccountRepository(api, store);
    final plan = _create(ResourceKind.plan, {
      'id': 'plan',
      'date': day,
      'recipe_version_id': 'recipe',
      'servings': 2,
    });
    final dependent = _create(
      ResourceKind.diary,
      _diary('dependent', day, sample),
      dependency: 'plan',
    );
    final independent = _create(
      ResourceKind.diary,
      _diary('manual', day, sample),
    );
    api.reject = plan.id;
    for (final op in [plan, dependent, independent]) {
      await store.enqueue('A', op);
    }
    await repository.synchronize('A', () {});
    final local = await store.load('A');
    expect(api.attempted, [plan.id, independent.id]);
    expect(local.pending.map((op) => op.id), [plan.id, dependent.id]);
    expect(local.pending.first.conflict, isNotNull);
    expect(
      local.diaryFor(day).map((meal) => meal.id),
      unorderedEquals(['manual', 'dependent']),
    );
  });

  test('checkpoint and tombstone reject a late, older version', () async {
    final body = _diary('meal', day, sample);
    await store.applySync(
      'A',
      records: [CachedRecord(ResourceKind.diary, 'meal', 1, body)],
      cursor: 'start',
      snapshot: true,
    );
    await store.applySync(
      'A',
      records: [const CachedRecord(ResourceKind.diary, 'meal', 2, null)],
      cursor: 'deleted',
      snapshot: false,
    );
    await store.applySync(
      'A',
      records: [CachedRecord(ResourceKind.diary, 'meal', 1, body)],
      cursor: 'latest',
      snapshot: false,
    );
    final state = await store.load('A');
    expect(state.diaryFor(day), isEmpty);
    expect(state.records.single.version, 2);
    expect(state.cursor, 'latest');
  });

  test(
    'failed reconciliation does not publish conflicts over unconfirmed writes',
    () async {
      final api = _SyncApi();
      addTearDown(api.close);
      final repository = AccountRepository(api, store);
      final applied = _create(
        ResourceKind.diary,
        _diary('accepted', day, sample),
      );
      final rejected = _create(
        ResourceKind.diary,
        _diary('rejected', day, sample),
      );
      await store.enqueue('A', applied);
      await store.enqueue('A', rejected);
      api.reject = rejected.id;
      api.successfulPullsBeforeFailure = 1;
      await expectLater(
        repository.synchronize('A', () {}),
        throwsA(isA<ApiException>()),
      );
      final interrupted = await store.load('A');
      expect(interrupted.pending.map((op) => op.id), [applied.id, rejected.id]);
      expect(interrupted.pending.every((op) => op.conflict == null), isTrue);

      await repository.synchronize('A', () {});
      final reconciled = await store.load('A');
      expect(reconciled.pending.single.id, rejected.id);
      expect(reconciled.pending.single.conflict, isNotNull);
      expect(api.attempted.where((id) => id == applied.id), hasLength(1));
    },
  );

  test('failed cache update rolls back the outbox insertion', () async {
    await store.load('A');
    final db = await databaseFactoryFfi.openDatabase(store.path!);
    await db.execute('''
      CREATE TRIGGER reject_title BEFORE INSERT ON recipe_title
      BEGIN SELECT RAISE(ABORT, 'simulated write failure'); END
    ''');
    final op = _create(ResourceKind.plan, {
      'id': 'plan',
      'date': day,
      'recipe_version_id': 'recipe',
      'servings': 1,
    });
    await expectLater(
      store.enqueue('A', op, recipeId: 'recipe', recipeTitle: 'Owsianka'),
      throwsA(isA<DatabaseException>()),
    );
    final local = await store.load('A');
    expect(local.pending, isEmpty);
    expect(local.planFor(day), isEmpty);
    expect(local.recipeTitles, isEmpty);
  });

  test(
    'database upgrade preserves outbox and scopes cached recipes per account',
    () async {
      final op = _create(ResourceKind.diary, _diary('meal', day, sample));
      await store.enqueue('A', op);
      await store.close();
      final db = await databaseFactoryFfi.openDatabase(store.path!);
      await db.execute('DROP TABLE catalog_cache');
      await db.setVersion(1);
      await db.close();

      final api = _SyncApi();
      addTearDown(api.close);
      final repository = AccountRepository(api, store);
      final savedAt = DateTime.utc(2026, 11, 30);
      await repository.rememberSearch(
        'A',
        SavedRecipeSearch(
          'zupa',
          'Wszystkie',
          [
            RecipeSearchResult.fromJson({
              'recipe_version_id': 'recipe',
              'title': 'Zupa',
            }),
          ],
          [],
          savedAt,
        ),
      );
      await store.saveCatalogItem('A', 'recipe:recipe', {
        'recipe': {
          'ingredients': [
            {'name': 'Por'},
          ],
        },
        'estimate': {'estimate_per_serving': sample.snapshot()},
      });
      await store.close();
      expect((await store.load('A')).pending.single.id, op.id);
      expect(
        (await repository.recentSearch('A'))!.results.single.title,
        'Zupa',
      );
      expect(await repository.recentSearch('B'), isNull);
      api.offline = true;
      final detail = await repository.recipeDetails('A', 'recipe', () {});
      expect(detail.fromDevice, isTrue);
      expect(detail.nutrition[Nutrient.kcal], 120);
      await expectLater(
        repository.recipeDetails('B', 'recipe', () {}),
        throwsA(isA<ApiException>()),
      );
      await store.clear('A');
      expect(await repository.recentSearch('A'), isNull);
    },
  );

  test(
    'offline restore preserves account data and revocation hides it',
    () async {
      final api = _SyncApi();
      addTearDown(api.close);
      final sessions = _Sessions();
      const account = AccountIdentity(
        id: 'A',
        email: 'a@example.test',
        timeZone: 'Europe/Warsaw',
      );
      final scope = jsonEncode([api.serverOrigin, account.id]);
      await sessions.save(
        api.serverOrigin,
        StoredSession(account, _credentials),
      );
      api.offline = true;
      final controller = AccountController(
        AccountRepository(api, store),
        sessions,
        now: () => DateTime.utc(2026, 11, 29, 23, 25),
      );
      addTearDown(controller.dispose);
      await controller.start();
      await controller.synchronize();
      expect(controller.selectedDay, day);
      expect(controller.offline, isTrue);
      expect(
        await controller.saveDiary(day: day, name: 'Zupa', nutrition: sample),
        isTrue,
      );
      await controller.synchronize();
      expect(controller.cache.diaryFor(day).single.name, 'Zupa');
      api.setSession(null);
      expect(controller.revoked, isTrue);
      expect(controller.activeSession, isFalse);
      expect(controller.cache.pending, isEmpty);
      expect((await store.load(scope)).pending, hasLength(1));
      expect(
        (await store.load(jsonEncode([api.serverOrigin, 'B']))).pending,
        isEmpty,
      );
    },
  );

  test(
    'label draft survives restart per account and ends with the diary entry',
    () async {
      final api = _SyncApi();
      addTearDown(api.close);
      final sessions = _Sessions();
      const account = AccountIdentity(
        id: 'A',
        email: 'a@example.test',
        timeZone: 'Europe/Warsaw',
      );
      final scope = jsonEncode([api.serverOrigin, account.id]);
      await sessions.save(
        api.serverOrigin,
        StoredSession(account, _credentials),
      );
      api.offline = true;
      Future<AccountController> open() async {
        final controller = AccountController(
          AccountRepository(api, store),
          sessions,
          now: () => DateTime.utc(2026, 11, 30, 12),
        );
        await controller.start();
        return controller;
      }

      var controller = await open();
      await controller.saveLabelDraft({'name': 'Jogurt', 'kcal': '61'});
      controller.dispose();
      await store.close();
      store = _open(directory);
      api.setSession(_credentials);
      controller = await open();
      addTearDown(controller.dispose);
      expect(await controller.labelDraft(), {'name': 'Jogurt', 'kcal': '61'});
      expect(
        await store.catalogItem(
          jsonEncode([api.serverOrigin, 'B']),
          'label_draft',
        ),
        isNull,
      );

      expect(
        await controller.saveDiary(
          day: day,
          name: 'Jogurt',
          quantity: 125,
          unit: 'g',
          nutrition: Nutrition({Nutrient.kcal: 76.25}),
          origin: 'label',
          finishLabelDraft: true,
        ),
        isTrue,
      );
      expect(await controller.labelDraft(), isNull);
      final pending = (await store.load(scope)).pending.single;
      expect(pending.body['origin'], 'label');
      expect(pending.body.keys, isNot(contains('image')));

      await controller.saveLabelDraft({'name': 'Serek'});
      api.setSession(null);
      expect(await controller.labelDraft(), isNull);
      expect(await store.catalogItem(scope, 'label_draft'), {'name': 'Serek'});
    },
  );

  testWidgets('label scan fills a draft that is confirmed into the diary', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(412, 915);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    final api = _SyncApi()..offline = true;
    final sessions = _Sessions();
    const account = AccountIdentity(
      id: 'A',
      email: 'a@example.test',
      timeZone: 'Europe/Warsaw',
    );
    final scope = jsonEncode([api.serverOrigin, account.id]);
    await sessions.save(api.serverOrigin, StoredSession(account, _credentials));
    final scanner = _FakeScanner([
      const LabelScan(LabelScanStatus.denied),
      LabelScan(LabelScanStatus.recognized, [
        for (final line
            in 'w 100 g\nEnergia 418 kJ / 100 kcal\nTłuszcz 3 g\nBiałko 10 g'
                .split('\n'))
          OcrLine(line),
      ]),
    ]);
    await tester.pumpWidget(
      MiaraApp(
        accountRepository: AccountRepository(api, store),
        sessionStore: sessions,
        labelScanner: scanner,
      ),
    );
    Future<void> settle() async {
      for (var i = 0; i < 5; i++) {
        await tester.runAsync(
          () => Future.delayed(const Duration(milliseconds: 50)),
        );
        await tester.pump();
      }
    }

    await settle();
    await tester.tap(find.text('Dziennik').last);
    await settle();
    await tester.tap(find.text('Skanuj etykietę'));
    await settle();

    await tester.tap(find.text('Zrób zdjęcie'));
    await settle();
    expect(find.textContaining('Brak dostępu do aparatu'), findsOneWidget);

    await tester.tap(find.text('Wybierz z telefonu'));
    await settle();
    expect(scanner.sources, [LabelSource.camera, LabelSource.gallery]);
    expect(find.textContaining('Sprawdź odczyt'), findsOneWidget);
    expect(
      tester
          .widget<TextFormField>(find.byKey(const ValueKey('label-kcal')))
          .controller!
          .text,
      '100',
    );
    expect(
      tester
          .widget<TextFormField>(
            find.byKey(const ValueKey('label-carbohydrate_g')),
          )
          .controller!
          .text,
      isEmpty,
    );
    Future<void> type(String key, String text) async {
      final field = find.byKey(ValueKey('label-$key'));
      await tester.ensureVisible(field);
      await tester.enterText(field, text);
    }

    await type('name', 'Serek');
    await tester.ensureVisible(find.text('Część opakowania'));
    await tester.tap(find.text('Część opakowania'));
    await tester.pump();
    await type('package_amount', '250');
    await type('portion', '1/2');
    await tester.pump();
    expect(find.text('Do dziennika: 125 g'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 500));
    await settle();
    expect(
      (await tester.runAsync(
        () => store.catalogItem(scope, 'label_draft'),
      ))!['name'],
      'Serek',
    );

    final confirm = find.text('Zatwierdź i zapisz w dzienniku');
    await tester.ensureVisible(confirm);
    await tester.tap(confirm);
    await settle();
    await tester.pump(const Duration(seconds: 1));
    await settle();
    expect(find.text('Serek'), findsOneWidget);
    final local = (await tester.runAsync(() => store.load(scope)))!;
    final entry = local.pending.single.body;
    expect(entry['origin'], 'label');
    expect(entry['quantity'], 125);
    expect(entry['unit'], 'g');
    expect((entry['nutrition_snapshot'] as Map)['kcal'], 125);
    expect((entry['nutrition_snapshot'] as Map)['carbohydrate_g'], isNull);
    expect(
      await tester.runAsync(() => store.catalogItem(scope, 'label_draft')),
      isNull,
    );
    await tester.pumpWidget(const SizedBox());
    await settle();
    api.close();
    await tester.runAsync(store.close);
  });

  test('per-nutrient totals preserve known zero and signal missing values', () {
    expect(
      NutritionTotal.forDay([sample, const Nutrition()], Nutrient.fat).value,
      0,
    );
    expect(
      NutritionTotal.forDay([
        sample,
        const Nutrition(),
      ], Nutrient.fat).missingCount,
      1,
    );
    expect(NutritionTotal.forDay([sample], Nutrient.protein).value, isNull);
  });

  final address = Platform.environment['MIARA_TEST_API'];
  test(
    'Flutter transport against local API and PostgreSQL',
    () async {
      final api = ApiClient(baseUrl: address!);
      final peer = ApiClient(baseUrl: address);
      addTearDown(api.close);
      addTearDown(peer.close);
      final email = 'client-${newOperationId()}@example.test';
      const password = 'Local-test-2026!';
      final controller = AccountController(
        AccountRepository(api, store),
        _Sessions(),
      );
      addTearDown(controller.dispose);
      await controller.signIn(email: email, password: password, register: true);
      expect(controller.activeSession, isTrue, reason: controller.sessionError);
      final day = controller.today;
      await controller.synchronize();
      expect(await controller.saveProfile(1840, ['sojowy']), isTrue);
      await controller.synchronize();
      expect(controller.syncError, isNull);
      expect(controller.cache.pending, isEmpty);
      expect(controller.cache.targetFor(day), 1840);
      final recipe = Platform.environment['MIARA_TEST_RECIPE'];
      if (recipe != null) {
        final detail = await controller.recipeDetails(recipe);
        expect(detail.nutrition[Nutrient.kcal], 200);
        expect(
          await controller.addPlan(
            recipeId: recipe,
            title: 'Owsianka testowa',
            perServing: detail.nutrition,
            day: day,
            servings: 2,
          ),
          isTrue,
        );
        await controller.synchronize();
        final planned = controller.cache.planFor(day).single;
        expect(planned.nutrition[Nutrient.kcal], 400);
        expect(controller.cache.detectableExclusions(recipe), ['sojowy']);
        expect(await controller.logPlan(planned, day, 0.5), isTrue);
        await controller.synchronize();
        expect(await controller.deletePlan(planned), isTrue);
        await controller.synchronize();
        expect(controller.cache.planFor(day), isEmpty);
        final eaten = controller.cache.diaryFor(day).single;
        expect(eaten.planEntryId, planned.id);
        expect(eaten.nutrition[Nutrient.kcal], 100);
        expect(await controller.deleteDiary(eaten), isTrue);
        await controller.synchronize();
      }
      expect(
        await controller.saveDiary(day: day, name: 'Zupa', nutrition: sample),
        isTrue,
      );
      await controller.synchronize();
      final meal = controller.cache.diaryFor(day).single;
      await peer.login(email: email, password: password);
      await peer.writeAccountResource(
        method: 'PATCH',
        path: '/v1/diary/entries/${meal.id}',
        operationId: newOperationId(),
        body: {'version': meal.version, 'name': 'Wersja z drugiego klienta'},
      );
      expect(
        await controller.saveDiary(
          meal: meal,
          day: day,
          name: 'Wersja lokalna',
          nutrition: sample,
        ),
        isTrue,
      );
      await controller.synchronize();
      final conflict = controller.cache.pending.single;
      expect(conflict.conflict, isNotNull);
      expect(
        controller.conflictDetails(conflict)?.remote?.data?['name'],
        'Wersja z drugiego klienta',
      );
      final staleDialog = controller.conflictDetails(conflict)!;
      await peer.writeAccountResource(
        method: 'PATCH',
        path: '/v1/diary/entries/${meal.id}',
        operationId: newOperationId(),
        body: {
          'version': staleDialog.remote!.version,
          'name': 'Kolejna wersja drugiego klienta',
        },
      );
      await controller.synchronize();
      expect(
        await controller.resolveConflict(staleDialog, keepLocal: true),
        isFalse,
      );
      expect(
        await controller.resolveConflict(
          controller.conflictDetails(conflict)!,
          keepLocal: true,
        ),
        isTrue,
      );
      await controller.synchronize();
      expect(controller.cache.pending, isEmpty);
      final edited = controller.cache.diaryFor(day).single;
      expect(edited.name, 'Wersja lokalna');
      await peer.writeAccountResource(
        method: 'DELETE',
        path: '/v1/diary/entries/${meal.id}',
        operationId: newOperationId(),
        body: const {},
        deleteVersion: edited.version,
      );
      controller.setForeground(false);
      expect(
        await controller.saveDiary(
          meal: edited,
          day: day,
          name: 'Pierwsza edycja offline',
          nutrition: sample,
        ),
        isTrue,
      );
      final optimistic = controller.cache.diaryFor(day).single;
      expect(
        await controller.saveDiary(
          meal: optimistic,
          day: day,
          name: 'Ostatnia edycja offline',
          nutrition: sample,
          quantity: 1.5,
          unit: 'porcja',
        ),
        isTrue,
      );
      controller.setForeground(true);
      await controller.synchronize();
      final deletion = controller.conflictDetails(
        controller.cache.pending.first,
      )!;
      expect(deletion.remote?.data, isNull);
      expect(deletion.latest.preview?['name'], 'Ostatnia edycja offline');
      expect(deletion.keep, LocalConflictResolution.copy);
      expect(
        await controller.resolveConflict(deletion, keepLocal: true),
        isTrue,
      );
      await controller.synchronize();
      expect(controller.cache.pending, isEmpty);
      final copy = controller.cache.diaryFor(day).single;
      expect(copy.id, isNot(edited.id));
      expect(copy.name, 'Ostatnia edycja offline');
      expect(copy.quantity, 1.5);
      expect(copy.nutrition[Nutrient.fat], 0);
      final formerProfile = controller.cache.profile!;
      await peer.writeAccountResource(
        method: 'DELETE',
        path: '/v1/profile',
        operationId: newOperationId(),
        body: const {},
        deleteVersion: formerProfile.version,
        expectedProfileId: formerProfile.id,
      );
      final nextProfileId = newOperationId();
      await peer.writeAccountResource(
        method: 'POST',
        path: '/v1/profile',
        operationId: newOperationId(),
        body: {
          'id': nextProfileId,
          'daily_kcal_target': 2500,
          'protein_g_target': 115,
        },
      );
      expect(await controller.saveProfile(1700, []), isTrue);
      await controller.synchronize();
      final profileConflict = controller.conflictDetails(
        controller.cache.pending.single,
      )!;
      expect(profileConflict.remote?.id, nextProfileId);
      expect(profileConflict.keep, LocalConflictResolution.applyToProfile);
      expect((await peer.getProfile())['daily_kcal_target'], 2500);
      await expectLater(
        peer.writeAccountResource(
          method: 'DELETE',
          path: '/v1/profile',
          operationId: newOperationId(),
          body: const {},
          deleteVersion: 1,
          expectedProfileId: formerProfile.id,
        ),
        throwsA(
          isA<ApiException>().having(
            (error) => error.code,
            'code',
            'VERSION_CONFLICT',
          ),
        ),
      );
      expect(
        await controller.resolveConflict(profileConflict, keepLocal: true),
        isTrue,
      );
      await controller.synchronize();
      final appliedProfile = controller.cache.profile!;
      expect(appliedProfile.id, nextProfileId);
      final savedProfile = await peer.getProfile();
      expect(savedProfile['daily_kcal_target'], 1700);
      expect(savedProfile['protein_g_target'], 115);
      controller.setForeground(false);
      expect(await controller.saveProfile(1800, ['soja']), isTrue);
      await peer.writeAccountResource(
        method: 'DELETE',
        path: '/v1/profile',
        operationId: newOperationId(),
        body: const {},
        deleteVersion: appliedProfile.version,
        expectedProfileId: appliedProfile.id,
      );
      controller.setForeground(true);
      await controller.synchronize();
      final missingProfile = controller.conflictDetails(
        controller.cache.pending.single,
      )!;
      expect(missingProfile.keep, LocalConflictResolution.copy);
      expect(
        await controller.resolveConflict(missingProfile, keepLocal: true),
        isTrue,
      );
      await controller.synchronize();
      expect(controller.cache.pending, isEmpty);
      expect(controller.cache.profile!.id, isNot(nextProfileId));
      final copiedProfile = await peer.getProfile();
      expect(copiedProfile['daily_kcal_target'], 1800);
      expect(copiedProfile['protein_g_target'], 115);
      await controller.signOut(discardPending: false);
      expect(controller.activeSession, isFalse);
    },
    skip: address == null
        ? 'Ustaw MIARA_TEST_API na adres testowego API lokalnego.'
        : false,
  );

  for (final keepPlan in [true, false]) {
    final recipe = Platform.environment['MIARA_TEST_RECIPE'];
    test(
      keepPlan
          ? 'deleted plan copy links queued meals'
          : 'accepting plan deletion keeps queued meals',
      () async {
        final api = ApiClient(baseUrl: address!);
        final peer = ApiClient(baseUrl: address);
        addTearDown(api.close);
        addTearDown(peer.close);
        final email = 'plan-conflict-${newOperationId()}@example.test';
        const password = 'Local-test-2026!';
        final controller = AccountController(
          AccountRepository(api, store),
          _Sessions(),
        );
        addTearDown(controller.dispose);
        await controller.signIn(
          email: email,
          password: password,
          register: true,
        );
        await controller.synchronize();
        final detail = await controller.recipeDetails(recipe!);
        expect(
          await controller.addPlan(
            recipeId: recipe,
            title: 'Owsianka testowa',
            perServing: detail.nutrition,
            day: day,
            servings: 2,
          ),
          isTrue,
        );
        await controller.synchronize();
        final original = controller.cache.planFor(day).single;

        controller.setForeground(false);
        expect(await controller.logPlan(original, day, .5), isTrue);
        expect(await controller.editPlan(original, day, 3), isTrue);
        final projected = controller.cache.planFor(day).single;
        expect(await controller.logPlan(projected, day, 1.5), isTrue);
        final laterMeal = controller.cache.diaryFor(day).last;
        expect(
          await controller.saveDiary(
            meal: laterMeal,
            day: day,
            name: 'Zjedzone później',
            nutrition: laterMeal.nutrition,
            unit: laterMeal.unit,
            quantity: laterMeal.quantity,
          ),
          isTrue,
        );
        final rowsBefore = controller.cache.pending.toList();
        await peer.login(email: email, password: password);
        await peer.writeAccountResource(
          method: 'DELETE',
          path: '/v1/plan/entries/${original.id}',
          operationId: newOperationId(),
          body: const {},
          deleteVersion: original.version,
        );
        controller.setForeground(true);
        await controller.synchronize();

        final pendingPlan = controller.cache.pending.singleWhere(
          (op) => op.kind == ResourceKind.plan,
        );
        final conflict = controller.conflictDetails(pendingPlan)!;
        expect(conflict.keep, LocalConflictResolution.copy);
        expect(conflict.dependentDiaryCount, 2);
        expect(conflict.remote?.data, isNull);
        expect(
          controller.cache.pending
              .singleWhere(
                (op) =>
                    op.kind == ResourceKind.diary &&
                    op.action == MutationKind.update,
              )
              .conflict,
          isNull,
        );
        controller.setForeground(false);
        expect(
          await controller.resolveConflict(conflict, keepLocal: keepPlan),
          isTrue,
        );
        final revised = controller.cache.pending;
        expect(
          revised.where(
            (op) =>
                op.kind == ResourceKind.diary &&
                op.action == MutationKind.create,
          ),
          hasLength(2),
        );
        expect(
          revised
              .where(
                (op) =>
                    op.kind == ResourceKind.diary &&
                    op.action == MutationKind.update,
              )
              .single
              .id,
          rowsBefore.last.id,
        );
        final oldCreates = rowsBefore.where(
          (op) =>
              op.kind == ResourceKind.diary && op.action == MutationKind.create,
        );
        expect(
          revised.any((op) => oldCreates.any((old) => old.id == op.id)),
          isFalse,
        );
        controller.setForeground(true);
        await controller.synchronize();
        expect(controller.cache.pending, isEmpty);

        final plans = controller.cache.planFor(day);
        if (keepPlan) {
          expect(plans.single.id, isNot(original.id));
          expect(plans.single.servings, 3);
        } else {
          expect(plans, isEmpty);
        }
        final meals = controller.cache.diaryFor(day);
        expect(meals, hasLength(2));
        expect(meals.map((meal) => meal.planEntryId).toSet(), {
          keepPlan ? plans.single.id : null,
        });
        expect(meals.map((meal) => meal.origin).toSet(), {
          keepPlan ? 'plan' : 'manual',
        });
        expect(
          meals.map((meal) => meal.nutrition[Nutrient.kcal]),
          unorderedEquals([100, 300]),
        );
        expect(
          meals.map((meal) => meal.name),
          unorderedEquals(['Owsianka testowa', 'Zjedzone później']),
        );

        if (!keepPlan) {
          expect(
            await controller.addPlan(
              recipeId: recipe,
              title: 'Owsianka testowa',
              perServing: detail.nutrition,
              day: day,
              servings: 1,
            ),
            isTrue,
          );
          await controller.synchronize();
          final missingParent = controller.cache.planFor(day).single;
          controller.setForeground(false);
          expect(await controller.logPlan(missingParent, day, 0.25), isTrue);
          await peer.writeAccountResource(
            method: 'DELETE',
            path: '/v1/plan/entries/${missingParent.id}',
            operationId: newOperationId(),
            body: const {},
            deleteVersion: missingParent.version,
          );
          controller.setForeground(true);
          await controller.synchronize();
          final pendingLog = controller.cache.pending.single;
          final logConflict = controller.conflictDetails(pendingLog)!;
          expect(logConflict.keep, LocalConflictResolution.copy);
          expect(
            await controller.resolveConflict(logConflict, keepLocal: true),
            isTrue,
          );
          await controller.synchronize();
          expect(controller.cache.pending, isEmpty);
          final quarter = controller.cache
              .diaryFor(day)
              .singleWhere((meal) => meal.quantity == 0.25);
          expect(quarter.planEntryId, isNull);
          expect(quarter.origin, 'manual');
          expect(quarter.nutrition[Nutrient.kcal], 50);
        }
      },
      skip: address == null || recipe == null
          ? 'Ustaw lokalne API i ID syntetycznego przepisu.'
          : false,
    );
  }
}

AccountStore _open(Directory directory) => AccountStore(
  factory: databaseFactoryFfi,
  path: '${directory.path}/test.db',
);

Json _diary(String id, String day, Nutrition nutrition) => {
  'id': id,
  'date': day,
  'origin': 'manual',
  'name': id,
  'nutrition_snapshot': nutrition.snapshot(),
};

PendingMutation _create(ResourceKind kind, Json body, {String? dependency}) =>
    PendingMutation(
      id: newOperationId(),
      kind: kind,
      resourceId: body['id'] as String,
      action: MutationKind.create,
      body: body,
      preview: {...body, 'version': 1},
      planDependency: dependency,
    );

final _credentials = ApiSession(
  accessToken: 'access',
  refreshToken: 'refresh',
  sessionId: 'session',
  accessExpiresAt: DateTime.utc(2100),
);

class _Sessions implements SessionStore {
  StoredSession? session;
  @override
  Future<StoredSession?> read(String origin) async => session;
  @override
  Future<void> save(String origin, StoredSession value) async =>
      session = value;
  @override
  Future<void> clear(String origin) async => session = null;
}

class _SyncApi extends ApiClient {
  _SyncApi() : super(baseUrl: 'http://127.0.0.1:18006');

  final attempted = <String>[];
  final receipts = <String, Json>{};
  final changes = <Json>[];
  bool offline = false;
  bool loseResponse = false;
  String? reject;
  int? successfulPullsBeforeFailure;

  static const _network = ApiException(
    statusCode: 0,
    code: 'NETWORK_UNAVAILABLE',
    message: 'Offline',
  );

  @override
  Future<Json> getRecipe(String id) async => throw _network;

  @override
  Future<Json> getRecipeEstimate(String id) async => throw _network;

  @override
  Future<Json> getSyncChanges({String? cursor}) async {
    if (offline) throw _network;
    if (successfulPullsBeforeFailure case final remaining?) {
      if (remaining == 0) {
        successfulPullsBeforeFailure = null;
        throw _network;
      }
      successfulPullsBeforeFailure = remaining - 1;
    }
    return {
      'mode': cursor == null ? 'snapshot' : 'delta',
      'items': changes.skip(int.parse(cursor ?? '0')).toList(),
      'sync_cursor': changes.length.toString(),
    };
  }

  @override
  Future<Json> getOperationReceipt(String operationId) async =>
      receipts[operationId] ??
      (throw const ApiException(
        statusCode: 404,
        code: 'NOT_FOUND',
        message: 'Missing',
      ));

  @override
  Future<void> writeAccountResource({
    required String method,
    required String path,
    required String operationId,
    required Json body,
    int? deleteVersion,
    String? expectedProfileId,
  }) async {
    attempted.add(operationId);
    if (operationId == reject) {
      throw const ApiException(
        statusCode: 409,
        code: 'VERSION_CONFLICT',
        message: 'Zmieniono na serwerze',
      );
    }
    final id = body['id'];
    final kind = path.contains('diary') ? 'diary_entry' : 'plan_entry';
    receipts[operationId] = {
      'operation_id': operationId,
      'resource_id': id,
      'resource_type': kind,
    };
    changes.add({
      'resource_id': id,
      'resource_type': kind,
      'version': 1,
      'action': 'create',
      'resource': {...body, 'version': 1},
    });
    if (loseResponse) {
      loseResponse = false;
      throw _network;
    }
  }
}

class _FakeScanner implements LabelScanner {
  _FakeScanner(this.results);
  final List<LabelScan> results;
  final sources = <LabelSource>[];

  @override
  Future<LabelScan> scan(LabelSource source) async {
    sources.add(source);
    return results.removeAt(0);
  }
}
