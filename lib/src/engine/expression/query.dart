import 'package:cql/src/internal.dart';

/// The Query operator represents a clause-based query.
class Query extends CqlExpression {
  Query({
    required this.source,
    this.let,
    this.relationship,
    this.where,
    this.returnClause,
    this.sort,
    this.aggregate,
    super.annotation,
    super.localId,
    super.locator,
    super.resultTypeName,
    super.resultTypeSpecifier,
  });

  factory Query.fromJson(Map<String, dynamic> json) => Query(
        source: List<AliasedQuerySource>.from(
          (json['source'] as List).map(
            (x) => AliasedQuerySource.fromJson(x as Map<String, dynamic>),
          ),
        ),
        let: json['let'] == null
            ? null
            : List<LetClause>.from(
                (json['let'] as List)
                    .map((x) => LetClause.fromJson(x as Map<String, dynamic>)),
              ),
        relationship: json['relationship'] == null
            ? null
            : List<RelationshipClause>.from(
                (json['relationship'] as List).map(
                  (x) => RelationshipClause.fromJson(x as Map<String, dynamic>),
                ),
              ),
        where: json['where'] == null
            ? null
            : CqlExpression.fromJson(json['where'] as Map<String, dynamic>),
        returnClause: json['return'] == null
            ? null
            : ReturnClause.fromJson(json['return'] as Map<String, dynamic>),
        sort: json['sort'] == null
            ? null
            : SortClause.fromJson(json['sort'] as Map<String, dynamic>),
        aggregate: json['aggregate'] == null
            ? null
            : AggregateClause.fromJson(
                json['aggregate'] as Map<String, dynamic>,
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
  List<LetClause>? let;
  List<RelationshipClause>? relationship;
  ReturnClause? returnClause;
  SortClause? sort;
  AggregateClause? aggregate;
  List<AliasedQuerySource> source;
  CqlExpression? where;

  @override
  Map<String, dynamic> toJson() {
    final val = <String, dynamic>{
      'type': type,
      'source': source.map((x) => x.toJson()).toList(),
    };
    void writeNotNull(String key, dynamic value) {
      if (value != null) {
        val[key] = value;
      }
    }

    writeNotNull('let', let?.map((e) => e.toJson()).toList());
    writeNotNull('relationship', relationship?.map((e) => e.toJson()).toList());
    writeNotNull('where', where?.toJson());
    writeNotNull('return', returnClause?.toJson());
    writeNotNull('sort', sort?.toJson());
    writeNotNull('aggregate', aggregate?.toJson());
    writeNotNull('annotation', annotation?.map((e) => e.toJson()).toList());
    writeNotNull('localId', localId);
    writeNotNull('locator', locator);
    writeNotNull('resultTypeName', resultTypeName);
    writeNotNull('resultTypeSpecifier', resultTypeSpecifier?.toJson());
    return val;
  }

  @override
  String get type => 'Query';

  @override
  List<String> getReturnTypes(CqlLibrary library) {
    final returnTypes = <String>[];
    for (final s in source) {
      returnTypes.addAll(s.getReturnTypes(library));
    }
    return returnTypes.toSet().toList();
  }

  @override
  Future<dynamic> execute(Map<String, dynamic> context) async {
    // 1) Build the Cartesian product of all sources
    var rows = <Map<String, dynamic>>[{}]; // ← start with a single, empty map
    // Track if source was originally a singleton (non-list) value
    var singletonSource = false;
    for (final src in source) {
      final dynamic rawValue = await src.expression.execute(context);
      if (rawValue == null) return null;
      if (rawValue is! Iterable) singletonSource = true;
      final listValue = rawValue is Iterable ? rawValue : [rawValue];

      final newRows = <Map<String, dynamic>>[];
      for (final row in rows) {
        for (final element in listValue) {
          // clone the existing row and add this source's alias → element
          final newRow = Map<String, dynamic>.from(row)..[src.alias] = element;
          newRows.add(newRow);
        }
      }
      rows = newRows;
    }

    // 2) LET clauses
    if (let != null) {
      for (final clause in let!) {
        for (final row in rows) {
          final execCtx = <String, dynamic>{}
            ..addAll(context)
            ..addAll(row);
          final v = await clause.expression.execute(execCtx);
          row[clause.identifier] = v;
        }
      }
    }

    // 3) RELATIONSHIP clauses (With/Without)
    if (relationship != null) {
      for (final rel in relationship!) {
        final relList = await rel.expression.execute(context);
        if (relList == null || relList is! Iterable) {
          if (rel is With) {
            rows = [];
          }
          continue;
        }

        final filtered = <Map<String, dynamic>>[];
        for (final row in rows) {
          var hasMatch = false;
          for (final relElement in relList) {
            if (rel.suchThat != null) {
              final execCtx = <String, dynamic>{}
                ..addAll(context)
                ..addAll(row)
                ..[rel.alias] = relElement;
              final cond = await rel.suchThat!.execute(execCtx);
              if (cond == true ||
                  (cond is CqlBoolean && cond.valueBoolean == true)) {
                hasMatch = true;
                break;
              }
            } else {
              hasMatch = true;
              break;
            }
          }

          if (rel is With && hasMatch) {
            filtered.add(row);
          } else if (rel is Without && !hasMatch) {
            filtered.add(row);
          }
        }
        rows = filtered;
      }
    }

    // 4) WHERE filter
    if (where != null) {
      final filtered = <Map<String, dynamic>>[];
      for (final row in rows) {
        final execCtx = <String, dynamic>{}
          ..addAll(context)
          ..addAll(row);
        final dynamic cond = await where!.execute(execCtx);
        if (cond == true || (cond is CqlBoolean && cond.valueBoolean == true)) {
          filtered.add(row);
        }
      }
      rows = filtered;
    }

    // 5a) AGGREGATE fold (mutually exclusive with return clause). The rows
    // are folded in sort order.
    if (aggregate != null) {
      if (sort != null && sort!.by.isNotEmpty) {
        rows = await _sorted(
          context,
          rows,
          [for (final row in rows) row[source.first.alias]],
        );
      }
      // Optional distinct on source rows — deduplicate on all source aliases
      if (aggregate!.distinct) {
        final aliases = source.map((s) => s.alias).toList();
        final seen = <String>{};
        rows = rows.where((row) {
          final key = aliases.map((a) => '${row[a]}').join('\x00');
          return seen.add(key);
        }).toList();
      }

      // Initialize accumulator
      dynamic accumulator = aggregate!.starting != null
          ? await aggregate!.starting!.execute(context)
          : null;

      // Fold over rows
      for (final row in rows) {
        final execCtx = <String, dynamic>{}
          ..addAll(context)
          ..addAll(row)
          ..[aggregate!.identifier] = accumulator;
        accumulator = await aggregate!.expression.execute(execCtx);
      }
      return accumulator;
    }

    // 5b) RETURN projection, then SORT, then DISTINCT. The sort applies to
    // the query's results: "the properties that can be specified within
    // the sort clause are determined by the result type of the query ...
    // Because the sort applies after the query results have been
    // determined, alias references are neither required nor allowed in the
    // sort" (CQL Author's Guide, Sorting, read 2026-12-17). Until
    // 2026-12-17 the rows were sorted before the return clause, so a sort
    // on an element only the result has did nothing.
    var result = <dynamic>[];
    if (returnClause != null) {
      for (final row in rows) {
        final execCtx = <String, dynamic>{}
          ..addAll(context)
          ..addAll(row);
        final res = await returnClause!.expression.execute(execCtx);
        result.add(res);
      }
    } else if (source.length == 1) {
      // No return clause with single source: the source elements.
      final alias = source.first.alias;
      for (final row in rows) {
        result.add(row[alias]);
      }
    } else {
      // No return clause with multiple sources: "a list of tuples with an
      // element for each source named the alias for the source" (CQL
      // Developer's Guide, read 2026-12-17). The row also holds the let
      // clauses' names, which are not elements of the result.
      for (final row in rows) {
        result
            .add(CqlTupleMap({for (final s in source) s.alias: row[s.alias]}));
      }
    }
    if (sort != null && sort!.by.isNotEmpty) {
      final order = await _sorted(
        context,
        [for (var n = 0; n < rows.length; n++) n],
        result,
        rowsForContext: rows,
      );
      result = [for (final n in order) result[n]];
    }
    // "if no return clause is specified, duplicates will be eliminated"
    // (Developer's Guide); a return clause removes them when distinct.
    if (returnClause == null && source.length > 1) {
      return result.toSet().toList();
    }
    if (returnClause != null && (returnClause!.distinct ?? false)) {
      return result.toSet().toList();
    }

    // For singleton sources, return the scalar result or null if filtered out
    if (singletonSource) {
      if (result.length == 1) {
        return result.first;
      }
      if (result.isEmpty) {
        return null;
      }
    }

    return result;
  }

  /// [items] in sort order: each keyed by the sort items over its result
  /// value in [values] (same index). A `sort by` name is an element of that
  /// value (ContextKey.sortRow); [rowsForContext], when given, also puts
  /// each row's aliases in scope, as before 2026-12-17, for expressions that
  /// still name one.
  Future<List<T>> _sorted<T>(
    Map<String, dynamic> context,
    List<T> items,
    List<dynamic> values, {
    List<Map<String, dynamic>>? rowsForContext,
  }) async {
    final keyLists = <List<Comparable<dynamic>?>>[];
    final descending = sort!.by
        .map(
          (spec) =>
              spec.direction == SortDirection.desc ||
              spec.direction == SortDirection.descending,
        )
        .toList();

    for (var n = 0; n < items.length; n++) {
      final value = values[n];
      final execCtx = <String, dynamic>{}
        ..addAll(context)
        ..addAll(rowsForContext?[n] ?? items[n] as Map<String, dynamic>)
        ..[r'$this'] = value
        ..[ContextKey.sortRow] = {r'$result': value};
      final keys = <Comparable<dynamic>?>[];
      for (final spec in sort!.by) {
        dynamic rawKey;
        if (spec is ByExpression) {
          rawKey = await spec.expression.execute(execCtx);
        } else if (spec is ByColumn) {
          rawKey = spec.path.split('.').fold<dynamic>(
                value,
                (curr, key) => curr is Map<String, dynamic> ? curr[key] : null,
              );
        } else if (spec is ByDirection) {
          // A bare direction sorts by the result value itself.
          rawKey = value;
        } else {
          throw ArgumentError('Unknown SortByItem type: ${spec.type}');
        }
        // A System String sorts by its text (2026-10-06).
        if (rawKey is CqlString) rawKey = rawKey.valueString;
        if (rawKey != null && rawKey is! Comparable) {
          throw ArgumentError('Sort key must be Comparable');
        }
        keys.add(rawKey as Comparable?);
      }
      keyLists.add(keys);
    }

    // Sort using the precomputed keys
    final indices = List<int>.generate(items.length, (i) => i)
      ..sort((i, j) {
        final k1 = keyLists[i];
        final k2 = keyLists[j];
        for (var idx = 0; idx < k1.length; idx++) {
          final a = k1[idx];
          final b = k2[idx];
          final cmp = (a == null && b == null)
              ? 0
              : (a == null ? -1 : (b == null ? 1 : a.compareTo(b)));
          if (cmp != 0) {
            return descending[idx] ? -cmp : cmp;
          }
        }
        return 0;
      });
    return [for (final idx in indices) items[idx]];
  }

  @override
  String toString() {
    return 'Query(source: $source, let: $let, relationship: $relationship, '
        'where: $where, returnClause: $returnClause, sort: $sort, '
        'aggregate: $aggregate)';
  }
}
