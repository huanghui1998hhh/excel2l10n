import 'dart:convert';
import 'dart:io';

import '../excel/excel.dart';
import '../exporter/exporter.dart';
import 'target.dart';

class GetX extends Target {
  GetX({
    required super.sheetData,
    required super.outputDirPath,
  });

  @override
  List<Exporter> get exporters => [
        _GetHelper(outputDirPath: outputDirPath),
        _GetTranslations(outputDirPath: outputDirPath),
      ];
}

/// 包含全部翻译 key 常量的帮助类文件
///
/// 生成结果示例：
/// ```dart
/// abstract class L {
///   static const greeting = 'greeting';
/// }
/// ```
class _GetHelper extends Exporter {
  const _GetHelper({required super.outputDirPath});

  @override
  String get fileName => 'locales_helper';

  @override
  String? get extensionName => 'g.dart';

  String get className => 'L';

  @override
  Future<void> buildFile(File outputFile, L10nSheet sheetData) async {
    final buffer = StringBuffer();
    buffer.writeln('abstract class $className {');
    final reg = RegExp(r'^[a-zA-Z0-9_]+$');
    for (final item in sheetData.items) {
      final keyTemp = item.key.replaceAll(' ', '_');
      if (!reg.hasMatch(keyTemp)) continue;
      if (item.description != null) {
        buffer.writeln('  /// ${item.description}');
      }
      buffer.writeln("  static const $keyTemp = '${item.key}';");
    }
    buffer.writeln('}');

    await outputFile.writeAsString(
      getDartFormatter(outputDirPath).format(buffer.toString()),
    );
  }
}

/// 包含全部语言翻译 Map 的文件
///
/// Plural/Select/Ordinal 词条输出 ICU 字符串作为 value，
/// 需配合支持 ICU 的库（如 intl）使用。
class _GetTranslations extends Exporter {
  const _GetTranslations({required super.outputDirPath});

  @override
  String get fileName => 'locales';

  @override
  String? get extensionName => 'g.dart';

  String get className => 'MyLocale';

  @override
  Future<void> buildFile(File outputFile, L10nSheet sheetData) async {
    final buffer = StringBuffer();
    buffer.writeln('// coverage:ignore-file');
    buffer.writeln('// ignore_for_file: type=lint');
    buffer.writeln();
    buffer.writeln("import 'package:get/get.dart';");
    buffer.writeln();
    buffer.writeln('class $className extends Translations {');
    buffer.writeln('  @override');

    final mapDataTemp = <String, Map<String, String>>{};
    for (final language in sheetData.languages) {
      final temp = <String, String>{};
      for (final item in sheetData.items) {
        final value = _getXValue(item, language);
        if (value != null) temp[item.key] = value;
      }
      mapDataTemp[language] = temp;
    }

    final mapString = const JsonEncoder.withIndent('  ').convert(mapDataTemp);
    buffer
        .writeln('  Map<String, Map<String, String>> get keys => $mapString;');
    buffer.writeln('}');

    await outputFile.writeAsString(
      getDartFormatter(outputDirPath).format(buffer.toString()),
    );
  }
}

// ── 工具函数 ────────────────────────────────────────────────────

/// 为 GetX 获取词条在指定语言的值
///
/// - SimpleItem/PlaceholderItem：返回原始模板字符串（类型注解已去除）
/// - PluralItem/SelectItem/OrdinalItem：返回 ICU 字符串
/// - IcuItem：返回原始 ICU 字符串
String? _getXValue(L10nItem item, String language) {
  return switch (item) {
    SimpleItem() => item.valueFor(language),
    PlaceholderItem() => item.valueFor(language)?._stripTypes,
    PluralItem() => item.toIcu(language),
    SelectItem() => item.toIcu(language),
    OrdinalItem() => item.toIcu(language),
    IcuItem() => item.valueFor(language),
  };
}

extension on String {
  /// 去除 {name:type} 中的类型注解，还原为 {name}
  String get _stripTypes => replaceAllMapped(
        RegExp(r'\{(\w+):\w+\}'),
        (m) => '{${m.group(1)!}}',
      );
}
