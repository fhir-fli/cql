import 'package:collection/collection.dart';

import 'package:cql/src/internal.dart';

/// Expression that references an unresolved or resolved identifier.
class IdentifierRef extends Ref {
  IdentifierRef({
    required super.name,
    super.libraryName,
    super.annotation,
    super.localId,
    super.locator,
    super.resultTypeName,
    super.resultTypeSpecifier,
  });

  factory IdentifierRef.fromJson(Map<String, dynamic> json) {
    final name = json['name'];
    if (name == null) {
      throw ArgumentError('JSON name cannot be null');
    }

    return IdentifierRef(
      name: name as String,
      libraryName: json['libraryName'] as String?,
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
  }

  @override
  String get type => 'IdentifierRef';

  @override
  Map<String, dynamic> toJson() {
    final val = super.toJson();
    return val;
  }

  @override
  Future<dynamic> execute(Map<String, dynamic> context) async {
    // Cross-library resolution: if libraryName is set, resolve from the
    // included lib
    if (libraryName != null) {
      final cacheKey = '$libraryName.$name';
      if (context.containsKey(cacheKey)) {
        return context[cacheKey];
      }
      final library = context['library'];
      if (library is CqlLibrary) {
        final includedLib = await library.resolveIncludedLibrary(libraryName!);
        if (includedLib != null) {
          // Check statements first
          final def = includedLib.statements?.def
              .firstWhereOrNull((d) => d.name == name);
          if (def != null) {
            final savedLibrary = context['library'];
            context['library'] = includedLib;
            final result = await def.expression?.execute(context);
            context['library'] = savedLibrary;
            context[cacheKey] = result;
            return result;
          }
          // Check valueset definitions
          final vsDef = includedLib.valueSets?.def
              .firstWhereOrNull((d) => d.name == name);
          if (vsDef != null) {
            final result = CqlValueSet.fromValueSetDef(vsDef);
            context[cacheKey] = result;
            return result;
          }
          // Check code definitions (null when the library has none).
          final codeDef = includedLib.resolveCodeRef(name);
          if (codeDef != null) {
            context[cacheKey] = codeDef;
            return codeDef;
          }
          // Then the concept definitions, resolved with their codes in the
          // included library (2026-10-07: `Common.testConcept` answered
          // null, cql-engine IncludedConceptRefTest).
          final concept = await ConceptRef(name: name, libraryName: libraryName)
              .execute(context);
          if (concept != null) {
            context[cacheKey] = concept;
            return concept;
          }
        }
      }
      return null;
    }

    // A `sort by` name is an element of the row being sorted, before any
    // definition or other value of that name (ContextKey.sortRow).
    final sortRow = context[ContextKey.sortRow];
    if (sortRow is Map<String, dynamic>) {
      final mr = getModelResolver(context);
      for (final val in sortRow.values) {
        final map = _elementsOf(val, mr);
        if (map != null && map.containsKey(name)) return map[name];
      }
    }

    // Direct lookup in context
    if (context.containsKey(name)) {
      return context[name];
    }

    // Lazy evaluation: if the name matches a library expression definition,
    // evaluate it now (handles forward references).
    final library = context['library'];
    if (library is CqlLibrary && library.statements != null) {
      for (final def in library.statements!.def) {
        if (def.name == name) {
          final result = await def.expression?.execute(context);
          context[name] = result;
          return result;
        }
      }
    }

    // In sort/return clauses, identifiers implicitly resolve against source
    // elements. The context has aliased entries like {'O': <observation>}.
    // Try each aliased resource (raw FHIR JSON or a typed model object) and
    // see if it carries the property.
    final mr = getModelResolver(context);
    for (final entry in context.entries) {
      final map = _elementsOf(entry.value, mr);
      if (map != null && map.containsKey(name)) {
        return map[name];
      }
    }

    return null;
  }

  /// [val]'s elements by name: a tuple's own (CqlTupleMap), a resource's
  /// JSON, or what the model resolver gives for a model object.
  static Map<String, dynamic>? _elementsOf(dynamic val, ModelResolver? mr) {
    if (val is CqlTupleMap) return val;
    if (val is Map<String, dynamic> && val.containsKey('resourceType')) {
      return val;
    }
    return mr?.toElementMap(val);
  }
}
