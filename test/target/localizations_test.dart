import 'dart:io';

import 'package:csv/csv.dart';
import 'package:excel2l10n/excel/excel.dart';
import 'package:excel2l10n/target/localizations.dart';
import 'package:test/test.dart';

// ── 测试数据加载 ────────────────────────────────────────────────

const _csvPath = 'test/assets/test_l10n_excel.csv';
const _testSheet = Sheet('test_id', 'Test Sheet');

List<List<String?>> _loadCsv(String path) {
  final csvString = File(path).readAsStringSync();
  final rows = csv.decode(csvString);
  return rows.map((row) => row.map((e) => e?.toString()).toList()).toList();
}

// ── 辅助：运行导出并读取生成内容 ────────────────────────────────

Future<Map<String, String>> _export({
  String className = 'L',
  String outputFileName = 'app_l10n',
  bool genExtension = false,
  Directory? dir,
}) async {
  final tmpDir = dir ?? Directory.systemTemp.createTempSync('l10n_test_');
  final sheet = L10nSheet(_testSheet, _loadCsv(_csvPath));
  final target = Localizations(
    sheetData: sheet,
    outputDirPath: tmpDir.path,
    outputFileName: outputFileName,
    className: className,
    genExtension: genExtension,
  );
  await target.export();
  final files = <String, String>{};
  for (final f in tmpDir.listSync().whereType<File>()) {
    files[f.uri.pathSegments.last] = f.readAsStringSync();
  }
  return files;
}

// ── 主测试入口 ──────────────────────────────────────────────────

void main() {
  late Directory tmpDir;
  late Map<String, String> files;

  setUpAll(() async {
    tmpDir = Directory.systemTemp.createTempSync('l10n_test_main_');
    files = await _export(dir: tmpDir);
  });

  tearDownAll(() => tmpDir.deleteSync(recursive: true));

  // ── 抽象文件(app_l10n.dart)mixin 签名 ─────────────────────

  group('抽象文件 · mixin 签名', () {
    late String content;
    setUpAll(() => content = files['app_l10n.dart']!);

    group('SimpleItem(greeting)', () {
      test('description 注释存在', () {
        expect(content, contains('/// 问候语'));
      });
      test('抽象 getter 声明', () {
        expect(content, contains('String get greeting;'));
      });
    });

    group('PlaceholderItem(welcome)', () {
      test('String 方法声明', () {
        expect(content, contains('String welcome(String name);'));
      });
      test('TextSpan 方法声明', () {
        expect(content, contains('TextSpan welcomeSpan(InlineSpan name);'));
      });
    });

    group('PlaceholderItem 类型化占位符(fileSize)', () {
      test('String 方法声明(double 参数)', () {
        expect(content, contains('String fileSize(double size);'));
      });
      test('TextSpan 方法声明(InlineSpan 参数)', () {
        expect(content, contains('TextSpan fileSizeSpan(InlineSpan size);'));
      });
    });

    group('PluralItem(itemCount)', () {
      test('String 方法声明(num pivot)', () {
        expect(content, contains('String itemCount(num count);'));
      });
      test('TextSpan 方法声明(num pivot)', () {
        expect(content, contains('TextSpan itemCountSpan(num count);'));
      });
    });

    group('SelectItem(userTitle)', () {
      test('String 方法声明(String pivot + String additional)', () {
        expect(
          content,
          contains('String userTitle(String gender, String name);'),
        );
      });
      test('TextSpan 方法声明(String pivot + InlineSpan additional)', () {
        expect(
          content,
          contains('TextSpan userTitleSpan(String gender, InlineSpan name);'),
        );
      });
    });

    group('OrdinalItem(rankLabel)', () {
      test('String 方法声明(num pivot)', () {
        expect(content, contains('String rankLabel(num position);'));
      });
      test('TextSpan 方法声明(num pivot)', () {
        expect(content, contains('TextSpan rankLabelSpan(num position);'));
      });
    });

    group('IcuItem(complex)跳过', () {
      test('不包含 complex 任何声明', () {
        expect(content, isNot(contains('complex')));
      });
      test('不包含 IcuItem 的 String getter', () {
        expect(content, isNot(contains('String get complex')));
      });
    });
  });

  // ── en 语言实现(app_l10n_en.dart)────────────────────────────

  group('en 语言实现', () {
    late String content;
    setUpAll(() => content = files['app_l10n_en.dart']!);

    group('SimpleItem(greeting)', () {
      test('String getter 返回 Hello', () {
        expect(content, contains("String get greeting => 'Hello';"));
      });
    });

    group('PlaceholderItem(welcome)', () {
      test('String 方法含插值', () {
        // Dart 源码中 ${name} 是插值，读为文本时为 ${name}
        expect(
          content,
          contains(r"String welcome(String name) => 'Hello, ${name}';"),
        );
      });
      test('TextSpan 方法含纯文本 span', () {
        expect(content, contains("TextSpan(text: 'Hello, ')"));
      });
      test('TextSpan 方法含 InlineSpan 参数 name', () {
        // name 作为 InlineSpan 直接出现在 children 中
        expect(content, contains('welcomeSpan(InlineSpan name)'));
        expect(content, contains('name,'));
      });
    });

    group('PlaceholderItem 类型化占位符(fileSize)', () {
      test('String 方法含插值', () {
        expect(
          content,
          contains(r"String fileSize(double size) => '${size} MB';"),
        );
      });
      test('TextSpan 方法含纯文本 span " MB"', () {
        expect(content, contains("TextSpan(text: ' MB')"));
      });
      test('TextSpan 方法含 InlineSpan 参数 size', () {
        expect(content, contains('fileSizeSpan(InlineSpan size)'));
      });
    });

    group('PluralItem · String 版本(itemCount)', () {
      test('使用 intl.Intl.plural', () {
        expect(content, contains('intl.Intl.plural('));
      });
      test('包含 one 形式', () {
        expect(content, contains(r"one: '${count} item'"));
      });
      test('包含 other 形式', () {
        expect(content, contains(r"other: '${count} items'"));
      });
    });

    group('PluralItem · TextSpan 版本(itemCount)', () {
      test('使用 intl.Intl.pluralLogic', () {
        expect(content, contains('intl.Intl.pluralLogic('));
      });
      test('方法签名正确', () {
        expect(content, contains('TextSpan itemCountSpan(num count)'));
      });
      test('one 形式含 pivot span 和纯文本', () {
        expect(content, contains(r"TextSpan(text: '$count')"));
        expect(content, contains("const TextSpan(text: ' item')"));
      });
      test('other 形式含纯文本 " items"', () {
        expect(content, contains("const TextSpan(text: ' items')"));
      });
    });

    group('SelectItem · String 版本(userTitle)', () {
      test('使用 intl.Intl.select', () {
        expect(content, contains('intl.Intl.select('));
      });
      test('包含 male 形式', () {
        expect(content, contains(r"'male': 'Mr. ${name}'"));
      });
      test('包含 female 形式', () {
        expect(content, contains(r"'female': 'Ms. ${name}'"));
      });
      test('包含 other 形式', () {
        expect(content, contains(r"'other': 'Mt. ${name}'"));
      });
    });

    group('SelectItem · TextSpan 版本(userTitle)', () {
      test('使用 intl.Intl.selectLogic', () {
        expect(content, contains('intl.Intl.selectLogic('));
      });
      test('方法签名正确(String pivot + InlineSpan additional)', () {
        expect(
          content,
          contains('TextSpan userTitleSpan(String gender, InlineSpan name)'),
        );
      });
      test('male 形式含纯文本 "Mr. " 和 InlineSpan name', () {
        expect(content, contains("const TextSpan(text: 'Mr. ')"));
      });
      test('female 形式含纯文本 "Ms. "', () {
        expect(content, contains("const TextSpan(text: 'Ms. ')"));
      });
      test('other 形式含纯文本 "Mt. "', () {
        expect(content, contains("const TextSpan(text: 'Mt. ')"));
      });
    });

    group('OrdinalItem · String 版本(rankLabel)', () {
      test('使用 intl.Intl.plural(ordinal 复用 plural)', () {
        // 注意：en 文件同时含 itemCount 和 rankLabel，两者都用 plural；
        // 通过检查 position 参数来区分
        expect(content, contains('intl.Intl.plural('));
      });
      test('one 形式 "st"', () {
        expect(content, contains(r"one: '${position}st'"));
      });
      test('two 形式 "nd"', () {
        expect(content, contains(r"two: '${position}nd'"));
      });
      test('few 形式 "rd"', () {
        expect(content, contains(r"few: '${position}rd'"));
      });
      test('other 形式 "th"', () {
        expect(content, contains(r"other: '${position}th'"));
      });
    });

    group('OrdinalItem · TextSpan 版本(rankLabel)', () {
      test('方法签名正确', () {
        expect(content, contains('TextSpan rankLabelSpan(num position)'));
      });
      test('使用 intl.Intl.pluralLogic', () {
        // 两处 pluralLogic：itemCount 和 rankLabel；均应存在
        expect(content, contains('intl.Intl.pluralLogic('));
      });
      test('one 形式含 "st" 纯文本', () {
        expect(content, contains("const TextSpan(text: 'st')"));
      });
      test('two 形式含 "nd" 纯文本', () {
        expect(content, contains("const TextSpan(text: 'nd')"));
      });
      test('few 形式含 "rd" 纯文本', () {
        expect(content, contains("const TextSpan(text: 'rd')"));
      });
      test('other 形式含 "th" 纯文本', () {
        expect(content, contains("const TextSpan(text: 'th')"));
      });
      test('pivot position 以 TextSpan 渲染', () {
        expect(content, contains(r"TextSpan(text: '$position')"));
      });
    });

    group('IcuItem(complex)跳过', () {
      test('不包含 complex 任何实现', () {
        expect(content, isNot(contains('complex')));
      });
    });
  });

  // ── zh 语言实现(app_l10n_zh.dart)────────────────────────────

  group('zh 语言实现', () {
    late String content;
    setUpAll(() => content = files['app_l10n_zh.dart']!);

    test('SimpleItem greeting 中文', () {
      expect(content, contains("String get greeting => '你好';"));
    });

    test('PlaceholderItem welcome 中文插值', () {
      expect(
        content,
        contains(r"String welcome(String name) => '你好，${name}';"),
      );
    });

    test('PlaceholderItem welcome TextSpan 含中文纯文本', () {
      expect(content, contains("TextSpan(text: '你好，')"));
    });

    test('PluralItem itemCount zh one 形式', () {
      expect(content, contains(r"one: '${count} 件'"));
    });

    test('PluralItem itemCount TextSpan zh one 含 "件"', () {
      expect(content, contains("const TextSpan(text: ' 件')"));
    });

    test('SelectItem userTitle zh male 形式(name 在前)', () {
      expect(content, contains(r"'male': '${name}先生'"));
    });

    test('SelectItem userTitle TextSpan zh male 含 "先生"', () {
      expect(content, contains("const TextSpan(text: '先生')"));
    });

    test('OrdinalItem rankLabel zh one 形式', () {
      expect(content, contains(r"one: '第${position}名'"));
    });

    test('OrdinalItem rankLabel TextSpan zh 含 "第" 和 "名"', () {
      expect(content, contains("const TextSpan(text: '第')"));
      expect(content, contains("const TextSpan(text: '名')"));
    });

    test('不包含 complex 任何实现', () {
      expect(content, isNot(contains('complex')));
    });
  });

  // ── 文件结构断言 ─────────────────────────────────────────────

  group('生成文件结构', () {
    test('genExtension=false 时不生成 extension 文件', () {
      final extensionFiles =
          files.keys.where((k) => k.startsWith('extension_')).toList();
      expect(extensionFiles, isEmpty);
    });
  });

  // ── genExtension 骨架生成 ────────────────────────────────────

  group('genExtension=true 骨架生成', () {
    late Directory extDir;
    late Map<String, String> extFiles;

    setUpAll(() async {
      extDir = Directory.systemTemp.createTempSync('l10n_test_ext_');
      extFiles = await _export(
        dir: extDir,
        className: 'AppL',
        outputFileName: 'app_localizations',
        genExtension: true,
      );
    });

    tearDownAll(() => extDir.deleteSync(recursive: true));

    test('生成主 extension 骨架文件', () {
      expect(extFiles.keys, contains('extension_app_localizations.dart'));
    });

    test('生成 en extension 骨架文件', () {
      expect(extFiles.keys, contains('extension_app_localizations_en.dart'));
    });

    test('生成 zh extension 骨架文件', () {
      expect(extFiles.keys, contains('extension_app_localizations_zh.dart'));
    });

    test('主 extension 含正确的 mixin 声明', () {
      final ext = extFiles['extension_app_localizations.dart']!;
      expect(ext, contains('mixin AppLExtensionMixin'));
    });

    test('en extension 含正确的 mixin 声明', () {
      final ext = extFiles['extension_app_localizations_en.dart']!;
      expect(ext, contains('mixin AppLExtensionEnMixin'));
    });

    test('语言实现文件 with extension mixin', () {
      final en = extFiles['app_localizations_en.dart']!;
      expect(en, contains('with AppLExtensionEnMixin'));
    });

    test('二次导出时 extension 骨架文件不覆盖(NoOverrideExporter)', () async {
      // 向 extension 文件写入自定义内容
      final extFile = File('${extDir.path}/extension_app_localizations.dart');
      const marker = '// CUSTOM CONTENT - should not be overwritten';
      extFile.writeAsStringSync(marker);

      // 再次导出
      await _export(
        dir: extDir,
        className: 'AppL',
        outputFileName: 'app_localizations',
        genExtension: true,
      );

      // 自定义内容应保留
      expect(extFile.readAsStringSync(), equals(marker));
    });
  });
}
