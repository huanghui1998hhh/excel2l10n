import 'dart:io';

import 'package:csv/csv.dart';
import 'package:excel2l10n/excel/excel.dart';
import 'package:test/test.dart';

// ── 测试数据加载 ────────────────────────────────────────────────

/// 从 CSV 文件加载并转换为 L10nSheet 所需的 List<List<String?>>
List<List<String?>> _loadCsv(String path) {
  final csvString = File(path).readAsStringSync();
  // csv v7 API：csv.decode() 返回 List<List<dynamic>>，自动处理引号字段
  final rows = csv.decode(csvString);
  return rows.map((row) => row.map((e) => e?.toString()).toList()).toList();
}

// 测试用 CSV 路径（相对于项目根目录运行 dart test）
const _csvPath = 'test/assets/test_l10n_excel.csv';
const _testSheet = Sheet('test_id', 'Test Sheet');

// ── 主测试入口 ──────────────────────────────────────────────────

void main() {
  late L10nSheet sheet;

  setUpAll(() {
    final data = _loadCsv(_csvPath);
    sheet = L10nSheet(_testSheet, data);
  });

  // ── 基础结构 ────────────────────────────────────────────────

  group('基础结构', () {
    test('解析出正确的语言列表', () {
      expect(sheet.languages, equals(['en', 'zh']));
    });

    test('解析出正确的词条数量（7 条）', () {
      // greeting, welcome, fileSize, itemCount, userTitle, rankLabel, complex
      expect(sheet.items.length, equals(7));
    });

    test('itemMap 包含所有 key', () {
      expect(
        sheet.itemMap.keys,
        containsAll([
          'greeting',
          'welcome',
          'fileSize',
          'itemCount',
          'userTitle',
          'rankLabel',
          'complex',
        ]),
      );
    });
  });

  // ── 第一层：SimpleItem ──────────────────────────────────────

  group('第一层 · SimpleItem（greeting）', () {
    late SimpleItem item;

    setUpAll(() => item = sheet.itemMap['greeting']! as SimpleItem);

    test('类型正确', () => expect(item, isA<SimpleItem>()));
    test('description 正确', () => expect(item.description, '问候语'));

    test('en 翻译正确', () => expect(item.translations['en'], 'Hello'));
    test('zh 翻译正确', () => expect(item.translations['zh'], '你好'));

    test('valueFor en', () => expect(item.valueFor('en'), 'Hello'));
    test('valueFor zh', () => expect(item.valueFor('zh'), '你好'));

    test('valueFor 未知语言 fallback 到首个非空值', () {
      expect(item.valueFor('fr'), 'Hello');
    });
  });

  // ── 第一层：PlaceholderItem（String 占位符） ─────────────────

  group('第一层 · PlaceholderItem · String 占位符（welcome）', () {
    late PlaceholderItem item;

    setUpAll(() => item = sheet.itemMap['welcome']! as PlaceholderItem);

    test('类型正确', () => expect(item, isA<PlaceholderItem>()));

    test('params 数量为 1', () => expect(item.params.length, 1));
    test('param[0] 名称为 name', () => expect(item.params[0].name, 'name'));
    test('param[0] 类型为 string', () {
      expect(item.params[0].type, PlaceholderType.string);
    });

    test('en 翻译保留原始模板', () {
      // CSV 中的 "Hello, {name}" 是引号字段，csv 解析后应去除外层引号
      expect(item.translations['en'], 'Hello, {name}');
    });
    test('zh 翻译正确', () => expect(item.translations['zh'], '你好，{name}'));
  });

  // ── 第一层：PlaceholderItem（类型化占位符 :double） ──────────

  group('第一层 · PlaceholderItem · 类型化占位符（fileSize）', () {
    late PlaceholderItem item;

    setUpAll(() => item = sheet.itemMap['fileSize']! as PlaceholderItem);

    test('类型正确', () => expect(item, isA<PlaceholderItem>()));

    test('params 数量为 1', () => expect(item.params.length, 1));
    test('param[0] 名称为 size', () => expect(item.params[0].name, 'size'));
    test('param[0] 类型为 doubleType', () {
      expect(item.params[0].type, PlaceholderType.doubleType);
    });
    test('dartType 为 double', () {
      expect(item.params[0].type.dartType, 'double');
    });
    test('arbType 为 double', () {
      expect(item.params[0].type.arbType, 'double');
    });

    test('翻译保留类型注解（供 Target 层处理）', () {
      expect(item.translations['en'], '{size:double} MB');
    });
  });

  // ── 第二层：PluralItem ──────────────────────────────────────

  group('第二层 · PluralItem（itemCount）', () {
    late PluralItem item;

    setUpAll(() => item = sheet.itemMap['itemCount']! as PluralItem);

    test('类型正确', () => expect(item, isA<PluralItem>()));
    test('pivotParam 为 count', () => expect(item.pivotParam, 'count'));

    test('en 含 one 和 other 两个形式', () {
      expect(
        item.translations['en']?.keys,
        containsAll([PluralForm.one, PluralForm.other]),
      );
    });
    test('en · one 形式值正确', () {
      expect(item.translations['en']?[PluralForm.one], '{count} item');
    });
    test('en · other 形式值正确', () {
      expect(item.translations['en']?[PluralForm.other], '{count} items');
    });
    test('zh · one 形式值正确', () {
      expect(item.translations['zh']?[PluralForm.one], '{count} 件');
    });

    test('additionalParams 为空（count 是 pivot）', () {
      expect(item.additionalParams, isEmpty);
    });
    test('allParams 只含 pivot（num count）', () {
      expect(item.allParams.length, 1);
      expect(item.allParams[0].name, 'count');
      expect(item.allParams[0].type, PlaceholderType.numType);
    });

    test('toIcu en 生成正确的 ICU 字符串', () {
      expect(
        item.toIcu('en'),
        '{count, plural, one{{count} item} other{{count} items}}',
      );
    });
    test('valueFor en 返回 ICU 字符串', () {
      expect(item.valueFor('en'), item.toIcu('en'));
    });
  });

  // ── 第二层：SelectItem ──────────────────────────────────────

  group('第二层 · SelectItem（userTitle）', () {
    late SelectItem item;

    setUpAll(() => item = sheet.itemMap['userTitle']! as SelectItem);

    test('类型正确', () => expect(item, isA<SelectItem>()));
    test('pivotParam 为 gender', () => expect(item.pivotParam, 'gender'));

    test('en 含 male/female/other 三个 case', () {
      expect(
        item.translations['en']?.keys,
        containsAll(['male', 'female', 'other']),
      );
    });
    test('en · male 值正确', () {
      expect(item.translations['en']?['male'], 'Mr. {name}');
    });
    test('en · female 值正确', () {
      expect(item.translations['en']?['female'], 'Ms. {name}');
    });
    test('zh · male 值正确', () {
      expect(item.translations['zh']?['male'], '{name}先生');
    });

    // gender 是 pivot，name 出现在 form 值中 → 应被提取为 additionalParams
    test('additionalParams 含 name（name 不是 pivot）', () {
      expect(item.additionalParams.length, 1);
      expect(item.additionalParams[0].name, 'name');
      expect(item.additionalParams[0].type, PlaceholderType.string);
    });
    test('allParams 含 pivot gender 和附加参数 name，共 2 个', () {
      expect(item.allParams.length, 2);
      expect(item.allParams[0].name, 'gender');
      expect(item.allParams[0].type, PlaceholderType.string);
      expect(item.allParams[1].name, 'name');
      expect(item.allParams[1].type, PlaceholderType.string);
    });

    test('toIcu en 包含 select 关键字', () {
      expect(item.toIcu('en'), contains('{gender, select,'));
    });
    test('toIcu en 包含 male case', () {
      expect(item.toIcu('en'), contains('male{Mr. {name}}'));
    });
    test('toIcu en 包含 female case', () {
      expect(item.toIcu('en'), contains('female{Ms. {name}}'));
    });
    test('toIcu en 完整 ICU 字符串', () {
      expect(
        item.toIcu('en'),
        '{gender, select, male{Mr. {name}} female{Ms. {name}} other{Mt. {name}}}',
      );
    });
  });

  // ── 第二层：OrdinalItem ─────────────────────────────────────

  group('第二层 · OrdinalItem（rankLabel）', () {
    late OrdinalItem item;

    setUpAll(() => item = sheet.itemMap['rankLabel']! as OrdinalItem);

    test('类型正确', () => expect(item, isA<OrdinalItem>()));
    test('pivotParam 为 position', () => expect(item.pivotParam, 'position'));

    test('en 含 one/two/few/other 四个形式', () {
      expect(
        item.translations['en']?.keys,
        containsAll([
          PluralForm.one,
          PluralForm.two,
          PluralForm.few,
          PluralForm.other,
        ]),
      );
    });
    test('en · one 值正确', () {
      expect(item.translations['en']?[PluralForm.one], '{position}st');
    });
    test('en · two 值正确', () {
      expect(item.translations['en']?[PluralForm.two], '{position}nd');
    });
    test('en · few 值正确', () {
      expect(item.translations['en']?[PluralForm.few], '{position}rd');
    });
    test('en · other 值正确', () {
      expect(item.translations['en']?[PluralForm.other], '{position}th');
    });
    test('zh 翻译正确', () {
      expect(item.translations['zh']?[PluralForm.one], '第{position}名');
    });

    test('additionalParams 为空（position 是 pivot）', () {
      expect(item.additionalParams, isEmpty);
    });

    test('toIcu en 使用 selectordinal 关键字', () {
      expect(item.toIcu('en'), contains('{position, selectordinal,'));
    });
    test('toIcu en 包含 one case', () {
      expect(item.toIcu('en'), contains('one{{position}st}'));
    });
    test('toIcu en 完整 ICU 字符串', () {
      expect(
        item.toIcu('en'),
        '{position, selectordinal, one{{position}st} two{{position}nd} few{{position}rd} other{{position}th}}',
      );
    });
  });

  // ── 第三层：IcuItem ─────────────────────────────────────────

  group('第三层 · IcuItem（complex）', () {
    late IcuItem item;

    setUpAll(() => item = sheet.itemMap['complex']! as IcuItem);

    test('类型正确', () => expect(item, isA<IcuItem>()));

    test('en 保留原始 ICU 字符串', () {
      expect(
        item.translations['en'],
        '{c, plural, one{1 item} other{{c} items}}',
      );
    });
    test('zh 翻译为空时不存入 translations', () {
      expect(item.translations.containsKey('zh'), isFalse);
    });

    test('valueFor en 直接返回 ICU 字符串', () {
      expect(item.valueFor('en'), '{c, plural, one{1 item} other{{c} items}}');
    });
    test('description 为 null（@icu 注解被消费）', () {
      expect(item.description, isNull);
    });
  });

  // ── L10nSheet 合并运算符 ────────────────────────────────────

  group('L10nSheet operator +', () {
    test('合并后词条数量为两表之和', () {
      final sheet2 = L10nSheet(
        const Sheet('id2', 'Sheet 2'),
        [
          ['key', 'description', 'en', 'zh'],
          ['extra', '额外词条', 'Extra', '额外'],
        ],
      );
      final merged = sheet + sheet2;
      expect(merged.items.length, sheet.items.length + 1);
      expect(merged.itemMap['extra'], isA<SimpleItem>());
    });

    test('合并语言列表取并集', () {
      final sheet2 = L10nSheet(
        const Sheet('id2', 'Sheet 2'),
        [
          ['key', 'description', 'en', 'ja'],
          ['hello_ja', '', 'Hello', 'こんにちは'],
        ],
      );
      final merged = sheet + sheet2;
      expect(merged.languages, containsAll(['en', 'zh', 'ja']));
    });

    test('重复 key 后者覆盖前者', () {
      final sheet2 = L10nSheet(
        const Sheet('id2', 'Sheet 2'),
        [
          ['key', 'description', 'en', 'zh'],
          ['greeting', '覆盖', 'Hi', '嗨'],
        ],
      );
      final merged = sheet + sheet2;
      final greeting = merged.itemMap['greeting']! as SimpleItem;
      expect(greeting.translations['en'], 'Hi');
      expect(greeting.translations['zh'], '嗨');
    });
  });

  // ── itemMap 快速访问 ────────────────────────────────────────

  group('itemMap', () {
    test('通过 key 快速访问词条', () {
      expect(sheet.itemMap['greeting'], isA<SimpleItem>());
      expect(sheet.itemMap['itemCount'], isA<PluralItem>());
      expect(sheet.itemMap['complex'], isA<IcuItem>());
    });

    test('不存在的 key 返回 null', () {
      expect(sheet.itemMap['nonExistent'], isNull);
    });
  });

  // ── 注解后附加描述文本的解析 ─────────────────────────────────
  //
  // 验证 description 字段中"注解 + 换行 + 描述文本"格式的正确处理：
  // 注解部分作为词条类型标记，剩余文本作为词条描述传给 item。

  group('注解后附加描述文本', () {
    // ── 辅助：内联构造 L10nSheet ───────────────────────────────

    L10nSheet makeSheet(List<List<String?>> rows) => L10nSheet(
          const Sheet('inline', 'Inline'),
          [
            ['key', 'description', 'en', 'zh'],
            ...rows,
          ],
        );

    // ── PluralItem ─────────────────────────────────────────────

    group('PluralItem 注解后跟描述文本', () {
      late PluralItem item;

      setUpAll(() {
        final s = makeSheet([
          ['cnt', '@plural(count)\n数量', null, null],
          ['cnt[one]', null, '{count} item', '{count} 件'],
          ['cnt[other]', null, '{count} items', '{count} 件'],
        ]);
        item = s.itemMap['cnt']! as PluralItem;
      });

      test('类型识别正确', () => expect(item, isA<PluralItem>()));
      test('pivotParam 正确', () => expect(item.pivotParam, 'count'));
      test('description 为注解后的文本', () => expect(item.description, '数量'));
      test('翻译数据正常解析', () {
        expect(item.translations['en']?[PluralForm.one], '{count} item');
        expect(item.translations['en']?[PluralForm.other], '{count} items');
      });
    });

    // ── SelectItem ─────────────────────────────────────────────

    group('SelectItem 注解后跟描述文本', () {
      late SelectItem item;

      setUpAll(() {
        final s = makeSheet([
          ['title', '@select(gender)\n性别称谓', null, null],
          ['title[male]', null, 'Mr.', '先生'],
          ['title[female]', null, 'Ms.', '女士'],
          ['title[other]', null, 'Mx.', '其他'],
        ]);
        item = s.itemMap['title']! as SelectItem;
      });

      test('类型识别正确', () => expect(item, isA<SelectItem>()));
      test('pivotParam 正确', () => expect(item.pivotParam, 'gender'));
      test('description 为注解后的文本', () => expect(item.description, '性别称谓'));
      test('翻译数据正常解析', () {
        expect(item.translations['en']?['male'], 'Mr.');
        expect(item.translations['zh']?['female'], '女士');
      });
    });

    // ── OrdinalItem ────────────────────────────────────────────

    group('OrdinalItem 注解后跟描述文本', () {
      late OrdinalItem item;

      setUpAll(() {
        final s = makeSheet([
          ['rank', '@ordinal(pos)\n排名顺序', null, null],
          ['rank[one]', null, '{pos}st', '第{pos}名'],
          ['rank[other]', null, '{pos}th', '第{pos}名'],
        ]);
        item = s.itemMap['rank']! as OrdinalItem;
      });

      test('类型识别正确', () => expect(item, isA<OrdinalItem>()));
      test('pivotParam 正确', () => expect(item.pivotParam, 'pos'));
      test('description 为注解后的文本', () => expect(item.description, '排名顺序'));
      test('翻译数据正常解析', () {
        expect(item.translations['en']?[PluralForm.one], '{pos}st');
      });
    });

    // ── IcuItem ────────────────────────────────────────────────

    group('IcuItem @icu 注解后跟描述文本', () {
      late IcuItem item;

      setUpAll(() {
        final s = makeSheet([
          [
            'msg',
            '@icu\n原始ICU说明',
            '{c, plural, one{1 item} other{{c} items}}',
            null,
          ],
        ]);
        item = s.itemMap['msg']! as IcuItem;
      });

      test('类型识别正确', () => expect(item, isA<IcuItem>()));
      test('description 为注解后的文本', () => expect(item.description, '原始ICU说明'));
      test('翻译数据正常解析', () {
        expect(
          item.translations['en'],
          '{c, plural, one{1 item} other{{c} items}}',
        );
      });
    });

    // ── 边界情况 ───────────────────────────────────────────────

    group('注解之后仅有空白 → description 为 null', () {
      test('PluralItem 纯注解（无附加文本）description 为 null', () {
        final s = makeSheet([
          ['x', '@plural(n)', null, null],
          ['x[one]', null, 'one', '一'],
          ['x[other]', null, 'other', '其他'],
        ]);
        final item = s.itemMap['x']! as PluralItem;
        expect(item.description, isNull);
      });

      test('SelectItem 注解后跟纯空白 → description 为 null', () {
        final s = makeSheet([
          ['y', '@select(type)   ', null, null],
          ['y[a]', null, 'A', 'A'],
          ['y[other]', null, 'Other', '其他'],
        ]);
        final item = s.itemMap['y']! as SelectItem;
        expect(item.description, isNull);
      });

      test('@icu 注解后跟纯空白 → description 为 null', () {
        final s = makeSheet([
          ['z', '@icu  ', '{n, plural, other{{n}}}', null],
        ]);
        final item = s.itemMap['z']! as IcuItem;
        expect(item.description, isNull);
      });
    });

    group('多行描述文本（注解后有多行）', () {
      test('PluralItem description 保留换行后的全部文本', () {
        final s = makeSheet([
          ['w', '@plural(n)\n第一行\n第二行', null, null],
          ['w[one]', null, 'one', '一'],
          ['w[other]', null, 'other', '多'],
        ]);
        final item = s.itemMap['w']! as PluralItem;
        // description 应为注解之后去除首尾空白的完整文本
        expect(item.description, '第一行\n第二行');
      });
    });
  });
}
