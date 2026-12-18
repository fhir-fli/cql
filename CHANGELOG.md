# Changelog

## [0.9.2]

A tuple is its own value at run time, never taken for a FHIR resource.

- **A tuple's elements read by name, whatever the name.** A tuple was a
  plain map, the same as a resource's JSON, and Property sent any map with
  a `resourceType` key to the model resolver: `Tuple { resourceType: 'x',
  a: 1 }.a` failed. Tuples are now `CqlTupleMap` (still a `Map`), from
  tuple selectors, multi-source queries and ELM `Times`; a host passing a
  tuple in (a parameter with parts) wraps it in one. CQL Author's Guide,
  "Structured Values (Tuples)": tuples "are values that contain named
  elements", read "using a dot qualifier (.) followed by the name of the
  element".
- **A multi-source query with no return clause** gives one tuple per row
  with an element per source alias, duplicates removed (Developer's
  Guide: "a list of tuples with an element for each source named the
  alias for the source"; "if no return clause is specified, duplicates
  will be eliminated"). Rows carried the `let` names too, and kept
  duplicates.
- **Equal tuples are one in a distinct result**: `from ({1, 1}) X return
  distinct Tuple { a: X }` gave two tuples (maps compared by identity);
  elements that are lists compare by content.
- **A query sorts its results, after the return clause.** Author's
  Guide, Sorting: "the properties that can be specified within the sort
  clause are determined by the result type of the query ... the sort
  applies after the query results have been determined". Rows were sorted
  before the return clause, so `return Tuple{c: T.b} sort by c` did not
  sort, and `from ({Tuple{a: 2}, Tuple{a: 1}}) T sort by a` was left
  unsorted. Not fixed: a definition or `let` with the same name as the
  sort element still wins (the translator resolves it first).

## [0.9.1]

Two fixes to quantity arithmetic, from the released CQL 2.0.0
(cql.hl7.org/R2). Requires ucum 0.10.1.

- **Sums and differences are in the more granular unit.** Appendix B, Add:
  "The unit of the result will be the most granular unit of either input."
  `1 'm' + 1 'cm'` is 101 'cm' (was 1.010 'm'); `1 'kg' + 500 'g'` is
  1500 'g'.
- **Arithmetic on a UCUM special unit is null.** Appendix B, under Add,
  Subtract, Multiply, Divide, Modulo and TruncatedDivide: "Attempting to
  operate on quantities with invalid or special units will result in a
  null." `37 'Cel' + 1 'K'` was -235.15 'Cel' and `37 'Cel' + 1 'Cel'` was
  38 'Cel'; both are null, as is any `+ - * / mod div` with Cel, [degF],
  [pH] or another special unit. Chapter 4 of the same release says a
  run-time error for Add and Subtract; this follows Appendix B.
  Comparisons are unchanged: `23 'Cel' = 73.4 '[degF]'` is true. What
  Appendix B builds from Add and Subtract follows them: `width` and `Size`
  ("end - start") and `expand` ("adding the per") give null or nothing for
  a special unit, and `Sum` (aggregates "utilize these basic ...
  computations") is null where a step is null, instead of throwing.
  `collapse`, defined by overlap and meeting, still merges temperature
  intervals.
- **Calendar years and months convert only to each other** (Appendix B,
  Equal: conversion between years or months and days or below "results in
  null"). `1 year + 1 day` was 1.0027 'year' and is null; `1 year + 1 'a'`
  is null; `1 year + 1 month` is 13 'month'.

## [0.9.0]

Breaking: an identifier nothing declares is now a translation error (see
below), and ucum 0.10.0 is required.

- **Requires ucum 0.10.0**, its port of Ucum-java 1.0.11 and 1.0.12. The
  CQL suite's `2 'm' * 10 '/d'` and `convert '+10 'A'' to Quantity` work
  as before; ucum fixed both after its port first broke them.
- **An identifier nothing declares is a translation error, and its define is Null.** The reference translator reports "Could not resolve identifier X in the current library." and writes the define as `Null`; this translator wrote an `IdentifierRef` with no error, which evaluated to null at run time. A misspelled define in a `case` therefore silently chose the wrong branch (orbweaver CPG probe, 2026-11-09: a 3 kg neonate got two suppositories instead of one). Now both match the reference, measured on the same sources against cqframework/cql-translation-service: an unknown name, and an implicit element name in `where` or `return`, are errors; a forward reference and `sort by a` are not. Over the 32 CQL files in this package's tests and 104 CQL files in fhir_r4/r5/r6_cql and cicada, the only new error is `Common` in cqf-engine's MeasureA.cql, which has no include for it and which the reference reports identically. Names qualified by an include alias are not yet checked: the included library is loaded asynchronously at run time.
- **An aggregate accumulator is a `QueryLetRef`**, as the reference translator writes it (`({ 1, 2, 3 }) N aggregate R starting 1: R * N`); it was an `IdentifierRef`.

## [0.8.0]

Breaking: every string operator answers a `CqlString` (not a Dart
`String`); `Successor`/`Predecessor` at a type's bound answer null where
they threw; Variance of quantities keeps the elements' unit. Where the CQL
reference and the Java engine's suite disagree, this release follows the
reference and the majority of the three reference engines (Java,
JavaScript cql-execution, Firely .NET), each case cited in its test.

- **Variance and PopulationVariance over quantities keep the elements' unit** (#31, reversing #20). CQL reference 09-b's example is `Variance({ 1.0 'mg', … 5.0 'mg' }) // 2.5 'mg'`; the JavaScript cql-execution engine (`finalizeAggregateResult`, first item's unit) and Firely's .NET SDK (`new CqlQuantity(varianceVal, stdDev.unit)`) do the same, read from their main branches 2026-10-07. Only the Java engine squares and canonicalizes the unit (its suite expects `0 'm6'` for millilitres, the squared value lost below 8 decimals); #20 had followed it against the spec. The value is computed in the mean's unit, at the Decimal scale of 8.
- **`expand` over quantity intervals converts a `per` in another unit into the interval's unit** (#30). CQL reference 09-b, Expand: "For intervals of quantities, the semantics of quantity arithmetic and comparison apply, including unit conversion." Until now the per stayed in its own unit and the predecessor subtracted 1 of the interval's unit, so `expand { Interval[2 'g', 2.003 'g'] } per 1 'mg'` threw "Invalid Interval". The spec gives no precision rule for the converted per; the reference engine's answer comes from UCUM decimal arithmetic (1 'mg' in g is `0.0010`, four places; 1 'g' in mg is `1000`), so the sub-interval highs sit one unit of that precision below the next start: `Interval[2 'g', 2.0009 'g'], Interval[2.0010 'g', 2.0019 'g'], Interval[2.0020 'g', 2.0029 'g']`, as the cqf CqlTestSuite expects. A boundary already on the per's grid is kept as written (`2999 'mg'`, not `2999.0`). A per whose unit does not convert answers null.
- **A conditional's `Interval<Date>` branches become `Interval<DateTime>` beside one; a let name is a `QueryLetRef`; an interval boundary takes its model conversion** (#29). CQL Developer's Guide "Type Inference of Conditional Expressions": a later branch convertible to the inferred type takes it, and Date → DateTime is implicit (Table 3-J). The reference translator writes the converted interval as `ToDateTime` of the source's `low`/`high` with the source's `lowClosed`/`highClosed` as the closed-indicator expressions, and types a null branch `as Interval<DateTime>`; this translator now writes the same (QICoreCommon `toInterval`/`abatementInterval`, FHIRCommon `ToInterval`/`ToAbatementInterval`). `Interval` writes `lowClosed`/`highClosed` only when no closed-indicator expression is present (expression.xsd defaults them to true). A `let` identifier used as a fluent receiver (`raceEx.extensions('ombCategory')`) is written `QueryLetRef`, and `QueryLetRef` is a `Ref`. A model-typed interval boundary takes its declared conversion (`FHIRHelpers.ToDateTime(condition.recordedDate)`). FHIRCommon and QICoreCommon are exact: every reference file in `test/test/exercises/` and `test/test/cql_to_elm_tests/` now is, bar the Time deviation in CqlTypesTest.
- **`=` and `~` over a model-typed operand insert the model's declared implicit conversion** (#28). CQL Developer's Guide §3.5.3 lets a data model declare implicit conversions; the FHIR 4.0.1 modelinfo declares 264 (`FHIR.CodeableConcept → System.Concept` via `FHIRHelpers.ToConcept`, `FHIR.AdministrativeGender → System.String` via `ToString`…). A model-typed operand beside a System-typed one (a literal, a code or concept reference, a converted value) is now wrapped as the reference translator writes: `FHIRHelpers.ToString(Patient.gender) = 'male'`, `FHIRHelpers.ToConcept(Patient.maritalStatus) ~ ToConcept("Married")`. Two model values, or a model value beside an alias whose type is unknown, compare as they are. A query with a `return` now carries its result type, so an alias over it is typed. Exercises05 and Exercises08 are exact against the reference; QICoreCommon's differing nodes fall from 73 to 47.
- **Numeric promotion reads the translator's own type inference; a bare model type name takes the model's namespace** (#27). `strength.value * 1000` writes `ToDecimal` on the 1000 (the Quantity define's `value` is Decimal); a function operand typed `DomainResource` is written `{http://hl7.org/fhir}DomainResource`. Exercises03 is exact; FHIRCommon 75 → 41 differing nodes, QICoreCommon 110 → 73.
- **Nulls under the list operators are typed; the type of a constructor, a define and a Quantity element is known** (#26). A null list source of `IndexOf`, `Skip`, `Tail` or `Take` is written `As(Null, List<Any>)`, the element operand of `IndexOf` over a typed list `As(Null, T)`, a null beside `DateTime(…)` in a list is typed DateTime. CqlListOperatorsTest is exact; 16 of the 17 reference files are.
- **A concept reference resolves in an included library** (#25): `ConceptRef` and `IdentifierRef` with a library name read that library's concepts.
- **`AgeInWeeksAt`, `AgeInHoursAt`, `AgeInMinutesAt`, `AgeInSecondsAt` dispatch** (#24); they were parsed and never evaluated.
- **Eight answers set to the CQL reference** (#23): `ToString` needs no model over System values; a property of null is null; `Successor`/`Predecessor` at a type's bound answer null (CQL reference 09-b; the cqf error suite expects a throw, pinned); the union of two typed nulls is `{}`; a closed null boundary contains its point (`Interval[null, 5]` contains 1 is true, open is null); `concept = code` converts the code to a concept first; `Length` of a single value promotes it to a list; a Decimal literal keeps its written scale (`1.50` is not `1.5`).
- **The indexer reads a `CqlString`** (#22): `'abc'[1]` answered null once strings became `CqlString`.
- **`Property` reads the elements of System composites** (#21): `.value`/`.unit` of a Quantity, `.code`/`.system`/`.display` of a Code, `.codes` of a Concept, `.low`/`.high` of an Interval, `.numerator`/`.denominator` of a Ratio, in that order (CQL reference 09-b, Types).
- **Every ELM reader and writer checked against the schema and the reference translator's output, after the Literal fix below turned up its siblings.** Two censuses (`tool/elm_census/`) and three sweep tests: every one of the 17 reference ELM files in `test/test/cql_to_elm_tests` loads and reloads unchanged (two did not load at all), every translated CQL source reloads unchanged and executes to the same values (five did not survive a reload), and each reader accepts what `expression.xsd` / `clinicalexpression.xsd` let a producer omit. Fixed: `AggregateClause.distinct` was cast as a required bool (schema: optional, default false; the reference translator omits it on 8 of 13 clauses); `Convert` required both `toType` and `toTypeSpecifier` (schema: either); `Split.separator`, `Aggregate.initialValue`, `Concept.code`, `Quantity.unit` (default `'1'`, CQL reference 09-b) and the n-ary operators' `operand` were cast as required (schema: optional); the top-level reader did not dispatch `OnOrAfter` (so `CqlIntervalOperatorsTest` could not reload), nor the engine's own `Skip` and `Take`; `OperatorExpression.fromJson` read `Concatenate` only as `Contactenate`; `LiteralDateTime.toJson` dropped the timezone offset, so `@2013-01-02T00:00:00.000Z` reloaded as a local time; `LiteralDecimal.toJson` threw a `RangeError` on a literal with more than 21 significant digits (now written as its source text, as the reference does; `CqlArithmeticFunctionsTest` and `ValueLiteralsAndSelectors` translate); the interval literal classes wrote no `type` and Literal objects for their closures, so nothing could read them (now the ELM `Interval` shape). Not changed: `FunctionRef.name`, `QueryLetRef.name`, `Repeat.scope`, `Total.scope`, `ByColumn.path` are schema-optional strings the engine still requires, since a ref without a name has no meaning. Two translator defects stay pinned in the tests: `CqlDateTimeOperatorsTest` (null cast in the timing visitor) and `CqlTypesTest` (`24:59:59.999` refused as a time).
- **Variance and PopulationVariance over quantities keep the reference engine's squared, canonicalized unit** (#20; #17 had changed them to the CQL reference 09-b example's unsquared `2.5 'mg'`). The reference engine's conformance suite (cqf-engine CqlTestSuite.cql: "The unit of the variance is the unit of the sequence elements squared", `Variance_q2 = 2.5 'm2'`, `0 'm6'` for ml) and the spec example disagree; the engine follows the reference implementation, measured by the suite's 1,789 cases (5 of them had failed). Both sources are cited beside the code and the tests.
- **One string representation: every string operator answers a System String (`CqlString`) and reads either a `CqlString` or a bare Dart `String`** (#18). Measured 2026-10-06 with the June 2026 fhir_r4_cql suite: `+`, `&`, Concatenate, Combine, ReplaceMatches and the String literal answered bare Dart Strings while Upper, Lower, Substring and the rest answered `CqlString`, and StartsWith, EndsWith, Matches, Split, PositionOf, LastPositionOf, Length, Min, Max, the comparisons, a query's sort key, ToDate, ToDateTime, ToLong, ToDecimal, ToQuantity, ToConcept and Equivalent accepted only the bare String. One shared `textOf` reads both. Combine over anything but a list of strings is now a run-time error (`CqlException`, carried as the define's value) instead of an `ArgumentError` that stopped the whole library: that one define had stopped the CqlTestSuite's 1,789 cases.
- **All 291 of Grey's original engine cases, verbatim** (#17), with ten expectations set to the CQL reference's examples (Variance 2.5, StdDev 1.58113883, Decimal scale 8, SingletonFrom's run-time error). They found: any library with a `define function` threw (the FunctionDef was evaluated as a statement); Today/TimeOfDay rendered the request timestamp in UTC; Concatenate answered a bare Dart String.
- **Grey's original per-operator engine tests are back** (#16). 93 cases under `test/test/engine/original/`, one file per operator, with the titles and assertions as written in 2025 (`fhir_r4_cql/test/engine/expression`); the 2026-02-10 consolidation had dropped 82 of 262 named cases, and 50 of those covered operators nothing else exercised. Two engine defects they found: `Start`/`End` required a ModelResolver before looking at a System value, so `start of Interval[1, 5]` threw; and the JSON reader built `NullExpression` for a `Null` node while the translator and every null check in the engine use `LiteralNull`, so `Interval[null, null]` reloaded as an unbounded interval. `CqlIntervalOperatorsTest` now executes without a model and the reload test compares it.
- **Grey's translator harness is back, and the reference comparison is exact** (#9, #10). `test/test/exercises/` translates each of the 14 CQL/ELM pairs the original `fhir_r4_cql/lib/main.dart` harness held and compares the written ELM with the reference tree with `DeepCollectionEquality`; the 17-pair conformance test does the same instead of matching type strings and a 50% node-type threshold. Named exclusions, applied to both sides: `annotation`, empty arrays (every list in the schema is optional), and the test suite's own `skipped` / "Translation Error" cases. A file not yet equal is pinned at its first differing path, and a pin fails once the file matches.
- **The translator writes what the reference translator writes**, measured against those 31 files (#10–#15): the context retrieve's templateId from the model info (QUICK → the QICore profile); operands and query aliases hide library-level names; comment `@tags` become the define's Annotation; `cast … as` is strict and a cast is never wrapped at the cast, the operator inserts the model's conversion; an unqualified type in `is`/`as` resolves to the operand's choice member of that name; `a.b` over an operand, alias, let, define or parameter is a Property; bare nulls are typed from a sibling (Boolean under the logical operators, the list type on the list side of `contains`/`in`); Integer literals keep their source text and are promoted with ToDecimal wherever a Decimal is required; an Integer list under Avg goes through a query, a Decimal list stays bare; set operators cast only lists of different element types; `on or after` is SameOrAfter (ELM has no OnOrAfter); `Concept { codes: Code {…} }` promotes with ToList; `exists null` types the null as List<Any>. Twelve of the 17 reference files and ten of the 12 referenced harness files are exact.
- **Translation errors are recorded on the library, never thrown** (#6). A date, datetime or time literal no calendar holds (`@T24:59:59.999`) and a define with a syntax error inside it each become a `CqlToElmError` annotation with a `Null` in place; the rest of the library translates. The parser's listener records ELM `CqlToElmError` (it recorded this package's own `ErrorAnnotation`, which a caller filtering on the ELM type did not see). `CqlTime` refuses `:60` seconds and more than three fraction digits (CQL Developer's Guide Table 3-G). Every CQL source in the test suite now translates.
- **`DateTime` writes its `timezoneOffset` whatever its precision** (#4): it was written only after a `millisecond`, so `@2017-03-12T01:00:00-07:00` lost its offset on every write (24 reference nodes).
- **`Interval` reads and writes `lowClosedExpression` and `highClosedExpression`** (#5), the schema's optional closed-indicator expressions; the reference reload test now also asserts no non-empty value of the reference ELM is lost on a load and write.
- **The System type table is complete** (#7): `Date`, `Long`, `Any`, `CodeSystem` and `Vocabulary` were missing (CQL Reference Appendix B), so `minimum Date` translated with the FHIR namespace.
- **`minimum` / `maximum` of a type outside the seven the reference defines them for is a `CqlException` naming the type** (#8), carried as the definition's value, instead of a bare `UnimplementedError` that stopped the run.
- **A library reloaded from its own ELM JSON writes the same ELM JSON.** `Literal.toJson` wrote the scalar literal class's whole `toJson()` under `value`, so every `CqlLibrary.fromJson(x).toJson()` nested a literal's value one level deeper (`"value": {"valueType": …, "value": "true", "type": "Literal"}`), and a library reloaded twice failed to execute (`type 'String' is not a subtype of type 'bool'`). The translator never builds the `Literal` wrapper, only `fromJson` does, which is why one reload worked. `value` is the scalar now, as the reference translator writes it (all 10,324 Literal nodes in `test/test/cql_to_elm_tests` carry a string). `TimeExpression` writes its ELM type as `Time` (it wrote `TimeExpression`, which only the operator dispatch read; both still read). Four two-reload tests, one over the reference translator's own ELM.

## [0.7.0]

- **Dates no calendar holds are refused everywhere.** `CqlDate` / `CqlDateTime` checked year, month, day, time fields and their nesting with `assert`s, which a compiled app skips: on a device Feb 30 2024 constructed. The checks are now `CqlDateTimeBase.checkFields`, run on every construction path, throwing a `FormatException` naming the field. The string parser also reads the whole string or refuses it (`'2024-13-01'` used to read as the year 2024), raises `FormatException` rather than `ArgumentError` for text that is not a date-time, and accepts CQL's `@2016T` / `@2012-01T` literal forms. `CqlLong` enforces the 64-bit range its message always claimed.
- **Every `catch (_)` in the engine names what it absorbs, with the CQL sentence it implements** (62 sites). `ToDate`, `ToDateTime`, `ToTime`, `ToLong`, `ToInteger` (Long out of range), `ToRatio`, `ToQuantity` and `ToString` answer null for input they cannot convert instead of throwing; `ConvertsTo*` and `CanConvert*` are exactly `To* != null`; quantity comparisons and interval operators answer null for units that do not compare (previously `after` / `before` / `same or before` could throw a `UcumException` out of the engine); `predecessor` / `successor` at the calendar's edge are null. A library's `resolveCodeRef` / `resolveValueSetRef` / `resolveCodeSystemRef` return null for an unknown name instead of throwing. A defect (an `Error`) inside any of these now surfaces instead of becoming false or null.

- The annotation types (`Annotation`, `ErrorAnnotation`, `CqlToElmError`, `CqlToElmInfo`, `Locator`, `Tag`, `Narrative`, `ErrorSeverity`, `ErrorType`, `CqlToElmBase`) are exported from the public barrel. `libraryFromCql` has always recorded translation errors on `CqlLibrary.annotation` instead of throwing; without the types a caller could not tell a library that translated from one that did not.
- **`CqlDateTimeBase.valueDateTime` is the instant the value denotes.** A value with `Z` or an explicit offset is returned in UTC, as `DateTime.parse` does: `2013-01-14T10:00:00+02:00` is 08:00Z. It used to build a local `DateTime` from the wall-clock components and discard the offset, so that value read 10:00 in whatever zone the machine ran in. A value with no offset is still returned in the local zone. `DurationBetween` and `DifferenceBetween` had compensated for the old behaviour by re-applying the offset themselves; they no longer do, so their answers are unchanged (the spec's own cross-offset cases, `hours between @2017-03-12T01:00:00-07:00 and @2017-03-12T03:00:00-06:00 = 1`, are now engine tests).

## [0.6.3]

- `BundleDataProvider` exported from the public barrel (retrieve data directly from a Bundle without a custom provider)

## 0.6.2

- Widen meta constraint to ^1.16.0 (was ^1.19.0, which conflicted with the meta version pinned by current Flutter SDKs, making cql unresolvable alongside Flutter packages)

## 0.6.1

- Fix: fractional timezone offsets (+05:30, +05:45, -03:30) were truncated to whole hours when rendering CqlDateTime value strings (same defect class as fhir_r4 0.6.1); regression test added

## 0.6.0

> Versioned 0.6.0 (not 0.1.0) to ship on the same release train as the
> fhir_r4/r5/r6 family — the fhir-fli packages version in lockstep (ucum
> excepted, which is independent).

Initial release of the standalone, model-independent CQL engine and
CQL-to-ELM translator, extracted from `fhir_r4_cql` (which is now a thin
R4B binding over this package, alongside `fhir_r5_cql` and `fhir_r6_cql`).

- **Architecture**: FHIR-free. Concrete data access enters through the
  `ModelResolver` / `RetrieveProvider` boundary interfaces, implemented by
  the per-version binding packages. A port of the reference cqframework
  (Java) engine and translator; 595 tests including the CQL conformance
  suites.
- **CQL System primitives are deliberately wrapped** (`CqlLong` is
  BigInt-backed — Dart `int` is a JS double on the web; `CqlDecimal`
  preserves source scale for `equivalent`). The reference implementations
  went native because *their* native types fit; Dart's don't.
- **Package layout**: implementation under `lib/src/` with a curated
  `package:cql/cql.dart` barrel (engine, translator API, ELM model, System
  primitives, boundary interfaces, exceptions). The ANTLR-generated
  lexer/parser is internal.
- **Data**: ships the modelinfo data served by `StandardModelInfoProvider`
  (FHIR 1.0.2–4.0.1, QDM 4.1.2–5.6, QUICK, QICore, US Core, System/Test) —
  regenerable via the checked-in `tool/regenerate_modelinfo.dart`. The
  ~23MB of generated QDM/QUICK model *classes* (never imported) and the
  experimental modelinfo variants were removed; superseded generator
  scripts deleted in favor of the tool/ pipeline.
- Known limitation: library/valueset file loading uses `dart:io` in a few
  exported files, so web support is pending their move behind provider
  seams.
