#!/usr/bin/env bash
# Replaces test/test/hl7_cql_tests/cql-tests with HL7's CQL test suite at
# the given commit or branch (default: the repository's default branch),
# unchanged, and records it in
# SOURCE. Then run `dart run tool/hl7_cql_tests_report.dart out.tsv` and
# update known_failures.tsv from what changed.
set -euo pipefail
ref="${1:-}"
dest="test/test/hl7_cql_tests/cql-tests"
work="$(mktemp -d "${TMPDIR:-.}/cql-tests.XXXXXX")"
trap 'rm -rf "$work"' EXIT
git clone -q https://github.com/cqframework/cql-tests "$work/repo"
[ -z "$ref" ] || git -C "$work/repo" checkout -q "$ref"
sha="$(git -C "$work/repo" rev-parse HEAD)"
date="$(git -C "$work/repo" log -1 --format=%ad --date=short)"
rm -rf "$dest"
mkdir -p "$dest"
cp "$work/repo"/tests/cql/*.xml "$work/repo/tests/testSchema.xsd" \
  "$work/repo/LICENSE" "$dest/"
printf 'https://github.com/cqframework/cql-tests\ncommit %s (%s)\nfiles: tests/cql/*.xml, tests/testSchema.xsd, LICENSE (Apache-2.0), copied unchanged\n' \
  "$sha" "$date" > "$dest/SOURCE"
echo "cql-tests at $sha ($date)"
