# Kiểm chứng thao tác phục hồi trên Flutter — 26/11/2026

## Thay đổi đã thực hiện

- `PENDING` và `INVENTORY_UNKNOWN` xuất hiện trong số đếm và bộ lọc **Cần kiểm tra**.
- Khách hàng có nút **Kiểm tra đơn hàng** gọi cùng hành động `reconcile` cho hai trạng thái này. Không tạo key hoặc đơn mới từ nút phục hồi.
- Nút bị vô hiệu hóa trong lúc bận; tài khoản bếp không có quyền thao tác đối soát của khách.
- Nhãn tiếng Việt phân biệt **Đang tiếp nhận** với **Chờ xác minh kho**. Nội dung hướng dẫn kiểm tra kết quả cũ, tránh đặt thêm đơn khi kết quả chưa rõ.
- Giữ nguyên màu, bố cục, các thao tác trạng thái cũ và cơ chế giảm chuyển động. Không thêm tài sản ảnh hoặc sửa skill đi kèm.

Tệp ứng dụng thay đổi: `frontend_flutter/lib/orders_view.dart`, `frontend_flutter/lib/ui_kit.dart`. Test hành vi mới: `frontend_flutter/test/order_recovery_test.dart`.

## Kết quả mới

- **7/7 kiểm thử hành vi đạt**, gồm nhãn, khách đối soát cả hai trạng thái, nút vô hiệu khi bận, lọc đơn cần kiểm tra và chặn nút đối soát đối với bếp.
- **1/1 kiểm thử xuất ảnh đạt**, tạo bốn ảnh từ Flutter engine thật tại 1440×1000 và 390×844 cho `PENDING`/`INVENTORY_UNKNOWN`.
- Tổng runner: **8/8 đạt**, log `order-recovery-tests.log`; biên dịch runner thành công, log `order-recovery-compile.log`.
- Dart analysis server kiểm tra **14 tệp, 0 findings**; JSON gốc `flutter-analysis.json`.
- `dart2js` trực tiếp biên dịch mã ứng dụng hiện tại thành công trong khoảng **59,74 giây**. Bản local `frontend_flutter/build/web` đã được cập nhật sau khi so khớp hash nguồn. `node --check` đạt với `main.dart.js` và `flutter_bootstrap.js`. Log `flutter-web-build.log`; nguồn được nhận diện trong `flutter-build-source-hashes.json`.

Đây là kết quả `frontend_server_aot`/`flutter_tester` và `dart2js` chạy trực tiếp, **không phải** tuyên bố `flutter test` hoặc `flutter build web` CLI tiêu chuẩn đã chạy thành công.

## Ảnh render đã xem

- `recovery-inventory_unknown-1440.png`
- `recovery-inventory_unknown-390.png`
- `recovery-pending-1440.png`
- `recovery-pending-390.png`

Đã xem bốn ảnh: nhãn trạng thái, nội dung xử lý và nút phục hồi nằm trong chiều rộng; không thấy chồng chữ hoặc cắt nút. Ảnh `inventory_unknown-390` được cuộn xuống khoảng 44px để nút nằm hoàn toàn trong khung nhìn; phần tiêu đề ở mép trên là nội dung đã cuộn, không phải lỗi tràn ngang. Test không phát hiện exception bố cục ở các ảnh này.

Các ảnh là `OrdersView` trong test harness có theme/font thực, không phải ảnh chụp toàn bộ ứng dụng chạy trên browser. Chúng chỉ xác nhận phạm vi thay đổi chức năng này.

## Phương pháp và giới hạn

Đã đọc `skills/design-taste-frontend/SKILL.md` (Taste Skill 2.5.1) và các tham chiếu bố cục/hệ thống/nội dung liên quan để kiểm tra tính đọc được, nút rõ nghĩa và cạnh nội dung. Áp dụng vào widget Flutter, không tái thiết kế trang hay dùng quy tắc DOM để suy luận canvas.

Các kiểm tra HTML/DOM và `GATE` của skill không xác minh được nội dung Flutter canvas. Lượt này không có kết quả browser E2E hoặc gate trình duyệt thành công. Root task đã ghi nhận giới hạn khởi chạy browser; widget và ảnh engine không thay thế kiểm thử browser.

Lệnh native dùng trong môi trường hiện tại (SDK tại `D:/flutter`, package config và asset thử đã có):

```powershell
& D:/flutter/bin/cache/dart-sdk/bin/dartaotruntime.exe D:/flutter/bin/cache/artifacts/engine/windows-x64/frontend_server_aot.dart.snapshot --sdk-root D:/flutter/bin/cache/artifacts/engine/common/flutter_patched_sdk/ --target flutter --packages frontend_flutter/.dart_tool/package_config.json --output-dill .runtime/order-recovery-tests.dill --enable-asserts .runtime/order_recovery_runner.dart
$env:FLUTTER_TEST = 'true'
& D:/flutter/bin/cache/artifacts/engine/windows-x64/flutter_tester.exe --disable-vm-service --enable-software-rendering --flutter-assets-dir=D:/pt_phanmem_huong_dich_vu/frontend_flutter/build/unit_test_assets .runtime/order-recovery-tests.dill
```

Bản sao runner/preview nằm cùng thư mục minh chứng; các đường dẫn import trong bản sao đã chỉnh để có thể biên dịch từ thư mục minh chứng thay `.runtime`. Trên môi trường Flutter đầy đủ có thể chạy test hành vi bằng `flutter test test/order_recovery_test.dart` trong `frontend_flutter`; lệnh này là hướng dẫn, không phải kết quả thực thi của lượt này.
