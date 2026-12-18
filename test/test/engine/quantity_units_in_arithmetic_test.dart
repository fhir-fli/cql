import 'package:cql/src/cql_to_elm/library_from_cql.dart';
import 'package:test/test.dart';
import 'package:ucum/ucum.dart';

/// Quantity arithmetic and units, CQL 2.0.0 (cql.hl7.org/R2, read
/// 2026-12-17).
///
/// Appendix B, Add: "The unit of the result will be the most granular unit
/// of either input. Attempting to operate on quantities with invalid or
/// special units will result in a null." Subtract says the same; Multiply,
/// Divide, Modulo and TruncatedDivide give null for special units too.
/// Author's guide, Unit Conversion: "if f <= 1, A is the most granular; if
/// f > 1, B is the most granular." Special units are UCUM's (§21 ■1).
void main() {
  Future<Map<String, dynamic>> run(String defines) async {
    final library = libraryFromCql('library T\n$defines');
    return await library.execute() as Map<String, dynamic>;
  }

  String show(Object? v) =>
      v is ValidatedQuantity ? "${v.value.asUcumDecimal()} '${v.unit}'" : '$v';

  test('sums and differences are in the more granular unit', () async {
    final r = await run('''
define "MCm": 1 'm' + 1 'cm'
define "CmM": 1 'cm' + 1 'm'
define "MMinusCm": 1 'm' - 1 'cm'
define "KgG": 1 'kg' + 500 'g'
define "Same": 2 'mg' + 3 'mg'
define "SameSize": 1 'mL' + 1 'cm3'
''');
    expect(show(r['MCm']), "101 'cm'");
    expect(show(r['CmM']), "101 'cm'");
    expect(show(r['MMinusCm']), "99 'cm'");
    expect(show(r['KgG']), "1500 'g'");
    expect(show(r['Same']), "5 'mg'");
    // f = 1: A (the left unit) is the most granular.
    final same = r['SameSize'] as ValidatedQuantity;
    expect(same.unit, 'mL');
    expect(num.parse(same.value.asUcumDecimal()), 2);
  });

  test('any arithmetic on a special unit is null', () async {
    final r = await run('''
define "CelK": 37 'Cel' + 1 'K'
define "KCel": 1 'K' + 37 'Cel'
define "CelCel": 37 'Cel' + 1 'Cel'
define "CelMinus": 37 'Cel' - 1 'Cel'
define "FF": 98.6 '[degF]' + 1 '[degF]'
define "PH": 7.4 '[pH]' - 0.1 '[pH]'
define "Times": 2 'Cel' * 2
define "TimesQ": 2 'Cel' * 2 'm'
define "Div": 4 'Cel' / 2
define "DivQ": 4 'Cel' / 2 'Cel'
define "Mod": 5 'Cel' mod 2 'Cel'
define "TDiv": 5 'Cel' div 2 'Cel'
''');
    for (final name in [
      'CelK',
      'KCel',
      'CelCel',
      'CelMinus',
      'FF',
      'PH',
      'Times',
      'TimesQ',
      'Div',
      'DivQ',
      'Mod',
      'TDiv',
    ]) {
      expect(r[name], isNull, reason: '$name: ${show(r[name])}');
    }
  });

  test('comparing temperatures still works', () async {
    final r = await run('''
define "Eq": 23 'Cel' = 73.4 '[degF]'
''');
    expect('${r['Eq']}', 'true');
  });
}
