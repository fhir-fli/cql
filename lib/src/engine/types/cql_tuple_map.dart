import 'dart:collection';

import 'package:collection/collection.dart';

/// A tuple's value at run time: its elements by name, in the order given.
///
/// CQL Author's Guide, "Structured Values (Tuples)"
/// (cql.hl7.org/02-authorsguide.html, read 2026-12-17): "Structured values,
/// or tuples, are values that contain named elements, each having a value
/// of some type", read with "a dot qualifier (.) followed by the name of
/// the element".
///
/// It is a [Map], as tuples were before, so code that reads a tuple as a
/// map still works. It is its own type so that a tuple is never taken for
/// a FHIR resource's JSON, which is a map too: Property used to tell the
/// two apart by a key named `resourceType`, so a tuple with an element of
/// that name went to the model resolver and its elements read as null.
/// A host passing a tuple in (a parameter whose value has parts) wraps it
/// in this class.
class CqlTupleMap extends MapBase<String, dynamic> {
  /// A tuple with [elements], copied in their order.
  CqlTupleMap([Map<String, dynamic>? elements])
      : _elements = <String, dynamic>{...?elements};

  final Map<String, dynamic> _elements;

  @override
  dynamic operator [](Object? key) => _elements[key];

  @override
  void operator []=(String key, dynamic value) => _elements[key] = value;

  @override
  void clear() => _elements.clear();

  @override
  Iterable<String> get keys => _elements.keys;

  @override
  dynamic remove(Object? key) => _elements.remove(key);

  /// The same element names, each element equal, lists and maps by their
  /// contents (so a distinct query result and a `Set` keep one of equal
  /// tuples; Dart maps and lists compare by identity).
  // A tuple is a value (CQL equality is by element), and the engine only
  // fills one while building it; MapBase keeps it mutable for the code
  // that treats tuples as maps.
  @override
  // ignore: avoid_equals_and_hash_code_on_mutable_classes
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    if (other is! CqlTupleMap || other.length != length) return false;
    for (final MapEntry(:key, :value) in _elements.entries) {
      if (!other.containsKey(key) || !_deep.equals(other[key], value)) {
        return false;
      }
    }
    return true;
  }

  @override
  // ignore: avoid_equals_and_hash_code_on_mutable_classes
  int get hashCode => Object.hashAllUnordered(
        _elements.entries.map((e) => Object.hash(e.key, _deep.hash(e.value))),
      );

  static const DeepCollectionEquality _deep = DeepCollectionEquality();
}
