import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:field_sales/core/database/database_provider.dart';
import 'package:field_sales/core/network/api_failure.dart';
import 'package:http_parser/http_parser.dart';

/// Uploads a delivery's photo and signature as multipart. Runs as a direct
/// outbox sender, so it inherits retry, backoff and the pending list.
class ProofUploader {
  ProofUploader(this._dio);

  final Dio _dio;

  Future<void> call(OutboxEntry entry) async {
    final payload = jsonDecode(entry.payload) as Map<String, dynamic>;
    final photo = File(payload['photoPath'] as String);
    final signature = File(payload['signaturePath'] as String);
    if (!photo.existsSync() || !signature.existsSync()) {
      // Retrying cannot bring a deleted file back.
      throw const ValidationFailure('proof file missing', {});
    }
    final form = FormData.fromMap({
      'photo': await MultipartFile.fromFile(
        photo.path,
        filename: 'photo.jpg',
        contentType: MediaType('image', 'jpeg'),
      ),
      'signature': await MultipartFile.fromFile(
        signature.path,
        filename: 'signature.png',
        contentType: MediaType('image', 'png'),
      ),
    });
    try {
      await _dio.post<void>(
        '/api/v1/field/deliveries/${payload['deliveryId']}/proof',
        data: form,
      );
    } on DioException catch (e) {
      throw ApiFailure.from(e);
    }
  }
}
