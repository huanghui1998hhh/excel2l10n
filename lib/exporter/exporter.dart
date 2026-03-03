import 'dart:io';

import '../excel/excel.dart';

/// 导出器基类
abstract class BaseExporter {
  const BaseExporter({required this.outputDirPath});

  final String outputDirPath;

  String get fileName;
  String? get extensionName;

  String get fullFileName =>
      '$fileName${extensionName == null ? '' : '.$extensionName'}';

  String get fullPath => '$outputDirPath/$fullFileName';

  Future<void> export(L10nSheet sheetData);
}

/// 单文件导出器
///
/// One exporter for one file
abstract class Exporter extends BaseExporter {
  const Exporter({required super.outputDirPath});

  @override
  Future<void> export(L10nSheet sheetData) async {
    File outputFile = File(fullPath);
    outputFile = await outputFile.create(recursive: true);
    await buildFile(outputFile, sheetData);
  }

  Future<void> buildFile(File outputFile, L10nSheet sheetData);
}

/// 不覆盖已存在文件的导出器
abstract class NoOverrideExporter extends Exporter {
  const NoOverrideExporter({required super.outputDirPath});

  @override
  Future<void> export(L10nSheet sheetData) async {
    File outputFile = File(fullPath);
    if (outputFile.existsSync()) {
      return;
    }
    outputFile = await outputFile.create(recursive: true);
    await buildFile(outputFile, sheetData);
  }
}
