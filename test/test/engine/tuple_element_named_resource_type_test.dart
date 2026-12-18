import 'package:cql/src/cql_to_elm/library_from_cql.dart';
import 'package:cql/src/internal.dart';
import 'package:test/test.dart';

/// A tuple's elements are its own, whatever they are called. CQL Author's
/// Guide, "Structured Values (Tuples)" (cql.hl7.org/02-authorsguide.html,
/// read 2026-12-17): "Structured values, or tuples, are values that contain
/// named elements, each having a value of some type", and "The values of
/// the elements of a tuple can be accessed using a dot qualifier (.)
/// followed by the name of the element". At run time a tuple was a plain
/// Dart map, the same as a FHIR resource's JSON, and Property told them
/// apart by a key named `resourceType` (property.dart). So a tuple with an
/// element of that name went to the model resolver as if it were a
/// resource, and its elements read as null. Found 2026-12-17 building
/// fhirant's $cql parameters, where a parameter's parts become a tuple and
/// a part may have any name.
void main() {
  test('a Tuple literal with an element named resourceType reads it', () async {
    final library = libraryFromCql('''
library L version '1'
define T: Tuple { resourceType: 'Patient', a: 1 }
define A: T.a
define R: T.resourceType
''');
    final results = await library.execute() as Map<String, dynamic>;
    expect(results['A'], CqlInteger(1));
    expect('${results['R']}', 'Patient');
  });

  test('a tuple a host passes in is read as a tuple', () async {
    final library = libraryFromCql('''
library L version '1'
parameter P Tuple { resourceType String, a Integer }
define A: P.a
''');
    final results = await library.execute({
      'P': CqlTupleMap({'resourceType': 'Patient', 'a': CqlInteger(1)}),
    }) as Map<String, dynamic>;
    expect(results['A'], CqlInteger(1));
  });

  test('a multi-source query row with an alias named resourceType', () async {
    final library = libraryFromCql('''
library L version '1'
define Q: from ({1}) resourceType, ({2}) b return resourceType + b
define Rows: from ({1}) resourceType, ({2}) b
define First: First(Rows).b
''');
    final results = await library.execute() as Map<String, dynamic>;
    expect(results['Q'], [CqlInteger(3)]);
    expect(results['First'], CqlInteger(2));
  });

  // Developer's Guide (cql.hl7.org/03-developersguide.html, read
  // 2026-12-17): a multi-source query with no return clause gives "a list
  // of tuples with an element for each source named the alias for the
  // source", and "if no return clause is specified, duplicates will be
  // eliminated"; return clauses are distinct by default.
  test('multi-source rows hold the aliases only, without let names', () async {
    final library = libraryFromCql('''
library L version '1'
define Rows: from ({1}) A, ({2}) B let C: A + B
''');
    final results = await library.execute() as Map<String, dynamic>;
    final rows = results['Rows'] as List;
    expect(rows, hasLength(1));
    expect((rows.single as Map).keys.toSet(), {'A', 'B'});
  });

  test('equal tuples are one in a distinct result', () async {
    final library = libraryFromCql('''
library L version '1'
define R: from ({1, 1}) X return distinct Tuple { a: X }
define Rows: from ({1, 1}) A, ({2}) B
''');
    final results = await library.execute() as Map<String, dynamic>;
    expect(results['R'] as List, hasLength(1));
    expect(results['Rows'] as List, hasLength(1));
  });

  test('a query over tuples sorts by an element name', () async {
    final library = libraryFromCql('''
library L version '1'
define Earlier: Tuple { a: 99 }
define S: from ({Tuple { a: 2 }, Tuple { a: 1 }, Tuple { a: 3 }}) T sort by a
''');
    final results = await library.execute() as Map<String, dynamic>;
    expect(
      [for (final t in results['S'] as List) (t as Map)['a']],
      [CqlInteger(1), CqlInteger(2), CqlInteger(3)],
    );
  });

  test('ELM Times gives tuples', () async {
    final times = Times(
      operand: [
        Tuple(
          element: [
            TupleElement(name: 'resourceType', value: LiteralString('x')),
            TupleElement(name: 'a', value: LiteralInteger(1)),
          ],
        ),
        Tuple(element: [TupleElement(name: 'b', value: LiteralInteger(2))]),
      ],
    );
    final result = await times.execute(<String, dynamic>{}) as List;
    expect(result.single, isA<CqlTupleMap>());
    expect((result.single as Map)['a'], CqlInteger(1));
  });

  // Author's Guide, Sorting (cql.hl7.org/02-authorsguide.html, read
  // 2026-12-17): "the properties that can be specified within the sort
  // clause are determined by the result type of the query".
  test('sort by applies to the result of the return clause', () async {
    final library = libraryFromCql('''
library L version '1'
define S: from ({Tuple{a: 2, b: 1}, Tuple{a: 1, b: 2}}) T
  return Tuple{a: T.b} sort by a
define C: from ({Tuple{a: 1, b: 5}, Tuple{a: 3, b: 2}}) T
  return Tuple{c: T.b} sort by c
define D: from ({3, 1, 2}) X return X + 10 sort desc
''');
    final results = await library.execute() as Map<String, dynamic>;
    expect(
      [for (final t in results['S'] as List) (t as Map)['a']],
      [CqlInteger(1), CqlInteger(2)],
    );
    expect(
      [for (final t in results['C'] as List) (t as Map)['c']],
      [CqlInteger(2), CqlInteger(5)],
    );
    expect(results['D'], [CqlInteger(13), CqlInteger(12), CqlInteger(11)]);
  });

  test('tuples holding equal lists are one in a distinct result', () async {
    final library = libraryFromCql('''
library L version '1'
define R: from ({1, 1}) X return distinct Tuple { a: {X} }
define Rows: from ({{1}, {1}}) A, ({2}) B
define All: from ({1, 1}) X return all Tuple { a: X }
''');
    final results = await library.execute() as Map<String, dynamic>;
    expect(results['R'] as List, hasLength(1));
    expect(results['Rows'] as List, hasLength(1));
    expect(results['All'] as List, hasLength(2));
  });
}
