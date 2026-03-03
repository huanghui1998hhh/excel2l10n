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

// ── 抽象基类文件生成器 ───────────────────────────────────────────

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

    // 生成抽象 mixin，每个 L10nItem 对应一个抽象成员
    buffer.writeln('mixin ${className}Mixin {');
    for (final item in sheetData.items) {
      if (item is IcuItem) {
        stderr.writeln(
          '[localizations] warning: "${item.key}" is an IcuItem, skipped.',
        );
        continue;
      }
      if (item.description != null) {
        buffer.writeln('  /// ${item.description}');
      }
      switch (item) {
        case SimpleItem():
          buffer.writeln('  String get ${item.key};');

        case PlaceholderItem():
          final paramList =
              item.params.map((p) => '${p.type.dartType} ${p.name}').join(', ');
          buffer.writeln('  String ${item.key}($paramList);');
          buffer.writeln();
          final spanParams =
              item.params.map((p) => 'InlineSpan ${p.name}').join(', ');
          buffer.writeln('  TextSpan ${item.key}Span($spanParams);');

        case PluralItem():
          final paramList = item.allParams
              .map((p) => '${p.type.dartType} ${p.name}')
              .join(', ');
          buffer.writeln('  String ${item.key}($paramList);');
          buffer.writeln();
          buffer.writeln(
            '  TextSpan ${item.key}Span(${_spanSignature(item.pivotParam, PlaceholderType.numType, item.additionalParams)});',
          );

        case SelectItem():
          final paramList = item.allParams
              .map((p) => '${p.type.dartType} ${p.name}')
              .join(', ');
          buffer.writeln('  String ${item.key}($paramList);');
          buffer.writeln();
          buffer.writeln(
            '  TextSpan ${item.key}Span(${_spanSignature(item.pivotParam, PlaceholderType.string, item.additionalParams)});',
          );

        case OrdinalItem():
          final paramList = item.allParams
              .map((p) => '${p.type.dartType} ${p.name}')
              .join(', ');
          buffer.writeln('  String ${item.key}($paramList);');
          buffer.writeln();
          buffer.writeln(
            '  TextSpan ${item.key}Span(${_spanSignature(item.pivotParam, PlaceholderType.numType, item.additionalParams)});',
          );

        case IcuItem():
          break; // 已在上方过滤，不可达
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

    await outputFile.writeAsString(
      getDartFormatter(outputDirPath).format(buffer.toString()),
    );
  }
}

// ── 具体语言实现文件生成器 ───────────────────────────────────────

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
    buffer.writeln("import 'package:intl/intl.dart' as intl;");
    buffer.writeln();
    buffer.writeln("import '${config.outputFileName}.dart';");
    if (config.genExtension) {
      buffer.writeln(
        "import 'extension_${config.outputFileName}_$language.dart';",
      );
    }
    buffer.writeln();
    buffer.writeln(
      'class ${config.getClassName(language: language)} extends $className '
      '${config.genExtension ? 'with ${config.getMixinName(language: language)} ' : ''}{',
    );
    buffer.writeln(
      "  ${config.getClassName(language: language)}([String locale = '$language']) : super(locale);",
    );
    buffer.writeln();

    for (final item in sheetData.items) {
      if (item is IcuItem) continue; // 已在抽象文件生成时发出警告，此处静默跳过

      buffer.writeln('  @override');
      switch (item) {
        case SimpleItem():
          final value = item.valueFor(language) ?? '';
          buffer.writeln("  String get ${item.key} => '${value.escaping}';");

        case PlaceholderItem():
          final value = item.valueFor(language) ?? '';
          final paramList =
              item.params.map((p) => '${p.type.dartType} ${p.name}').join(', ');
          final interpolated = value._transformForDart;
          buffer.writeln(
            "  String ${item.key}($paramList) => '$interpolated';",
          );
          buffer.writeln();
          buffer.writeln('  @override');
          final spanParams =
              item.params.map((p) => 'InlineSpan ${p.name}').join(', ');
          final spanChildren = value.splitMapJoin(
            _typedPlaceholderReg,
            onMatch: (m) => '${m.group(1)!},',
            onNonMatch: (s) =>
                s.isEmpty ? '' : "TextSpan(text: '${s.escaping}'),",
          );
          buffer.writeln(
            '  TextSpan ${item.key}Span($spanParams) => '
            'TextSpan(children: [$spanChildren],);',
          );

        case PluralItem():
          final paramList = item.allParams
              .map((p) => '${p.type.dartType} ${p.name}')
              .join(', ');
          final forms = item.translations[language] ??
              item.translations.values.firstOrNull ??
              const {};
          buffer.writeln(
            '  String ${item.key}($paramList) => intl.Intl.plural(',
          );
          buffer.writeln('    ${item.pivotParam},');
          buffer.writeln('    locale: localeName,');
          for (final entry in forms.entries) {
            buffer.writeln(
              "    ${entry.key.name}: '${entry.value._transformForDart}',",
            );
          }
          // intl 要求 other 形式存在，若缺失则使用最后一个可用形式作为兜底
          if (!forms.containsKey(PluralForm.other)) {
            final fallback = forms.values.lastOrNull?._transformForDart ?? '';
            buffer.writeln("    other: '$fallback',");
          }
          buffer.writeln('  );');
          // Span 实现：使用 pluralLogic 直接返回 TextSpan
          buffer.writeln();
          buffer.writeln('  @override');
          final pluralSpanSig = _spanSignature(
            item.pivotParam,
            PlaceholderType.numType,
            item.additionalParams,
          );
          buffer.writeln(
            '  TextSpan ${item.key}Span($pluralSpanSig) =>'
            ' intl.Intl.pluralLogic(',
          );
          buffer.writeln('    ${item.pivotParam},');
          buffer.writeln('    locale: localeName,');
          for (final entry in forms.entries) {
            final children = _toSpanChildren(
              entry.value,
              item.pivotParam,
              item.additionalParams,
            );
            buffer.writeln(
              '    ${entry.key.name}: TextSpan(children: [$children]),',
            );
          }
          if (!forms.containsKey(PluralForm.other)) {
            final fallbackTpl = forms.values.lastOrNull ?? '';
            final children = _toSpanChildren(
              fallbackTpl,
              item.pivotParam,
              item.additionalParams,
            );
            buffer.writeln('    other: TextSpan(children: [$children]),');
          }
          buffer.writeln('  );');

        case SelectItem():
          final paramList = item.allParams
              .map((p) => '${p.type.dartType} ${p.name}')
              .join(', ');
          final cases = item.translations[language] ??
              item.translations.values.firstOrNull ??
              const {};
          buffer.writeln(
            '  String ${item.key}($paramList) => intl.Intl.select(',
          );
          buffer.writeln('    ${item.pivotParam},');
          buffer.writeln('    {');
          for (final entry in cases.entries) {
            buffer.writeln(
              "      '${entry.key}': '${entry.value._transformForDart}',",
            );
          }
          buffer.writeln('    },');
          buffer.writeln('    locale: localeName,');
          buffer.writeln('  );');
          // Span 实现：使用 selectLogic 直接返回 TextSpan
          buffer.writeln();
          buffer.writeln('  @override');
          final selectSpanSig = _spanSignature(
            item.pivotParam,
            PlaceholderType.string,
            item.additionalParams,
          );
          buffer.writeln(
            '  TextSpan ${item.key}Span($selectSpanSig) =>'
            ' intl.Intl.selectLogic(',
          );
          buffer.writeln('    ${item.pivotParam},');
          buffer.writeln('    {');
          for (final entry in cases.entries) {
            final children = _toSpanChildren(
              entry.value,
              item.pivotParam,
              item.additionalParams,
            );
            buffer.writeln(
              "      '${entry.key}': TextSpan(children: [$children]),",
            );
          }
          // selectLogic 要求 'other' 存在，若缺失则用最后一个可用形式兜底
          if (!cases.containsKey('other')) {
            final fallbackTpl = cases.values.lastOrNull ?? '';
            final children = _toSpanChildren(
              fallbackTpl,
              item.pivotParam,
              item.additionalParams,
            );
            buffer.writeln(
              "      'other': TextSpan(children: [$children]),",
            );
          }
          buffer.writeln('    },');
          buffer.writeln('  );');

        case OrdinalItem():
          final paramList = item.allParams
              .map((p) => '${p.type.dartType} ${p.name}')
              .join(', ');
          final forms = item.translations[language] ??
              item.translations.values.firstOrNull ??
              const {};
          buffer.writeln(
            '  String ${item.key}($paramList) => intl.Intl.plural(',
          );
          buffer.writeln('    ${item.pivotParam},');
          buffer.writeln('    locale: localeName,');
          for (final entry in forms.entries) {
            buffer.writeln(
              "    ${entry.key.name}: '${entry.value._transformForDart}',",
            );
          }
          if (!forms.containsKey(PluralForm.other)) {
            final fallback = forms.values.lastOrNull?._transformForDart ?? '';
            buffer.writeln("    other: '$fallback',");
          }
          buffer.writeln('  );');
          // Span 实现：OrdinalItem 同样借助 pluralLogic（intl 暂不提供独立
          // ordinal logic，语义与 plural 一致）
          buffer.writeln();
          buffer.writeln('  @override');
          final ordinalSpanSig = _spanSignature(
            item.pivotParam,
            PlaceholderType.numType,
            item.additionalParams,
          );
          buffer.writeln(
            '  TextSpan ${item.key}Span($ordinalSpanSig) =>'
            ' intl.Intl.pluralLogic(',
          );
          buffer.writeln('    ${item.pivotParam},');
          buffer.writeln('    locale: localeName,');
          for (final entry in forms.entries) {
            final children = _toSpanChildren(
              entry.value,
              item.pivotParam,
              item.additionalParams,
            );
            buffer.writeln(
              '    ${entry.key.name}: TextSpan(children: [$children]),',
            );
          }
          if (!forms.containsKey(PluralForm.other)) {
            final fallbackTpl = forms.values.lastOrNull ?? '';
            final children = _toSpanChildren(
              fallbackTpl,
              item.pivotParam,
              item.additionalParams,
            );
            buffer.writeln('    other: TextSpan(children: [$children]),');
          }
          buffer.writeln('  );');

        case IcuItem():
          break; // 已在上方过滤，不可达
      }
      buffer.writeln();
    }
    buffer.writeln('}');
    buffer.writeln();

    await outputFile.writeAsString(
      getDartFormatter(outputDirPath).format(buffer.toString()),
    );
  }
}

// ── Extension 文件生成器（可选，不覆盖已存在文件） ──────────────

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
    await outputFile.writeAsString(
      getDartFormatter(outputDirPath).format(buffer.toString()),
    );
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

    await outputFile.writeAsString(
      getDartFormatter(outputDirPath).format(buffer.toString()),
    );
  }
}

// ── 工具扩展 ────────────────────────────────────────────────────

extension on String {
  String get firstUpperCase => this[0].toUpperCase() + substring(1);
}

/// 匹配类型化占位符：{name} 或 {name:type}
final _typedPlaceholderReg = RegExp(r'\{(\w+)(?::(\w+))?\}');

extension on String {
  /// 转换为 Dart 字符串插值格式，同时转义单引号和 $
  ///
  /// 例如："{count:int} item's" → "${count} item\'s"
  String get _transformForDart => splitMapJoin(
        _typedPlaceholderReg,
        onMatch: (m) => '\${${m.group(1)!}}',
        onNonMatch: (s) => s.escaping,
      );

  /// 转义 Dart 字符串字面量中的特殊字符（单引号和 $）
  String get escaping => replaceAll(r"'", r"\'").replaceAll(r'$', r'\$');
}

// ── 代码生成辅助函数 ─────────────────────────────────────────────

/// 生成 Span 方法的参数签名字符串
///
/// Pivot 参数保持原始类型；Additional 参数替换为 [InlineSpan]。
///
/// 示例：`_spanSignature('count', numType, [])` → `'num count'`
/// 示例：`_spanSignature('gender', string, [name])` → `'String gender, InlineSpan name'`
String _spanSignature(
  String pivotParam,
  PlaceholderType pivotType,
  List<PlaceholderParam> additionalParams,
) {
  final parts = [
    '${pivotType.dartType} $pivotParam',
    ...additionalParams.map((p) => 'InlineSpan ${p.name}'),
  ];
  return parts.join(', ');
}

/// 将本地化模板字符串转换为生成代码中 [TextSpan] children 列表片段
///
/// - 纯文本段 → `const TextSpan(text: '...')`
/// - 占位符与 [pivotParam] 同名 → `TextSpan(text: '\$param')`（保持原始类型）
/// - 占位符属于 [additionalParams] → 直接使用 [InlineSpan] 参数名
///
/// 示例：`_toSpanChildren('{count} item', 'count', [])` →
///   `"TextSpan(text: '\$count'), const TextSpan(text: ' item')"`
String _toSpanChildren(
  String template,
  String pivotParam,
  List<PlaceholderParam> additionalParams,
) {
  final additionalNames = {for (final p in additionalParams) p.name};
  final parts = <String>[];
  template.splitMapJoin(
    _typedPlaceholderReg,
    onMatch: (m) {
      final name = m.group(1)!;
      if (name == pivotParam) {
        parts.add("TextSpan(text: '\$$name')");
      } else if (additionalNames.contains(name)) {
        parts.add(name);
      }
      return '';
    },
    onNonMatch: (s) {
      if (s.isNotEmpty) {
        parts.add("const TextSpan(text: '${s.escaping}')");
      }
      return '';
    },
  );
  if (parts.isEmpty) return "const TextSpan(text: '${template.escaping}')";
  return parts.join(', ');
}
