// Runs HL7's CQL test suite and writes one line per test, as it goes, to
// the TSV named on the command line (default hl7_cql_tests_results.tsv):
// id, PASS/FAIL/NOT RUN, detail. Run from the package root:
//   dart run tool/hl7_cql_tests_report.dart <out.tsv>
import 'dart:io';

import '../test/test/hl7_cql_tests/suite.dart';

Future<void> main(List<String> args) async {
  final out = File(args.isEmpty ? 'hl7_cql_tests_results.tsv' : args.first)
      .openSync(mode: FileMode.write)
    ..writeStringSync('id\tresult\tdetail\n');
  final tests = loadSuite();
  var passed = 0;
  var notRun = 0;
  for (final t in tests) {
    final skip = notApplicable(t);
    final String result;
    final String detail;
    if (skip != null) {
      notRun++;
      (result, detail) = ('NOT RUN', skip);
    } else {
      final r = await runTest(t);
      if (r.passed) passed++;
      (result, detail) = (r.passed ? 'PASS' : 'FAIL', r.detail);
    }
    out
      ..writeStringSync('${t.id}\t$result\t${detail.replaceAll('\t', ' ')}\n')
      ..flushSync();
  }
  out.closeSync();
  stdout.writeln(
    '$passed of ${tests.length - notRun} passed; $notRun not run '
    '(CQL version)',
  );
}
