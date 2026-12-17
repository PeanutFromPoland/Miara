import '../data/account_models.dart';

/// Linia tekstu rozpoznana przez OCR wraz z położeniem na obrazie.
///
/// Położenie pozwala złożyć wiersz tabeli, gdy silnik OCR rozdzieli nazwę
/// składnika i wartość na osobne bloki (typowe dla tabel z kolumnami).
class OcrLine {
  const OcrLine(
    this.text, {
    this.left = 0,
    this.top = 0,
    this.right = 0,
    this.bottom = 0,
  });

  final String text;
  final double left;
  final double top;
  final double right;
  final double bottom;

  bool get hasBox => bottom > top;
  double get centerY => (top + bottom) / 2;
  double get height => bottom - top;
}

/// Odczyt tabeli wartości odżywczych: wartości dla jednostki odniesienia.
///
/// Brak wartości to `null` (nieznana), nigdy zero.
class LabelReading {
  const LabelReading({
    required this.baseAmount,
    required this.baseUnit,
    required this.values,
    required this.baseDetected,
  });

  final num baseAmount;
  final String baseUnit;
  final Map<Nutrient, num?> values;
  final bool baseDetected;

  bool get isEmpty => values.values.every((value) => value == null);
  Set<Nutrient> get recognized => {
    for (final entry in values.entries)
      if (entry.value != null) entry.key,
  };
}

const _number = r'(\d+(?:[.,]\d+)?)';

/// Parser polskich (i angielskich) tabel wartości odżywczych.
///
/// Wynik zawsze wymaga sprawdzenia przez użytkownika (ADR-007, ADR-019).
class LabelParser {
  const LabelParser();

  LabelReading parse(List<OcrLine> lines) {
    final cleaned = [
      for (final line in lines)
        if (line.text.trim().isNotEmpty) line,
    ];
    final all = cleaned.map((line) => normalize(line.text)).join('\n');
    final base = _base(all);
    final values = <Nutrient, num?>{
      for (final nutrient in Nutrient.values) nutrient: null,
    };

    final energyRows = <String>[];
    for (final line in cleaned) {
      final text = normalize(line.text);
      final nutrient = _nutrientOf(text);
      if (nutrient == null || values[nutrient] != null) continue;
      final row = _row(line, cleaned);
      if (nutrient == Nutrient.kcal) {
        energyRows.add(row);
        values[nutrient] = _kcal(row);
      } else {
        values[nutrient] = _firstAmount(_afterKeyword(row, nutrient));
      }
    }
    // Energia bywa rozbita na osobne linie („1550 kJ” / „370 kcal”).
    values[Nutrient.kcal] ??= _kcal(all);
    // Tylko kJ: przeliczenie 1 kcal = 4,184 kJ.
    for (final row in [...energyRows, all]) {
      if (values[Nutrient.kcal] != null) break;
      final kj = RegExp('$_number\\s*kj').firstMatch(row);
      final value = kj == null ? null : _parse(kj.group(1)!);
      if (value != null) values[Nutrient.kcal] = (value / 4.184).round();
    }

    return LabelReading(
      baseAmount: base?.$1 ?? 100,
      baseUnit: base?.$2 ?? 'g',
      values: values,
      baseDetected: base != null,
    );
  }

  /// Małe litery bez polskich znaków diakrytycznych; ujednolicone odstępy.
  static String normalize(String text) {
    const map = {
      'ą': 'a',
      'ć': 'c',
      'ę': 'e',
      'ł': 'l',
      'ń': 'n',
      'ó': 'o',
      'ś': 's',
      'ź': 'z',
      'ż': 'z',
    };
    final lower = text.toLowerCase();
    final buffer = StringBuffer();
    for (final char in lower.split('')) {
      buffer.write(map[char] ?? char);
    }
    return buffer
        .toString()
        // Częste pomyłki OCR w liczbach: „O” zamiast zera w „1O0 g”.
        .replaceAllMapped(RegExp(r'(?<=\d)o|o(?=\d)'), (_) => '0')
        .replaceAll(RegExp(r'[ \t]+'), ' ')
        .trim();
  }

  static Nutrient? _nutrientOf(String text) {
    // Wiersze podrzędne („w tym cukry”, „kwasy tłuszczowe nasycone”) pomijamy.
    if (RegExp(
          r'^(w tym|of which|kwas|nasyc|cukr|sugar|saturat|blonnik|fib|sol\b|salt)',
        ).hasMatch(text) ||
        (RegExp(r'kwasy tluszcz|nasycon').hasMatch(text) &&
            !RegExp(r'^(tluszcz|fat\b)').hasMatch(text))) {
      return null;
    }
    if (RegExp(r'energ|kcal|\bkj\b').hasMatch(text)) return Nutrient.kcal;
    if (RegExp(r'tluszcz|\bfat\b').hasMatch(text)) return Nutrient.fat;
    if (RegExp(r'weglowodan|carbohydrate').hasMatch(text)) {
      return Nutrient.carbohydrates;
    }
    if (RegExp(r'bialk|protein').hasMatch(text)) return Nutrient.protein;
    return null;
  }

  static const _keywords = {
    Nutrient.fat: r'(tluszcz\w*|fat)',
    Nutrient.carbohydrates: r'(weglowodan\w*|carbohydrates?)',
    Nutrient.protein: r'(bialk\w*|protein)',
  };

  static String _afterKeyword(String row, Nutrient nutrient) {
    final match = RegExp(_keywords[nutrient]!).firstMatch(row);
    return match == null ? row : row.substring(match.end);
  }

  /// Wiersz tabeli: linia z nazwą i linie na tej samej wysokości po prawej.
  static String _row(OcrLine line, List<OcrLine> lines) {
    if (!line.hasBox) return normalize(line.text);
    final tolerance = line.height * 0.6;
    final same =
        lines
            .where(
              (other) =>
                  identical(other, line) ||
                  (other.hasBox &&
                      other.left >= line.left &&
                      (other.centerY - line.centerY).abs() <= tolerance),
            )
            .toList()
          ..sort((a, b) => a.left.compareTo(b.left));
    return same.map((other) => normalize(other.text)).join(' ');
  }

  static num? _firstAmount(String text) {
    final match = RegExp('<?\\s*$_number\\s*(g|mg)?\\b').firstMatch(text);
    if (match == null) return null;
    final value = _parse(match.group(1)!);
    if (value == null) return null;
    return match.group(2) == 'mg' ? value / 1000 : value;
  }

  static num? _kcal(String text) {
    // „1550 kJ / 370 kcal”, „370 kcal”.
    final kcal = RegExp('$_number\\s*kcal').firstMatch(text);
    if (kcal != null) return _parse(kcal.group(1)!);
    // „Energia kJ/kcal 1550/370”.
    final pair = RegExp(
      'kj\\s*/\\s*kcal[^\\d]*$_number\\s*(?:kj)?\\s*/\\s*$_number',
    ).firstMatch(text);
    if (pair != null) return _parse(pair.group(2)!);
    // „kcal 370”.
    final after = RegExp('kcal\\s*:?\\s*$_number').firstMatch(text);
    return after == null ? null : _parse(after.group(1)!);
  }

  static (num, String)? _base(String text) {
    final match = RegExp(r'100\s*(g|ml)\b').firstMatch(text);
    return match == null ? null : (100, match.group(1)!);
  }

  static num? _parse(String value) {
    final parsed = num.tryParse(value.replaceAll(',', '.'));
    return parsed == null || !parsed.isFinite ? null : parsed;
  }
}

/// Część opakowania: „1/2”, „0,5”, „50%”, „1” (całe).
num? parsePortion(String? value) {
  final text = (value ?? '').trim().replaceAll(',', '.').replaceAll(' ', '');
  if (text.isEmpty) return null;
  num? result;
  final fraction = RegExp(r'^(\d+(?:\.\d+)?)/(\d+(?:\.\d+)?)$')
      .firstMatch(text);
  if (fraction != null) {
    final a = num.parse(fraction.group(1)!);
    final b = num.parse(fraction.group(2)!);
    result = b == 0 ? null : a / b;
  } else if (text.endsWith('%')) {
    final percent = num.tryParse(text.substring(0, text.length - 1));
    result = percent == null ? null : percent / 100;
  } else {
    result = num.tryParse(text);
  }
  return result == null || !result.isFinite || result <= 0 || result > 100
      ? null
      : result;
}

/// Wartości odżywcze zjedzonej ilości wyliczone z wartości na jednostkę
/// odniesienia. Brakujące wartości pozostają nieznane.
Nutrition nutritionForAmount(
  Map<Nutrient, num?> perBase,
  num baseAmount,
  num eaten,
) {
  final factor = eaten / baseAmount;
  return Nutrition({
    for (final nutrient in Nutrient.values)
      nutrient: perBase[nutrient] == null
          ? null
          : _round(perBase[nutrient]! * factor),
  });
}

num _round(num value) => (value * 100).round() / 100;
