// Filters generated code out of coverage/lcov.info and prints the line
// coverage. With `--badge <file>` it also writes a shields.io endpoint JSON.
//
//   dart run tool/coverage.dart [--min 70] [--badge coverage.json]
import 'dart:convert';
import 'dart:io';

// tables.dart is Drift's table DSL: read by the code generator, never run.
const _generated = [
  '.g.dart',
  '.drift.dart',
  'l10n/generated/',
  'core/database/tables.dart',
];

void main(List<String> args) {
  final input = File('coverage/lcov.info');
  final records = input.readAsStringSync().split('end_of_record');
  final kept = records.where((r) {
    final source = RegExp('SF:(.*)').firstMatch(r)?.group(1);
    if (source == null) return false;
    final path = source.replaceAll(r'\', '/');
    return !_generated.any(path.contains);
  }).toList();

  var found = 0;
  var hit = 0;
  for (final r in kept) {
    found += int.parse(RegExp(r'LF:(\d+)').firstMatch(r)?.group(1) ?? '0');
    hit += int.parse(RegExp(r'LH:(\d+)').firstMatch(r)?.group(1) ?? '0');
  }
  File('coverage/lcov.filtered.info').writeAsStringSync(
    '${kept.map((r) => r.trim()).join('\nend_of_record\n')}\nend_of_record\n',
  );

  final percent = found == 0 ? 0.0 : hit * 100 / found;
  stdout.writeln('Line coverage: ${percent.toStringAsFixed(1)}% ($hit/$found)');

  final badge = _option(args, '--badge');
  if (badge != null) {
    final color = percent >= 80
        ? 'brightgreen'
        : percent >= 70
        ? 'green'
        : 'yellow';
    File(badge).writeAsStringSync(
      jsonEncode({
        'schemaVersion': 1,
        'label': 'coverage',
        'message': '${percent.round()}%',
        'color': color,
      }),
    );
  }

  final min = double.tryParse(_option(args, '--min') ?? '');
  if (min != null && percent < min) {
    stderr.writeln('Coverage below $min%');
    exitCode = 1;
  }
}

String? _option(List<String> args, String name) {
  final i = args.indexOf(name);
  return i >= 0 && i + 1 < args.length ? args[i + 1] : null;
}
