import 'dart:convert';
import 'dart:io';

import '../excel/excel.dart';
import '../exporter/exporter.dart';
import 'target.dart';

class Arb extends Target {
  Arb({
    required super.sheetData,
    required super.outputDirPath,
    required bool genL10nYaml,
  }) : _genL10nYaml = genL10nYaml;

  final bool _genL10nYaml;

  @override
  List<BaseExporter> get exporters => [
        if (_genL10nYaml) _L10nYaml(outputDirPath: outputDirPath),
        for (final language in sheetData.languages)
          _ArbHelper(
            language: language,
            outputDirPath: outputDirPath,
          ),
      ];
}

class _L10nYaml extends BaseExporter {
  const _L10nYaml({required super.outputDirPath});

  @override
  String get fileName => 'l10n';

  @override
  String? get extensionName => 'yaml';

  String get outputClassName => 'L';

  @override
  Future<void> export(L10nSheet sheetData) async {
    // l10n.yaml 应该放在项目根目录，而不是 output 目录
    File outputFile = File(fullFileName);
    outputFile = await outputFile.create(recursive: true);

    await outputFile.writeAsString('''
arb-dir: $outputDirPath
output-dir: $outputDirPath/gen
template-arb-file: app_${sheetData.languages.first}.arb
synthetic-package: false
output-class: $outputClassName
''');
  }
}

class _ArbHelper extends Exporter {
  const _ArbHelper({
    required this.language,
    required super.outputDirPath,
  });

  @override
  String get fileName => 'app_$language';

  @override
  String? get extensionName => 'arb';

  final String language;

  @override
  Future<void> buildFile(File outputFile, L10nSheet sheetData) async {
    final arbTemplate = <String, dynamic>{};
    arbTemplate['@@locale'] = language;

    for (final item in sheetData.items) {
      final value = _arbValue(item, language);
      if (value == null) continue;

      arbTemplate[item.key] = value;
      final meta = _arbMetadata(item);
      if (meta.isNotEmpty) arbTemplate['@${item.key}'] = meta;
    }

    await outputFile
        .writeAsString(const JsonEncoder.withIndent('  ').convert(arbTemplate));
  }
}

// ── ARB 值生成 ──────────────────────────────────────────────────

/// 为指定语言生成 ARB value 字符串
String? _arbValue(L10nItem item, String language) {
  return switch (item) {
    SimpleItem() => item.valueFor(language),
    // PlaceholderItem 需要去除类型注解：{count:int} → {count}
    PlaceholderItem() => item.valueFor(language)?._stripTypes,
    PluralItem() => item.toIcu(language),
    SelectItem() => item.toIcu(language),
    OrdinalItem() => item.toIcu(language),
    IcuItem() => item.valueFor(language),
  };
}

/// 生成 ARB @metadata 对象
Map<String, dynamic> _arbMetadata(L10nItem item) {
  final meta = <String, dynamic>{};
  if (item.description != null) meta['description'] = item.description;

  switch (item) {
    case SimpleItem() || IcuItem():
      // 无 placeholders 元数据
      break;

    case PlaceholderItem():
      if (item.params.isNotEmpty) {
        meta['placeholders'] = {
          for (final p in item.params) p.name: {'type': p.type.arbType},
        };
      }

    case PluralItem():
      meta['placeholders'] = {
        item.pivotParam: {'type': 'num'},
        for (final p in item.additionalParams) p.name: {'type': p.type.arbType},
      };

    case SelectItem():
      meta['placeholders'] = {
        item.pivotParam: {'type': 'String'},
        for (final p in item.additionalParams) p.name: {'type': p.type.arbType},
      };

    case OrdinalItem():
      meta['placeholders'] = {
        item.pivotParam: {'type': 'num'},
        for (final p in item.additionalParams) p.name: {'type': p.type.arbType},
      };
  }

  return meta;
}

// ── 工具扩展 ────────────────────────────────────────────────────

extension on String {
  /// 去除 {name:type} 中的类型注解，还原为 ARB 格式的 {name}
  String get _stripTypes => replaceAllMapped(
        RegExp(r'\{(\w+):\w+\}'),
        (m) => '{${m.group(1)!}}',
      );
}
