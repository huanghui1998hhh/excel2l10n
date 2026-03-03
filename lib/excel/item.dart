/// 占位符参数类型，对应 Excel 中 {name:type} 语法的 type 部分
enum PlaceholderType {
  string,
  intType,
  doubleType,
  numType,
  dateTimeType;

  /// Dart 类型名，用于生成方法签名
  String get dartType => switch (this) {
        string => 'String',
        intType => 'int',
        doubleType => 'double',
        numType => 'num',
        dateTimeType => 'DateTime',
      };

  /// ARB 格式中的类型名（与 Dart 类型名相同）
  String get arbType => dartType;

  /// 从 Excel 注解字符串解析类型，如 "int" → intType，未知类型默认 string
  static PlaceholderType fromString(String? s) => switch (s?.toLowerCase()) {
        'int' => intType,
        'double' => doubleType,
        'num' => numType,
        'datetime' => dateTimeType,
        _ => string,
      };
}

/// ICU 复数／序数形式
enum PluralForm {
  zero,
  one,
  two,
  few,
  many,
  other;

  /// 从字符串解析，如 "one" → PluralForm.one，未知形式返回 null
  static PluralForm? fromString(String s) {
    for (final form in PluralForm.values) {
      if (form.name == s) return form;
    }
    return null;
  }
}

/// 类型化占位符参数
class PlaceholderParam {
  const PlaceholderParam({
    required this.name,
    this.type = PlaceholderType.string,
  });

  final String name;
  final PlaceholderType type;
}

// ── Sealed 词条层级 ─────────────────────────────────────────────

/// L10n 词条基类（sealed）
///
/// 每个词条对应 Excel 中的一个 key（含子键聚合后的结果）。
/// 子类通过 [valueFor] 返回各语言的展示值：
/// - 简单/占位符词条返回原始模板字符串
/// - Plural/Select/Ordinal 返回聚合后的 ICU 字符串
/// - ICU 词条直接返回原始 ICU 字符串
sealed class L10nItem {
  const L10nItem({required this.key, this.description});

  final String key;

  /// 词条描述，来自 Excel description 列（注解行为 null）
  final String? description;

  /// 获取指定语言的值，若该语言无翻译则 fallback 到首个非空语言
  String? valueFor(String language);
}

// ── 具体子类 ────────────────────────────────────────────────────

/// 普通文本词条（无占位符）
///
/// Excel 示例：greeting | 问候语 | Hello | 你好
final class SimpleItem extends L10nItem {
  const SimpleItem({
    required super.key,
    super.description,
    required this.translations,
  });

  /// language → 纯文本
  final Map<String, String> translations;

  @override
  String? valueFor(String language) =>
      translations[language] ?? translations.values.firstOrNull;
}

/// 含类型化占位符词条 {name} / {count:int}
///
/// Excel 示例：welcome | | Hello, {name} | 你好，{name}
/// 类型注解示例：fileSize | | {size:double} MB | {size:double} MB
final class PlaceholderItem extends L10nItem {
  const PlaceholderItem({
    required super.key,
    super.description,
    required this.params,
    required this.translations,
  });

  /// 有序参数列表，顺序以首个非空语言值的出现顺序为准
  final List<PlaceholderParam> params;

  /// language → 含 {name} / {name:type} 的原始模板字符串
  final Map<String, String> translations;

  @override
  String? valueFor(String language) =>
      translations[language] ?? translations.values.firstOrNull;
}

/// 复数词条（key[one]/key[other] 子键 + @plural(var) 注解）
///
/// Excel 示例：
///   itemCount | @plural(count) |  |           ← 父行（注解）
///   itemCount[one]   | | {count} item  | {count} 件
///   itemCount[other] | | {count} items | {count} 件
final class PluralItem extends L10nItem {
  const PluralItem({
    required super.key,
    super.description,
    required this.pivotParam,
    required this.additionalParams,
    required this.translations,
  });

  /// 驱动复数变化的变量名（如 "count"），类型固定为 num
  final String pivotParam;

  /// 除 pivot 以外的其他类型化参数（提取自各 form 值）
  final List<PlaceholderParam> additionalParams;

  /// language → (PluralForm → 模板字符串)
  final Map<String, Map<PluralForm, String>> translations;

  /// 所有参数：pivot 排第一，之后是 additionalParams
  List<PlaceholderParam> get allParams => [
        PlaceholderParam(name: pivotParam, type: PlaceholderType.numType),
        ...additionalParams,
      ];

  @override
  String? valueFor(String language) => toIcu(language);

  /// 生成该语言的 ICU plural 字符串
  String toIcu(String language) {
    final forms =
        translations[language] ?? translations.values.firstOrNull ?? const {};
    final parts = forms.entries
        .map((e) => '${e.key.name}{${e.value._stripPlaceholderTypes}}')
        .join(' ');
    return '{$pivotParam, plural, $parts}';
  }
}

/// 选择/性别词条（key[male]/key[female] 子键 + @select(var) 注解）
///
/// Excel 示例：
///   userTitle | @select(gender) |    |      ← 父行（注解）
///   userTitle[male]   | | Mr. | 先生
///   userTitle[female] | | Ms. | 女士
///   userTitle[other]  | |     |
final class SelectItem extends L10nItem {
  const SelectItem({
    required super.key,
    super.description,
    required this.pivotParam,
    required this.additionalParams,
    required this.translations,
  });

  /// 驱动选择的变量名（如 "gender"），类型固定为 String
  final String pivotParam;

  /// 除 pivot 以外的其他类型化参数
  final List<PlaceholderParam> additionalParams;

  /// language → (case → 模板字符串)
  final Map<String, Map<String, String>> translations;

  /// 所有参数：pivot 排第一，之后是 additionalParams
  List<PlaceholderParam> get allParams => [
        PlaceholderParam(name: pivotParam),
        ...additionalParams,
      ];

  @override
  String? valueFor(String language) => toIcu(language);

  /// 生成该语言的 ICU select 字符串
  String toIcu(String language) {
    final cases =
        translations[language] ?? translations.values.firstOrNull ?? const {};
    final parts = cases.entries
        .map((e) => '${e.key}{${e.value._stripPlaceholderTypes}}')
        .join(' ');
    return '{$pivotParam, select, $parts}';
  }
}

/// 序数词条（key[one]/key[other] 子键 + @ordinal(var) 注解）
///
/// Excel 示例：
///   rankLabel | @ordinal(position) |           |
///   rankLabel[one]   | | {position}st place | 第 {position} 名
///   rankLabel[other] | | {position}th place | 第 {position} 名
final class OrdinalItem extends L10nItem {
  const OrdinalItem({
    required super.key,
    super.description,
    required this.pivotParam,
    required this.additionalParams,
    required this.translations,
  });

  /// 驱动序数变化的变量名（如 "position"），类型固定为 num
  final String pivotParam;

  /// 除 pivot 以外的其他类型化参数
  final List<PlaceholderParam> additionalParams;

  /// language → (PluralForm → 模板字符串)
  final Map<String, Map<PluralForm, String>> translations;

  /// 所有参数：pivot 排第一，之后是 additionalParams
  List<PlaceholderParam> get allParams => [
        PlaceholderParam(name: pivotParam, type: PlaceholderType.numType),
        ...additionalParams,
      ];

  @override
  String? valueFor(String language) => toIcu(language);

  /// 生成该语言的 ICU selectordinal 字符串
  String toIcu(String language) {
    final forms =
        translations[language] ?? translations.values.firstOrNull ?? const {};
    final parts = forms.entries
        .map((e) => '${e.key.name}{${e.value._stripPlaceholderTypes}}')
        .join(' ');
    return '{$pivotParam, selectordinal, $parts}';
  }
}

/// ICU 直通词条（description 列标注 @icu，单元格直接写原始 ICU 字符串）
///
/// 适用于 plural + select 嵌套等极复杂场景。
/// Excel 示例：
///   complexMsg | @icu | {gender, select, male{{count, plural, one{He has 1 item} other{He has {count} items}}} other{...}} | ...
final class IcuItem extends L10nItem {
  const IcuItem({
    required super.key,
    super.description,
    required this.translations,
  });

  /// language → 原始 ICU 字符串（直接透传，不做任何处理）
  final Map<String, String> translations;

  @override
  String? valueFor(String language) =>
      translations[language] ?? translations.values.firstOrNull;
}

// ── 内部工具扩展 ────────────────────────────────────────────────

extension on String {
  /// 去除 {name:type} 中的类型注解，还原为标准的 {name} 格式
  /// 例如："{count:int} item" → "{count} item"
  String get _stripPlaceholderTypes => replaceAllMapped(
        RegExp(r'\{(\w+):\w+\}'),
        (m) => '{${m.group(1)!}}',
      );
}
