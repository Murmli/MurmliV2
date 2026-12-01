import 'dart:io';

const widgetbookPackage = 'murmli_widgetbook';
const widgetbookLibrary = '../widgetbook/lib';

const _generatedSuffixes = ['.g.dart', '.gr.dart', '.mapper.dart'];

final _directivePattern = RegExp(
  r'''(?<=^|;)[ \t]*(?:(?:import|export|part)|part\s+of)\s*['"][^;]*;''',
  multiLine: true,
);
final _quotedPattern = RegExp(r'''['"]([^'"]+)['"]''');

Map<String, String> readSources(List<String> roots) {
  final sources = <String, String>{};
  for (final root in roots) {
    for (final entity in Directory(root).listSync(recursive: true)) {
      if (entity is! File) {
        continue;
      }
      final path = entity.path.replaceAll(r'\', '/');
      if (!path.endsWith('.dart') || _generatedSuffixes.any(path.endsWith)) {
        continue;
      }
      sources[path] = entity.readAsStringSync();
    }
  }
  final paths = sources.keys.toList()..sort();
  return {for (final path in paths) path: sources[path]!};
}

String stripComments(String source) =>
    _SourceScanner(source, blankStrings: false).scan();

String stripCommentsAndStrings(String source) =>
    _SourceScanner(source, blankStrings: true).scan();

List<String> directiveTargets(String source) {
  final withoutStrings = stripCommentsAndStrings(source);
  final withoutComments = stripComments(source);
  return [
    for (final directive in _directivePattern.allMatches(withoutStrings))
      for (final target in _quotedPattern.allMatches(
        withoutComments.substring(directive.start, directive.end),
      ))
        target.group(1)!,
  ];
}

String resolveImport(String fromPath, String importTarget) {
  final target = Uri.parse(importTarget);
  if (target.scheme == 'dart') {
    return importTarget;
  }
  if (target.scheme == 'package') {
    final segments = target.pathSegments;
    final base = switch (segments.first) {
      'app' => 'lib',
      widgetbookPackage => widgetbookLibrary,
      _ => null,
    };
    if (base == null) {
      return importTarget;
    }
    return Uri(pathSegments: [...base.split('/'), ...segments.skip(1)])
        .normalizePath()
        .path;
  }
  if (target.hasScheme || target.path.startsWith('/')) {
    return importTarget;
  }
  return Uri(pathSegments: fromPath.replaceAll(r'\', '/').split('/'))
      .resolveUri(target)
      .normalizePath()
      .path;
}

int lineCount(String source) => '\n'.allMatches(source).length;

const int _newline = 0x0A;
const int _carriageReturn = 0x0D;
const int _space = 0x20;
const int _dollar = 0x24;
const int _singleQuote = 0x27;
const int _asterisk = 0x2A;
const int _slash = 0x2F;
const int _backslash = 0x5C;
const int _doubleQuote = 0x22;
const int _lowerR = 0x72;
const int _openBrace = 0x7B;
const int _closeBrace = 0x7D;

class _SourceScanner {
  _SourceScanner(this._source, {required this._blankStrings})
    : _output = _source.codeUnits.toList();

  final String _source;
  final bool _blankStrings;
  final List<int> _output;

  String scan() {
    _scanCode(0, inInterpolation: false);
    return String.fromCharCodes(_output);
  }

  int _scanCode(int start, {required bool inInterpolation}) {
    var index = start;
    var braceDepth = 0;
    while (index < _source.length) {
      final unit = _source.codeUnitAt(index);
      final next = _unitAt(index + 1);
      if (unit == _slash && next == _slash) {
        index = _blankLineComment(index);
      } else if (unit == _slash && next == _asterisk) {
        index = _blankBlockComment(index);
      } else if (_startsString(index)) {
        index = _scanString(index);
      } else {
        if (unit == _openBrace) {
          braceDepth++;
        } else if (unit == _closeBrace) {
          if (braceDepth == 0 && inInterpolation) {
            return index + 1;
          }
          if (braceDepth > 0) {
            braceDepth--;
          }
        }
        index++;
      }
    }
    return index;
  }

  int _blankLineComment(int start) {
    var index = start;
    while (index < _source.length && _source.codeUnitAt(index) != _newline) {
      _blank(index);
      index++;
    }
    return index;
  }

  int _blankBlockComment(int start) {
    var index = start;
    var depth = 0;
    while (index < _source.length) {
      final unit = _source.codeUnitAt(index);
      final next = _unitAt(index + 1);
      if (unit == _slash && next == _asterisk) {
        depth++;
        _blank(index);
        _blank(index + 1);
        index += 2;
      } else if (unit == _asterisk && next == _slash) {
        depth--;
        _blank(index);
        _blank(index + 1);
        index += 2;
        if (depth == 0) {
          return index;
        }
      } else {
        _blank(index);
        index++;
      }
    }
    return index;
  }

  bool _startsString(int index) {
    final unit = _source.codeUnitAt(index);
    if (_isQuote(unit)) {
      return true;
    }
    return unit == _lowerR &&
        _isQuote(_unitAt(index + 1)) &&
        (index == 0 || !_isIdentifierUnit(_source.codeUnitAt(index - 1)));
  }

  int _scanString(int start) {
    var index = start;
    final raw = _source.codeUnitAt(index) == _lowerR;
    if (raw) {
      index++;
    }
    final quote = _source.codeUnitAt(index);
    final triple = _unitAt(index + 1) == quote && _unitAt(index + 2) == quote;
    final delimiterLength = triple ? 3 : 1;
    index += delimiterLength;
    while (index < _source.length) {
      final unit = _source.codeUnitAt(index);
      final next = _unitAt(index + 1);
      if (!raw && unit == _backslash) {
        _blankString(index);
        _blankString(index + 1);
        index += 2;
      } else if (unit == quote &&
          (!triple || (next == quote && _unitAt(index + 2) == quote))) {
        return index + delimiterLength;
      } else if (!triple && unit == _newline) {
        return index;
      } else if (!raw && unit == _dollar && next == _openBrace) {
        index = _scanCode(index + 2, inInterpolation: true);
      } else if (!raw && unit == _dollar && _isIdentifierStart(next)) {
        index++;
        while (_isIdentifierUnit(_unitAt(index))) {
          index++;
        }
      } else {
        _blankString(index);
        index++;
      }
    }
    return index;
  }

  int _unitAt(int index) =>
      index < _source.length ? _source.codeUnitAt(index) : -1;

  void _blankString(int index) {
    if (_blankStrings) {
      _blank(index);
    }
  }

  void _blank(int index) {
    if (index >= _output.length) {
      return;
    }
    final unit = _output[index];
    if (unit != _newline && unit != _carriageReturn) {
      _output[index] = _space;
    }
  }

  static bool _isQuote(int unit) =>
      unit == _singleQuote || unit == _doubleQuote;

  static bool _isIdentifierStart(int unit) =>
      (unit >= 0x41 && unit <= 0x5A) ||
      (unit >= 0x61 && unit <= 0x7A) ||
      unit == 0x5F;

  static bool _isIdentifierUnit(int unit) =>
      _isIdentifierStart(unit) || (unit >= 0x30 && unit <= 0x39);
}
