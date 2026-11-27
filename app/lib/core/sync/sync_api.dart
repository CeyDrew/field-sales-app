import 'package:dio/dio.dart';
import 'package:field_sales/core/network/api_failure.dart';

enum PushStatus { applied, duplicate, rejected, conflict }

final class PushOperation {
  const PushOperation({
    required this.id,
    required this.type,
    required this.payload,
  });

  final String id;
  final String type;
  final Map<String, dynamic> payload;

  Map<String, dynamic> toJson() => {'id': id, 'type': type, 'payload': payload};
}

final class PushResult {
  const PushResult({
    required this.id,
    required this.status,
    this.code,
    this.message,
    this.data,
  });

  factory PushResult.fromJson(Map<String, dynamic> json) => PushResult(
    id: json['id'] as String,
    status: PushStatus.values.byName(json['status'] as String),
    code: json['code'] as String?,
    message: json['message'] as String?,
    data: json['data'] as Map<String, dynamic>?,
  );

  final String id;
  final PushStatus status;
  final String? code;
  final String? message;
  final Map<String, dynamic>? data;
}

/// `/api/v1/field/sync`. Responses above ~50 KB are JSON-decoded on a
/// background isolate by Dio's default `BackgroundTransformer`, so a first
/// sync with hundreds of rows does not jank the UI thread.
class SyncApi {
  SyncApi(this._dio);

  static const pageSize = 500;
  static const maxPushBatch = 100;

  final Dio _dio;

  Future<Map<String, dynamic>> changes(String? since) => _guard(() async {
    final response = await _dio.get<Map<String, dynamic>>(
      '/api/v1/field/sync/changes',
      queryParameters: {'since': ?since, 'limit': pageSize},
    );
    return response.data!;
  });

  Future<List<PushResult>> push(List<PushOperation> operations) =>
      _guard(() async {
        final response = await _dio.post<Map<String, dynamic>>(
          '/api/v1/field/sync/push',
          data: {'operations': operations.map((o) => o.toJson()).toList()},
        );
        return (response.data!['results'] as List<dynamic>)
            .cast<Map<String, dynamic>>()
            .map(PushResult.fromJson)
            .toList();
      });

  Future<T> _guard<T>(Future<T> Function() call) async {
    try {
      return await call();
    } on DioException catch (e) {
      throw ApiFailure.from(e);
    }
  }
}
