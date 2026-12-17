part of 'main.dart';

/// Odczyt etykiety do dziennika (PU-M06, RF-M18, T-22/T-33).
Future<void> _openLabelScan(
  BuildContext context,
  AccountController account,
  LabelScanner? scanner,
) => Navigator.of(context).push(
  MaterialPageRoute<void>(
    builder: (_) =>
        _LabelScanPage(account, scanner: scanner ?? MlKitLabelScanner()),
  ),
);

class _LabelScanPage extends StatefulWidget {
  const _LabelScanPage(this.account, {required this.scanner});

  final AccountController account;
  final LabelScanner scanner;

  @override
  State<_LabelScanPage> createState() => _LabelScanPageState();
}

class _LabelScanPageState extends State<_LabelScanPage> {
  static const _textKeys = [
    'name',
    'day',
    'base_amount',
    'kcal',
    'protein_g',
    'carbohydrate_g',
    'fat_g',
    'amount',
    'package_amount',
    'portion',
  ];

  final _form = GlobalKey<FormState>();
  final _fields = {for (final key in _textKeys) key: TextEditingController()};
  String _baseUnit = 'g';
  bool _package = false;
  Set<String> _recognized = {};
  bool _loading = true;
  bool _scanning = false;
  bool _saving = false;
  bool _resumed = false;
  String? _notice;
  Timer? _persist;

  AccountController get _account => widget.account;

  @override
  void initState() {
    super.initState();
    _account.addListener(_accountChanged);
    _restore();
  }

  Future<void> _restore() async {
    final draft = await _account.labelDraft();
    if (!mounted) return;
    setState(() {
      if (draft == null) {
        _fields['day']!.text = _account.selectedDay;
        _fields['base_amount']!.text = '100';
        _fields['portion']!.text = '1';
      } else {
        _resumed = true;
        for (final key in _textKeys) {
          _fields[key]!.text = draft[key] ?? '';
        }
        _baseUnit = draft['base_unit'] == 'ml' ? 'ml' : 'g';
        _package = draft['mode'] == 'package';
        _recognized = (draft['recognized'] ?? '')
            .split(',')
            .where((key) => key.isNotEmpty)
            .toSet();
      }
      _loading = false;
    });
    for (final controller in _fields.values) {
      controller.addListener(_changed);
    }
  }

  void _accountChanged() {
    // Wylogowanie lub odwołana sesja blokują dostęp do szkicu (ADR-018/025).
    if (!_account.activeSession && mounted) {
      _persist?.cancel();
      Navigator.of(context).maybePop();
    }
  }

  void _changed() {
    if (_loading) return;
    setState(() {});
    _persist?.cancel();
    _persist = Timer(const Duration(milliseconds: 400), _saveDraft);
  }

  Map<String, String> get _draft => {
    for (final key in _textKeys) key: _fields[key]!.text,
    'base_unit': _baseUnit,
    'mode': _package ? 'package' : 'amount',
    'recognized': _recognized.join(','),
  };

  Future<void> _saveDraft() async {
    _persist?.cancel();
    if (_saving || !_account.activeSession) return;
    await _account.saveLabelDraft(_draft);
  }

  @override
  void dispose() {
    _account.removeListener(_accountChanged);
    if (_persist?.isActive ?? false) {
      _persist!.cancel();
      unawaited(_account.saveLabelDraft(_draft));
    }
    for (final controller in _fields.values) {
      controller.dispose();
    }
    super.dispose();
  }

  Future<void> _scan(LabelSource source) async {
    setState(() {
      _scanning = true;
      _notice = null;
    });
    final scan = await widget.scanner.scan(source);
    if (!mounted) return;
    final reading = scan.status == LabelScanStatus.recognized
        ? const LabelParser().parse(scan.lines)
        : null;
    setState(() {
      _scanning = false;
      switch (scan.status) {
        case LabelScanStatus.cancelled:
          _notice = null;
        case LabelScanStatus.denied:
          _notice = source == LabelSource.camera
              ? 'Brak dostępu do aparatu. Wybierz zdjęcie z telefonu albo wpisz wartości ręcznie.'
              : 'Brak dostępu do zdjęć. Zrób zdjęcie albo wpisz wartości ręcznie.';
        case LabelScanStatus.unavailable:
          _notice = 'Aparat jest niedostępny. Wybierz zdjęcie z telefonu albo wpisz wartości ręcznie.';
        case LabelScanStatus.failed:
          _notice = 'Nie udało się odczytać zdjęcia. Spróbuj ponownie albo wpisz wartości ręcznie.';
        case LabelScanStatus.recognized:
          if (reading == null || reading.isEmpty) {
            _notice = 'Nie rozpoznano tabeli wartości odżywczych. Zrób wyraźniejsze zdjęcie albo wpisz wartości ręcznie.';
          } else {
            _apply(reading);
          }
      }
    });
  }

  void _apply(LabelReading reading) {
    _fields['base_amount']!.text = _numberInput(reading.baseAmount);
    _baseUnit = reading.baseUnit;
    for (final nutrient in Nutrient.values) {
      _fields[nutrient.key]!.text = _numberInput(reading.values[nutrient]);
    }
    _recognized = {for (final nutrient in reading.recognized) nutrient.key};
    final missing = Nutrient.values.length - reading.recognized.length;
    _notice = [
      'Sprawdź odczyt i popraw błędy przed zapisem.',
      if (missing > 0)
        'Nie odczytano wszystkich wartości (brak: $missing). Puste pole oznacza brak danych.',
      if (!reading.baseDetected)
        'Nie znaleziono jednostki odniesienia; przyjęto 100 g.',
    ].join(' ');
    _changed();
  }

  num? get _baseAmount => _positive(_fields['base_amount']!.text);

  num? get _portion => parsePortion(_fields['portion']!.text);

  num? get _eaten {
    if (!_package) return _positive(_fields['amount']!.text);
    final size = _positive(_fields['package_amount']!.text);
    final part = _portion;
    if (size == null || part == null) return null;
    final value = size * part;
    return value > 100000 ? null : (value * 100).round() / 100;
  }

  static num? _positive(String value) {
    final number = _parseNumber(value);
    return number == null || !number.isFinite || number <= 0 || number > 100000
        ? null
        : number;
  }

  Map<Nutrient, num?> get _perBase => {
    for (final nutrient in Nutrient.values)
      nutrient: _parseNumber(_fields[nutrient.key]!.text),
  };

  Future<void> _confirm() async {
    if (!_form.currentState!.validate()) return;
    final eaten = _eaten!;
    _persist?.cancel();
    await _account.saveLabelDraft(_draft);
    setState(() => _saving = true);
    final saved = await _account.saveDiary(
      day: _fields['day']!.text.trim(),
      name: _fields['name']!.text.trim(),
      quantity: eaten,
      unit: _baseUnit,
      nutrition: nutritionForAmount(_perBase, _baseAmount!, eaten),
      origin: 'label',
      finishLabelDraft: true,
    );
    if (!mounted) return;
    if (saved) {
      Navigator.of(context).pop();
      return;
    }
    setState(() {
      _saving = false;
      _notice = 'Nie udało się zapisać wpisu. Szkic pozostał na urządzeniu; spróbuj ponownie.';
    });
  }

  Future<void> _cancel() async {
    final discard = await _confirmDialog(
      context,
      'Odrzucić odczyt?',
      'Szkic etykiety zostanie usunięty, a wpis nie powstanie.',
    );
    if (!discard) return;
    _persist?.cancel();
    _saving = true;
    await _account.discardLabelDraft();
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final busy = _loading || _scanning || _saving || !_account.activeSession;
    final eaten = _eaten;
    final base = _baseAmount;
    return Scaffold(
      backgroundColor: _paper,
      appBar: AppBar(
        backgroundColor: _paper,
        title: const Text('Etykieta produktu'),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
              child: Form(
                key: _form,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const _InlineNote(
                      'Sfotografuj tabelę wartości odżywczych albo wybierz zdjęcie z telefonu. '
                      'Odczyt odbywa się na telefonie, także bez internetu. Zdjęcie nie jest '
                      'zapisywane ani wysyłane, a oryginał w galerii pozostaje bez zmian.',
                    ),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 12,
                      runSpacing: 8,
                      children: [
                        FilledButton.icon(
                          onPressed: busy
                              ? null
                              : () => _scan(LabelSource.camera),
                          icon: const Icon(Icons.photo_camera_outlined),
                          label: const Text('Zrób zdjęcie'),
                        ),
                        OutlinedButton.icon(
                          onPressed: busy
                              ? null
                              : () => _scan(LabelSource.gallery),
                          icon: const Icon(Icons.photo_library_outlined),
                          label: const Text('Wybierz z telefonu'),
                        ),
                      ],
                    ),
                    if (_scanning)
                      const Padding(
                        padding: EdgeInsets.only(top: 12),
                        child: LinearProgressIndicator(),
                      ),
                    if (_resumed && _notice == null)
                      const Padding(
                        padding: EdgeInsets.only(top: 12),
                        child: Text(
                          'Wznowiono niezatwierdzony odczyt etykiety.',
                        ),
                      ),
                    if (_notice != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 12),
                        child: Text(
                          _notice!,
                          key: const ValueKey('label-notice'),
                        ),
                      ),
                    const _SectionHeading(title: 'Produkt'),
                    _field(
                      'name',
                      'Nazwa produktu',
                      validate: (value) =>
                          value == null ||
                              value.trim().isEmpty ||
                              value.length > 500
                          ? 'Wpisz nazwę do 500 znaków.'
                          : null,
                    ),
                    _field('day', 'Data (RRRR-MM-DD)', validate: _dayError),
                    const _SectionHeading(title: 'Wartości z etykiety'),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: _field(
                            'base_amount',
                            'Wartości na',
                            number: true,
                            validate: (value) => _positive(value ?? '') == null
                                ? 'Podaj ilość odniesienia.'
                                : null,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Padding(
                          padding: const EdgeInsets.only(top: 8),
                          child: SegmentedButton<String>(
                            segments: const [
                              ButtonSegment(value: 'g', label: Text('g')),
                              ButtonSegment(value: 'ml', label: Text('ml')),
                            ],
                            selected: {_baseUnit},
                            onSelectionChanged: busy
                                ? null
                                : (value) {
                                    _baseUnit = value.single;
                                    _changed();
                                  },
                          ),
                        ),
                      ],
                    ),
                    for (final nutrient in Nutrient.values)
                      _field(
                        nutrient.key,
                        '${nutrient.label} (${nutrient.unit})',
                        number: true,
                        helper: _recognized.contains(nutrient.key)
                            ? 'Odczytano z etykiety — sprawdź'
                            : 'Puste pole oznacza brak danych',
                        validate: (value) {
                          if (value == null || value.trim().isEmpty) {
                            return null;
                          }
                          final amount = _parseNumber(value);
                          return amount == null ||
                                  !amount.isFinite ||
                                  amount < 0
                              ? 'Wpisz liczbę od zera.'
                              : null;
                        },
                      ),
                    const _SectionHeading(title: 'Zjedzona ilość'),
                    SegmentedButton<bool>(
                      segments: [
                        ButtonSegment(
                          value: false,
                          label: Text('Ilość w $_baseUnit'),
                        ),
                        const ButtonSegment(
                          value: true,
                          label: Text('Część opakowania'),
                        ),
                      ],
                      selected: {_package},
                      onSelectionChanged: busy
                          ? null
                          : (value) {
                              _package = value.single;
                              _changed();
                            },
                    ),
                    if (_package) ...[
                      _field(
                        'package_amount',
                        'Zawartość opakowania ($_baseUnit)',
                        number: true,
                        validate: (value) => _positive(value ?? '') == null
                            ? 'Podaj masę lub objętość opakowania.'
                            : null,
                      ),
                      _field(
                        'portion',
                        'Zjedzona część (np. 1/2, 0,5 lub 50%)',
                        validate: (_) =>
                            _portion == null ? 'Podaj zjedzoną część.' : null,
                      ),
                    ] else
                      _field(
                        'amount',
                        'Zjedzona ilość ($_baseUnit)',
                        number: true,
                        validate: (value) => _positive(value ?? '') == null
                            ? 'Wpisz ilość większą od zera, do 100 000.'
                            : null,
                      ),
                    const SizedBox(height: 12),
                    if (eaten != null && base != null) ...[
                      Text(
                        'Do dziennika: ${_number(eaten)} $_baseUnit',
                        key: const ValueKey('label-eaten'),
                      ),
                      _NutritionSummary([
                        nutritionForAmount(_perBase, base, eaten),
                      ], compact: true),
                    ] else
                      const _InlineNote(
                        'Podaj zjedzoną ilość, aby zobaczyć przeliczenie.',
                      ),
                    const SizedBox(height: 16),
                    FilledButton(
                      onPressed: busy ? null : _confirm,
                      child: const Text('Zatwierdź i zapisz w dzienniku'),
                    ),
                    TextButton(
                      onPressed: busy ? null : _cancel,
                      child: const Text('Odrzuć odczyt'),
                    ),
                    const _InlineNote(
                      'Szkic zapisuje się na bieżąco i wróci po ponownym otwarciu aplikacji, '
                      'dopóki go nie zatwierdzisz, nie odrzucisz albo się nie wylogujesz.',
                    ),
                  ],
                ),
              ),
            ),
    );
  }

  Widget _field(
    String key,
    String label, {
    bool number = false,
    String? helper,
    FormFieldValidator<String>? validate,
  }) => TextFormField(
    key: ValueKey('label-$key'),
    controller: _fields[key],
    enabled: !_saving,
    decoration: InputDecoration(labelText: label, helperText: helper),
    keyboardType: number
        ? const TextInputType.numberWithOptions(decimal: true)
        : null,
    validator: validate,
  );
}

Future<bool> _confirmDialog(
  BuildContext context,
  String title,
  String text,
) async =>
    await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: Text(text),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Wróć'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Odrzuć'),
          ),
        ],
      ),
    ) ??
    false;
