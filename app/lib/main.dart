import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart' show defaultTargetPlatform;
import 'package:google_sign_in/google_sign_in.dart';

import 'api/api_client.dart';
import 'data/account_controller.dart';
import 'data/account_models.dart';
import 'data/account_repository.dart';
import 'data/account_store.dart';
import 'data/recipe_catalog.dart';
import 'label/label_reading.dart';
import 'label/label_scanner.dart';

part 'account_views.dart';
part 'label_views.dart';

const _paper = Color(0xFFF4EEE5);
const _paperBright = Color(0xFFFFFAF2);
const _ink = Color(0xFF2A2031);
const _muted = Color(0xFF706778);
const _orange = Color(0xFFFA6947);
const _yellow = Color(0xFFFFD859);
const _line = Color(0xFFCFC2BB);

void main() => runApp(const MiaraApp());

class MiaraApp extends StatelessWidget {
  const MiaraApp({
    super.key,
    this.accountRepository,
    this.sessionStore,
    this.labelScanner,
  });

  final AccountRepository? accountRepository;
  final SessionStore? sessionStore;
  final LabelScanner? labelScanner;

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Miara',
    debugShowCheckedModeBanner: false,
    theme: ThemeData(
      useMaterial3: true,
      scaffoldBackgroundColor: _paper,
      colorScheme: ColorScheme.fromSeed(seedColor: _orange),
      textSelectionTheme: const TextSelectionThemeData(
        cursorColor: _orange,
        selectionHandleColor: _orange,
      ),
    ),
    home: _MiaraHome(accountRepository, sessionStore, labelScanner),
  );
}

class _MiaraHome extends StatefulWidget {
  const _MiaraHome(this.repository, this.sessions, this.labelScanner);

  final AccountRepository? repository;
  final SessionStore? sessions;
  final LabelScanner? labelScanner;

  @override
  State<_MiaraHome> createState() => _MiaraHomeState();
}

class _MiaraHomeState extends State<_MiaraHome> with WidgetsBindingObserver {
  late final AccountController _account;
  ApiClient get _api => _account.api;
  String? _lastAccountId;
  int _tab = 0;
  String _filter = 'Wszystkie';
  String _query = '';
  final _queryController = TextEditingController();
  List<RecipeSearchResult> _serverResults = [];
  List<String> _serverWarnings = [];
  String? _searchId;
  String? _searchOperationId;
  String? _searchOperationFingerprint;
  String? _cancelOperationId;
  String _serverStatus = 'Wyszukaj przepisy na serwerze';
  String? _serverError;
  bool _searchBusy = false;
  bool _showingPreviousResults = false;
  DateTime? _cachedSearchAt;
  int _searchGeneration = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _account = AccountController(
      widget.repository ?? AccountRepository(ApiClient(), AccountStore()),
      widget.sessions ?? const SecureSessionStore(),
    );
    _account.addListener(_accountChanged);
    unawaited(_account.start());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) =>
      _account.setForeground(state == AppLifecycleState.resumed);

  void _accountChanged() {
    if (!mounted) return;
    final id = _account.identity?.id;
    final switched = id != _lastAccountId;
    final hidePrivateRoutes = switched && id == null;
    setState(() {
      if (switched) {
        _lastAccountId = id;
        _searchGeneration++;
        _searchId = null;
        _searchOperationId = null;
        _searchOperationFingerprint = null;
        _cancelOperationId = null;
        _searchBusy = false;
        _serverStatus = 'Wyszukaj przepisy na serwerze';
        _serverError = null;
        _serverResults = [];
        _serverWarnings = [];
        _showingPreviousResults = false;
        _query = '';
        _cachedSearchAt = null;
        _queryController.clear();
      }
    });
    if (switched && id != null) unawaited(_restoreSearch(_searchGeneration));
    if (hidePrivateRoutes) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && !_account.activeSession) {
          Navigator.of(
            context,
            rootNavigator: true,
          ).popUntil((route) => route.isFirst);
        }
      });
    }
  }

  Future<void> _restoreSearch(int generation) async {
    try {
      final saved = await _account.recentSearch();
      if (!mounted || generation != _searchGeneration || saved == null) return;
      setState(() {
        _query = saved.query;
        _queryController.text = saved.query;
        _filter = saved.filter;
        _serverResults = saved.results;
        _serverWarnings = saved.warnings;
        _cachedSearchAt = saved.savedAt;
        _serverStatus = 'Ostatnie wyniki na urządzeniu';
      });
    } catch (_) {
      if (mounted && generation == _searchGeneration) {
        setState(
          () => _serverError =
              'Nie udało się odczytać wyników zapisanych na urządzeniu.',
        );
      }
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _queryController.dispose();
    _account.removeListener(_accountChanged);
    _account.dispose();
    if (widget.repository == null) {
      _api.close();
      unawaited(_account.repository.store.close());
    }
    super.dispose();
  }

  void _goTo(int tab) {
    setState(() => _tab = tab);
    if (tab == 1 && _searchId != null && _searchBusy) {
      _pollSearch(_searchId!, ++_searchGeneration);
    }
  }

  Future<void> _searchOnServer(String value) async {
    _query = value.trim();
    if (_query.isEmpty) {
      setState(() {
        _serverError = 'Wpisz nazwę dania lub składnik.';
        _serverStatus = 'Brak wyszukiwania';
        _serverResults = [];
        _serverWarnings = [];
        _showingPreviousResults = false;
      });
      return;
    }
    if (!_account.activeSession) {
      setState(() {
        _serverError = 'Zaloguj się do serwera w zakładce Profil, aby wyszukiwać przepisy.';
        _serverStatus = 'Wymagane logowanie';
        _serverResults = [];
        _serverWarnings = [];
        _showingPreviousResults = false;
      });
      return;
    }

    final generation = ++_searchGeneration;
    final fingerprint = '$_query|$_filter';
    if (_searchOperationId == null ||
        _searchOperationFingerprint != fingerprint) {
      _searchOperationId = newOperationId();
      _searchOperationFingerprint = fingerprint;
    }
    _searchId = null;
    setState(() {
      _searchBusy = true;
      _serverError = null;
      _showingPreviousResults = _serverResults.isNotEmpty;
      _serverStatus = 'Wysyłanie żądania…';
    });

    try {
      final response = await _api.createRecipeSearch(
        query: _query,
        operationId: _searchOperationId!,
        maxTimeMinutes: _filter == 'Do 15 min' ? 15 : null,
        minProteinG: _filter == 'Więcej białka' ? 25 : null,
        vegetarianOnly: _filter == 'Roślinne' ? true : null,
      );
      if (!mounted || generation != _searchGeneration) return;
      _searchId = response['search_id'] as String?;
      if (_searchId == null) {
        throw const FormatException('Odpowiedź nie zawiera search_id.');
      }
      _searchOperationId = null;
      _searchOperationFingerprint = null;
      setState(() {
        _serverStatus = response['status'] as String? ?? 'pending';
      });
      await _pollSearch(_searchId!, generation);
    } catch (error) {
      if (!mounted || generation != _searchGeneration) return;
      setState(() {
        _searchBusy = false;
        _serverError = _apiErrorMessage(error);
        _serverStatus = 'Nie udało się rozpocząć wyszukiwania';
      });
    }
  }

  Future<void> _pollSearch(String searchId, int generation) async {
    var polls = 0;
    final started = DateTime.now();
    while (mounted && generation == _searchGeneration && _tab == 1) {
      if (polls > 0) {
        final delay = polls <= 10
            ? const Duration(seconds: 2)
            : const Duration(seconds: 5);
        await Future<void>.delayed(delay);
      }
      if (!mounted || generation != _searchGeneration || _tab != 1) return;
      try {
        final response = await _api.getRecipeSearch(searchId);
        if (!mounted || generation != _searchGeneration || _tab != 1) return;
        final status = response['status'] as String? ?? 'unknown';
        final parsedResults = (response['results'] as List? ?? const [])
            .whereType<Map>()
            .map(
              (item) =>
                  RecipeSearchResult.fromJson(Map<String, dynamic>.from(item)),
            )
            .toList();
        var nextCursor = response['next_cursor'] as String?;
        var pageCount = 0;
        while (nextCursor != null &&
            pageCount < 50 &&
            mounted &&
            generation == _searchGeneration &&
            _tab == 1) {
          final page = await _api.getRecipeSearch(searchId, cursor: nextCursor);
          if (!mounted || generation != _searchGeneration || _tab != 1) return;
          parsedResults.addAll(
            (page['results'] as List? ?? const []).whereType<Map>().map(
              (item) =>
                  RecipeSearchResult.fromJson(Map<String, dynamic>.from(item)),
            ),
          );
          nextCursor = page['next_cursor'] as String?;
          pageCount++;
        }
        final parsedWarnings = (response['warnings'] as List? ?? const [])
            .map(
              (warning) => warning is Map
                  ? (warning['message'] ?? warning['code'] ?? warning)
                        .toString()
                  : warning.toString(),
            )
            .toList();
        final isFinal = const {
          'completed',
          'partial',
          'failed',
          'cancelled',
        }.contains(status);
        setState(() {
          _serverStatus = status;
          if (parsedResults.isNotEmpty ||
              status == 'completed' ||
              status == 'partial') {
            _serverResults = parsedResults;
            _showingPreviousResults = false;
            _cachedSearchAt = null;
          } else if (isFinal) {
            _showingPreviousResults = false;
          }
          _serverWarnings = parsedWarnings;
          _serverError = _serverErrorFromSearch(response['error']);
          _searchBusy = !isFinal;
        });
        if (status == 'completed' || status == 'partial') {
          try {
            await _account.rememberSearch(
              SavedRecipeSearch(
                _query,
                _filter,
                parsedResults,
                parsedWarnings,
                DateTime.now().toUtc(),
              ),
            );
          } catch (_) {
            if (mounted && generation == _searchGeneration) {
              setState(
                () => _serverError ??=
                    'Nie udało się zachować wyników na urządzeniu.',
              );
            }
          }
        }
        if (isFinal) return;
      } catch (error) {
        if (!mounted || generation != _searchGeneration) return;
        setState(() {
          _serverError = _apiErrorMessage(error);
          _serverStatus =
              error is ApiException && error.code == 'SEARCH_EXPIRED'
              ? 'Zadanie wygasło'
              : 'Nie można odczytać stanu zadania';
          _searchBusy = true;
        });
        return;
      }
      polls++;
      if (DateTime.now().difference(started) > const Duration(minutes: 5)) {
        setState(() {
          _serverStatus = 'Przekroczono czas oczekiwania';
          _serverBusyFalse();
        });
        return;
      }
    }
  }

  void _serverBusyFalse() => _searchBusy = false;

  Future<void> _cancelSearch() async {
    final id = _searchId;
    final generation = _searchGeneration;
    if (id == null) return;
    setState(() {
      _serverError = null;
      _serverStatus = 'Wysyłanie prośby o anulowanie…';
    });
    try {
      _cancelOperationId ??= newOperationId();
      final response = await _api.cancelRecipeSearch(
        id,
        operationId: _cancelOperationId!,
      );
      if (!mounted || generation != _searchGeneration || _searchId != id) {
        return;
      }
      _cancelOperationId = null;
      setState(
        () => _serverStatus = response['status'] as String? ?? 'cancelling',
      );
      if (const {
        'cancelled',
        'completed',
        'partial',
        'failed',
      }.contains(_serverStatus)) {
        setState(() => _searchBusy = false);
      } else {
        _pollSearch(id, ++_searchGeneration);
      }
    } catch (error) {
      if (mounted) setState(() => _serverError = _apiErrorMessage(error));
    }
  }

  Future<void> _openServerRecipe(RecipeSearchResult item) async {
    final owner = _account.identity?.id;
    if (owner == null) return;
    final navigator = Navigator.of(context, rootNavigator: true);
    final progress = DialogRoute<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) =>
          const Center(child: CircularProgressIndicator(color: _orange)),
    );
    unawaited(navigator.push(progress));
    late RecipeDetails details;
    try {
      details = await _account.recipeDetails(item.recipeVersionId);
    } catch (error) {
      if (mounted && owner == _account.identity?.id) {
        _showMessage(
          error is ApiException && isConnectionError(error)
              ? 'Brak połączenia i zapisanych szczegółów tego przepisu.'
              : _apiErrorMessage(error),
        );
      }
      return;
    } finally {
      if (navigator.mounted && progress.isActive) {
        navigator.removeRoute(progress);
      }
    }
    if (!mounted || owner != _account.identity?.id) return;
    final added = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: _paper,
      builder: (_) => _ServerRecipeDetails(
        searchResult: item,
        details: details,
        onPlan: (context, perServing) => _editPortions(
          context,
          title: 'Dodaj do planu',
          day: _account.selectedDay,
          servings: 1,
          perServing: perServing,
          save: (day, servings) async {
            if (owner != _account.identity?.id) return false;
            final saved = await _account.addPlan(
              recipeId: item.recipeVersionId,
              title: item.title,
              perServing: perServing,
              day: day,
              servings: servings,
            );
            if (saved) _account.selectDay(day);
            return saved;
          },
        ),
      ),
    );
    if (mounted && added == true) _goTo(2);
  }

  String _apiErrorMessage(Object error) => error is ApiException
      ? '${error.code}: ${error.message}${error.requestId == null ? '' : ' (ID: ${error.requestId})'}'
      : error is FormatException
      ? error.message
      : 'Wystąpił nieoczekiwany błąd komunikacji z serwerem.';

  String? _serverErrorFromSearch(Object? error) {
    if (error == null) return null;
    if (error is Map) {
      return error['message'] as String? ??
          error['code'] as String? ??
          'Wyszukiwanie zakończone błędem.';
    }
    return error.toString();
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          backgroundColor: _ink,
          behavior: SnackBarBehavior.floating,
          duration: const Duration(seconds: 2),
        ),
      );
  }

  Widget _screen() {
    return switch (_tab) {
      0 || 2 || 3 => _AccountDay(
        _account,
        _tab,
        _goTo,
        labelScanner: widget.labelScanner,
      ),
      1 => DiscoverScreen(
        recipes: [
          for (final item in _serverResults)
            if (item.matchStatus != 'incompatible' &&
                _account.cache
                    .detectableExclusions(item.recipeVersionId)
                    .isEmpty)
              item,
        ],
        filter: _filter,
        queryController: _queryController,
        status: switch (_serverStatus) {
          'pending' => 'Oczekuje w kolejce',
          'running' => 'Wyszukiwanie w toku',
          'cancelling' => 'Anulowanie w toku',
          'cancelled' => 'Wyszukiwanie anulowane',
          'completed' => 'Wyszukiwanie zakończone',
          'partial' => 'Dostępne są częściowe wyniki',
          'failed' => 'Wyszukiwanie nie powiodło się',
          _ => _serverStatus,
        },
        error: _serverError,
        warnings: _serverWarnings,
        showingPreviousResults: _showingPreviousResults,
        cachedAt: _cachedSearchAt,
        isBusy: _searchBusy,
        hasSession: _account.activeSession,
        onSearch: _searchOnServer,
        onFilter: (value) {
          setState(() => _filter = value);
          if (_query.isNotEmpty) _searchOnServer(_query);
        },
        onOpen: _openServerRecipe,
        onCancel: _cancelSearch,
        onRetry: () {
          if (_searchId != null &&
              _serverStatus != 'failed' &&
              _serverStatus != 'Zadanie wygasło') {
            _pollSearch(_searchId!, ++_searchGeneration);
          } else {
            if (_searchId != null) {
              _searchId = null;
              _searchOperationId = null;
              _searchOperationFingerprint = null;
            }
            _searchOnServer(_query);
          }
        },
      ),
      _ => _AccountProfile(_account),
    };
  }

  @override
  Widget build(BuildContext context) =>
      _AppFrame(selectedTab: _tab, onTabSelected: _goTo, child: _screen());
}

class _AppFrame extends StatelessWidget {
  const _AppFrame({
    required this.child,
    required this.selectedTab,
    required this.onTabSelected,
  });
  final Widget child;
  final int selectedTab;
  final ValueChanged<int> onTabSelected;

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      bottom: false,
      child: Column(
        children: [
          const _StatusBar(),
          Expanded(child: child),
          _BottomNavigation(
            selectedTab: selectedTab,
            onSelected: onTabSelected,
          ),
          Container(
            height: 17,
            color: _ink,
            alignment: Alignment.center,
            child: Container(
              width: 104,
              height: 4,
              decoration: BoxDecoration(
                color: _paperBright,
                borderRadius: BorderRadius.circular(4),
              ),
            ),
          ),
        ],
      ),
    ),
  );
}

class _StatusBar extends StatelessWidget {
  const _StatusBar();
  @override
  Widget build(BuildContext context) => Container(
    height: 38,
    color: _paper,
    padding: const EdgeInsets.fromLTRB(23, 10, 23, 0),
    child: const Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          '9:41',
          style: TextStyle(fontSize: 11, fontWeight: FontWeight.w900),
        ),
        Text('●●●  ▰', style: TextStyle(fontSize: 10, letterSpacing: 1)),
      ],
    ),
  );
}

class _BottomNavigation extends StatelessWidget {
  const _BottomNavigation({
    required this.selectedTab,
    required this.onSelected,
  });
  final int selectedTab;
  final ValueChanged<int> onSelected;

  static const _items = [
    (Icons.home_outlined, 'Dziś'),
    (Icons.search, 'Odkrywaj'),
    (Icons.calendar_view_month_outlined, 'Plan'),
    (Icons.schedule_outlined, 'Dziennik'),
    (Icons.circle_outlined, 'Profil'),
  ];

  @override
  Widget build(BuildContext context) => Container(
    color: _ink,
    child: Row(
      children: [
        for (var index = 0; index < _items.length; index++)
          Expanded(
            child: InkWell(
              onTap: () => onSelected(index),
              child: Container(
                constraints: const BoxConstraints(minHeight: 57),
                padding: const EdgeInsets.symmetric(vertical: 5),
                decoration: BoxDecoration(
                  border: Border(
                    top: BorderSide(
                      color: index == selectedTab
                          ? _orange
                          : Colors.transparent,
                      width: 4,
                    ),
                  ),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      _items[index].$1,
                      size: 22,
                      color: index == selectedTab
                          ? _paperBright
                          : const Color(0xFFC7BAC8),
                    ),
                    Text(
                      _items[index].$2,
                      style: TextStyle(
                        fontSize: 9,
                        fontWeight: FontWeight.w700,
                        color: index == selectedTab
                            ? _paperBright
                            : const Color(0xFFC7BAC8),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
      ],
    ),
  );
}

class DiscoverScreen extends StatelessWidget {
  const DiscoverScreen({
    super.key,
    required this.recipes,
    required this.filter,
    required this.queryController,
    required this.status,
    required this.error,
    required this.warnings,
    required this.showingPreviousResults,
    required this.cachedAt,
    required this.isBusy,
    required this.hasSession,
    required this.onSearch,
    required this.onFilter,
    required this.onOpen,
    required this.onCancel,
    required this.onRetry,
  });
  final List<RecipeSearchResult> recipes;
  final String filter;
  final TextEditingController queryController;
  final String status;
  final String? error;
  final List<String> warnings;
  final bool showingPreviousResults;
  final DateTime? cachedAt;
  final bool isBusy, hasSession;
  final ValueChanged<String> onSearch;
  final ValueChanged<String> onFilter;
  final ValueChanged<RecipeSearchResult> onOpen;
  final VoidCallback onCancel;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => _StaticPage(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _PageTitle(
          eyebrow: '02 / ODKRYWAJ',
          title: 'Przepisy,\nktóre pasują.',
          accentLine: 1,
          subtitle: 'Otwórz, porównaj, wybierz po swojemu.',
        ),
        const SizedBox(height: 24),
        Container(
          decoration: BoxDecoration(
            color: _paperBright,
            border: Border.all(color: _ink, width: 2),
          ),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  controller: queryController,
                  onSubmitted: onSearch,
                  decoration: const InputDecoration(
                    hintText: 'Danie lub składnik',
                    border: InputBorder.none,
                    contentPadding: EdgeInsets.all(12),
                    isDense: true,
                  ),
                ),
              ),
              InkWell(
                onTap: () => onSearch(queryController.text),
                child: Container(
                  color: _orange,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 15,
                    vertical: 13,
                  ),
                  child: const Text(
                    'Szukaj',
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800),
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 18),
        Wrap(
          spacing: 15,
          children: [
            for (final item in [
              'Wszystkie',
              'Do 15 min',
              'Więcej białka',
              'Roślinne',
            ])
              InkWell(
                onTap: () => onFilter(item),
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 7),
                  child: Text(
                    item,
                    style: TextStyle(
                      color: filter == item ? _ink : _muted,
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                      decoration: filter == item
                          ? TextDecoration.underline
                          : null,
                      decorationColor: _orange,
                      decorationThickness: 2,
                    ),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 18),
        Container(
          padding: const EdgeInsets.all(11),
          color: _paperBright,
          child: Row(
            children: [
              if (isBusy)
                const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: _orange,
                  ),
                ),
              if (isBusy) const SizedBox(width: 9),
              Expanded(
                child: Text(
                  'Serwer: $status',
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              if (isBusy)
                TextButton(onPressed: onCancel, child: const Text('Anuluj')),
            ],
          ),
        ),
        if (!hasSession)
          const Padding(
            padding: EdgeInsets.only(top: 10),
            child: _InlineNote(
              'Zaloguj się w zakładce Profil, aby wysłać zapytanie do serwera.',
            ),
          ),
        if (error != null)
          Container(
            margin: const EdgeInsets.only(top: 10),
            padding: const EdgeInsets.all(12),
            color: const Color(0xFFFFE0D8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  error!,
                  style: const TextStyle(
                    color: Color(0xFF8A2F21),
                    fontSize: 12,
                  ),
                ),
                if (!isBusy)
                  Align(
                    alignment: Alignment.centerRight,
                    child: TextButton(
                      onPressed: onRetry,
                      child: const Text('Ponów'),
                    ),
                  ),
              ],
            ),
          ),
        if (warnings.isNotEmpty)
          Container(
            margin: const EdgeInsets.only(top: 10),
            padding: const EdgeInsets.all(12),
            color: _yellow,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Ograniczenia wyników',
                  style: TextStyle(fontWeight: FontWeight.w800, fontSize: 11),
                ),
                for (final warning in warnings)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(
                      '• $warning',
                      style: const TextStyle(fontSize: 11),
                    ),
                  ),
              ],
            ),
          ),
        if (showingPreviousResults)
          const Padding(
            padding: EdgeInsets.only(top: 10),
            child: _InlineNote('Poniżej są wyniki poprzedniego wyszukiwania.'),
          ),
        if (cachedAt case final saved?)
          _InlineNote('Zapis na urządzeniu z ${localDay(saved.toLocal())}.'),
        const SizedBox(height: 18),
        _MonoText('${recipes.length} WYNIKÓW', size: 10, color: _muted),
        const SizedBox(height: 13),
        for (var index = 0; index < recipes.length; index++)
          _ServerRecipeCard(
            result: recipes[index],
            index: index + 1,
            onTap: () => onOpen(recipes[index]),
          ),
        if (recipes.isEmpty &&
            !isBusy &&
            error == null &&
            const {'completed', 'partial'}.contains(status))
          const _EmptyMessage(
            'Wyszukiwanie zakończone. Serwer nie zwrócił pasujących przepisów.',
          ),
        if (recipes.isEmpty &&
            !isBusy &&
            error == null &&
            !const {'completed', 'partial'}.contains(status))
          const _EmptyMessage(
            'Wpisz danie lub składnik, aby wysłać wyszukiwanie do serwera.',
          ),
      ],
    ),
  );
}

class _ServerRecipeCard extends StatelessWidget {
  const _ServerRecipeCard({
    required this.result,
    required this.index,
    required this.onTap,
  });
  final RecipeSearchResult result;
  final int index;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onTap,
    child: Container(
      margin: const EdgeInsets.only(right: 5, bottom: 16),
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: _paperBright,
        border: Border.all(color: _ink, width: 2),
        boxShadow: const [BoxShadow(color: _ink, offset: Offset(4, 4))],
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _MonoText(
            '№ ${index.toString().padLeft(2, '0')}',
            size: 10,
            color: _orange,
          ),
          const SizedBox(width: 11),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  result.title,
                  style: const TextStyle(
                    fontFamily: 'Georgia',
                    fontSize: 19,
                    height: 1.05,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  '≈ ${result.kcal?.toString() ?? '—'} kcal / porcję · białko ${result.proteinG?.toString() ?? '—'} g',
                  style: TextStyle(color: _muted, fontSize: 10),
                ),
                const SizedBox(height: 7),
                Wrap(
                  spacing: 6,
                  children: [
                    if (result.completeness != null)
                      _Tag(result.completeness!.toUpperCase()),
                    if (result.matchStatus != null)
                      _Tag(
                        result.matchStatus!.toUpperCase(),
                        color: result.matchStatus == 'unverified'
                            ? _yellow
                            : _paperBright,
                      ),
                  ],
                ),
                const SizedBox(height: 6),
                const Text(
                  'Szczegóły przepisu ›',
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                    decoration: TextDecoration.underline,
                    decorationColor: _orange,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}

class _ServerRecipeDetails extends StatelessWidget {
  const _ServerRecipeDetails({
    required this.searchResult,
    required this.details,
    required this.onPlan,
  });

  final RecipeSearchResult searchResult;
  final RecipeDetails details;
  final Future<bool> Function(BuildContext, Nutrition) onPlan;

  @override
  Widget build(BuildContext context) => SafeArea(
    child: DraggableScrollableSheet(
      expand: false,
      initialChildSize: .82,
      minChildSize: .55,
      builder: (context, scrollController) => ListView(
        controller: scrollController,
        padding: const EdgeInsets.all(22),
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  searchResult.title,
                  style: const TextStyle(fontFamily: 'Georgia', fontSize: 28),
                ),
              ),
              IconButton(
                tooltip: 'Zamknij szczegóły',
                onPressed: () => Navigator.pop(context),
                icon: const Icon(Icons.close),
              ),
            ],
          ),
          if (details.fromDevice) const _Tag('SZCZEGÓŁY Z URZĄDZENIA'),
          if (details.sourceUrl case final url?)
            SelectableText(
              url,
              style: const TextStyle(color: _muted, fontSize: 11),
            ),
          const _SectionHeading(title: 'Szacunek na porcję'),
          _NutritionSummary([details.nutrition], compact: true),
          if (searchResult.matchStatus == 'unverified')
            const _InlineNote(
              'Zgodność z profilem jest niepotwierdzona. Sprawdź skład.',
            ),
          const SizedBox(height: 12),
          FilledButton(
            onPressed:
                searchResult.matchStatus == 'incompatible' || details.isProposal
                ? null
                : () async {
                    final saved = await onPlan(context, details.nutrition);
                    if (saved && context.mounted) {
                      Navigator.pop(context, true);
                    }
                  },
            child: const Text('Dodaj do planu'),
          ),
          const _SectionHeading(title: 'Składniki'),
          if (details.ingredients case final ingredients?)
            for (final item in ingredients) _IngredientRow(item)
          else
            const _InlineNote('Brak listy składników.'),
          const _SectionHeading(title: 'Instrukcje'),
          if (details.instructions case final instructions?)
            for (final (index, step) in instructions.indexed)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Text(
                  '${index + 1}. $step',
                  style: const TextStyle(fontSize: 13, height: 1.45),
                ),
              )
          else
            const _InlineNote('Brak instrukcji.'),
          if (details.missing.isNotEmpty) ...[
            const _SectionHeading(title: 'Brakujące dane'),
            for (final item in details.missing) _InlineNote(item),
          ],
        ],
      ),
    ),
  );
}

class _StaticPage extends StatelessWidget {
  const _StaticPage({required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    padding: const EdgeInsets.fromLTRB(22, 24, 22, 35),
    child: child,
  );
}

class _PageTitle extends StatelessWidget {
  const _PageTitle({
    required this.eyebrow,
    required this.title,
    this.subtitle,
    this.accentLine,
  });
  final String eyebrow, title;
  final String? subtitle;
  final int? accentLine;
  @override
  Widget build(BuildContext context) {
    final lines = title.split('\n');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _Eyebrow(eyebrow),
        Text.rich(
          TextSpan(
            children: [
              for (var index = 0; index < lines.length; index++) ...[
                if (index > 0) const TextSpan(text: '\n'),
                TextSpan(
                  text: lines[index],
                  style: index == accentLine
                      ? const TextStyle(color: _orange)
                      : null,
                ),
              ],
            ],
          ),
          style: const TextStyle(
            fontFamily: 'Georgia',
            fontSize: 39,
            height: .99,
            letterSpacing: -2.2,
            color: _ink,
          ),
        ),
        if (subtitle != null) ...[
          const SizedBox(height: 13),
          Text(
            subtitle!,
            style: TextStyle(color: _muted, fontSize: 13, height: 1.45),
          ),
        ],
      ],
    );
  }
}

class _Eyebrow extends StatelessWidget {
  const _Eyebrow(this.text);
  final String text;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Text(
      text.toUpperCase(),
      style: const TextStyle(
        fontFamily: 'monospace',
        fontSize: 10,
        fontWeight: FontWeight.w800,
        letterSpacing: 1.2,
      ),
    ),
  );
}

class _SectionHeading extends StatelessWidget {
  const _SectionHeading({required this.title});
  final String title;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 25, bottom: 11),
    child: Text(
      title,
      style: const TextStyle(
        fontFamily: 'Georgia',
        fontSize: 23,
        height: 1,
        letterSpacing: -1.1,
      ),
    ),
  );
}

class _MonoText extends StatelessWidget {
  const _MonoText(this.text, {this.size = 10, this.color = _ink});
  final String text;
  final double size;
  final Color color;
  @override
  Widget build(BuildContext context) => Text(
    text,
    style: TextStyle(
      fontFamily: 'monospace',
      fontSize: size,
      fontWeight: FontWeight.w800,
      letterSpacing: .25,
      color: color,
    ),
  );
}

class _Tag extends StatelessWidget {
  const _Tag(this.text, {this.color = _paperBright});
  final String text;
  final Color color;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
    decoration: BoxDecoration(
      color: color,
      border: Border.all(color: _ink),
    ),
    child: Text(
      text,
      style: const TextStyle(
        fontFamily: 'monospace',
        fontSize: 9,
        fontWeight: FontWeight.w800,
      ),
    ),
  );
}

class _IngredientRow extends StatelessWidget {
  const _IngredientRow(this.label);
  final String label;
  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: const EdgeInsets.symmetric(vertical: 11),
    decoration: const BoxDecoration(
      border: Border(bottom: BorderSide(color: _line)),
    ),
    child: Text.rich(
      TextSpan(
        children: [
          const TextSpan(
            text: '↳ ',
            style: TextStyle(color: _orange, fontWeight: FontWeight.w900),
          ),
          TextSpan(text: label),
        ],
      ),
      style: const TextStyle(fontSize: 12),
    ),
  );
}

class _InlineNote extends StatelessWidget {
  const _InlineNote(this.text);
  final String text;
  @override
  Widget build(BuildContext context) =>
      Text(text, style: TextStyle(color: _muted, fontSize: 11, height: 1.5));
}

class _EmptyMessage extends StatelessWidget {
  const _EmptyMessage(this.text);
  final String text;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(25),
    color: _paperBright,
    child: Text(
      text,
      textAlign: TextAlign.center,
      style: TextStyle(color: _muted, fontSize: 13, height: 1.5),
    ),
  );
}
