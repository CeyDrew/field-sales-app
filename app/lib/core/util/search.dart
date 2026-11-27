/// Folds Turkish case and accents so "ışık", "IŞIK" and "isik" all match.
/// Plain toLowerCase maps "I" to "i", which is wrong in Turkish.
String searchKey(Iterable<String?> parts) {
  final buffer = StringBuffer();
  for (final part in parts) {
    if (part == null || part.isEmpty) continue;
    if (buffer.isNotEmpty) buffer.write(' ');
    for (final rune in part.runes) {
      final char = String.fromCharCode(rune);
      buffer.write(_fold[char] ?? char.toLowerCase());
    }
  }
  return buffer.toString();
}

const _fold = {
  'I': 'i',
  'ı': 'i',
  'İ': 'i',
  'Ç': 'c',
  'ç': 'c',
  'Ğ': 'g',
  'ğ': 'g',
  'Ö': 'o',
  'ö': 'o',
  'Ş': 's',
  'ş': 's',
  'Ü': 'u',
  'ü': 'u',
};
