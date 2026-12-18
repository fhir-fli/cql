import 'dart:io';

import 'package:cql/src/cql_to_elm/library_from_cql.dart';
import 'package:cql/src/internal.dart';
import 'package:ucum/ucum.dart';
import 'package:xml/xml.dart';

/// HL7's CQL test suite (https://github.com/cqframework/cql-tests), read
/// straight from its published XML in `cql-tests/` (the commit is in
/// `cql-tests/SOURCE`; refresh with `tool/update_hl7_cql_tests.sh`).
///
/// Each test has a CQL `expression` and either an expected `output` (itself
/// CQL, a literal or selector) or `invalid="true"`/`"semantic"`, meaning
/// translation or evaluation must fail (testSchema.xsd, InvalidType). As in
/// HL7's runner (cqframework/cql-tests-runner, run-test-core.ts: "All four
/// error kinds (syntax, semantic, execution, true) are treated alike"), an
/// expected failure passes when the engine fails in any way.
///
/// The expected output is evaluated by this engine as its own define, and
/// the two values are compared by kind and value (see [sameValue]).
const suiteDir = 'test/test/hl7_cql_tests/cql-tests';

class Hl7CqlTest {
  Hl7CqlTest({
    required this.file,
    required this.group,
    required this.name,
    required this.expression,
    required this.invalid,
    required this.outputs,
    this.version,
    this.versionTo,
  });

  final String file;
  final String group;
  final String name;
  final String expression;

  /// `false`, `true`, `semantic`, `syntax` or `execution`; null when absent.
  final String? invalid;
  final List<String> outputs;

  /// The CQL version that introduced what the test checks, and the last
  /// version it applies to (testSchema.xsd).
  final String? version;
  final String? versionTo;

  String get id => '$file/$group/$name';
  bool get expectsError => invalid != null && invalid != 'false';
}

List<Hl7CqlTest> loadSuite([String dir = suiteDir]) {
  final tests = <Hl7CqlTest>[];
  final files = Directory(dir)
      .listSync()
      .whereType<File>()
      .where((f) => f.path.endsWith('.xml'))
      .toList()
    ..sort((a, b) => a.path.compareTo(b.path));
  for (final f in files) {
    final doc = XmlDocument.parse(f.readAsStringSync());
    final fileName = f.uri.pathSegments.last.replaceAll('.xml', '');
    for (final group in doc.rootElement.findElements('group')) {
      for (final t in group.findElements('test')) {
        final expr = t.getElement('expression');
        if (expr == null) {
          throw StateError(
            '$fileName ${t.getAttribute('name')}: no expression (a library '
            'test, which the suite did not have when this runner was '
            'written)',
          );
        }
        tests.add(
          Hl7CqlTest(
            file: fileName,
            group: group.getAttribute('name') ?? '',
            name: t.getAttribute('name') ?? '',
            expression: expr.innerText.trim(),
            invalid: expr.getAttribute('invalid'),
            outputs: [
              for (final o in t.findElements('output')) o.innerText.trim(),
            ],
            version: t.getAttribute('version'),
            versionTo: t.getAttribute('versionTo'),
          ),
        );
      }
    }
  }
  return tests;
}

/// The CQL version this engine is held to: HL7's runner's default
/// (cql-tests-runner, README: `CqlVersion` "1.5"; run-test-core.ts skips a
/// test whose `version` is later or whose `versionTo` is earlier).
const engineCqlVersion = '1.5';

int compareVersions(String a, String b) {
  final pa = a.trim().split('.').map((n) => int.tryParse(n) ?? 0).toList();
  final pb = b.trim().split('.').map((n) => int.tryParse(n) ?? 0).toList();
  for (var i = 0; i < pa.length || i < pb.length; i++) {
    final x = i < pa.length ? pa[i] : 0;
    final y = i < pb.length ? pb[i] : 0;
    if (x != y) return x < y ? -1 : 1;
  }
  return 0;
}

/// Why [t] does not apply to a CQL [engineCqlVersion] engine, or null.
String? notApplicable(Hl7CqlTest t) {
  if (t.version != null && compareVersions(engineCqlVersion, t.version!) < 0) {
    return 'test version ${t.version} is later than CQL $engineCqlVersion';
  }
  if (t.versionTo != null &&
      compareVersions(engineCqlVersion, t.versionTo!) > 0) {
    return 'test versionTo ${t.versionTo} is earlier than CQL '
        '$engineCqlVersion';
  }
  return null;
}

/// A model resolver for a run with no data model: the suite uses only
/// System types, so any call to it is reported as a failure. The engine
/// asks for a resolver before it evaluates `is` even on a System type
/// (2026-12-18), which without one fails tests that never need a model.
class _NoModel implements ModelResolver {
  @override
  dynamic noSuchMethod(Invocation i) =>
      throw UnsupportedError('no data model in this run: ${i.memberName}');
}

class Hl7CqlResult {
  Hl7CqlResult(this.test, {required this.passed, required this.detail});
  final Hl7CqlTest test;
  final bool passed;

  /// Why it failed, or how an expected error showed itself; one line.
  final String detail;
}

Hl7CqlResult _pass(Hl7CqlTest t, [String detail = '']) =>
    Hl7CqlResult(t, passed: true, detail: detail);

Hl7CqlResult _fail(Hl7CqlTest t, String detail) =>
    Hl7CqlResult(t, passed: false, detail: detail);

List<CqlToElmError> _errorsOf(CqlLibrary library) => (library.annotation ?? [])
    .whereType<CqlToElmError>()
    .where((e) => e.errorSeverity == ErrorSeverity.error)
    .toList();

String _oneLine(Object? o) {
  final s = o.toString().replaceAll(RegExp(r'\s+'), ' ');
  return s.length > 300 ? '${s.substring(0, 300)}…' : s;
}

/// Some operators hand back an exception as their value instead of throwing
/// it; that is the engine failing all the same.
bool _isFailure(dynamic v) => v is Exception || v is Error;

Future<Hl7CqlResult> runTest(Hl7CqlTest t) async {
  if (!t.expectsError && t.outputs.length != 1) {
    return _fail(
      t,
      'runner: ${t.outputs.length} outputs; this runner compares one',
    );
  }
  // One library per test, so one failure cannot take down another.
  final source = StringBuffer()
    ..writeln("library T version '1'")
    ..writeln('define "Actual": ${t.expression}');
  if (!t.expectsError) {
    source.writeln('define "Expected": ${t.outputs.single}');
  }
  CqlLibrary library;
  try {
    library = libraryFromCql(source.toString());
  } catch (e) {
    return t.expectsError
        ? _pass(t, 'translation threw')
        : _fail(t, 'translation threw: ${_oneLine(e)}');
  }
  final errors = _errorsOf(library);
  if (errors.isNotEmpty) {
    if (t.expectsError) return _pass(t, 'translation error');
    final msg = errors.map((e) => '${e.startLine}: ${e.message}').join('; ');
    // Line 2 is the expression, line 3 the expected output.
    return _fail(t, 'translation error: ${_oneLine(msg)}');
  }
  Map<String, dynamic> results;
  try {
    results = await library.execute(null, _NoModel()) as Map<String, dynamic>;
  } catch (e) {
    return t.expectsError
        ? _pass(t, 'evaluation threw')
        : _fail(t, 'evaluation threw: ${_oneLine(e)}');
  }
  final actual = results['Actual'];
  if (t.expectsError) {
    return _isFailure(actual)
        ? _pass(t, 'returned an exception')
        : _fail(t, 'expected an error, got ${_oneLine(describe(actual))}');
  }
  final expected = results['Expected'];
  // A null or failed expected value from anything but the literal null
  // means the engine could not evaluate the expected output itself; a
  // match against it would prove nothing.
  if (_isFailure(expected) ||
      (expected == null && t.outputs.single != 'null')) {
    return _fail(
      t,
      'expected output "${t.outputs.single}" evaluated to '
      '${_oneLine(describe(expected))}; got ${_oneLine(describe(actual))}',
    );
  }
  // The expected output is evaluated by this same engine, so a literal it
  // reads wrong would match an answer that is wrong the same way. A
  // literal expected output must read back as itself.
  final misread = _misreadLiteral(t.outputs.single, expected);
  if (misread != null) {
    return _fail(t, 'expected output literal read as $misread');
  }
  if (_isFailure(actual)) {
    return _fail(t, 'returned an exception: ${_oneLine(actual)}');
  }
  if (sameValue(actual, expected)) return _pass(t);
  return _fail(
    t,
    'expected ${_oneLine(describe(expected))}, '
    'got ${_oneLine(describe(actual))}',
  );
}

/// Same kind and same value. Lists in order (CQL list equality is
/// ordered); tuples by element names and values; a Decimal by its exact
/// numeric value, so 1.0, 1.00 and 1e0 are one value (HL7's runner
/// compares numbers); intervals and concepts by their parts; everything
/// else by the runtime type's own `==`.
bool sameValue(dynamic a, dynamic b) {
  if (a == null || b == null) return a == null && b == null;
  if (a is List && b is List) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (!sameValue(a[i], b[i])) return false;
    }
    return true;
  }
  if (a is Map && b is Map) {
    if (a.length != b.length) return false;
    for (final k in a.keys) {
      if (!b.containsKey(k) || !sameValue(a[k], b[k])) return false;
    }
    return true;
  }
  // An interval's runtime type carries its point type as a Dart type
  // argument, which a selector and an operator may fill in differently
  // (CqlInterval<dynamic> and CqlInterval<CqlInteger>).
  if (a is CqlInterval && b is CqlInterval) {
    return a.lowClosed == b.lowClosed &&
        a.highClosed == b.highClosed &&
        sameValue(a.low, b.low) &&
        sameValue(a.high, b.high);
  }
  // CqlConcept's own == compares its code lists by identity (2026-12-18),
  // so two equal concepts are never ==.
  if (a is CqlConcept && b is CqlConcept) {
    return a.display == b.display && sameValue(a.codes, b.codes);
  }
  if (a.runtimeType != b.runtimeType) return false;
  if (a is CqlDecimal && b is CqlDecimal) {
    return _exactDecimal(a.valueString) == _exactDecimal(b.valueString);
  }
  // The runtime types' own == is CQL equality: a Quantity converts units
  // (1 'g' = 1000 'mg') and a DateTime compares instants across offsets.
  // HL7's runner compares the value and the unit as written, and a date
  // or time with its precision and offset, so these compare the parts.
  if (a is ValidatedQuantity && b is ValidatedQuantity) {
    return a.unit == b.unit &&
        _exactDecimal(a.value.asUcumDecimal()) ==
            _exactDecimal(b.value.asUcumDecimal());
  }
  if (a is CqlDateTimeBase || a is CqlTime) {
    return _temporalText('$a') == _temporalText('$b');
  }
  return a == b;
}

/// A date or time as text with its fraction of a second written to three
/// digits (`.1`, `.10` and `.100` are all 100 milliseconds; a CQL time's
/// fraction is milliseconds) and `Z` written as the offset `+00:00` it
/// stands for, so each value has one text. A DateTime with a time but no
/// offset is read at UTC, as HL7's runner reads it at its evaluation
/// offset, UTC by default (cql-tests-runner datetime-comparison.ts and
/// run-test-core.ts).
String _temporalText(String s) {
  final t = s
      .replaceFirstMapped(
        RegExp(r'\.(\d{1,3})(?!\d)'),
        (m) => '.${m[1]!.padRight(3, '0')}',
      )
      .replaceFirst(RegExp(r'Z$'), '+00:00');
  final dateTimeNoOffset =
      RegExp(r'^@?-?\d{4}-\d{2}-\d{2}T\d[\d:.]*$').hasMatch(t);
  return dateTimeNoOffset ? '$t+00:00' : t;
}

/// How the engine read [text] when it is a single Integer, Long, Decimal,
/// Date, DateTime or Time literal and the value does not print as the
/// literal (null when it reads back, or is not such a literal).
String? _misreadLiteral(String text, dynamic value) {
  final t = text.trim();
  if (RegExp(r'^-?\d+(\.\d+)?$').hasMatch(t)) {
    if (value is CqlDecimal) {
      return _exactDecimal(value.valueString) == _exactDecimal(t)
          ? null
          : describe(value);
    }
    if (value is CqlInteger || value is CqlLong) {
      return '$value' == t ? null : describe(value);
    }
    return null;
  }
  if (RegExp(r'^-?\d+L$').hasMatch(t) && value is CqlLong) {
    return '${value}L' == t ? null : describe(value);
  }
  if (t.startsWith('@') && !t.contains(' ')) {
    if (value is CqlDateTimeBase || value is CqlTime) {
      // `@2012-10-06T` is a DateTime at day precision; it prints without
      // the T.
      final literal = t
          .substring(1)
          .replaceFirst(RegExp('^T'), '')
          .replaceFirst(RegExp(r'T$'), '');
      return _temporalText('$value') == _temporalText(literal)
          ? null
          : describe(value);
    }
  }
  return null;
}

/// A decimal's exact value as `<digits>e<power of ten>` without trailing
/// zeros, so `1.0`, `1.00` and `1e0` are one value and `1e-8` is
/// `0.00000001`. The digits are never parsed into a double.
String? _exactDecimal(String? s) {
  if (s == null) return null;
  final m = RegExp(r'^([+-]?)(\d*)(?:\.(\d*))?(?:[eE]([+-]?\d+))?$')
      .firstMatch(s.trim());
  if (m == null) return s;
  final frac = m.group(3) ?? '';
  var exp = int.parse(m.group(4) ?? '0') - frac.length;
  var digits = BigInt.parse('0${m.group(2) ?? ''}$frac');
  if (digits == BigInt.zero) return '0';
  final ten = BigInt.from(10);
  while (digits % ten == BigInt.zero) {
    digits ~/= ten;
    exp++;
  }
  return '${m.group(1) == '-' ? '-' : ''}${digits}e$exp';
}

String describe(dynamic v) {
  if (v == null) return 'null';
  if (v is List) return '{${v.map(describe).join(', ')}}';
  if (v is Map) {
    final parts = v.entries.map((e) => '${e.key}: ${describe(e.value)}');
    return 'Tuple{${parts.join(', ')}}';
  }
  return '${v.runtimeType}($v)';
}
