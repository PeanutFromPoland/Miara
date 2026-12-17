import 'package:app/data/account_models.dart';
import 'package:app/label/label_reading.dart';
import 'package:flutter_test/flutter_test.dart';

List<OcrLine> _plain(String text) => [
  for (final line in text.split('\n')) OcrLine(line),
];

OcrLine _box(String text, double left, double top) =>
    OcrLine(text, left: left, top: top, right: left + 120, bottom: top + 20);

void main() {
  const parser = LabelParser();

  test('reads a typical Polish nutrition table per 100 g', () {
    final reading = parser.parse(
      _plain('''
Wartość odżywcza w 100 g
Wartość energetyczna 1550 kJ / 370 kcal
Tłuszcz 12 g
w tym kwasy tłuszczowe nasycone 5,2 g
Węglowodany 55 g
w tym cukry 30 g
Białko 8,1 g
Sól 0,5 g'''),
    );
    expect(reading.baseAmount, 100);
    expect(reading.baseUnit, 'g');
    expect(reading.baseDetected, isTrue);
    expect(reading.values, {
      Nutrient.kcal: 370,
      Nutrient.fat: 12,
      Nutrient.carbohydrates: 55,
      Nutrient.protein: 8.1,
    });
  });

  test('joins columns split by OCR into one row by position', () {
    final reading = parser.parse([
      _box('Wartość odżywcza', 0, 0),
      _box('100 ml', 200, 0),
      _box('Energia', 0, 40),
      _box('kJ/kcal 270/64', 200, 42),
      _box('Tłuszcz', 0, 80),
      _box('3,5 g', 200, 79),
      _box('Węglowodany', 0, 120),
      _box('4,7 g', 200, 121),
      _box('w tym cukry', 0, 160),
      _box('4,7 g', 200, 160),
      _box('Białko', 0, 200),
      _box('3,2 g', 200, 201),
    ]);
    expect(reading.baseUnit, 'ml');
    expect(reading.values[Nutrient.kcal], 64);
    expect(reading.values[Nutrient.fat], 3.5);
    expect(reading.values[Nutrient.carbohydrates], 4.7);
    expect(reading.values[Nutrient.protein], 3.2);
  });

  test('missing values stay unknown and kJ-only energy is converted', () {
    final reading = parser.parse(
      _plain('Energia 1046 kJ\nTłuszcz <0,5 g\nNieczytelne'),
    );
    expect(reading.values[Nutrient.kcal], 250);
    expect(reading.values[Nutrient.fat], 0.5);
    expect(reading.values[Nutrient.protein], isNull);
    expect(reading.values[Nutrient.carbohydrates], isNull);
    expect(reading.baseDetected, isFalse);
    expect(reading.recognized, {Nutrient.kcal, Nutrient.fat});
  });

  test('unreadable text gives an empty reading, never zeros', () {
    final reading = parser.parse(_plain('Skład: mleko, kultury bakterii'));
    expect(reading.isEmpty, isTrue);
  });

  test('half of a 250 g package at 100 kcal/100 g is 125 kcal (ADR-020)', () {
    final part = parsePortion('1/2')!;
    expect(parsePortion('50%'), part);
    expect(parsePortion('0,5'), part);
    expect(parsePortion('0'), isNull);
    final eaten = 250 * part;
    expect(eaten, 125);
    final nutrition = nutritionForAmount(
      {Nutrient.kcal: 100, Nutrient.protein: null},
      100,
      eaten,
    );
    expect(nutrition[Nutrient.kcal], 125);
    expect(nutrition[Nutrient.protein], isNull);
  });
}
