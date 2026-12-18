import 'package:cql/src/internal.dart';

/// Times operator performs the cartesian product of two lists of tuples.
/// The return type of a Times operator is a tuple with all the components
/// from the tuple types of both arguments.
/// If either argument is null, the result is null.
class Times extends BinaryExpression {
  Times({
    required super.operand,
    super.annotation,
    super.localId,
    super.locator,
    super.resultTypeName,
    super.resultTypeSpecifier,
  });

  factory Times.fromJson(Map<String, dynamic> json) => Times(
        operand: List<CqlExpression>.from(
          (json['operand'] as List<dynamic>).map(
            (dynamic x) => CqlExpression.fromJson(x as Map<String, dynamic>),
          ),
        ),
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
    final data = <String, dynamic>{};
    data['type'] = type;
    data['operand'] = operand.map((e) => e.toJson()).toList();
    if (annotation != null) {
      data['annotation'] = annotation!.map((e) => e.toJson()).toList();
    }
    if (localId != null) {
      data['localId'] = localId;
    }
    if (locator != null) {
      data['locator'] = locator;
    }
    if (resultTypeName != null) {
      data['resultTypeName'] = resultTypeName;
    }
    if (resultTypeSpecifier != null) {
      data['resultTypeSpecifier'] = resultTypeSpecifier!.toJson();
    }
    return data;
  }

  @override
  String get type => 'Times';

  @override
  Future<dynamic> execute(Map<String, dynamic> context) async {
    final left = await operand[0].execute(context);
    final right = await operand[1].execute(context);
    if (left == null || right == null) return null;
    final leftList = left is List ? left : [left];
    final rightList = right is List ? right : [right];
    final results = <Map<String, dynamic>>[];
    for (final l in leftList) {
      for (final r in rightList) {
        // Each result is a tuple (CqlTupleMap), never taken for a
        // resource's JSON.
        final merged = CqlTupleMap();
        if (l is Map<String, dynamic>) {
          merged.addAll(l);
        }
        if (r is Map<String, dynamic>) {
          merged.addAll(r);
        }
        results.add(merged);
      }
    }
    return results;
  }
}
