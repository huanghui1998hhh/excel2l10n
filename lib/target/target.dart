import 'dart:collection';
import 'dart:io';

import 'package:dart_style/dart_style.dart';
import 'package:meta/meta.dart';
import 'package:pub_semver/pub_semver.dart';

import '../excel/excel.dart';
import '../exporter/exporter.dart';
import '../settings.dart';
import 'arb.dart';
import 'getx.dart';
import 'localizations.dart';

/// 导出目标接口
///
/// 定义将本地化数据导出为特定格式的标准接口
abstract class Target {
  const Target({
    required this.sheetData,
    required this.outputDirPath,
  });

  final L10nSheet sheetData;
  final String outputDirPath;

  List<BaseExporter> get exporters;

  Future<void> export() async =>
      Future.wait(exporters.map((e) => e.export(sheetData)));
}

/// 目标工厂类
///
/// 负责根据配置创建对应的导出目标实例
class TargetFactory {
  const TargetFactory(this.settings);

  final Settings settings;

  /// 创建目标实例
  Target create(L10nSheet sheetData) {
    final targetNode = settings.targetNode;
    final outputDirPath = settings.outputDirPath;

    final name = switch (targetNode) {
      final String e => e,
      {'name': final String e} => e,
      _ => throw const TargetSettingsError(),
    };

    T possibleTargetValue<T>(String key, {required T defaultValue}) {
      if (targetNode is MapBase) {
        return (targetNode[key] as T?) ?? defaultValue;
      } else {
        return defaultValue;
      }
    }

    try {
      switch (name) {
        case 'getx':
          return GetX(
            sheetData: sheetData,
            outputDirPath: outputDirPath,
          );
        case 'arb':
          return Arb(
            sheetData: sheetData,
            outputDirPath: outputDirPath,
            genL10nYaml: possibleTargetValue(
              'genL10nYaml',
              defaultValue: false,
            ),
          );
        case 'localizations':
          return Localizations(
            sheetData: sheetData,
            outputDirPath: outputDirPath,
            className: possibleTargetValue(
              'className',
              defaultValue: 'L',
            ),
            outputFileName: possibleTargetValue(
              'outputFileName',
              defaultValue: 'app_localizations',
            ),
            genExtension: possibleTargetValue(
              'genExtension',
              defaultValue: false,
            ),
          );
      }
    } catch (e) {
      if (e is TargetSettingsError) rethrow;
      throw TargetSettingsError(name, e.toString());
    }

    throw UnsupportedTargetError(name);
  }
}

/// 目标配置错误
class TargetSettingsError extends FormatException {
  const TargetSettingsError([String? target, String? detail])
      : super(
          detail != null
              ? 'Yaml target($target) settings error: $detail'
              : 'Yaml target($target) settings error',
        );
}

/// 不支持的目标错误
class UnsupportedTargetError extends Error {
  UnsupportedTargetError(this.target);
  final String target;

  @override
  String toString() => 'Unsupported target: $target';
}

final dartFormatter = DartFormatter(
  languageVersion: getDartLanguageVersion(),
);

@visibleForTesting
Version getDartLanguageVersion() {
  final version = Platform.version.split(' ').first;
  final parts = version.split('.');
  if (parts.length >= 2) {
    return Version(int.parse(parts[0]), int.parse(parts[1]), 0);
  }
  return Version(3, 0, 0);
}
