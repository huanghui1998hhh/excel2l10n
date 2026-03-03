import 'dart:io';

import 'package:excel2l10n/platform/platform.dart';
import 'package:excel2l10n/settings.dart';
import 'package:excel2l10n/target/target.dart';

void main(List<String> arguments) async {
  try {
    // 1. 加载配置
    final configPath = _parseConfigPath(arguments);
    final settings = Settings.fromFile(configPath);

    // 2. 创建平台实例并准备
    final platformFactory = PlatformFactory(settings);
    final platform = platformFactory.create();
    await platform.prepare();

    // 3. 获取所有工作表数据
    final sheets = await platform.getSheets();
    if (sheets.isEmpty) {
      print('warning: no sheets found');
      return;
    }

    print(
      'found ${sheets.length} sheet(s): ${sheets.map((e) => e.title).join(', ')}',
    );

    // 4. 获取并合并所有本地化数据
    final sheetsData = (await Future.wait(sheets.map(platform.getL10nSheet)))
        .reduce((a, b) => a + b);

    print(
      '${sheetsData.items.length} key(s), ${sheetsData.languages.length} language(s)',
    );

    // 5. 创建目标并导出
    final targetFactory = TargetFactory(settings);
    final target = targetFactory.create(sheetsData);
    await target.export();

    print('done. output: ${settings.outputDirPath}');
  } on SettingsFileNotFoundError catch (e) {
    _exitWithError('config error: $e');
  } on SettingsFileEmptyError catch (e) {
    _exitWithError('config error: $e');
  } on SettingsFormatError catch (e) {
    _exitWithError('config format error: $e');
  } on PlatformSettingsError catch (e) {
    _exitWithError('platform config error: $e');
  } on UnsupportedPlatformError catch (e) {
    _exitWithError('$e');
  } on TargetSettingsError catch (e) {
    _exitWithError('target config error: $e');
  } on UnsupportedTargetError catch (e) {
    _exitWithError('$e');
  } catch (e, stackTrace) {
    _exitWithError('unexpected error: $e\n$stackTrace');
  }
}

/// 解析配置文件路径
String _parseConfigPath(List<String> arguments) {
  // 简单的参数解析，支持 --config=path 或 -c path
  for (var i = 0; i < arguments.length; i++) {
    final arg = arguments[i];
    if (arg.startsWith('--config=')) {
      return arg.substring('--config='.length);
    }
    if ((arg == '--config' || arg == '-c') && i + 1 < arguments.length) {
      return arguments[i + 1];
    }
  }
  return 'excel2l10n.yaml';
}

/// 打印错误并退出
Never _exitWithError(String message) {
  stderr.writeln('error: $message');
  exit(1);
}
