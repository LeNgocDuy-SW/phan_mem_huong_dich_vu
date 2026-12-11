import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'package:http/http.dart' as http;

class ApiException implements Exception {
  final int status;
  final String detail;
  const ApiException(this.status, this.detail);
  @override
  String toString() => detail;
}

class ApiClient {
  final http.Client _client;
  ApiClient({http.Client? client}) : _client = client ?? http.Client();
  String token = '';
  static const host = String.fromEnvironment(
    'API_HOST',
    defaultValue: 'http://localhost',
  );
  void close() => _client.close();
  String newKey() {
    final random = Random.secure();
    final bytes = List<int>.generate(16, (_) => random.nextInt(256));
    bytes[6] = (bytes[6] & 15) | 64;
    bytes[8] = (bytes[8] & 63) | 128;
    final hex = bytes.map((n) => n.toRadixString(16).padLeft(2, '0')).join();
    return '${hex.substring(0, 8)}-${hex.substring(8, 12)}-${hex.substring(12, 16)}-${hex.substring(16, 20)}-${hex.substring(20)}';
  }

  Future<dynamic> call(
    int port,
    String path, {
    String method = 'GET',
    Object? body,
    Map<String, String> headers = const {},
  }) async {
    try {
      final request = http.Request(
        method,
        Uri.parse('$host:$port/api/v1$path'),
      );
      request.headers.addAll({
        'Content-Type': 'application/json',
        'Authorization': 'Bearer $token',
        'X-Correlation-ID': newKey(),
        ...headers,
      });
      if (body != null) request.body = jsonEncode(body);
      final response = await (() async => http.Response.fromStream(
        await _client.send(request),
      ))().timeout(const Duration(seconds: 20));
      dynamic data;
      try {
        data = jsonDecode(utf8.decode(response.bodyBytes));
      } on FormatException {
        throw const ApiException(
          502,
          'Máy chủ trả về dữ liệu không hợp lệ. Bạn hãy thử lại.',
        );
      }
      if (response.statusCode >= 400) {
        final detail = data is Map ? data['detail'] : data;
        throw ApiException(
          response.statusCode,
          detail is String
              ? detail
              : 'Thông tin chưa hợp lệ. Vui lòng kiểm tra lại.',
        );
      }
      return data;
    } on TimeoutException {
      throw const ApiException(
        0,
        'Kết nối mất nhiều thời gian. Vui lòng kiểm tra lại kết quả trước khi đặt thêm đơn.',
      );
    } on http.ClientException {
      throw const ApiException(
        0,
        'Chưa kết nối được với Bếp Nhà. Kiểm tra kết nối và thử lại nhé.',
      );
    }
  }
}

String friendlyError(Object error) {
  final detail = error is ApiException ? error.detail : '';
  return switch (detail) {
    'Table is occupied' =>
      'Bàn này vừa có khách sử dụng. Bạn hãy chọn bàn trống khác.',
    'Table has unfinished orders' =>
      'Bàn còn đơn chưa hoàn tất. Hãy xử lý đơn trước khi trả bàn.',
    'Invalid credentials' => 'Tên đăng nhập hoặc mật khẩu chưa đúng.',
    'Username already exists' =>
      'Tên đăng nhập này đã được sử dụng. Hãy chọn tên khác nhé.',
    'Invalid or expired token' =>
      'Phiên đăng nhập đã hết hạn. Bạn hãy đăng nhập lại.',
    'Current password is incorrect' => 'Mật khẩu hiện tại chưa đúng.',
    'New password must differ from current password' =>
      'Mật khẩu mới cần khác mật khẩu hiện tại.',
    'Stock unavailable' || 'Stock conflict or sold out' =>
      'Món vừa hết suất hoặc tồn kho đã thay đổi. Hãy kiểm tra lại giỏ món.',
    'Cannot cancel this order' =>
      'Đơn đã chuyển trạng thái nên không thể hủy lúc này.',
    'Invalid transition' =>
      'Trạng thái đơn vừa thay đổi. Danh sách sẽ được cập nhật.',
    'Order processing; retry with same key' =>
      'Đơn vẫn đang được xử lý. Bạn hãy kiểm tra lại sau ít giây.',
    'Insufficient permissions' =>
      'Tài khoản chưa có quyền thực hiện thao tác này.',
    'Reconciliation unavailable' || 'Inventory reconciliation pending' =>
      'Chưa kiểm tra được kết quả. Hãy thử lại sau ít giây.',
    'Release pending; retry cancellation' =>
      'Đang xử lý hoàn suất ăn. Bạn hãy tiếp tục hủy sau ít giây.',
    _ =>
      error is ApiException && error.status == 0
          ? detail
          : error is ApiException && error.status == 502
          ? detail
          : 'Chưa hoàn tất thao tác. Bạn hãy thử lại hoặc làm mới dữ liệu.',
  };
}
