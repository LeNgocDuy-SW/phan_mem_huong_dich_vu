# Chi tiết món — 26/11/2026

Thẻ thực đơn trước đây chưa có hành động mở chi tiết. Nay bấm ảnh, tên hoặc phần trống trên thẻ mở hộp thoại có ảnh lớn, danh mục, tên, mô tả, giá, kho và số lượng đã trong giỏ. Nút thêm nhanh trên thẻ vẫn hoạt động riêng. Nút thêm trong chi tiết đóng hộp thoại và dùng lại hiệu ứng bay vào giỏ, không hiện SnackBar.

Dữ liệu chi tiết cập nhật theo thực đơn và giỏ từ ứng dụng, kể cả khi hộp thoại đang mở. Hết suất, đạt giới hạn số lượng hoặc ứng dụng đang khóa thao tác sẽ vô hiệu hóa nút thêm. Món bị gỡ khỏi thực đơn có thông báo và nút đóng. Tôn trọng giảm chuyển động, có nút đóng với tooltip tiếng Việt và vùng nội dung cuộn khi thiếu chiều cao. Chỉ dùng mô tả, giá và ảnh đã có, không thêm thông tin kinh doanh hay tài sản ảnh.

Đã dùng skill thiết kế cục bộ, tham chiếu motion.md và system.md. Các kiểm tra DOM của skill không xác minh Flutter canvas; chưa chạy browser gate/E2E và không tuyên bố chúng đạt.

- Analyzer trực tiếp: 18 file, 0 phát hiện.
- frontend_server_aot/flutter_tester trực tiếp: 17/17 kiểm thử đạt (8 ca widget hiện có, 4 ca chi tiết ở 320/390/768/1440 px, 1 ca cập nhật kho/giỏ/khóa/gỡ món, 4 ca hiệu ứng giỏ).
- Ảnh Flutter engine: `.runtime/food-detail-{320,390,768,1440}.png`; đã xem ảnh 390 và 1440. Harness nạp font thật; ảnh mạng dùng fallback trong widget test. Chưa xác minh tải ảnh mạng trên trình duyệt.
- Biên dịch web bằng dart2js trực tiếp, sau đó cập nhật thư mục phục vụ web cục bộ. Đây không phải kết quả `flutter test` hoặc `flutter build web` CLI tiêu chuẩn.
