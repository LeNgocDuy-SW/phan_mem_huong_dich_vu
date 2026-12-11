# Hiệu ứng thêm món vào giỏ — 26/11/2026

- Bỏ SnackBar khi thêm món; cập nhật giỏ ngay, ảnh món thu nhỏ và bay theo đường cong về mục Giỏ món trong 650 ms. Dùng lại ảnh món hiện có, không thêm tài sản ảnh.
- Cả lần thêm đầu tiên và nút tăng số lượng dùng cùng hiệu ứng. Giữ giới hạn kho, giới hạn 100 suất và khóa thao tác hiện có.
- Tắt hiệu ứng khi hệ điều hành hoặc cài đặt ứng dụng yêu cầu giảm chuyển động. Overlay không chặn thao tác và được dọn khi hoàn tất hoặc hủy ứng dụng.
- Đọc Taste Skill 2.5.1 và tham chiếu motion.md, áp dụng vào Flutter. Kiểm tra HTML/DOM của skill không xác minh canvas Flutter; không chạy hay tuyên bố browser gate/E2E đạt.

Kiểm chứng: analyzer trực tiếp phân tích 16 file, không có lỗi/cảnh báo. Bộ chạy frontend_server_aot/flutter_tester trực tiếp đạt 12/12 kiểm thử (8 kiểm thử widget hiện có và 4 ca thêm giỏ ở 390/1440 px với giảm chuyển động bật/tắt). Kiểm tra số lượng, không có SnackBar, đích bay trong màn hình, kết thúc hiệu ứng và hủy giữa hiệu ứng.

Ảnh engine Flutter trong `.runtime/cart-flight-{390,1440}-{false,true}.png`; đã xem hai ảnh có chuyển động. Ảnh kiểm thử dùng fallback của FoodPhoto vì ảnh mạng bị giả lập trong widget test; chưa xác minh tải ảnh mạng trên trình duyệt. Phông chữ và biểu tượng thật đã được nạp trong harness ảnh.

Flutter CLI tiêu chuẩn không chạy được vì quyền truy cập SDK; không coi đây là kết quả `flutter test` hay `flutter build web`. Bản web cục bộ được biên dịch bằng dart2js trực tiếp qua công cụ sẵn có `.runtime/build_profile_web.py`.
