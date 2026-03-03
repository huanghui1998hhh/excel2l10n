import 'package:dio/dio.dart';

import '../excel/excel.dart';
import 'platform.dart';

/// 飞书平台实现
class Feishu implements Platform {
  Feishu({
    required this.appId,
    required this.appSecret,
    required this.spreadsheetToken,
    required Dio dio,
  }) : _dio = dio;

  final String appId;
  final String appSecret;
  final String spreadsheetToken;
  final Dio _dio;

  @override
  Future<void> prepare() async {
    _dio.options.baseUrl = 'https://open.feishu.cn/open-apis';

    try {
      final response = await _dio.post(
        '/auth/v3/app_access_token/internal',
        data: {
          'app_id': appId,
          'app_secret': appSecret,
        },
      );

      final token = response.data['app_access_token'] as String?;
      if (token == null || token.isEmpty) {
        throw FeishuAuthError('获取 access_token 失败: ${response.data}');
      }

      _dio.options.headers['Authorization'] = 'Bearer $token';
    } on DioException catch (e) {
      throw FeishuAuthError('认证请求失败: ${e.message}');
    }
  }

  @override
  Future<List<Sheet>> getSheets() async {
    try {
      final response = await _dio
          .get('/sheets/v3/spreadsheets/$spreadsheetToken/sheets/query');

      final data = response.data['data'] as Map<String, dynamic>?;
      final sheets = data?['sheets'] as List?;

      if (sheets == null) {
        throw FeishuApiError('获取工作表列表失败: 响应数据格式错误');
      }

      return sheets
          .map(
            (e) => Sheet(
              e['sheet_id'] as String,
              e['title'] as String,
            ),
          )
          .toList();
    } on DioException catch (e) {
      throw FeishuApiError('获取工作表列表请求失败: ${e.message}');
    }
  }

  @override
  Future<L10nSheet> getL10nSheet(Sheet sheet) async {
    try {
      final response = await _dio
          .get('/sheets/v2/spreadsheets/$spreadsheetToken/values/${sheet.id}');

      final data = response.data['data'] as Map<String, dynamic>?;
      final valueRange = data?['valueRange'] as Map<String, dynamic>?;
      final values = valueRange?['values'] as List?;

      if (values == null) {
        throw FeishuApiError('获取工作表 "${sheet.title}" 数据失败: 响应数据格式错误');
      }

      return L10nSheet(
        sheet,
        values
            .map(
              (e) => (e as List).map<String?>((e) {
                if (e is String?) {
                  return e;
                }
                return null;
              }).toList(),
            )
            .toList(),
      );
    } on DioException catch (e) {
      throw FeishuApiError('获取工作表 "${sheet.title}" 数据请求失败: ${e.message}');
    }
  }
}

/// 飞书认证错误
class FeishuAuthError extends Error {
  FeishuAuthError(this.message);
  final String message;

  @override
  String toString() => 'FeishuAuthError: $message';
}

/// 飞书 API 错误
class FeishuApiError extends Error {
  FeishuApiError(this.message);
  final String message;

  @override
  String toString() => 'FeishuApiError: $message';
}
