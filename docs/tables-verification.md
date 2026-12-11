# Sơ đồ bàn — 26/11/2026

Ứng dụng có mục Bàn ăn cho khách và bếp, sơ đồ bàn/ghế native Flutter, trạng thái Trống/Đang dùng/Bàn của bạn, bàn đang chọn màu đỏ. Dải bàn 01–100 lấy từ lựa chọn có sẵn của ứng dụng; chia 5 nhóm, mỗi nhóm 20 bàn. Hình ghế là ký hiệu trực quan, không tuyên bố sức chứa hoặc vị trí vật lý của nhà hàng.

Khách chọn bàn trên sơ đồ rồi trở về giỏ. Bàn có khách khác không cho chọn; bàn có các đơn của chính tài khoản cho gọi thêm. Giỏ thay dropdown bằng nút mở sơ đồ. Dữ liệu dùng chung từ Order service, làm mới theo chu kỳ 5 giây hiện có hoặc nút Cập nhật bàn. Không thể đặt đơn mới từ dữ liệu bàn lỗi/chưa tải; thao tác kiểm tra lại đơn chưa rõ vẫn giữ nguyên key và payload.

`GET /api/v1/tables` cần đăng nhập, trả trạng thái tổng hợp mọi tài khoản mà không trả thông tin khách/đơn. `PATCH /api/v1/tables/{number}` chỉ dành cho KITCHEN, nhận EMPTY hoặc OCCUPIED. Trạng thái lưu trong records của DB Order; không cần sửa schema DB. API/OpenAPI đã có contract cho hai route.

Mặc định đã thông báo trong phiên: bàn tự sang Đang dùng từ khi nhận đơn; đơn hoàn tất vẫn giữ bàn đến khi nhân viên xác nhận khách rời bàn. Bếp có thể đánh dấu đang dùng cho khách chưa gọi món. Không trả bàn khi có đơn đang xử lý, đang đối soát hoặc hủy chưa xong. Khi mọi đơn tự động bị hủy, bàn tự trống trừ trường hợp nhân viên đã đánh dấu đang dùng. Trả bàn ghi lại các đơn cũ để lịch sử hoàn tất không chiếm bàn ở lượt khách sau. Đơn lịch sử chưa được trả bàn cũng được xem là đang dùng, nhân viên cần xác nhận trả bàn thực tế.

Máy chủ khóa bản ghi bàn khi nhận đơn và khi cập nhật bàn; kiểm thử hai khách khác nhau đồng thời chỉ một khách tạo được đơn. Từ chối bàn có khách khác bằng 409 trước bước giữ kho/thanh toán và rollback claim key; có thể gửi lại cùng key sau khi bàn trống. Replay của đơn đã tạo tiếp tục hoạt động. Hai test chống va chạm idempotency cũ dùng bàn khác nhau cho hai tài khoản để tiếp tục kiểm tra đúng phạm vi khóa, thay vì xung đột với quy tắc bàn mới.

Kiểm chứng:

- 72/72 pytest: tables, backend regressions, API contracts, recovery, SOA scenarios và Postman collection. Bộ SOA scenarios dùng các dịch vụ cục bộ; 9 test bàn dùng DB riêng. Sau đó restart riêng Order service bằng PID/identity đã xác minh, giữ nguyên DB.
- 51/51 Flutter: widget cũ, chi tiết món, 6 test sơ đồ/chọn bàn/quyền trả bàn/dữ liệu lỗi, 4 ca xuất ảnh bản ứng dụng, profile, recovery và hiệu ứng giỏ. Dùng frontend_server_aot/flutter_tester trực tiếp, không tuyên bố Flutter CLI chuẩn thành công.
- Analyzer trực tiếp: 20 file, 0 phát hiện.
- Ảnh engine: `.runtime/tables-{320,390,768,1440}.png`, đã xem 320/390/1440. Harness dùng font và icon thật, dữ liệu bàn giả lập. Ảnh ở chế độ giảm chuyển động. Kiểm thử hành vi ở 4 kích thước không có lỗi bố cục.
- Đã dùng Taste Skill 2.5.1 với system.md, motion.md, layout-v4.md; giữ thương hiệu, màu hiện có, nhãn tiếng Việt, semantics bàn và layout responsive. Không thêm ảnh nên không phát sinh giấy phép/credit mới. Không sửa skill.
- Skill HTML/DOM không kiểm chứng nội dung Flutter canvas; không có browser gate/E2E thành công. Web biên dịch bằng dart2js trực tiếp rồi cập nhật build/web cục bộ.
- Live API sau restart: 100 bàn, 97 trống và 3 đang dùng tại thời điểm kiểm tra; cả 5 health endpoint phản hồi ok. Số lượng này là dữ liệu hiện có ở thời điểm kiểm tra.
