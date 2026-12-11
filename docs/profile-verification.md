# Kiểm chứng hồ sơ cá nhân — 25/11/2026

## Chức năng hoàn tất

- Avatar và menu tài khoản mở trang hồ sơ trên desktop và điện thoại.
- Xem thông tin tài khoản, sửa họ tên và đổi mật khẩu qua API Auth; không cho sửa tên đăng nhập, chủ tài khoản hoặc vai trò.
- Kiểm tra mật khẩu hiện tại, mật khẩu mới và xác nhận; hiển thị lỗi tiếng Việt, xóa các trường mật khẩu sau khi thành công.
- Lối tắt khách hàng mở thực đơn, đơn hàng và giỏ món; tài khoản bếp mở đúng đơn bếp và kho suất ăn.
- Có tùy chọn giảm chuyển động và xác nhận đăng xuất.
- Phản hồi tự làm mới bắt đầu trước thao tác sửa hồ sơ không còn ghi đè tên vừa lưu. Kiểm thử giữ phản hồi GET cũ, hoàn tất PATCH rồi trả GET để xác nhận tên mới vẫn còn trong tiêu đề và khi mở lại hồ sơ.
- Shell web và URL JavaScript dùng phiên bản `profile-v4` để tải mã mới.

## Kết quả chạy trong phiên tiếp tục

- `py -3.14 -m pytest tests/test_profile_api.py tests/test_backend_regressions.py tests/test_start_local.py -q -p no:cacheprovider`: **42 passed**. Các test dùng database riêng, gồm phân quyền hồ sơ, kiểm tra dữ liệu, lưu qua lần khởi tạo lại và đổi mật khẩu đồng thời.
- Dart analysis server: **13 file, 0 findings**; kết quả `.runtime/ui-analysis.json`.
- Flutter engine chạy mã test vừa biên dịch: **18/18 passed**, gồm 17 kiểm thử hành vi và một kiểm thử xuất ảnh tại 1440, 1024, 768, 390 và 320 px. Log: `.runtime/profile-tests.log`.
- Kiểm thử hồi quy màn chào, đăng nhập, đăng ký, giỏ món và responsive entry screens bằng Flutter engine: **9/9 passed** (`.runtime/current-app-tests.log`).
- dart2js biên dịch mã hiện tại thành công; bản local tại `frontend_flutter/build/web` được cập nhật sau khi kiểm tra hash nguồn. `node --check` đạt với `main.dart.js` và `flutter_bootstrap.js`. Chưa kiểm chứng chạy bản web trong trình duyệt.
- Đã xem ảnh render Flutter thật: đầu trang ở 1440/390 px, phần mật khẩu ở 320 px và phần cuối trang ở 390 px. Các ảnh nằm tại `.runtime/previews/profile-*.png` và được tạo lại trong lượt kiểm thử này.

## Thiết kế và giới hạn

Áp dụng nguyên tắc của `skills/design-taste-frontend/SKILL.md` cho widget Flutter, giữ màu đỏ/kem và font Bếp Nhà, bố cục hai cột trên màn hình rộng và xếp dọc trên điện thoại. Lượt này không thêm ảnh hay thay đổi giấy phép tài sản.

Các kiểm tra DOM/HTML của skill không xác minh được nội dung canvas Flutter. Không có kết quả Chrome/browser gate hoặc kiểm thử hiệu năng trình duyệt thành công trong lượt này; widget test và ảnh engine không thay thế kiểm thử trình duyệt.

Máy giới hạn ghi cache Flutter SDK, vì vậy dùng `frontend_server_aot` và `flutter_tester` trực tiếp thay cho tuyên bố `flutter test` thành công. Dart formatter xử lý xong hai file (không đổi định dạng), sau đó báo không ghi được telemetry ngoài workspace. Bản web được biên dịch bằng dart2js trực tiếp, không phải kết quả `flutter build web` tiêu chuẩn.

Chưa kiểm chứng PostgreSQL/Docker. JWT đã cấp giữ thời hạn hiện tại sau khi đổi mật khẩu, do các dịch vụ xác minh JWT độc lập. Tùy chọn giảm chuyển động áp dụng trong phiên ứng dụng hiện tại.
