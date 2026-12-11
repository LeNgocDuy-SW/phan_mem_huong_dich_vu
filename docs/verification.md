# Đối chiếu yêu cầu và hồ sơ kiểm chứng

Cập nhật tài liệu: 26/11/2026. **Kết quả được gắn với thời điểm và phiên bản**, không
suy ra một kết quả cũ vẫn đúng sau mọi thay đổi. Các tệp trong
`docs/kiem_chung_2026-11-26/` là lần rà soát ban đầu; `source-sha256.json` nhận
diện nguồn của lần đó. Báo cáo `bao_cao.docx` và kết quả mới hơn (nếu có) cần đọc
cùng phạm vi thực thi được ghi trong chính tài liệu.

## 1. Những gì đã có trong hệ thống

| Yêu cầu | Triển khai / Nguồn |
|---|---|
| Ít nhất ba dịch vụ nghiệp vụ riêng | Inventory, Order, Payment; Auth và Mock Gateway là bổ trợ. Cổng/command trong docker-compose.yml và launcher. |
| Một quy trình phối hợp ba dịch vụ | Order điều phối Inventory.reserve → Payment.charge → Inventory.confirm/release. |
| Một dịch vụ dùng trong hai quy trình | Inventory dùng khi tạo, hủy và bù trừ. Sơ đồ trong sequence_diagrams/flows.md. |
| Dữ liệu nghiệp vụ lưu được | DB riêng; records/snapshot và bảng nghiệp vụ cập nhật cùng transaction. |
| Hai vai trò và phạm vi dữ liệu | CUSTOMER/KITCHEN, JWT, quyền API và chủ sở hữu đơn. |
| Đồng thời | Optimistic version khi giữ kho; một transaction cho nhiều món. |
| Lặp | Key duy nhất + hash payload; reserve/release/charge chặn lặp. |
| Lỗi giữa quy trình | Bù trừ trả kho; lưu bước/yêu cầu, tra theo order_id và đối soát kết quả chưa rõ. |
| Hủy theo trạng thái | CONFIRMED/CANCELLING có thể hoàn kho; PREPARING/COMPLETED không thể hủy. |
| Hợp đồng API | api_contracts.md và OpenAPI trên mỗi backend; ghi cả header, output và lỗi. |
| API demo | postman_collection.json + postman_environment.json; các kịch bản có ID/key riêng. |
| Trạng thái và nhật ký | Correlation-ID truyền qua HTTP và ghi log; phân biệt trạng thái kho/thanh toán chưa rõ. |
| Chạy lại | README, .env.example, launcher, seed và reset_demo.py tạo session mới. |
| Hồ sơ nhóm | Có team_contributions.md, nhưng tên/MSSV/phân công/minh chứng/tự đánh giá phải do nhóm điền thực tế. |

“Đã có” nghĩa là có triển khai/tài liệu, không thay thế một kiểm thử thực thi
của mọi tình huống. Các đường lỗi mới phải được xác nhận bằng test mới.

## 2. Kết quả thực thi đã lưu và giới hạn

| Thời điểm / Phạm vi | Kết quả | Minh chứng / Diễn giải |
|---|---|---|
| Hoàn thiện sau sửa 26/11 | **92/92 ca hồi quy đạt**, 43,13 giây | kiem_chung_hoan_thien_2026-11-26/unit-results.xml; backend/profile/launcher, 12 ca phục hồi, 21 ca hợp đồng, reset và cấu trúc collection. |
| Hoàn thiện sau sửa 26/11 | **16/16 ca HTTP và 3/3 tình huống transport đạt** | Năm Uvicorn/SQLite/cổng riêng; proxy chuyển đến service thật rồi ngắt phản hồi sau commit, hoặc trả 503. integration-results.xml / integration-summary.json; khoảng 186,94 giây cho phần pytest+harness, chưa gồm ba probe. |
| Hoàn thiện sau sửa 26/11 | **73/73 request, 225/225 assertion đạt** | collection-results.json; custom Node runner chạy chính pm.test qua HTTP, không phải Newman/Postman Runtime. |
| Flutter phục hồi 26/11 | **8/8 native đạt**, 14 tệp analysis không có findings | 7 ca hành vi + 1 ca xuất 4 ảnh; engine/analysis server trực tiếp. dart2js biên dịch + hash-verified publish; node --check hai tệp JS đạt. Xem kiem_chung_hoan_thien_2026-11-26/frontend-recovery-verification.md. |
| Rà soát ban đầu 26/11, trước lần hoàn thiện | 42 ca hồi quy đạt | kiem_chung_2026-11-26/unit-results.xml; backend/profile/launcher, SQLite riêng. |
| Rà soát ban đầu 26/11, trước lần hoàn thiện | 16 ca HTTP đạt | integration-results.xml; năm tiến trình thật và cổng/DB thử riêng, khoảng 188,12 giây gồm harness. |
| Chẩn đoán ban đầu 26/11 | Tái hiện ba khoảng trống L01–L03 | backend-probes.json; TestClient và dependency mô phỏng tại Order.call, không phải mất gói mạng thật. Kết quả này mô tả nguồn trước khi sửa. |
| Công cụ dữ liệu sạch, lượt hoàn thiện 26/11 | 12 ca reset_demo đạt; seed thực tế thành công | `python -m pytest tests/test_reset_demo.py -q -p no:cacheprovider`; tạo năm DB mới, hai user, sáu món đều 30 suất trong phiên docs-smoke-20261126. Gọi lại cùng target bị từ chối. Không chạy/xóa service hoặc demo đang dùng. |
| Bộ xuất PDF, lượt hoàn thiện 26/11 | Kết xuất thành công | Nguồn Markdown lịch sử xuất ra .runtime/reports/documentation-export-check.pdf; không ghi đè PDF nộp cũ, không phải kiểm chứng nội dung phiên bản mới. |
| Flutter hồ sơ, lịch sử 25/11 | Tài liệu cũ ghi engine 18/18 và hồi quy 9/9 | profile-verification.md; chưa chạy lại trong phạm vi cập nhật tài liệu này. |
| Docker/PostgreSQL | Chưa có kết quả mới được xác nhận ở đây | Không coi Dockerfile/Compose hợp lệ là toàn bộ hệ thống đã chạy đạt. |
| Browser/E2E Flutter | Chưa chạy được browser trong môi trường này | Đã thử Chrome headless với about:blank, cả chế độ thường và single-process: lỗi Mojo/Crashpad Access denied 0x5, không tạo ảnh. Đây là kiểm tra khả năng khởi chạy, không phải test UI. Log trong thư mục minh chứng hoàn thiện: chrome-capability*.json. Widget/engine và ảnh không thay thế trình duyệt; DOM gate không xác minh canvas Flutter. |

Lượt hoàn thiện đã lưu lệnh, JUnit/log và hash nguồn mới trong thư mục minh chứng
hoàn thiện; báo cáo hiện tại ở bao_cao_du_an.md và bao_cao.docx. Không ghi “flutter analyze/build web đạt”
nếu thực tế chỉ dùng analysis server/dart2js/engine trực tiếp. Tài liệu lịch sử
25/11 đã nêu hạn chế này; bản mất dấu cũ của tệp verification.md được thay bằng
nội dung phân biệt phạm vi hiện tại.

Minh chứng của lượt hoàn thiện được lưu riêng trong
`docs/kiem_chung_hoan_thien_2026-11-26/` khi kết quả mới được chốt. Không thay thế
hoặc sửa lại các JSON chẩn đoán lịch sử để khiến lỗi cũ biến mất khỏi hồ sơ.

## 3. Cách chạy lại và lưu bằng chứng

Hồi quy không cần backend đang chạy, dùng DB riêng:

```powershell
python -m pytest tests/test_backend_regressions.py tests/test_start_local.py tests/test_profile_api.py tests/test_recovery.py tests/test_api_contracts.py tests/test_postman_collection.py tests/test_reset_demo.py -q -p no:cacheprovider --junitxml=.runtime/verification/results.xml
```

Tạo dữ liệu demo mới cho bộ HTTP (năm terminal được hướng dẫn trong root README):

```powershell
python scripts/reset_demo.py --target-dir .runtime/demo-sessions/verification-01
python -m pytest tests/test_soa_scenarios.py -q -p no:cacheprovider --junitxml=.runtime/verification/http-results.xml
```

Lệnh pytest thứ hai chỉ chạy **sau khi** cả năm service của phiên mới đã được
khởi động. Không gọi nó trên database quan trọng: bộ HTTP thay tồn kho và tạo
đơn. Dùng thư mục phiên mới cho lần lặp tiếp theo, không xóa dữ liệu cũ tự động.

Lưu bảng ca kiểm thử có dữ liệu, mong đợi, thực tế; kèm snapshot trước/sau,
request/response đã bỏ token nhạy cảm, correlation ID và log. Đưa bằng chứng cần
nộp vào `docs/` hoặc gói nộp, vì `.runtime/` bị `.gitignore` loại. Test chỉ assert
correlation header không tự chứng minh trace xuyên suốt cả hệ thống; khi demo
hãy tìm cùng ID trong log các service liên quan.

## 4. Giới hạn cần công bố

- Mô phỏng thanh toán/thông báo được phép; DELIVERED trong mock không là gửi thật.
- Hủy hoàn suất, chưa có API hoàn tiền thật. Nếu đề tài riêng yêu cầu hoàn tiền
  phải bổ sung; không tự coi là có sẵn.
- Không có worker tự phục hồi nền. Đối soát/phục hồi có kiểm soát và số lần gọi
  hữu hạn cần được trình diễn. Không tự thu lại sau kết quả chưa rõ.
- Tiến trình chết giữa transaction/các bước có thể đòi hỏi xử lý vận hành; không
  khẳng định đã giải quyết mọi kiểu crash.
- Không bắt buộc thêm broker, ESB hoặc API Gateway chỉ để đáp ứng SOA trong đề.
- Hồ sơ thành viên chưa có dữ liệu thật; biểu mẫu không thay minh chứng đóng góp.
