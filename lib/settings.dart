import 'dart:io';

import 'package:yaml/yaml.dart';

/// 应用配置类
///
/// 通过依赖注入使用，而不是静态访问
class Settings {
  factory Settings.fromFile([String path = 'excel2l10n.yaml']) {
    final file = File(path);
    if (!file.existsSync()) {
      throw SettingsFileNotFoundError(path);
    }

    final content = file.readAsStringSync();
    if (content.trim().isEmpty) {
      throw SettingsFileEmptyError(path);
    }

    final yaml = loadYaml(content);
    if (yaml is! YamlMap) {
      throw const SettingsFormatError('配置文件根节点必须是一个 Map');
    }

    return Settings._(yaml);
  }

  Settings._(this._map);

  final YamlMap _map;

  /// 获取原始配置 Map
  YamlMap get raw => _map;

  /// 输出目录路径
  String get outputDirPath => _map['output_dir'] as String? ?? 'output';

  /// 获取平台配置节点
  dynamic get platformNode => _map['platform'];

  /// 获取目标配置节点
  dynamic get targetNode => _map['target'];

  /// 安全获取配置值
  T? getValue<T>(String key) {
    final value = _map[key];
    return value is T ? value : null;
  }
}

/// 配置文件未找到错误
class SettingsFileNotFoundError extends Error {
  SettingsFileNotFoundError(this.path);
  final String path;

  @override
  String toString() => '配置文件未找到: $path';
}

/// 配置文件为空错误
class SettingsFileEmptyError extends Error {
  SettingsFileEmptyError(this.path);
  final String path;

  @override
  String toString() => '配置文件为空: $path';
}

/// 配置格式错误
class SettingsFormatError extends FormatException {
  const SettingsFormatError(super.message);
}
