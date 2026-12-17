part of 'main.dart';

class _AccountDay extends StatelessWidget {
  const _AccountDay(this.account, this.tab, this.navigate, {this.labelScanner});

  final AccountController account;
  final int tab;
  final ValueChanged<int> navigate;
  final LabelScanner? labelScanner;

  @override
  Widget build(BuildContext context) {
    final day = account.selectedDay;
    final plan = account.cache.planFor(day);
    final diary = account.cache.diaryFor(day);
    final target = account.cache.targetFor(day);
    final (eyebrow, title) = switch (tab) {
      2 => ('03 / PLAN POSIŁKÓW', 'Plan'),
      3 => ('04 / DZIENNIK', 'Dziennik'),
      _ => ('01 / BILANS DNIA', 'Dziś'),
    };
    return _StaticPage(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _PageTitle(eyebrow: eyebrow, title: title),
          const SizedBox(height: 16),
          if (!account.activeSession) ...[
            _SessionRequired(account, onProfile: () => navigate(4)),
          ] else ...[
            _DaySelector(account),
            _SyncStatus(account),
            if (account.cache.cursor == null && account.cache.pending.isEmpty)
              _EmptyMessage(
                account.syncing ? 'Pobieramy dane konta.' : 'Dane tego konta nie zostały jeszcze zapisane na urządzeniu.',
              )
            else if (tab == 0) ...[
              const _SectionHeading(title: 'Zjedzone'),
              _NutritionSummary(
                diary.map((meal) => meal.nutrition),
                target: target,
              ),
              const _SectionHeading(title: 'W planie'),
              _NutritionSummary(
                plan.map((meal) => meal.nutrition),
                target: target,
              ),
              if (target == null)
                TextButton(
                  onPressed: () => navigate(4),
                  child: const Text('Ustaw cel w profilu'),
                ),
              Wrap(
                spacing: 12,
                children: [
                  OutlinedButton(
                    onPressed: () => navigate(2),
                    child: const Text('Otwórz plan'),
                  ),
                  OutlinedButton(
                    onPressed: () => navigate(3),
                    child: const Text('Otwórz dziennik'),
                  ),
                ],
              ),
            ] else if (tab == 2) ...[
              _NutritionSummary(
                plan.map((meal) => meal.nutrition),
                target: target,
              ),
              const _SectionHeading(title: 'Posiłki'),
              if (plan.isEmpty)
                const _EmptyMessage('Plan tego dnia jest pusty.'),
              for (final meal in plan) _planCard(context, meal),
            ] else ...[
              _NutritionSummary(
                diary.map((meal) => meal.nutrition),
                target: target,
              ),
              const _SectionHeading(title: 'Zapisane posiłki'),
              if (diary.isEmpty)
                const _EmptyMessage('Dziennik tego dnia jest pusty.'),
              for (final meal in diary) _diaryCard(context, meal),
            ],
            if (tab == 2)
              FilledButton(
                onPressed: () => navigate(1),
                child: const Text('Znajdź przepis'),
              ),
            if (tab == 3)
              Wrap(
                spacing: 12,
                runSpacing: 8,
                children: [
                  FilledButton.icon(
                    onPressed: account.saving
                        ? null
                        : () => _openLabelScan(context, account, labelScanner),
                    icon: const Icon(Icons.photo_camera_outlined),
                    label: const Text('Skanuj etykietę'),
                  ),
                  OutlinedButton(
                    onPressed: account.saving
                        ? null
                        : () => _editDiary(context, account),
                    child: const Text('Dodaj wpis ręcznie'),
                  ),
                ],
              ),
          ],
        ],
      ),
    );
  }

  Widget _planCard(BuildContext context, PlannedMeal meal) {
    final title = account.cache.recipeTitles[meal.recipeId] ?? 'Przepis';
    final exclusions = meal.day.compareTo(account.today) >= 0
        ? account.cache.detectableExclusions(meal.recipeId)
        : const <String>[];
    return _AccountMealCard(
      title: title,
      nutrition: meal.nutrition,
      portion: '${_number(meal.servings)} porcji',
      pending: account.cache.pending.any((op) => op.resourceId == meal.id),
      warning: exclusions.isEmpty
          ? null
          : 'Niezgodność z profilem · ${exclusions.join(', ')}',
      actions: [
        TextButton(
          onPressed: account.saving
              ? null
              : () => _editPortions(
                  context,
                  title: 'Zapisz w dzienniku',
                  day: account.selectedDay,
                  servings: meal.servings,
                  perServing: meal.perServing,
                  save: (day, servings) => account.logPlan(meal, day, servings),
                ),
          child: const Text('Zapisz w dzienniku'),
        ),
        TextButton(
          onPressed: account.saving
              ? null
              : () => _editPortions(
                  context,
                  title: 'Edytuj pozycję planu',
                  day: meal.day,
                  servings: meal.servings,
                  perServing: meal.perServing,
                  save: (day, servings) =>
                      account.editPlan(meal, day, servings),
                ),
          child: const Text('Edytuj'),
        ),
        TextButton(
          onPressed: account.saving
              ? null
              : () async {
                  if (await _confirm(context, 'Usunąć z planu?', title)) {
                    await account.deletePlan(meal);
                  }
                },
          child: const Text('Usuń'),
        ),
      ],
    );
  }

  Widget _diaryCard(BuildContext context, DiaryMeal meal) {
    final title =
        meal.name ?? account.cache.recipeTitles[meal.recipeId] ?? 'Posiłek';
    return _AccountMealCard(
      title: title,
      nutrition: meal.nutrition,
      portion: meal.quantity == null
          ? null
          : '${_number(meal.quantity)} ${meal.unit ?? ''}',
      pending: account.cache.pending.any((op) => op.resourceId == meal.id),
      actions: [
        TextButton(
          onPressed: account.saving
              ? null
              : () => _editDiary(context, account, meal: meal),
          child: const Text('Edytuj'),
        ),
        TextButton(
          onPressed: account.saving
              ? null
              : () async {
                  if (await _confirm(context, 'Usunąć z dziennika?', title)) {
                    await account.deleteDiary(meal);
                  }
                },
          child: const Text('Usuń'),
        ),
      ],
    );
  }
}

class _AccountMealCard extends StatelessWidget {
  const _AccountMealCard({
    required this.title,
    required this.nutrition,
    required this.portion,
    required this.pending,
    required this.actions,
    this.warning,
  });

  final String title;
  final Nutrition nutrition;
  final String? portion;
  final bool pending;
  final List<Widget> actions;
  final String? warning;

  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.only(bottom: 12),
    decoration: BoxDecoration(
      color: _paperBright,
      border: Border.all(color: _line),
    ),
    padding: const EdgeInsets.fromLTRB(14, 12, 14, 4),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: const TextStyle(fontFamily: 'Georgia', fontSize: 20),
        ),
        if (portion != null)
          Text(portion!, style: const TextStyle(color: _muted)),
        _NutritionSummary([nutrition], compact: true),
        if (pending) const _Tag('ZAPIS LOKALNY', color: _yellow),
        if (warning != null) _InlineNote(warning!),
        Wrap(children: actions),
      ],
    ),
  );
}

class _NutritionSummary extends StatelessWidget {
  const _NutritionSummary(this.items, {this.target, this.compact = false});

  final Iterable<Nutrition> items;
  final int? target;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Wrap(
        spacing: 20,
        runSpacing: 8,
        children: [
          for (final nutrient in Nutrient.values)
            _value(nutrient, NutritionTotal.forDay(items, nutrient)),
        ],
      ),
    );
  }

  Widget _value(Nutrient nutrient, NutritionTotal total) {
    final goal = nutrient == Nutrient.kcal && target != null
        ? ' / $target'
        : '';
    final value = total.value == null
        ? 'Brak danych'
        : '${_number(total.value)}$goal ${nutrient.unit}';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          nutrient.label,
          style: const TextStyle(color: _muted, fontSize: 12),
        ),
        _MonoText(value, size: compact ? 11 : 16),
        if (total.missingCount > 0 && total.value != null)
          Text(
            'Suma częściowa · brak danych w ${total.missingCount} wpisach',
            style: const TextStyle(color: _muted, fontSize: 11),
          ),
      ],
    );
  }
}

class _DaySelector extends StatelessWidget {
  const _DaySelector(this.account);
  final AccountController account;

  @override
  Widget build(BuildContext context) {
    final day = account.selectedDay;
    return Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        IconButton(
          tooltip: 'Poprzedni dzień',
          onPressed: () => account.selectDay(shiftDay(day, -1)),
          icon: const Icon(Icons.chevron_left),
        ),
        TextButton(
          onPressed: () async {
            final date = await showDatePicker(
              context: context,
              initialDate: DateTime.parse(day),
              firstDate: DateTime(1900),
              lastDate: DateTime(2200),
              helpText: 'Wybierz dzień',
              cancelText: 'Anuluj',
              confirmText: 'Wybierz',
            );
            if (date != null && context.mounted) {
              account.selectDay(localDay(date));
            }
          },
          child: Text(day),
        ),
        IconButton(
          tooltip: 'Następny dzień',
          onPressed: () => account.selectDay(shiftDay(day, 1)),
          icon: const Icon(Icons.chevron_right),
        ),
        if (day != account.today)
          TextButton(
            onPressed: () => account.selectDay(account.today),
            child: const Text('Dziś'),
          ),
      ],
    );
  }
}

class _SessionRequired extends StatelessWidget {
  const _SessionRequired(this.account, {required this.onProfile});
  final AccountController account;
  final VoidCallback onProfile;

  @override
  Widget build(BuildContext context) {
    if (account.restoring) {
      return const _EmptyMessage('Odtwarzamy sesję.');
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _EmptyMessage(
          account.revoked
              ? 'Sesja została odwołana. Zaloguj się ponownie, aby odzyskać dostęp do danych.'
              : 'Zaloguj się w profilu, aby zobaczyć dane konta.',
        ),
        OutlinedButton(
          onPressed: onProfile,
          child: const Text('Przejdź do profilu'),
        ),
      ],
    );
  }
}

class _AccountProfile extends StatefulWidget {
  const _AccountProfile(this.account);
  final AccountController account;

  @override
  State<_AccountProfile> createState() => _AccountProfileState();
}

class _AccountProfileState extends State<_AccountProfile> {
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _existingPassword = TextEditingController();
  final _emailField = GlobalKey<FormFieldState<String>>();
  final _passwordField = GlobalKey<FormFieldState<String>>();
  final _existingPasswordField = GlobalKey<FormFieldState<String>>();
  static Future<void>? _googleInitialization;
  bool _lastGoogle = false;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    _existingPassword.dispose();
    super.dispose();
  }

  bool _checkEmail() => _emailField.currentState?.validate() ?? false;
  bool _checkPassword() => _passwordField.currentState?.validate() ?? false;

  bool get _hasGoogle {
    final firebase = widget.account.api.firebase;
    return firebase != null &&
        firebase.emulator == null &&
        firebase.googleServerClientId.isNotEmpty &&
        defaultTargetPlatform == TargetPlatform.android;
  }

  Future<void> _signIn(bool register, {bool link = false}) async {
    if (!_checkEmail() || !_checkPassword()) return;
    if (link && !(_existingPasswordField.currentState?.validate() ?? false)) {
      return;
    }
    setState(() => _lastGoogle = false);
    await widget.account.signIn(
      email: _email.text.trim(),
      password: _password.text,
      register: register,
      existingPassword: link ? _existingPassword.text : null,
    );
    _clearPasswords();
  }

  Future<void> _signInGoogle({bool link = false}) async {
    setState(() => _lastGoogle = true);
    await widget.account.signInGoogle(
      _googleIdToken,
      link: link,
      existingPassword: link && _existingPassword.text.isNotEmpty
          ? _existingPassword.text
          : null,
    );
    _clearPasswords();
  }

  Future<String?> _googleIdToken() async {
    final google = GoogleSignIn.instance;
    try {
      await (_googleInitialization ??= google.initialize(
        serverClientId: widget.account.api.firebase!.googleServerClientId,
      ));
    } catch (_) {
      _googleInitialization = null;
      throw const ApiException(
        statusCode: 0,
        code: 'GOOGLE_UNAVAILABLE',
        message: 'Sprawdź konfigurację Google dla tej aplikacji.',
      );
    }
    try {
      final result = await google.authenticate();
      final token = result.authentication.idToken;
      if (token != null && token.isNotEmpty) return token;
    } on GoogleSignInException catch (error) {
      if (error.code == GoogleSignInExceptionCode.canceled) return null;
    }
    throw const ApiException(
      statusCode: 0,
      code: 'GOOGLE_UNAVAILABLE',
      message: 'Nie udało się potwierdzić logowania Google.',
    );
  }

  void _clearPasswords() {
    if (mounted && widget.account.activeSession) {
      _password.clear();
      _existingPassword.clear();
    }
  }

  @override
  Widget build(BuildContext context) {
    final account = widget.account;
    final profile = account.cache.profile;
    final firebase = account.api.firebase != null;
    final needsLink = const {
      'ACCOUNT_LINK_REQUIRED',
      'ACCOUNT_PROOF_REQUIRED',
    }.contains(account.sessionErrorCode);
    return _StaticPage(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const _PageTitle(eyebrow: '05 / KONTO', title: 'Profil'),
          const SizedBox(height: 16),
          if (account.sessionError case final message?) _EmptyMessage(message),
          if (account.sessionNotice case final message?) _InlineNote(message),
          if (account.restoring)
            const _EmptyMessage('Odtwarzamy sesję.')
          else if (!account.api.isConfigured)
            const _EmptyMessage(
              'Ustaw adres lokalnego API w konfiguracji aplikacji.',
            )
          else if (!account.activeSession)
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (account.revoked)
                  const _EmptyMessage(
                    'Sesja została odwołana. Zaloguj się ponownie.',
                  ),
                TextFormField(
                  key: _emailField,
                  controller: _email,
                  enabled: !account.authenticating,
                  decoration: const InputDecoration(labelText: 'Adres email'),
                  keyboardType: TextInputType.emailAddress,
                  autocorrect: false,
                  validator: (value) => value == null || !value.contains('@')
                      ? 'Wpisz adres email.'
                      : null,
                ),
                TextFormField(
                  key: _passwordField,
                  controller: _password,
                  enabled: !account.authenticating,
                  decoration: const InputDecoration(labelText: 'Hasło'),
                  obscureText: true,
                  validator: (value) =>
                      value == null || value.isEmpty ? 'Wpisz hasło.' : null,
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 12,
                  children: [
                    FilledButton(
                      onPressed: account.authenticating
                          ? null
                          : () => _signIn(false),
                      child: const Text('Zaloguj się'),
                    ),
                    OutlinedButton(
                      onPressed: account.authenticating
                          ? null
                          : () => _signIn(true),
                      child: const Text('Zarejestruj się'),
                    ),
                    if (_hasGoogle)
                      OutlinedButton(
                        onPressed: account.authenticating
                            ? null
                            : () => _signInGoogle(),
                        child: const Text('Zaloguj się przez Google'),
                      ),
                    if (firebase)
                      TextButton(
                        onPressed: account.authenticating
                            ? null
                            : () {
                                if (_checkEmail()) {
                                  unawaited(
                                    account.resetPassword(_email.text.trim()),
                                  );
                                }
                              },
                        child: const Text('Odzyskaj hasło'),
                      ),
                    if (firebase)
                      TextButton(
                        onPressed: account.authenticating
                            ? null
                            : () {
                                if (_checkEmail() && _checkPassword()) {
                                  unawaited(
                                    account.resendVerification(
                                      _email.text.trim(),
                                      _password.text,
                                    ),
                                  );
                                }
                              },
                        child: const Text('Wyślij link ponownie'),
                      ),
                  ],
                ),
                if (firebase && needsLink) ...[
                  const _SectionHeading(title: 'Połącz dotychczasowe konto'),
                  TextFormField(
                    key: _existingPasswordField,
                    controller: _existingPassword,
                    enabled: !account.authenticating,
                    decoration: InputDecoration(
                      labelText: _lastGoogle
                          ? 'Dotychczasowe hasło Miary (opcjonalne)'
                          : 'Dotychczasowe hasło Miary',
                    ),
                    obscureText: true,
                    validator: (value) => value == null || value.isEmpty
                        ? 'Podaj dotychczasowe hasło Miary.'
                        : null,
                  ),
                  FilledButton(
                    onPressed: account.authenticating
                        ? null
                        : () {
                            if (_lastGoogle) {
                              unawaited(_signInGoogle(link: true));
                            } else {
                              unawaited(_signIn(false, link: true));
                            }
                          },
                    child: const Text('Połącz i zaloguj się'),
                  ),
                ],
                if (account.authenticating) const LinearProgressIndicator(),
              ],
            )
          else ...[
            Text(
              account.identity!.email,
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
            _SyncStatus(account),
            const _SectionHeading(title: 'Cel i wykluczenia'),
            if (profile == null)
              const _EmptyMessage('Brak zapisanego profilu żywieniowego.')
            else ...[
              _MonoText('${profile.target} kcal dziennie', size: 16),
              if (profile.allergens.isNotEmpty)
                Text(profile.allergens.join(', ')),
            ],
            Wrap(
              spacing: 8,
              children: [
                FilledButton(
                  onPressed: account.saving || account.authenticating
                      ? null
                      : () => _editProfile(context, account, profile),
                  child: Text(
                    profile == null ? 'Ustaw profil' : 'Edytuj profil',
                  ),
                ),
                if (profile != null)
                  TextButton(
                    onPressed: account.saving || account.authenticating
                        ? null
                        : () async {
                            if (await _confirm(
                              context,
                              'Usunąć profil żywieniowy?',
                              'Spowoduje to zakończenie obecnego celu żywieniowego.',
                            )) {
                              await account.deleteProfile(profile);
                            }
                          },
                    child: const Text('Usuń profil żywieniowy'),
                  ),
              ],
            ),
            const SizedBox(height: 14),
            OutlinedButton(
              onPressed: account.authenticating || account.saving
                  ? null
                  : () => _signOut(context, account),
              child: const Text('Wyloguj się'),
            ),
          ],
        ],
      ),
    );
  }

  Future<void> _signOut(BuildContext context, AccountController account) async {
    if (account.cache.pending.isEmpty) {
      await account.signOut(discardPending: false);
      return;
    }
    final action = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Zmiany oczekują na wysłanie'),
        content: const Text(
          'Wylogowanie z odrzuceniem zmian skasuje ich lokalną kopię.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Wróć'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, 'discard'),
            child: const Text('Odrzuć i wyloguj'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, 'sync'),
            child: const Text('Wyślij i wyloguj'),
          ),
        ],
      ),
    );
    if (!context.mounted) return;
    if (action == 'sync') {
      await account.synchronize();
      if (account.cache.pending.isEmpty) {
        await account.signOut(discardPending: false);
      }
    }
    if (action == 'discard') await account.signOut(discardPending: true);
  }
}

class _SyncStatus extends StatelessWidget {
  const _SyncStatus(this.account);
  final AccountController account;

  @override
  Widget build(BuildContext context) {
    final pending = account.cache.pending;
    final conflicts = pending.where((op) => op.conflict != null);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (account.syncing) const LinearProgressIndicator(),
        if (account.syncError case final message?)
          _InlineNote(
            account.offline ? 'Brak połączenia z serwerem. $message' : message,
          ),
        Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 8,
          children: [
            if (pending.isNotEmpty)
              _Tag('DO WYSŁANIA · ${pending.length}', color: _yellow),
            if (account.cache.syncedAt case final last?
                when account.syncError != null)
              _Tag('DANE Z URZĄDZENIA · ${localDay(last.toLocal())}'),
            TextButton.icon(
              onPressed: account.syncing || account.authenticating
                  ? null
                  : () => account.synchronize(),
              icon: const Icon(Icons.sync, size: 18),
              label: const Text('Synchronizuj'),
            ),
          ],
        ),
        for (final op in conflicts)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: OutlinedButton(
              onPressed: account.canResolveConflicts
                  ? () => _conflict(context, op)
                  : null,
              child: Text('Rozwiąż konflikt · ${op.kind.label}'),
            ),
          ),
      ],
    );
  }

  Future<void> _conflict(BuildContext context, PendingMutation op) async {
    final details = account.conflictDetails(op);
    if (details == null) return;
    final keepLabel = switch (details.keep) {
      LocalConflictResolution.replay => 'Zachowaj zmianę lokalną',
      LocalConflictResolution.copy =>
        op.kind == ResourceKind.profile
            ? 'Utwórz profil ponownie'
            : 'Zapisz jako nowy wpis',
      LocalConflictResolution.applyToProfile => 'Zastosuj do bieżącego profilu',
      null => null,
    };
    final keepLocal = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(op.kind.label),
        content: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(op.conflict!),
              const SizedBox(height: 12),
              const Text(
                'Zmiana na urządzeniu',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
              Text(
                _describe(op.kind, details.latest.preview, 'Usunięcie wpisu'),
              ),
              const SizedBox(height: 12),
              const Text(
                'Wersja serwera',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
              Text(_describe(op.kind, details.remote?.data, 'Brak wpisu')),
              const SizedBox(height: 12),
              const Text(
                'Przyjęcie wersji serwera odrzuci lokalne zmiany tego wpisu.',
              ),
              if (details.dependentDiaryCount > 0)
                const Text(
                  'Oczekujące zapisy spożycia zachowają wartości odżywcze. Jeśli przyjmiesz usunięcie planu, trafią do dziennika jako samodzielne wpisy. Jeśli zapiszesz nowy wpis planu, aplikacja powiąże je z nim.',
                ),
              if (details.keep == LocalConflictResolution.copy &&
                  op.kind == ResourceKind.diary)
                const Text(
                  'Nowy wpis dziennika będzie samodzielny i zachowa dane o spożyciu.',
                ),
              if (op.kind == ResourceKind.profile &&
                  (details.keep == LocalConflictResolution.copy ||
                      details.keep == LocalConflictResolution.applyToProfile))
                const Text(
                  'Jeśli zmienisz cel w nowym profilu, zacznie obowiązywać dziś.',
                ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Wróć'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Przyjmij wersję serwera'),
          ),
          if (keepLabel != null)
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: Text(keepLabel),
            ),
        ],
      ),
    );
    if (keepLocal != null && context.mounted) {
      final applied = await account.resolveConflict(
        details,
        keepLocal: keepLocal,
      );
      if (!applied && context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Sprawdź aktualny stan konfliktu i spróbuj ponownie.',
            ),
          ),
        );
      }
    }
  }

  String _describe(ResourceKind kind, Json? data, String missing) {
    if (data == null) return missing;
    return switch (kind) {
      ResourceKind.profile =>
        '${data['daily_kcal_target']} kcal · ${(data['allergens'] as List? ?? const []).join(', ')}',
      ResourceKind.plan =>
        '${data['date']} · ${_number(data['servings'] as num?)} porcji',
      ResourceKind.diary =>
        '${data['date']} · ${data['name'] ?? 'Posiłek'} · ${_number(Nutrition.fromJson(data['nutrition_snapshot'])[Nutrient.kcal])} kcal',
      ResourceKind.goal =>
        '${data['effective_from']} · ${data['daily_kcal_target']} kcal',
    };
  }
}

String _number(num? value) {
  if (value == null) return '—';
  return value
      .toStringAsFixed(2)
      .replaceFirst(RegExp(r'\.?0{1,2}$'), '')
      .replaceAll('.', ',');
}

String _numberInput(num? value) => value?.toString().replaceAll('.', ',') ?? '';

num? _parseNumber(String? value) =>
    num.tryParse((value ?? '').trim().replaceAll(',', '.'));

String? _dayError(String? value) {
  final day = value?.trim() ?? '';
  final parsed = DateTime.tryParse('${day}T00:00:00Z');
  return parsed == null || localDay(parsed) != day
      ? 'Wpisz datę RRRR-MM-DD.'
      : null;
}

Future<bool> _confirm(
  BuildContext context,
  String title,
  String description,
) async =>
    await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: Text(description),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Anuluj'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Usuń'),
          ),
        ],
      ),
    ) ??
    false;

Future<bool> _editPortions(
  BuildContext context, {
  required String title,
  required String day,
  required num servings,
  required Nutrition perServing,
  required Future<bool> Function(String, num) save,
}) => _editAccount(
  context,
  title,
  {'day': day, 'servings': _numberInput(servings)},
  fields: (values, update) => [
    _accountField(
      values,
      'day',
      'Data (RRRR-MM-DD)',
      validate: _dayError,
      update: update,
    ),
    _accountField(
      values,
      'servings',
      'Liczba porcji',
      number: true,
      update: update,
      validate: (value) {
        final count = _parseNumber(value);
        return count == null || !count.isFinite || count <= 0 || count > 100
            ? 'Wpisz liczbę porcji od 0 do 100.'
            : null;
      },
    ),
    if (_parseNumber(values['servings']) case final count?
        when count.isFinite && count > 0)
      _NutritionSummary([perServing.times(count)], compact: true),
  ],
  save: (values) =>
      save(values['day']!.trim(), _parseNumber(values['servings'])!),
);

Future<bool> _editDiary(
  BuildContext context,
  AccountController account, {
  DiaryMeal? meal,
}) => _editAccount(
  context,
  meal == null ? 'Dodaj do dziennika' : 'Edytuj wpis',
  {
    'day': meal?.day ?? account.selectedDay,
    'name': meal?.name ?? account.cache.recipeTitles[meal?.recipeId] ?? '',
    'quantity': _numberInput(meal?.quantity),
    'unit': meal?.unit ?? '',
    for (final field in Nutrient.values)
      field.key: _numberInput(meal?.nutrition[field]),
  },
  fields: (values, update) => [
    _accountField(
      values,
      'day',
      'Data (RRRR-MM-DD)',
      validate: _dayError,
      update: update,
    ),
    _accountField(
      values,
      'name',
      'Nazwa posiłku',
      update: update,
      validate: (value) =>
          value == null || value.trim().isEmpty || value.length > 500
          ? 'Wpisz nazwę do 500 znaków.'
          : null,
    ),
    _accountField(
      values,
      'quantity',
      'Zjedzona ilość',
      number: true,
      update: update,
      validate: (value) {
        if (value == null || value.trim().isEmpty) return null;
        final quantity = _parseNumber(value);
        return quantity == null ||
                !quantity.isFinite ||
                quantity <= 0 ||
                quantity > 100000
            ? 'Wpisz ilość większą od zera, do 100 000.'
            : null;
      },
    ),
    _accountField(
      values,
      'unit',
      'Jednostka',
      update: update,
      validate: (value) =>
          (value?.length ?? 0) > 40 ? 'Użyj maksymalnie 40 znaków.' : null,
    ),
    const SizedBox(height: 12),
    const Text(
      'Wartości dla całej zjedzonej ilości. Puste pole oznacza brak danych.',
    ),
    for (final field in Nutrient.values)
      _accountField(
        values,
        field.key,
        '${field.label} (${field.unit})',
        number: true,
        update: update,
        validate: (value) {
          if (value == null || value.trim().isEmpty) return null;
          final amount = _parseNumber(value);
          return amount == null || !amount.isFinite || amount < 0
              ? 'Wpisz liczbę od zera.'
              : null;
        },
      ),
  ],
  save: (values) => account.saveDiary(
    meal: meal,
    day: values['day']!.trim(),
    name: values['name']!.trim(),
    quantity: _parseNumber(values['quantity']),
    unit: values['unit']!.trim().isEmpty ? null : values['unit']!.trim(),
    nutrition: Nutrition({
      for (final field in Nutrient.values)
        field: _parseNumber(values[field.key]),
    }),
  ),
);

Future<bool> _editProfile(
  BuildContext context,
  AccountController account,
  ProfileData? profile,
) => _editAccount(
  context,
  'Profil żywieniowy',
  {
    'target': profile?.target.toString() ?? '',
    'allergens': profile?.allergens.join(', ') ?? '',
  },
  fields: (values, update) => [
    _accountField(
      values,
      'target',
      'Cel dzienny (kcal)',
      number: true,
      update: update,
      validate: (value) {
        final target = int.tryParse(value?.trim() ?? '');
        return target == null || target < 1 || target > 10000
            ? 'Wpisz cel od 1 do 10 000 kcal.'
            : null;
      },
    ),
    _accountField(
      values,
      'allergens',
      'Alergeny oddzielone przecinkiem',
      update: update,
      validate: (value) => _allergenList(value).length > 100
          ? 'Wpisz maksymalnie 100 alergenów.'
          : null,
    ),
  ],
  save: (values) => account.saveProfile(
    int.parse(values['target']!.trim()),
    _allergenList(values['allergens']),
  ),
);

List<String> _allergenList(String? value) => (value ?? '')
    .split(',')
    .map((value) => value.trim().toLowerCase())
    .where((value) => value.isNotEmpty)
    .toSet()
    .toList();

Widget _accountField(
  Map<String, String> values,
  String key,
  String label, {
  required void Function(String, String) update,
  bool number = false,
  FormFieldValidator<String>? validate,
}) => TextFormField(
  key: ValueKey(key),
  initialValue: values[key],
  decoration: InputDecoration(labelText: label),
  keyboardType: number
      ? const TextInputType.numberWithOptions(decimal: true)
      : null,
  validator: validate,
  onChanged: (value) => update(key, value),
);

Future<bool> _editAccount(
  BuildContext context,
  String title,
  Map<String, String> values, {
  required List<Widget> Function(
    Map<String, String>,
    void Function(String, String),
  )
  fields,
  required Future<bool> Function(Map<String, String>) save,
}) async {
  final form = GlobalKey<FormState>();
  var saving = false;
  var failed = false;
  return await showDialog<bool>(
        context: context,
        barrierDismissible: false,
        builder: (context) => StatefulBuilder(
          builder: (context, setState) => PopScope(
            canPop: !saving,
            child: AlertDialog(
              title: Text(title),
              content: SingleChildScrollView(
                child: Form(
                  key: form,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      ...fields(
                        values,
                        (key, value) => setState(() => values[key] = value),
                      ),
                      if (failed)
                        const _InlineNote(
                          'Nie udało się zapisać. Sprawdź stan sesji i spróbuj ponownie.',
                        ),
                    ],
                  ),
                ),
              ),
              actions: [
                TextButton(
                  onPressed: saving ? null : () => Navigator.pop(context),
                  child: const Text('Anuluj'),
                ),
                FilledButton(
                  onPressed: saving
                      ? null
                      : () async {
                          if (!form.currentState!.validate()) return;
                          setState(() => saving = true);
                          final saved = await save(Map.of(values));
                          if (!context.mounted) return;
                          if (saved) {
                            Navigator.pop(context, true);
                          } else {
                            setState(() {
                              saving = false;
                              failed = true;
                            });
                          }
                        },
                  child: const Text('Zapisz'),
                ),
              ],
            ),
          ),
        ),
      ) ??
      false;
}
