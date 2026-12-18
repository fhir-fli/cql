import 'dart:io';

import 'package:test/test.dart';

import 'suite.dart';

/// Runs every test in HL7's CQL test suite (see suite.dart).
///
/// `known_failures.tsv` lists the tests this engine failed when the runner
/// was added (2026-12-18), with the failure seen then. Those are not yet
/// fixed and not yet checked one by one against the spec; HL7's suite can
/// itself be wrong. A listed test must still fail, the same way, and every
/// other test must pass, so a fix, a regression, a change in how a test
/// fails or a new upstream test each turns this red until the list is
/// updated. Tests for another CQL version than [engineCqlVersion] are
/// skipped, as HL7's runner skips them (`dart run tool/hl7_cql_tests_report.dart`
/// writes the current results).
void main() {
  final known = <String, String>{
    for (final line in File('test/test/hl7_cql_tests/known_failures.tsv')
        .readAsLinesSync()
        .where((l) => l.trim().isNotEmpty))
      line.split('\t').first: line.split('\t').skip(1).join('\t'),
  };
  final tests = loadSuite();

  test('the suite and the known-failure list agree on test names', () {
    final ids = {for (final t in tests) t.id};
    expect(ids, hasLength(tests.length), reason: 'test ids are unique');
    expect(known.keys.where((k) => !ids.contains(k)), isEmpty);
  });

  // The runner itself: a wrong expected value and a missing error fail.
  group('runner', () {
    test('a wrong expected value fails', () async {
      final r = await runTest(
        Hl7CqlTest(
          file: 'Runner',
          group: 'Self',
          name: 'WrongOutput',
          expression: '1 + 1',
          invalid: null,
          outputs: ['3'],
        ),
      );
      expect(r.passed, isFalse);
    });
    test('an expression that should fail but does not, fails', () async {
      final r = await runTest(
        Hl7CqlTest(
          file: 'Runner',
          group: 'Self',
          name: 'NoError',
          expression: '1 + 1',
          invalid: 'true',
          outputs: const [],
        ),
      );
      expect(r.passed, isFalse);
    });
    test('1.0 and 1.00 are the same Decimal; 1 and 1.0 are not', () async {
      Future<bool> run(String e, String o) async => (await runTest(
            Hl7CqlTest(
              file: 'Runner',
              group: 'Self',
              name: e,
              expression: e,
              invalid: null,
              outputs: [o],
            ),
          ))
              .passed;
      expect(await run('1.0', '1.00'), isTrue);
      expect(await run('1', '1.0'), isFalse);
    });
    test('a Quantity keeps its unit; a DateTime its offset', () async {
      Future<bool> run(String e, String o) async => (await runTest(
            Hl7CqlTest(
              file: 'Runner',
              group: 'Self',
              name: e,
              expression: e,
              invalid: null,
              outputs: [o],
            ),
          ))
              .passed;
      expect(await run("1 'g'", "1000 'mg'"), isFalse);
      expect(await run("1.0 'g'", "1 'g'"), isTrue);
      expect(
        await run('@2012-01-01T10:00:00+05:00', '@2012-01-01T05:00:00Z'),
        isFalse,
      );
      expect(
        await run('@2012-01-01T10:00:00Z', '@2012-01-01T10:00:00+00:00'),
        isTrue,
      );
    });
    test('tests for another CQL version are not run', () {
      Hl7CqlTest at(String? version, String? versionTo) => Hl7CqlTest(
            file: 'Runner',
            group: 'Self',
            name: 'V',
            expression: '1',
            invalid: null,
            outputs: ['1'],
            version: version,
            versionTo: versionTo,
          );
      expect(notApplicable(at('1.0', null)), isNull);
      expect(notApplicable(at('2.0', null)), isNotNull);
      expect(notApplicable(at(null, '1.3')), isNotNull);
      expect(notApplicable(at(null, '1.5.3')), isNull);
    });
  });

  for (final t in tests) {
    test(t.id, () async {
      final skip = notApplicable(t);
      if (skip != null) {
        markTestSkipped(skip);
        return;
      }
      final r = await runTest(t);
      if (known.containsKey(t.id)) {
        expect(
          r.passed,
          isFalse,
          reason: '${t.id} now passes: take it out of known_failures.tsv',
        );
        // The same failure as recorded, so a change in how it fails shows.
        expect(r.detail, known[t.id], reason: '${t.id} fails differently');
      } else {
        expect(r.passed, isTrue, reason: r.detail);
      }
    });
  }
}
