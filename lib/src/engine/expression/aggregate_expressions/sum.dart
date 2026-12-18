import 'package:cql/src/internal.dart';
import 'package:ucum/ucum.dart';

/// The Sum operator returns the sum of non-null elements in the source.
/// If a path is specified, elements with no value for the property specified
/// by the path are ignored.
/// If the source contains no non-null elements, null is returned.
/// If the list is null, the result is null.
/// Signature:
///
/// Sum(argument `List<Integer>`) Integer
/// Sum(argument `List<Long>`) Long
/// Sum(argument `List<Decimal>`) Decimal
/// Sum(argument `List<Quantity>`) Quantity
/// The Long type is a new feature being introduced in CQL 1.5, and has
/// trial-use status.
///
/// Description:
///
/// The Sum operator returns the sum of non-null elements in the source.
///
/// If the source contains no non-null elements, null is returned.
///
/// If the list is null, the result is null.
///
/// The following examples illustrate the behavior of the Sum operator:
///
/// define "DecimalSum": Sum({ 1.0, 2.0, 3.0, 4.0, 5.0 }) // 15.0
/// define "QuantitySum": Sum({ 1.0 'mg', 2.0 'mg', 3.0 'mg', 4.0 'mg', 5.0 'mg' }) // 15.0 'mg'
/// define "SumIsNull": Sum({ null as Quantity, null as Quantity,
///   null as Quantity })
/// define "SumIsAlsoNull": Sum(null as `List<Decimal>`)
class Sum extends AggregateExpression {
  Sum({
    required super.source,
    super.signature,
    super.path,
    super.annotation,
    super.localId,
    super.locator,
    super.resultTypeName,
    super.resultTypeSpecifier,
  });

  factory Sum.fromJson(Map<String, dynamic> json) => Sum(
        source: CqlExpression.fromJson(json['source']! as Map<String, dynamic>),
        signature: json['signature'] == null
            ? null
            : (json['signature'] as List)
                .map(
                  (e) => TypeSpecifierExpression.fromJson(
                    e as Map<String, dynamic>,
                  ),
                )
                .toList(),
        path: json['path'] as String?,
        annotation: json['annotation'] != null
            ? (json['annotation'] as List)
                .map((e) => CqlToElmBase.fromJson(e as Map<String, dynamic>))
                .toList()
            : null,
        localId: json['localId'] as String?,
        locator: json['locator'] as String?,
        resultTypeName: json['resultTypeName'] as String?,
        resultTypeSpecifier: json['resultTypeSpecifier'] != null
            ? TypeSpecifierExpression.fromJson(
                json['resultTypeSpecifier'] as Map<String, dynamic>,
              )
            : null,
      );

  @override
  Map<String, dynamic> toJson() {
    final json = <String, dynamic>{
      'type': type,
      'source': source.toJson(),
    };

    if (signature != null) {
      json['signature'] = signature!.map((e) => e.toJson()).toList();
    }

    if (path != null) {
      json['path'] = path;
    }

    if (annotation != null) {
      json['annotation'] = annotation!.map((e) => e.toJson()).toList();
    }

    if (localId != null) {
      json['localId'] = localId;
    }

    if (locator != null) {
      json['locator'] = locator;
    }

    if (resultTypeName != null) {
      json['resultTypeName'] = resultTypeName;
    }

    if (resultTypeSpecifier != null) {
      json['resultTypeSpecifier'] = resultTypeSpecifier!.toJson();
    }

    return json;
  }

  @override
  String get type => 'Sum';

  @override
  List<String> getReturnTypes(CqlLibrary library) {
    final returnTypes = source.getReturnTypes(library);
    if (returnTypes.isEmpty) {
      return [];
    }
    return [returnTypes.first];
  }

  @override
  Future<dynamic> execute(Map<String, dynamic> context) async {
    final sourceResult = await source.execute(context);
    return sum(sourceResult);
  }

  static dynamic sum(dynamic sourceResult) {
    if (sourceResult == null) {
      return null;
    } else if (sourceResult is List) {
      if (sourceResult.isEmpty) {
        return null;
      }
      sourceResult.removeWhere((e) => e == null);
      if (sourceResult.isEmpty) {
        return null;
      }
      if (sourceResult.every((e) => e is int)) {
        return sourceResult.cast<int>().reduce((a, b) => a + b);
      } else if (sourceResult.every((e) => e is double)) {
        return sourceResult.cast<double>().reduce((a, b) => a + b);
      } else if (sourceResult.every((e) => e is BigInt)) {
        return sourceResult.cast<BigInt>().reduce((a, b) => a + b);
      } else if (sourceResult.every((e) => e is CqlInteger)) {
        return sourceResult
            .cast<CqlInteger>()
            .reduce((a, b) => Add.add(a, b) as CqlInteger);
      } else if (sourceResult.every((e) => e is CqlDecimal)) {
        return sourceResult
            .cast<CqlDecimal>()
            .reduce((a, b) => Add.add(a, b) as CqlDecimal);
      } else if (sourceResult.every((e) => e is CqlLong)) {
        return sourceResult
            .cast<CqlLong>()
            .reduce((a, b) => Add.add(a, b) as CqlLong);
      } else if (sourceResult.every((e) => e is ValidatedQuantity)) {
        // Sum is Add over the list (author's guide, Quantity Operators:
        // aggregates "utilize these basic comparisons and computations"),
        // so a step Add makes null (special units, units that do not
        // convert) makes the Sum null rather than throwing.
        ValidatedQuantity? total;
        for (final q in sourceResult.cast<ValidatedQuantity>()) {
          if (total == null) {
            total = q;
            continue;
          }
          final next = Add.add(total, q);
          if (next is! ValidatedQuantity) return null;
          total = next;
        }
        return total;
      } else {
        throw ArgumentError('Sum operator can only be applied to a List of '
            'int, double, Decimal, or Quantity, '
            'but found ${sourceResult.first.runtimeType}');
      }
    } else {
      throw ArgumentError('Sum operator can only be applied to a List, '
          'but found ${sourceResult.runtimeType}');
    }
  }

  @override
  String toString() => 'Sum { source: $source }';
}
