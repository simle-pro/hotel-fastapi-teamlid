import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';

/// Запрос, который увидел фейковый бэкенд.
class SeenRequest {
  SeenRequest(this.options, this.body);

  final RequestOptions options;
  final Object? body;

  String get method => options.method;
  String get path => options.uri.path;
  String? header(String name) => options.headers[name]?.toString();
}

/// Ответ фейкового бэкенда.
class FakeResponse {
  const FakeResponse(this.body, [this.status = 200]);

  final Object? body;
  final int status;
}

/// Подменяет сеть Dio: обработчик получает запрос и возвращает JSON-ответ.
class FakeBackend implements HttpClientAdapter {
  FakeBackend(this.handler);

  final Future<FakeResponse> Function(SeenRequest request) handler;

  /// Dio с этим адаптером — передаётся в `ApiClient(dio: ...)`.
  Dio get dio => Dio()..httpClientAdapter = this;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    Object? body;
    if (requestStream != null) {
      final bytes = await requestStream.expand((chunk) => chunk).toList();
      // JSON → Map/List; файл (фото) остаётся байтами.
      if (bytes.isNotEmpty) {
        final type = options.headers[Headers.contentTypeHeader]?.toString() ?? '';
        body = type.startsWith('image/') ? Uint8List.fromList(bytes) : jsonDecode(utf8.decode(bytes));
      }
    }
    final response = await handler(SeenRequest(options, body));
    return ResponseBody.fromString(
      response.body == null ? '' : jsonEncode(response.body),
      response.status,
      headers: {
        Headers.contentTypeHeader: ['application/json; charset=utf-8'],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

/// Сетевой сбой: сервер недоступен.
class DownBackend implements HttpClientAdapter {
  Dio get dio => Dio()..httpClientAdapter = this;

  @override
  Future<ResponseBody> fetch(RequestOptions options, Stream<Uint8List>? requestStream, Future<void>? cancelFuture) =>
      throw DioException.connectionError(requestOptions: options, reason: 'refused');

  @override
  void close({bool force = false}) {}
}
