import 'package:dio/dio.dart';

import '../excel/excel.dart';
import '../settings.dart';
import 'feishu.dart';

/// 平台接口
///
/// 定义从在线表格平台获取数据的标准接口
abstract class Platform {
  /// Do some preparation work before using the platform.
  ///
  /// Like get access token & set to headers, etc.
  Future<void> prepare();

  /// Get all sheets data from the platform. Like [Sheet.id] and [Sheet.title].
  ///
  /// An excel file may contain multiple sheets.
  Future<List<Sheet>> getSheets();

  /// Get the l10n data by [Sheet].
  Future<L10nSheet> getL10nSheet(Sheet sheet);
}

/// 平台工厂类
///
/// 负责根据配置创建对应的平台实例
class PlatformFactory {
  const PlatformFactory(this.settings, {Dio? dio}) : _dio = dio;

  final Settings settings;
  final Dio? _dio;

  /// 创建平台实例
  Platform create() {
    final platformNode = settings.platformNode;
    final name = switch (platformNode) {
      final String e => e,
      {'name': final String e} => e,
      _ => throw const PlatformSettingsError(),
    };

    try {
      switch (name) {
        case 'feishu':
          return Feishu(
            appId: platformNode['app_id'] as String,
            appSecret: platformNode['app_secret'] as String,
            spreadsheetToken: platformNode['spreadsheet_token'] as String,
            dio: _dio ?? Dio(),
          );
      }
    } catch (e) {
      if (e is PlatformSettingsError) rethrow;
      throw PlatformSettingsError(name, e.toString());
    }

    throw UnsupportedPlatformError(name);
  }
}

/// 平台配置错误
class PlatformSettingsError extends FormatException {
  const PlatformSettingsError([String? platform, String? detail])
      : super(
          detail != null
              ? 'Yaml platform($platform) settings error: $detail'
              : 'Yaml platform($platform) settings error',
        );
}

/// 不支持的平台错误
class UnsupportedPlatformError extends Error {
  UnsupportedPlatformError(this.platform);
  final String platform;

  @override
  String toString() => 'Unsupported platform: $platform';
}
