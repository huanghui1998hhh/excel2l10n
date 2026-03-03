import 'dart:io';

import '../excel/excel.dart';
import '../exporter/exporter.dart';
import 'target.dart';

/// Localizations 配置
///
/// 用于在各个 Exporter 之间共享配置
class LocalizationsConfig {
  const LocalizationsConfig({
    required this.outputFileName,
    required this.className,
    required this.genExtension,
    required this.outputDirPath,
  });

  final String outputFileName;
  final String className;
  final bool genExtension;
  final String outputDirPath;

  String getClassName({String? language}) =>
      language == null ? className : '$className${language.firstUpperCase}';

  String getMixinName({String? language}) =>
      '${className}Extension${language == null ? '' : language.firstUpperCase}Mixin';
}

class Localizations extends Target {
  Localizations({
    required super.sheetData,
    required super.outputDirPath,
    required String outputFileName,
    required String className,
    required bool genExtension,
  }) : _config = LocalizationsConfig(
          outputFileName: outputFileName,
          className: className,
          genExtension: genExtension,
          outputDirPath: outputDirPath,
        );

  final LocalizationsConfig _config;

  @override
  List<Exporter> get exporters => [
        _Localizations(config: _config),
        for (final language in sheetData.languages)
          _LocalizationsLanguage(
            language: language,
            config: _config,
          ),
        if (_config.genExtension) ...[
          _LocalizationsExtension(config: _config),
          for (final language in sheetData.languages)
            _LocalizationsExtensionLanguage(
              language: language,
              config: _config,
            ),
        ],
      ];
}

class _Localizations extends Exporter {
  _Localizations({required this.config})
      : super(outputDirPath: config.outputDirPath);

  final LocalizationsConfig config;

  @override
  String get fileName => config.outputFileName;

  @override
  String? get extensionName => 'dart';

  String get className => config.className;

  @override
  Future<void> buildFile(File outputFile, L10nSheet sheetData) async {
    final buffer = StringBuffer();

    buffer.writeln('''
// coverage:ignore-file
// ignore_for_file: type=lint

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart' as intl;
''');

    final languages = sheetData.languages;
    for (final language in languages) {
      buffer.writeln("import '${config.outputFileName}_$language.dart';");
    }
    if (config.genExtension) {
      buffer.writeln("import 'extension_${config.outputFileName}.dart';");
    }
    buffer.writeln();

    buffer.writeln('''
abstract class $className with ${className}Mixin ${config.genExtension ? ', ${config.getMixinName()} ' : ''} {
  $className(String locale) : localeName = intl.Intl.canonicalizedLocale(locale);

  final String localeName;

  static $className of(BuildContext context) {
    return Localizations.of<$className>(context, $className) ?? $className${languages.first.firstUpperCase}();
  }

  static const LocalizationsDelegate<$className> delegate = _${className}Delegate();

  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
    delegate,
    GlobalMaterialLocalizations.delegate,
    GlobalCupertinoLocalizations.delegate,
    GlobalWidgetsLocalizations.delegate,
  ];

  static const List<Locale> supportedLocales = <Locale>[
''');
    for (final language in languages) {
      buffer.writeln("    Locale('$language'),");
    }

    buffer.writeln('  ];');
    buffer.writeln('}');
    buffer.writeln();

    buffer.writeln('mixin ${className}Mixin {');
    for (final e in sheetData.data.entries) {
      final key = e.key;
      final row = e.value;
      final placeholderMatches = row.placeholderMatches;
      if (row.description != null) {
        buffer.writeln('  /// ${row.description}');
      }
      if (placeholderMatches.isEmpty) {
        buffer.writeln('  String get $key;');
      } else {
        buffer.writeln(
          '  String $key(${placeholderMatches.map((e) => 'String ${e.group(1)}').join(', ')});',
        );
        buffer.writeln();
        buffer.writeln(
          '  TextSpan ${key}Span(${placeholderMatches.map((e) => 'InlineSpan ${e.group(1)}').join(', ')});',
        );
      }
      buffer.writeln();
    }
    buffer.writeln('}');
    buffer.writeln();

    buffer.writeln('''
class _${className}Delegate extends LocalizationsDelegate<$className> {
  const _${className}Delegate();

  @override
  Future<$className> load(Locale locale) {
    return SynchronousFuture<$className>(lookup$className(locale));
  }

  @override
  bool isSupported(Locale locale) => <String>[${languages.map((e) => "'$e'").join(', ')}].contains(locale.languageCode);

  @override
  bool shouldReload(_${className}Delegate old) => false;
}

''');

    buffer.write('''
$className lookup$className(Locale locale) {
  switch (locale.languageCode) {
''');
    for (final language in languages) {
      buffer.writeln(
        "    case '$language': return $className${language.firstUpperCase}();",
      );
    }
    buffer.writeln(r'''
  }

  throw FlutterError(
    'L.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.'
  );
}

''');

    await outputFile.writeAsString(dartFormatter.format(buffer.toString()));
  }
}

extension on String {
  String get firstUpperCase => this[0].toUpperCase() + substring(1);
}

final _placeholderReg = RegExp(r'\{(\w+)\}');

extension on DataRow {
  Iterable<RegExpMatch> get placeholderMatches =>
      _placeholderReg.allMatches(data.values.first!);
}

class _LocalizationsLanguage extends Exporter {
  _LocalizationsLanguage({
    required this.language,
    required this.config,
  }) : super(outputDirPath: config.outputDirPath);

  final String language;
  final LocalizationsConfig config;

  @override
  String get fileName => '${config.outputFileName}_$language';

  @override
  String? get extensionName => 'dart';

  String get className => config.className;

  @override
  Future<void> buildFile(File outputFile, L10nSheet sheetData) async {
    final buffer = StringBuffer();
    buffer.writeln('// coverage:ignore-file');
    buffer.writeln('// ignore_for_file: type=lint');
    buffer.writeln();
    buffer.writeln("import 'package:flutter/painting.dart';");
    buffer.writeln("import '${config.outputFileName}.dart';");
    if (config.genExtension) {
      buffer.writeln(
        "import 'extension_${config.outputFileName}_$language.dart';",
      );
    }
    buffer.writeln();
    buffer.writeln(
      'class ${config.getClassName(language: language)} extends $className ${config.genExtension ? 'with ${config.getMixinName(language: language)} ' : ''} {',
    );
    buffer.writeln(
      "  ${config.getClassName(language: language)}([String locale = '$language']) : super(locale);",
    );
    buffer.writeln();

    for (final e in sheetData.data.entries) {
      final key = e.key;
      final row = e.value;
      final value =
          row.data[language] ?? row.data.values.firstWhere((e) => e != null);
      if (value == null) {
        throw Exception('Value for $key all languages is null');
      }
      final placeholderMatches = row.placeholderMatches;
      buffer.writeln('  @override');
      if (placeholderMatches.isEmpty) {
        buffer.writeln("  String get $key => '${value.escaping}';");
      } else {
        buffer.writeln(
          "String $key(${placeholderMatches.map((e) => 'String ${e.group(1)}').join(', ')}) => '${value.splitMapJoin(_placeholderReg, onMatch: (match) => '\${${match.group(1)}}', onNonMatch: (e) => e.escaping)}';",
        );
        buffer.writeln();
        buffer.writeln('  @override');
        buffer.writeln(
          "  TextSpan ${key}Span(${placeholderMatches.map((e) => 'InlineSpan ${e.group(1)}').join(', ')}) => TextSpan(children: [${value.splitMapJoin(_placeholderReg, onMatch: (match) => '${match.group(1)},', onNonMatch: (e) => e.isEmpty ? '' : "TextSpan(text: '${e.escaping}'),")}],);",
        );
      }
      buffer.writeln();
    }
    buffer.writeln('}');
    buffer.writeln();

    await outputFile.writeAsString(dartFormatter.format(buffer.toString()));
  }
}

class _LocalizationsExtension extends NoOverrideExporter {
  _LocalizationsExtension({required this.config})
      : super(outputDirPath: config.outputDirPath);

  final LocalizationsConfig config;

  @override
  String get fileName => 'extension_${config.outputFileName}';

  @override
  String? get extensionName => 'dart';

  String get mixinName => config.getMixinName();

  @override
  Future<void> buildFile(File outputFile, L10nSheet sheetData) async {
    final buffer = StringBuffer();
    buffer.writeln("import '${config.outputFileName}.dart';");
    buffer.writeln();

    buffer.writeln(
      'mixin ${config.getMixinName()} on ${config.className}Mixin {}',
    );
    await outputFile.writeAsString(dartFormatter.format(buffer.toString()));
  }
}

class _LocalizationsExtensionLanguage extends NoOverrideExporter {
  _LocalizationsExtensionLanguage({
    required this.language,
    required this.config,
  }) : super(outputDirPath: config.outputDirPath);

  final String language;
  final LocalizationsConfig config;

  @override
  String get fileName => 'extension_${config.outputFileName}_$language';

  @override
  String? get extensionName => 'dart';

  String get className => config.className;
  String get mixinName => config.getMixinName(language: language);

  @override
  Future<void> buildFile(File outputFile, L10nSheet sheetData) async {
    final buffer = StringBuffer();

    buffer.writeln("import '${config.outputFileName}.dart';");
    buffer.writeln(
      "import 'extension_${config.outputFileName}.dart';",
    );
    buffer.writeln();
    buffer.writeln(
      'mixin $mixinName on ${className}Mixin, ${config.getMixinName()} {}',
    );

    await outputFile.writeAsString(dartFormatter.format(buffer.toString()));
  }
}

extension on String {
  String get escaping => replaceAll(r"'", r"\'").replaceAll(r'$', r'\$');
}
