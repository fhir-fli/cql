import 'package:ucum/ucum.dart';

/// Whether [value] is a quantity whose unit is, or is built from, a UCUM
/// special unit (UCUM §21 ■1: Cel, [degF], [pH], ...). CQL 2.0.0
/// (cql.hl7.org/R2, Appendix B, under Add, Subtract, Multiply, Divide,
/// Modulo and TruncatedDivide, read 2026-12-17), verbatim: "Attempting to
/// operate on quantities with invalid or special units will result in a
/// null." Chapter 4 of the same release says "a run-time error" for Add
/// and Subtract; Appendix B's null is followed here, matching the author's
/// guide (Unit Conversion): "return null if it is not capable of
/// normalizing the quantities involved in a given expression to a common
/// unit".
bool isSpecialQuantity(Object? value) {
  if (value is! ValidatedQuantity) return false;
  final unit = value.ucumUnit;
  if (unit == null) return false;
  try {
    return UcumService().isSpecialUnit(unit);
  } on UcumException {
    return false;
  }
}

/// [left] + [right], or [left] - [right] with [subtract], in the more
/// granular of their two units. CQL 2.0.0 Appendix B, Add: "The unit of the
/// result will be the most granular unit of either input." The author's
/// guide (Unit Conversion) defines it: "examining the conversion factor f
/// from A to B: if f <= 1, A is the most granular; if f > 1, B is the most
/// granular." So 1 'm' + 1 'cm' is 101 'cm'. Null when the units do not
/// convert. Calendar years and months convert only to each other: Appendix
/// B (Equal), "unit conversion between variable length calendar durations
/// (i.e. years and months) and definite-time durations (i.e. days or
/// below) results in null", and "the UCUM definite-quantity durations
/// above days (and weeks) are not comparable to calendar durations", so
/// 1 year + 1 day and 1 year + 1 'a' are null. The Add and Subtract
/// expressions refuse special units first ([isSpecialQuantity]); the
/// interval and aggregate operators that step with Add do not, since
/// Appendix B states the special-unit rule only for the arithmetic
/// operators.
ValidatedQuantity? addQuantities(
  ValidatedQuantity left,
  ValidatedQuantity right, {
  bool subtract = false,
}) {
  if (_isCalendarYearOrMonth(left) != _isCalendarYearOrMonth(right)) {
    return null;
  }
  ValidatedQuantity? combine(ValidatedQuantity a, ValidatedQuantity b) =>
      subtract ? a - b : a + b;
  if (left.unit == right.unit) return combine(left, right);
  final a = left.ucumUnit;
  final b = right.ucumUnit;
  if (a == null || b == null) return null;
  try {
    if (!UcumService().isComparable(a, b)) return null;
    final f = UcumService().convert(UcumDecimal.fromInt(1), a, b);
    if (f.comparesTo(UcumDecimal.fromInt(1)) <= 0) {
      return combine(left, right); // in left's unit: right converted to it
    }
    return combine(left.convertTo(right.unit), right);
  } on UcumException {
    return null;
  }
}

bool _isCalendarYearOrMonth(ValidatedQuantity q) =>
    const {'year', 'years', 'month', 'months'}.contains(q.unit);
