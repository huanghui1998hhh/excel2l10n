import 'item.dart';

export 'item.dart';

class L10nSheet {
  /// 从飞书等平台获取的原始表格数据解析为结构化词条列表。
  ///
  /// 三阶段解析流程：
  /// 1. 逐行解析为 [_RawRow]
  /// 2. 按基础 key 分组（识别 `key[form]` 子键）
  /// 3. 推断类型并构造 [L10nItem]
  factory L10nSheet(Sheet sheet, List<List<String?>> data) {
    List<String>? headers;
    try {
      headers = data.firstOrNull?.map((e) => e!).toList();
    } catch (e) {
      throw _SheetHeaderFormatError('$sheet');
    }
    if (headers == null) return L10nSheet.empty();

    if (headers
        case ['key', 'description', ...final List<String> rawLanguages]) {
      // 过滤空白语言列（如从 Excel 导出的 CSV 可能包含大量空白尾列）
      final languages = rawLanguages.where((l) => l.trim().isNotEmpty).toList();
      if (languages.isEmpty) return L10nSheet.empty();

      // ── 阶段一：逐行解析为原始行记录 ────────────────────────────
      final rawRows = <_RawRow>[];
      for (var i = 1; i < data.length; i++) {
        final row = data[i];
        final key = row.firstOrNull;
        if (key == null) {
          print(
            'warning: Row ${i + 1} of sheet "$sheet" has empty key, skipped',
          );
          continue;
        }
        rawRows.add(
          _RawRow(
            source: sheet,
            key: key,
            description: row.length > 1 ? row[1] : null,
            data: {
              for (var j = 2; j < row.length; j++)
                // 同时跳过 headers 中的空白语言列
                if (j < headers.length && headers[j].trim().isNotEmpty)
                  headers[j]: row[j],
            },
          ),
        );
      }

      // ── 阶段二：按基础 key 分组（识别 key[form] 子键）────────────
      // LinkedHashMap 保持插入顺序，确保输出文件词条顺序稳定
      final groups = <String, List<(String?, _RawRow)>>{};

      for (final raw in rawRows) {
        final match = _subKeyPattern.firstMatch(raw.key);
        if (match != null) {
          final baseKey = match.group(1)!;
          final form = match.group(2)!;
          groups.putIfAbsent(baseKey, () => []).add((form, raw));
        } else {
          groups.putIfAbsent(raw.key, () => []).add((null, raw));
        }
      }

      // ── 阶段三：推断类型并构造 L10nItem ─────────────────────────
      final items = <L10nItem>[];
      for (final entry in groups.entries) {
        final baseKey = entry.key;
        final rows = entry.value;

        // 分离父行（无 form 后缀）和子行（带 [form] 后缀）
        _RawRow? parentRow;
        final subEntries = <(String, _RawRow)>[];
        for (final r in rows) {
          if (r.$1 == null) {
            parentRow = r.$2;
          } else {
            subEntries.add((r.$1!, r.$2));
          }
        }

        L10nItem? item;
        if (subEntries.isEmpty) {
          // 单行词条：从首个非空语言的值推断类型
          if (parentRow == null) continue;
          item = _buildSingleRowItem(baseKey, parentRow);
        } else {
          // 多行词条：从父行 description 的注解推断类型
          item = _buildMultiRowItem(
            baseKey,
            parentRow,
            subEntries,
            languages,
          );
        }
        if (item != null) items.add(item);
      }

      return L10nSheet.raw(languages, items);
    }
    throw _SheetHeaderFormatError('$sheet');
  }

  L10nSheet.empty()
      : languages = const [],
        items = const [];

  L10nSheet.raw(this.languages, this.items);

  final List<String> languages;
  final List<L10nItem> items;

  /// 按 key 索引的 Map，懒加载（仅在首次访问时构建）
  late final Map<String, L10nItem> itemMap = {
    for (final item in items) item.key: item,
  };

  /// 合并两个 L10nSheet，相同 key 后者覆盖前者
  L10nSheet operator +(L10nSheet other) {
    final merged = <String, L10nItem>{};
    for (final item in items) {
      merged[item.key] = item;
    }
    for (final item in other.items) {
      if (merged.containsKey(item.key)) {
        print(
          'warning: Key "${item.key}" exists in multiple sheets, '
          'the later one will be kept',
        );
      }
      merged[item.key] = item;
    }
    return L10nSheet.raw(
      Set.of(languages + other.languages).toList(),
      merged.values.toList(),
    );
  }

  @override
  String toString() => items.toString();
}

// ── 内部数据类型 ────────────────────────────────────────────────

/// 解析阶段的原始行记录（内部使用，不对外暴露）
class _RawRow {
  const _RawRow({
    required this.source,
    required this.key,
    required this.description,
    required this.data,
  });

  final Sheet source;
  final String key;
  final String? description;

  /// language → 原始单元格值（可为 null 表示该语言未填写）
  final Map<String, String?> data;
}

class Sheet {
  const Sheet(this.id, this.title);

  final String id;
  final String title;

  @override
  String toString() => title;
}

class _SheetHeaderFormatError extends FormatException {
  const _SheetHeaderFormatError(String sheetName)
      : super('Sheet "$sheetName" headers format error');
}

// ── 正则表达式 ──────────────────────────────────────────────────

/// 匹配子键格式，如 "itemCount[one]" → group(1)="itemCount", group(2)="one"
final _subKeyPattern = RegExp(r'^(.+)\[(\w+)\]$');

/// 匹配父行注解，如 "@plural(count)" → group(1)="plural", group(2)="count"
///
/// 不要求匹配到行尾（`$`），允许注解后附加任意描述文本，
/// 例如 "@select(gender)\n性别称谓" 也能正确识别注解部分。
final _annotationPattern = RegExp(r'^@(plural|select|ordinal)\((\w+)\)');

/// 匹配类型化占位符，如 "{name}" 或 "{count:int}"
/// group(1) = 变量名，group(2) = 类型（可选）
final _placeholderPattern = RegExp(r'\{(\w+)(?::(\w+))?\}');

// ── 解析辅助函数 ────────────────────────────────────────────────

/// 构造单行词条（SimpleItem / PlaceholderItem / IcuItem）
L10nItem? _buildSingleRowItem(String key, _RawRow row) {
  final description = row.description?.trim();

  // @icu 直通：单元格直接写原始 ICU 字符串
  // 使用 \b 单词边界，允许注解后附加描述文本，如 "@icu\n说明文字"
  final icuAnnotationReg = RegExp(r'^@icu\b', caseSensitive: false);
  if (description != null && icuAnnotationReg.hasMatch(description)) {
    final icuRemaining = description
        .substring(icuAnnotationReg.firstMatch(description)!.end)
        .trim();
    final icuDescription = icuRemaining.isEmpty ? null : icuRemaining;
    final translations = <String, String>{
      for (final e in row.data.entries)
        if (e.value != null && e.value!.isNotEmpty) e.key: e.value!,
    };
    if (translations.isEmpty) {
      print('warning: IcuItem "$key" has no translations, skipped');
      return null;
    }
    return IcuItem(
      key: key,
      description: icuDescription,
      translations: translations,
    );
  }

  // 以首个非空语言的值判断词条类型
  String? firstValue;
  for (final v in row.data.values) {
    if (v != null && v.isNotEmpty) {
      firstValue = v;
      break;
    }
  }
  if (firstValue == null) {
    print('warning: Key "$key" has no translations in any language, skipped');
    return null;
  }

  final translations = <String, String>{
    for (final e in row.data.entries)
      if (e.value != null && e.value!.isNotEmpty) e.key: e.value!,
  };

  final matches = _placeholderPattern.allMatches(firstValue).toList();
  if (matches.isEmpty) {
    return SimpleItem(
      key: key,
      description: description,
      translations: translations,
    );
  }

  // 提取有序的类型化参数列表（以 firstValue 的出现顺序为准，去重）
  final params = <PlaceholderParam>[];
  final seenNames = <String>{};
  for (final match in matches) {
    final name = match.group(1)!;
    if (seenNames.add(name)) {
      params.add(
        PlaceholderParam(
          name: name,
          type: PlaceholderType.fromString(match.group(2)),
        ),
      );
    }
  }

  return PlaceholderItem(
    key: key,
    description: description,
    params: params,
    translations: translations,
  );
}

/// 构造多行词条（PluralItem / SelectItem / OrdinalItem）
L10nItem? _buildMultiRowItem(
  String key,
  _RawRow? parentRow,
  List<(String, _RawRow)> subEntries,
  List<String> languages,
) {
  final description = parentRow?.description?.trim();

  if (description == null) {
    print(
      'warning: Key "$key" has sub-keys but no parent row '
      'with @plural/@select/@ordinal annotation, skipped',
    );
    return null;
  }

  final annotationMatch = _annotationPattern.firstMatch(description);
  if (annotationMatch == null) {
    print(
      'warning: Key "$key" parent description '
      '"${description.split('\n').first}" '
      'is not a valid annotation (@plural/@select/@ordinal), skipped',
    );
    return null;
  }

  final annotationType = annotationMatch.group(1)!; // plural | select | ordinal
  final pivotParam = annotationMatch.group(2)!;

  // 注解之后的剩余文本作为词条描述（去除首尾空白，空字符串转 null）
  final remaining = description.substring(annotationMatch.end).trim();
  final itemDescription = remaining.isEmpty ? null : remaining;

  switch (annotationType) {
    case 'plural' || 'ordinal':
      final translations = <String, Map<PluralForm, String>>{};
      for (final lang in languages) {
        final forms = <PluralForm, String>{};
        for (final (formStr, subRow) in subEntries) {
          final form = PluralForm.fromString(formStr);
          if (form == null) {
            print(
              'warning: Key "$key" has unknown plural form '
              '"[$formStr]", skipped',
            );
            continue;
          }
          final value = subRow.data[lang];
          if (value != null && value.isNotEmpty) forms[form] = value;
        }
        if (forms.isNotEmpty) translations[lang] = forms;
      }

      if (translations.isEmpty) {
        print(
          'warning: Key "$key" ($annotationType) has no translations, skipped',
        );
        return null;
      }

      final additionalParams = _extractAdditionalParams(
        subEntries: subEntries,
        pivotParam: pivotParam,
        languages: languages,
      );

      if (annotationType == 'plural') {
        return PluralItem(
          key: key,
          description: itemDescription,
          pivotParam: pivotParam,
          additionalParams: additionalParams,
          translations: translations,
        );
      } else {
        return OrdinalItem(
          key: key,
          description: itemDescription,
          pivotParam: pivotParam,
          additionalParams: additionalParams,
          translations: translations,
        );
      }

    case 'select':
      final translations = <String, Map<String, String>>{};
      for (final lang in languages) {
        final cases = <String, String>{};
        for (final (formStr, subRow) in subEntries) {
          final value = subRow.data[lang];
          if (value != null && value.isNotEmpty) cases[formStr] = value;
        }
        if (cases.isNotEmpty) translations[lang] = cases;
      }

      if (translations.isEmpty) {
        print('warning: Key "$key" (select) has no translations, skipped');
        return null;
      }

      final additionalParams = _extractAdditionalParams(
        subEntries: subEntries,
        pivotParam: pivotParam,
        languages: languages,
      );

      return SelectItem(
        key: key,
        description: itemDescription,
        pivotParam: pivotParam,
        additionalParams: additionalParams,
        translations: translations,
      );

    default:
      return null;
  }
}

/// 从所有子行值中提取附加参数（排除 pivot 变量）
///
/// 以首个非空值的出现顺序为准，之后扫描其余值补充新参数。
List<PlaceholderParam> _extractAdditionalParams({
  required List<(String, _RawRow)> subEntries,
  required String pivotParam,
  required List<String> languages,
}) {
  // 首个非空值用于确定参数顺序
  String? referenceValue;
  outer:
  for (final (_, subRow) in subEntries) {
    for (final lang in languages) {
      final v = subRow.data[lang];
      if (v != null && v.isNotEmpty) {
        referenceValue = v;
        break outer;
      }
    }
  }

  // 收集所有值：参考值优先，其余值补充发现新参数
  final allValues = <String>[];
  if (referenceValue != null) allValues.add(referenceValue);
  for (final (_, subRow) in subEntries) {
    for (final lang in languages) {
      final v = subRow.data[lang];
      if (v != null && v.isNotEmpty && v != referenceValue) allValues.add(v);
    }
  }

  // 扫描所有值，收集不重复的非 pivot 参数
  final seen = <String>{pivotParam};
  final params = <PlaceholderParam>[];
  for (final value in allValues) {
    for (final match in _placeholderPattern.allMatches(value)) {
      final name = match.group(1)!;
      if (seen.add(name)) {
        params.add(
          PlaceholderParam(
            name: name,
            type: PlaceholderType.fromString(match.group(2)),
          ),
        );
      }
    }
  }
  return params;
}
