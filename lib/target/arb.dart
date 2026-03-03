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

    for (final entry in sheetData.data.entries) {
      final value = entry.value.data[language];
      if (value == null) continue;
      final key = entry.key;
      arbTemplate[key] = value;
      arbTemplate['@$key'] = entry.value.toMetadata(language);
    }

    await outputFile
        .writeAsString(const JsonEncoder.withIndent('  ').convert(arbTemplate));
  }
}

final _placeholderReg = RegExp(r'\{(\w+)\}');

extension on DataRow {
  dynamic toMetadata(String language) {
    final placeholders = _placeholderReg.allMatches(data[language]!);

    return {
      if (description != null) 'description': description,
      if (placeholders.isNotEmpty)
        'placeholders': {
          for (final match in placeholders) match.group(1): {'type': 'String'},
        },
    };
  }
}
