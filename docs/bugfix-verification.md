# Kiểm chứng sửa lỗi — 25/11/2026

## Các lỗi đã sửa

- Flutter không biên dịch: hai nhãn trợ năng dùng biến `name` ngoài phạm vi và một lời gọi `const Semantics` không hợp lệ.
- Không giảm được số món trong giỏ nếu số lượng hiện tại vượt quá tồn kho vừa cập nhật.
- Hai tài khoản có thể dùng chung khóa idempotency do cách nối tên và key bằng dấu `:`. Khóa mới băm cặp giá trị; khóa cũ chỉ được dùng lại khi xác minh đúng chủ đơn.
- Yêu cầu đặt món hết hàng trả lỗi nhưng gửi lại cùng key lại trả thành công. Phản hồi lỗi hiện được lưu và gửi lại cùng mã/nội dung.
- Đăng ký cùng tên đồng thời gây lỗi 500. Việc giữ tên hiện thực hiện nguyên tử; yêu cầu còn lại nhận 409.
- Đối soát chậm ghi đè trạng thái đơn mới hơn. Trạng thái được đọc lại trong transaction có khóa trước khi cập nhật.
- Launcher chặn vì PID cũ, báo thành công khi backend đã thoát, và có thể dừng nhầm PID được tái sử dụng. Launcher hiện kiểm tra thư viện/cổng, xác minh thời điểm tạo tiến trình và đợi cả 5 healthcheck.

## Backend và launcher

- Python 3.14, SQLite riêng cho từng dịch vụ; giữ nguyên các database demo có sẵn.
- `py -3.14 -m pytest tests/test_backend_regressions.py tests/test_start_local.py -q -p no:cacheprovider`: **20 passed**.
- `tests/test_soa_scenarios.py` qua HTTP đến 5 backend thật trên cổng 8000–8004: **16 passed**, 90,40 giây. Các tiến trình thử được dừng sau khi chạy.
- Xác minh thực tế hàm lấy thời điểm tạo tiến trình trên Windows: PID hiện tại trả identity; PID không tồn tại trả `None`.
- Python 3.12 mặc định thiếu thư viện: launcher trả thông báo thiếu thư viện trước khi tạo backend, thay vì báo khởi động thành công.
- Chưa chạy Docker/PostgreSQL trong đợt này.

## Flutter

- Dart analysis server kiểm tra 11 file ứng dụng/test: **0 findings** (`.runtime/ui-analysis.json`).
- Flutter engine test runner: **9/9 passed**, gồm đăng nhập, đăng ký, responsive entry screens ở 320/390/768/1440, render preview và giảm giỏ món sau khi tồn kho về 0 (`.runtime/bugfix-flutter-tests.log`).
- Frontend Dart được compile thành công vào `.runtime/fix-tests.dill`. Các lệnh `flutter analyze`/`flutter test` tiêu chuẩn không dùng được trên máy này vì Flutter SDK cache toàn máy bị giới hạn quyền ghi; kiểm thử engine đã chạy trực tiếp.
- Browser gate/screenshot Chrome không chạy thành công trong môi trường này, nên không khẳng định kiểm thử trình duyệt. Ảnh canvas preview vẫn được tạo tại `.runtime/previews/`.
