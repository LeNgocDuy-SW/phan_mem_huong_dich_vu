# Bếp Nhà — giao diện Flutter

Giao diện tiếng Việt cho khách và bếp. Backend/hướng dẫn tổng thể:
[README của dự án](../README.md).

## Chạy

Khởi động năm backend trước, rồi tại thư mục này:

```powershell
flutter pub get
flutter run -d chrome --web-port 8080
```

Client gọi Auth 8000, Inventory 8001, Order 8002. API_HOST mặc định
`http://localhost` (có scheme, không có cổng), có thể truyền
`--dart-define=API_HOST=http://127.0.0.1`.

## Chức năng

- Chào mừng, đăng nhập/đăng ký.
- Khách: thực đơn, giỏ, đặt món, đơn hàng, hủy và đối soát.
- Bếp: chế biến và cập nhật kho suất ăn.
- Hồ sơ: sửa họ tên, đổi mật khẩu, đăng xuất, giảm chuyển động.
- Demo: NORMAL/FAIL/TIMEOUT và request trùng dùng chung key.

Tài khoản mẫu: customer1/123 và kitchen1/123. Giao diện chỉ gọi API, không đọc DB.
Sau lỗi chưa rõ kết quả dùng cùng key hoặc đối soát, không tạo khoản thu mới để
đoán kết quả cũ. Dùng đơn khác nhau cho kịch bản Hủy và Bếp.

## Kiểm tra

```powershell
flutter analyze
flutter test
flutter build web
```

Đây là lệnh chạy lại, không phải tuyên bố đã đạt trên máy hiện tại. Xem
[kiểm chứng](../docs/verification.md) cho nền tảng/thời điểm/giới hạn. Widget test
và ảnh engine không xác nhận browser/E2E. DOM/HTML không xác minh canvas Flutter.
Thay đổi thiết kế phải theo AGENTS.md và skill tại đó; giữ danh tính Bếp Nhà,
nhãn trợ năng, bố cục đáp ứng và giảm chuyển động.
