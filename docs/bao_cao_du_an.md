# BÁO CÁO DỰ ÁN BẾP NHÀ — HỆ THỐNG ĐẶT MÓN SOA

Phiên bản hoàn thiện sau rà soát · Ngày 26/11/2026

Báo cáo phản ánh mã nguồn sau khi sửa các phát hiện L01–L03, hoàn thiện API, bộ request và tài liệu. Kết quả mới được lưu riêng với lần rà soát ban đầu. Các biểu mẫu thành viên chưa có thông tin thật được ghi rõ, không xem là minh chứng đã hoàn tất.

| Thông tin | Nội dung |
| --- | --- |
| Tên dự án | Bếp Nhà — Hệ thống đặt món và xử lý đơn tại nhà hàng |
| Mô hình | Kiến trúc hướng dịch vụ SOA, giao tiếp REST/HTTP JSON |
| Backend / Frontend | Python FastAPI / Flutter |
| Dữ liệu | SQLite riêng khi chạy local; cấu hình PostgreSQL với năm database riêng khi Docker |
| Thông tin nhóm, lớp, giảng viên | Chưa được cung cấp; xem biểu mẫu ở phụ lục hồ sơ nhóm |
| Hồ sơ mới | docs/kiem_chung_hoan_thien_2026-11-26/ |

# 1. Tổng quan và phạm vi nghiệp vụ

Hệ thống phục vụ khách gọi món tại bàn và nhân viên bếp. Khách xem thực đơn, tạo đơn và thanh toán mô phỏng, theo dõi, hủy trước chế biến hoặc kiểm tra lại kết quả chưa rõ. Bếp cập nhật suất ăn và chuyển trạng thái chế biến. Hồ sơ tài khoản cho phép sửa họ tên, đổi mật khẩu và sử dụng tùy chọn giảm chuyển động.

Hệ thống gồm đúng ba dịch vụ nghiệp vụ độc lập: Menu & Inventory, Order và Payment. Auth là dịch vụ hỗ trợ; Mock Gateway là mô phỏng bên ngoài. Không dùng Auth hoặc Gateway để thay thế mức tối thiểu ba dịch vụ nghiệp vụ theo yêu cầu môn học.

Quy trình tạo đơn phối hợp Order → Inventory → Payment. Inventory được dùng lại trong quy trình tạo đơn, hủy đơn và bù trừ khi thanh toán thất bại. Cả bốn nhóm vấn đề nâng cao đã được triển khai: tranh suất cuối, gửi lặp, lỗi giữa quy trình và hủy theo trạng thái.

# 2. Kiến trúc và phân chia dữ liệu

Cách mô tả phù hợp là SOA được hiện thực bằng các dịch vụ REST tách biệt, có đặc điểm của Microservices như tiến trình và dữ liệu riêng. Hai khái niệm có phần giao nhau; không phân loại chỉ dựa trên việc có Docker hay điều phối trung tâm.

| Dịch vụ | Cổng | Trách nhiệm | Phạm vi dữ liệu |
| --- | --- | --- | --- |
| Auth — hỗ trợ | 8000 | Đăng ký, đăng nhập JWT, hồ sơ, mật khẩu | users, snapshot tài khoản trong records |
| Menu & Inventory — nghiệp vụ | 8001 | Thực đơn, giá và số suất; giữ/xác nhận/hoàn kho, tra cứu bản giữ | menu_items, inventory_reservations, records giữ kho |
| Order — nghiệp vụ | 8002 | Đơn hàng, chống lặp, điều phối và phục hồi, quy trình bếp | orders, order_items, idempotency_keys, records điều phối |
| Payment — nghiệp vụ | 8003 | Giao dịch, gọi cổng mô phỏng, tra cứu theo tx_id hoặc order_id | transactions, records giao dịch |
| Mock Gateway — mô phỏng | 8004 | Thành công/thất bại/chậm phản hồi và thông báo giả lập | records theo tx_id |
| Flutter | 8080 | Giao diện khách/bếp | Trạng thái phiên trên client; nghiệp vụ lưu ở backend |

Mỗi backend là tiến trình Uvicorn riêng. Client và service gọi chức năng thông qua API; không truy cập trực tiếp database service khác. services/common là thư viện dùng chung, không phải một dịch vụ. Docker Compose dùng một instance PostgreSQL có năm database; bản local mặc định có năm SQLite riêng.

![Hình 1. Kiến trúc triển khai và các lời gọi REST chính.](kiem_chung_hoan_thien_2026-11-26/kien_truc.png)

## 2.1. Dữ liệu nghiệp vụ

| Bảng / Nhóm | Trường và nguyên tắc |
| --- | --- |
| users | id, username, password_hash, full_name, role. user_id thuộc snapshot/API/JWT, không phải cột riêng của bảng users. |
| menu_items | id, name, price, available_quantity, version; số suất không âm. Giá là số nguyên VNĐ. |
| inventory_reservations | order_id, item_id, quantity, status, created_at; một bản giữ theo order_id có thể chứa nhiều món. |
| orders / order_items | Chủ đơn, bàn, số tiền, trạng thái, mã giao dịch, correlation; danh sách món, số lượng, giá tại thời điểm đặt. |
| idempotency_keys | Khóa theo khách–key, hash payload và phản hồi; tránh trùng giữa các khách có tên/key chứa dấu phân cách. |
| transactions | id chứa giá trị tx_id; order_id duy nhất, amount, status, gateway_ref_id, created_at. API/snapshot gọi mã giao dịch là tx_id. |
| records | Khóa và snapshot JSON. Order lưu thêm requested_items, workflow_step để phục hồi. Snapshot và bảng nghiệp vụ cùng transaction; mỗi service có records riêng. |

## 2.2. Dữ liệu ban đầu

Hai tài khoản mẫu: customer1 / 123 (CUSTOMER), kitchen1 / 123 (KITCHEN). Đăng ký mới luôn là CUSTOMER. Sáu món: Phở bò 75.000đ; Cơm tấm 60.000đ; Burger bò 69.000đ; Khoai tây chiên 29.000đ; Trà đào 35.000đ; Kem vani 25.000đ. Database trống khởi tạo 30 suất mỗi món; seed không ghi đè dữ liệu đã tồn tại.

# 3. Quy tắc nghiệp vụ và trạng thái

| Quy tắc | Thực thi tại service |
| --- | --- |
| Dữ liệu đặt món | Bàn 1–100; danh sách 1–50 dòng; item_id > 0; quantity 1–100 mỗi dòng. Giá/số tiền lấy từ Inventory, không tin số tiền do khách đưa. |
| Kho | Số lượng cập nhật không âm; reserve theo version và đủ suất. Nhiều món trong một transaction, lỗi một món rollback tất cả. |
| Phân quyền | CUSTOMER thao tác đơn của mình; KITCHEN cập nhật kho/trạng thái bếp. API nội bộ yêu cầu X-Internal-Token. |
| Đơn bếp | CONFIRMED → PREPARING → COMPLETED. Không nhảy hoặc quay lùi tùy ý. |
| Hủy | Chỉ khi CONFIRMED hoặc tiếp tục CANCELLING. Đã PREPARING/COMPLETED không được hủy. Gửi lại hủy đã CANCELLED không hoàn kho thêm. |
| Yêu cầu lặp | Tạo đơn cần X-Idempotency-Key. Cùng khách/key/payload không tạo đơn hoặc khoản thu mới; payload khác cùng key trả 409. |
| Kết quả chưa rõ | Không suy ra thất bại chỉ vì chậm phản hồi. Tra cứu trước khi quyết định tiếp tục hoặc bù trừ. |

| Trạng thái Order | Ý nghĩa / Thao tác phù hợp |
| --- | --- |
| PENDING | Đơn đã ghi nhận, đang xử lý; dữ liệu gốc và bước điều phối được lưu. |
| INVENTORY_UNKNOWN | Chưa rõ bước giữ kho do lỗi hạ tầng/phản hồi. Kiểm tra reservation theo order_id. |
| PAYMENT_UNKNOWN | Chưa rõ kết quả thanh toán hoặc chưa chốt được bước xác nhận kho. Kiểm tra giao dịch theo tx_id hoặc order_id. |
| COMPENSATION_PENDING | Thanh toán thất bại, hoàn kho bù trừ chưa hoàn tất; đối soát/tiếp tục release chống lặp. |
| CONFIRMED | Thanh toán thành công và kho đã xác nhận; khách có thể hủy trước chế biến theo chính sách demo. |
| CANCELLING / CANCELLED | Đang trả kho do khách hủy / Đã hủy. |
| PREPARING / COMPLETED | Đang chế biến / Hoàn tất. Không bị phản hồi đối soát chậm ghi đè. |

Giao diện có nhãn và nút kiểm tra lại cho PENDING, INVENTORY_UNKNOWN và các trạng thái cần đối soát. Thao tác giữ giới hạn vai trò và trạng thái bận. Hủy trong bản demo hoàn suất, chưa có API hoàn tiền thật; giao diện đã công bố giới hạn này.

# 4. Quy trình phối hợp và phục hồi

## 4.1. Tạo đơn và bù trừ

Order ghi idempotency claim và đơn chứa requested_items trong cùng transaction. Sau đó Inventory.reserve giữ suất bằng order_id, trả món và tổng tiền. Payment nhận order_id/amount, giữ claim duy nhất trước khi gọi Gateway. SUCCESS dẫn tới confirm kho, FAILED dẫn tới release kho; kết quả chưa rõ giữ trạng thái chờ xác minh.

![Hình 2. Quy trình tạo đơn, bù trừ và kiểm tra lại kết quả.](kiem_chung_hoan_thien_2026-11-26/luong_tao_don.png)

## 4.2. Phục hồi mất phản hồi Kho — sửa L02/L03

Lỗi kết nối, timeout hoặc HTTP 5xx ở reserve không còn được kết luận là hết hàng hoặc lỗi thanh toán. Order giữ INVENTORY_UNKNOWN và bước RESERVING. Khi khách kiểm tra lại hoặc gửi lại cùng key đã có kết quả chưa rõ, Order gọi GET Inventory.reservations/{order_id}.

Nếu tìm thấy bản giữ, lấy lại chính dữ liệu đã ghi rồi tiếp tục. Nếu 404, chỉ gửi lại reserve với cùng order_id và requested_items; delayed request đến muộn vẫn đi qua claim duy nhất. Nếu lookup tiếp tục lỗi, giữ trạng thái chưa rõ. Lỗi nghiệp vụ 409 từ reserve mới được xử lý là hết/xung đột suất và phản hồi Stock unavailable.

## 4.3. Phục hồi mất phản hồi Thanh toán — sửa L01

Khi chưa có payment_tx_id, Order gọi GET Payment.orders/{order_id}/verify. Endpoint này chỉ đọc/đối soát giao dịch hiện có, không tạo khoản thu. Nếu giao dịch có, Order nhận lại tx_id và kết quả. PENDING/UNKNOWN_TIMEOUT tiếp tục được tra cứu; không gọi gateway charge mới.

Chỉ khi Payment trả 404 và Order có đủ dữ liệu gốc/số tiền hợp lệ, quy trình mới replay thao tác charge với cùng order_id. Payment dùng ràng buộc duy nhất và transaction để không tạo khoản thu thứ hai, kể cả yêu cầu cũ đến muộn. Nếu đã biết tx_id thì tra theo tx_id như trước. Khi kết quả xác định, confirm/release kho là thao tác chống lặp.

## 4.4. Điều kiện đồng thời, phản hồi chậm và bản ghi cũ

Các cập nhật phục hồi đọc lại Order dưới khóa trước khi ghi, chỉ thay đổi đơn còn chưa giải quyết. Không ghi đè CONFIRMED, CANCELLING, CANCELLED, PREPARING hoặc COMPLETED bằng phản hồi cũ. Payment cũng không để phản hồi chậm thay một kết quả SUCCESS/FAILED đã xác định.

Đơn cũ không có requested_items, không có tx_id và không có giao dịch tra được theo order_id có thể thiếu dữ liệu để phục hồi an toàn. Hệ thống không tự dựng lại món/số tiền; cần kiểm tra thủ công. Không có worker phục hồi nền và không khẳng định xử lý mọi kiểu tiến trình chết; người dùng có thể kiểm tra lại đơn đã lưu bằng endpoint reconcile.

# 5. Hợp đồng API và khả năng gọi trực tiếp

Hợp đồng đã công bố đầy đủ ở docs/api_contracts.md và /openapi.json của từng backend: đầu vào do Pydantic tạo, đầu ra/lỗi/security/header được mô tả bằng services/common/contracts.py. Cơ chế bổ sung OpenAPI chỉ làm rõ tài liệu; validation và quyền truy cập vẫn do endpoint hiện có thực thi.

Hai API tra cứu mới là GET /api/v1/inventory/reservations/{order_id} và GET /api/v1/payments/orders/{order_id}/verify, đều yêu cầu token nội bộ. Các API cũ được giữ để tương thích. Schema mô tả cả trường tùy chọn và các trạng thái mới. Ca kiểm thử kiểm tra route công bố, local schema refs, định nghĩa OpenAPI và một số phản hồi thực tế đối chiếu mô hình.

Phụ lục A của báo cáo chứa hợp đồng chi tiết: mục đích, quyền, trường/kiểu dữ liệu, phản hồi, lỗi và điều kiện sử dụng. 201 tạo Order không đồng nghĩa thanh toán thành công; client phải đọc status. Payment402/504 trả cấu trúc transaction, không phải ErrorDetail thông thường.

# 6. Bộ request API và khả năng chạy lại

docs/postman_collection.json hiện có73 request trong9 folder độc lập: xác thực/hồ sơ, thành công, thất bại/bù trừ, timeout/đối soát, hủy, bếp, idempotency, phân quyền/ownership và Inventory nội bộ. Mỗi luồng có token, order_id và key phù hợp; không dùng đơn đã hủy để chuyển chế biến.

Collection có pm.test, chờ đối soát hữu hạn, replay cùng key và test payload conflict. Environment riêng cho URL từng service, tài khoản và internal token. Có thể import vào Postman. Runner Node kèm theo thực thi chính script collection trên HTTP; đây là compatibility runner của dự án, không phải Newman/Postman Runtime.

```powershell
node scripts/run_postman_collection.js --check
node scripts/run_postman_collection.js --env docs/postman_environment.json --out .runtime/postman-results.json
```

Collection tạo dữ liệu thử; phần lớn đơn CONFIRMED được hủy dọn. Luồng bếp để lại một đơn COMPLETED và tiêu thụ một suất; luồng phân quyền tạo tài khoản thử. Không dùng dữ liệu quan trọng để chạy nghiệm thu nhiều lần.

# 7. Kết quả kiểm thử mới

| Nhóm kiểm tra | Kết quả mới | Phạm vi / Bằng chứng |
| --- | --- | --- |
| Hồi quy backend, launcher, profile, phục hồi, hợp đồng API, reset và cấu trúc collection | 92/92 đạt, 0 lỗi | unit-results.xml; 43,13 giây; TestClient/SQLite và các mô phỏng có kiểm soát |
| Nghiệp vụ tích hợp HTTP | 16/16 đạt | integration-results.xml; khoảng 186,94 giây cho pytest và harness, chưa gồm ba phép thử transport; năm backend thật và SQLite riêng |
| Mất phản hồi HTTP và lỗi 503 | 3/3 đạt | Proxy thực sự ngắt phản hồi sau commit hoặc trả 503; integration-summary.json |
| Collection API | 73/73 request, 225/225 assertion đạt | collection-results.json; custom Node runner thực thi pm.test, không phải Postman Runtime/Newman |
| Flutter mới | 8/8 đạt | 7 ca hành vi + 1 ca xuất 4 ảnh; frontend_server và flutter_tester trực tiếp, không tuyên bố flutter test CLI |
| Dart analysis | 14 tệp, 0 findings | dart-analysis.json; analysis server, không phải flutter analyze CLI |
| Web build | dart2js biên dịch và publish sau đối chiếu hash thành công | dart2js-build.log; node --check hai tệp JS đạt; không tuyên bố flutter build web CLI hoặc browser |
| Dữ liệu demo mới | 12 unit đã nằm trong 92 ca; seed smoke thực tế đạt | reset-results.xml; 5 DB, 2 tài khoản, 6 món × 30 suất; từ chối target cũ |
| Docker/PostgreSQL / Browser E2E | Chưa kiểm chứng đạt | Không có Docker CLI; Chrome khởi động bị chặn 0x5, xem chrome-capability*.json |

Kiểm thử hồi quy dùng TestClient/SQLite riêng. HTTP tích hợp dùng năm tiến trình Uvicorn thật/cổng riêng và DB riêng; test chỉ ánh xạ URL vào cổng thử, không sửa endpoint ứng dụng. Ba phép thử transport bổ sung dùng proxy HTTP chuyển request tới service thật, nhận phản hồi sau commit rồi chủ động ngắt phía Order, hoặc trả503 có kiểm soát. Phạm vi là máy local/SQLite, không phải môi trường PostgreSQL.

## 7.1. Mất phản hồi qua mạng thật

| Tình huống | Phản hồi ban đầu | Sau kiểm tra lại | Tác động dữ liệu |
| --- | --- | --- | --- |
| reserve_reply_lost_after_commit | INVENTORY_UNKNOWN; chưa có tx_id | CONFIRMED; tiếp tục thanh toán cùng order_id | Kho 96 → 95; một transaction Payment và một bản ghi Gateway |
| payment_reply_lost_after_charge | PAYMENT_UNKNOWN; chưa có tx_id | CONFIRMED: tìm lại tx_id | Kho 95 → 94; một transaction Payment và một bản ghi Gateway |
| inventory_http503 | INVENTORY_UNKNOWN; chưa có tx_id | CONFIRMED; tiếp tục giữ kho và thanh toán cùng order_id | Kho 94 → 93; một transaction Payment và một bản ghi Gateway |

## 7.2. Các ca nghiệm thu nghiệp vụ

| Mã / Ca | Đầu vào / Thao tác | Mong đợi | Thực tế mới |
| --- | --- | --- | --- |
| TC01 — test_invalid_login | customer1, mật khẩu bad | HTTP 401 | Đạt: 401 |
| TC02 — test_missing_auth | GET /orders không JWT | HTTP 401 | Đạt: 401 |
| TC03 — test_rbac | CUSTOMER PATCH kho món 1=20 | HTTP 403 | Đạt: 403 |
| TC04 — test_internal_guard | release(order_id=x), thiếu token nội bộ | HTTP 403 | Đạt: 403 |
| TC05 — test_stock | KITCHEN cập nhật món 1=100 | HTTP 200 | Đạt: 200 |
| TC06 — test_validation | Đặt món với quantity=-1 | HTTP 422 | Đạt: 422 |
| TC07 — test_idempotency_concurrent | 2 request đồng thời cùng key, món 1×1; sau đó đổi qty=2 | Một đơn; mã 200/201; payload khác 409 | Đạt: Mã [200,201], id trùng; request đổi payload 409 |
| TC08 — test_failed_compensates | Đặt món 1×1, X-Mock-Mode=FAIL | CANCELLED; kho sau = trước | Đạt: CANCELLED; tồn kho không đổi sau bù trừ |
| TC09 — test_timeout_reconcile | Đặt 1×1, TIMEOUT; chờ thêm 1,3 giây rồi reconcile | PAYMENT_UNKNOWN, kho giảm 1; sau đối soát CONFIRMED | Đạt: Đạt cả ba assert trạng thái/kho/đối soát |
| TC10 — test_kitchen_lifecycle | Tạo đơn NORMAL; bếp PREPARING; khách hủy; bếp COMPLETED | 200 chuẩn bị; hủy 400; hoàn tất 200 | Đạt: Các mã lần lượt 200,400,200 |
| TC11 — test_cancel_idempotent | Tạo NORMAL rồi hủy cùng đơn hai lần | Hai lần đều trả CANCELLED | Đạt: CANCELLED ở cả hai phản hồi |
| TC12 — test_last_portion_concurrency | Món 6 có 1 suất; 10 reserve đồng thời, order_id khác nhau | 1 thành công, 9 xung đột | Đạt: 1 HTTP 200, 9 HTTP 409 |
| TC13 — test_correlation | GET /orders, X-Correlation-ID=test-trace | Header phản hồi giữ đúng ID | Đạt: X-Correlation-ID=test-trace |
| TC14 — test_ownership | Đăng ký khách khác; đọc đơn của customer1 | HTTP 403 | Đạt: 403 |
| TC15 — test_reserve_atomic_rollback | reserve món 1×1 + món 99999×1 | HTTP 409; kho món 1 không đổi | Đạt: 409; rollback giữ nguyên tồn kho trước |
| TC16 — test_reservation_replay_and_release_once | 2 reserve đồng thời cùng order_id, rồi 2 release | Reserve giảm 1; release tăng 1; các phản hồi 200 | Đạt: Đạt assert giảm một lần, trả đúng một lần, HTTP 200 |

Kết quả từng ca, thời gian, snapshot, log và OpenAPI chụp mới nằm trong thư mục minh chứng hoàn thiện. Bộ test hồi quy mới kiểm tra cả mất phản hồi trước/sau tác động dữ liệu, đối soát đồng thời, từ chối khách khác, tra cứu nội bộ không tạo giao dịch và phản hồi gateway sai định dạng vẫn giữ trạng thái chưa rõ thay vì500.

## 7.3. Phân biệt bằng chứng và giới hạn

JUnit xác nhận kết quả assert của các ca; không thay thế bản ghi mọi request/response. integration-summary.json lưu dữ liệu trước/sau và ba tình huống transport. Collection-results ghi riêng từng request/assertion. Log service có correlation để tra cùng một yêu cầu; ca test header không tự nó chứng minh toàn bộ trace Flutter xuyên các service.

Chrome headless đã được thử thật ngay với about:blank và bị hệ điều hành từ chối (Mojo/Crashpad Access denied0x5), không tạo ảnh. Vì vậy chưa khẳng định E2E trình duyệt. Không có Docker CLI trong môi trường rà soát, nên Docker/PostgreSQL vẫn cần được chạy trên máy nhóm nếu chọn phương án triển khai này. Cấu hình sẵn không đồng nghĩa nghiệm thu nền tảng đó đã đạt.

# 8. Đối chiếu tiêu chí sau hoàn thiện

| Tiêu chí | Phần đã hoàn thiện | Phần cần nhóm xác nhận |
| --- | --- | --- |
| Hợp đồng dịch vụ | OpenAPI có schema vào/ra/lỗi, JWT/token nội bộ, key/correlation/mode, đủ route; hợp đồng Markdown và phụ lục | Khi thêm endpoint cần thêm contract và test |
| Phối hợp/tái sử dụng | Tạo đơn qua3 dịch vụ; Inventory dùng khi tạo/hủy/bù trừ; sơ đồ nguồn và ảnh | Demo trên dữ liệu thử sạch |
| Quy tắc nghiệp vụ | Validation, kho không âm, rollback nhiều món, kiểm soát trạng thái | Không mở rộng sang nghiệp vụ đề tài chưa được cung cấp |
| Xác thực/phân quyền | Hai vai trò, ownership, API nội bộ; có ca401/403 | Cấu hình secrets phù hợp khi triển khai ngoài demo |
| Gọi dịch vụ/xử lý lỗi | Sửa L01–L03, query-first, trạng thái riêng, replay cùng định danh, không thu trùng | Bản ghi legacy thiếu dữ liệu cần rà soát thủ công |
| Trạng thái/nhật ký | Lưu requested_items/workflow_step, database riêng, Correlation-ID | Chọn log/ảnh phù hợp khi trình bày |
| Kiểm thử | Vượt10ca; có hồi quy, HTTP, transport và collection tự động | PostgreSQL/browser chưa kiểm chứng ở máy này |
| Chạy lại | README, .env.example, seed, launcher, môi trường Postman, session dữ liệu sạch | Cài công cụ và xác nhận đúng phương án demo của nhóm |

# 9. Trạng thái các phát hiện trong báo cáo cũ

| Phát hiện | Kết quả xử lý |
| --- | --- |
| L01 — thiếu tx_id làm kẹt đối soát | Đã thêm lookup theo order_id và phục hồi có điều kiện, không tạo thu trùng; có test logic và mất phản hồi HTTP thật |
| L02 — lỗi reserve thành PAYMENT_UNKNOWN | Đã lưu yêu cầu/bước, thêm INVENTORY_UNKNOWN và API tra cứu reservation; recover cùng order_id |
| L03 — Inventory503 bị xem là hết hàng | Đã phân biệt lỗi hạ tầng và409 nghiệp vụ;503 giữ trạng thái kho chưa rõ; có test |
| API thiếu schema/header/endpoint | Đã bổ sung contracts.py, docs/api_contracts.md và test hợp đồng |
| Postman dùng chung ID/không assert | Đã thay bằng73 request/9 kịch bản độc lập,225 assertion được chạy |
| Cây thư mục/tài liệu mất dấu | Đã cập nhật tài liệu thực tế, flows.md/verification.md; có nguồn báo cáo và trình xuất tái tạo |
| Không có dữ liệu chạy lại nhất quán | Đã có reset_demo.py tạo session mới, không xóa/ghi đè DB cũ; có unit và smoke seed thật |
| Hồ sơ phân công/đóng góp | Đã chuẩn bị biểu mẫu đầy đủ; chưa có thông tin thật để điền thay nhóm |
| Docker/browser | Đã xác định giới hạn môi trường; chưa thể ghi nhận chạy đạt |

# 10. Hướng dẫn cài đặt, demo và kiểm tra dữ liệu

## 10.1. Chạy cục bộ

```powershell
python -m pip install -r requirements.txt
python scripts/start_local.py
cd frontend_flutter
flutter pub get
flutter run -d chrome --web-port 8080
```

Dùng cùng Python để cài và chạy; máy rà soát dùng py -3.14. Launcher kiểm tra thư viện, cổng và health; dừng đúng tiến trình bằng python scripts/start_local.py --stop. API_HOST Flutter có scheme, không gồm cổng, ví dụ http://localhost. README có hướng dẫn Docker và file .env.example.

## 10.2. Tạo lại dữ liệu demo an toàn

```powershell
python scripts/reset_demo.py --target-dir .runtime/demo-sessions/demo-01
python scripts/reset_demo.py --target-dir .runtime/demo-sessions/demo-01 --serve auth
```

Tệp HUONG_DAN.txt sinh ra chứa năm lệnh cho auth, inventory, order, payment và gateway; mở năm terminal, mỗi terminal một service. Tạo session có tên mới cho lần tiếp theo. Công cụ từ chối thư mục đã tồn tại, không tự xóa DB, không reset PostgreSQL hoặc dừng tiến trình. Có thể dùng --base-port cho API test; Flutter hiện dùng các cổng mặc định nên chọn 8000 để demo UI.

## 10.3. Chạy kiểm thử và xem dữ liệu

```powershell
python -m pytest tests/test_backend_regressions.py tests/test_start_local.py tests/test_profile_api.py tests/test_recovery.py tests/test_api_contracts.py tests/test_reset_demo.py tests/test_postman_collection.py -q -p no:cacheprovider
python scripts/verify_system.py --output .runtime/verification-session-moi
```

verify_system.py tự tạo DB/cổng/tiến trình riêng, chạy16 ca HTTP và3tình huống transport, rồi dừng các tiến trình do nó tạo. Thư mục output phải mới và nằm trong dự án. Không khởi chạy lại vào output cũ. Chạy collection sau khi backend sẵn sàng; dùng environment trỏ đúng session.

Để nghiệm thu, lưu trước/sau GET /menu và /orders/{id}; API nội bộ tra reservation/giao dịch theo order_id. Có thể dùng SQL chỉ đọc trong từng database để so sánh menu_items, inventory_reservations, orders và transactions. Không thêm truy cập chéo database vào ứng dụng.

## 10.4. Thứ tự demo

- Đăng nhập khách/bếp; xem thực đơn và số suất ban đầu.
- Tạo NORMAL: đơn CONFIRMED, kho giảm 1, transaction SUCCESS.
- Tạo FAIL: CANCELLED và kho trở về lượng trước đúng thao tác đó.
- Tạo TIMEOUT: giữ kho, PAYMENT_UNKNOWN; kiểm tra lại tới khi CONFIRMED, không tạo đơn khác để thu lại.
- Gửi cùng key/payload hai lần: một đơn; đổi payload cùng key trả 409.
- Dùng đơn riêng cho Hủy: hủy hai lần vẫn chỉ hoàn kho một lần.
- Dùng đơn khác cho Bếp: PREPARING, khách không thể hủy, rồi COMPLETED.
- Thử sai vai trò/chủ đơn; chạy test tranh suất cuối và mất phản hồi trên session riêng.

# 11. Phần chưa thể tự hoàn tất thay nhóm

Thông tin cá nhân, MSSV, ai làm phần nào, commit/PR, biên bản và tự đánh giá là dữ liệu thực tế của nhóm, chưa được cung cấp trong thư mục. docs/team_contributions.md đã có các bảng cần thiết nhưng biểu mẫu không thay minh chứng. Không tự điền tên hay tỷ lệ đóng góp.

Docker/PostgreSQL và browser E2E cần môi trường cho phép chạy tương ứng; đã ghi rõ kết quả thử và nguyên nhân giới hạn. Chưa có worker phục hồi nền, hoàn tiền qua cổng thật, ESB hay broker; đề hiện tại không bắt buộc các thành phần này. Chính sách JWT sau đổi mật khẩu và giới hạn mô phỏng vẫn được công bố.

# 12. Tái tạo báo cáo và danh mục minh chứng

Nguồn báo cáo hiện tại là docs/bao_cao_du_an.md. Có thể tái tạo Word bằng scripts/build_docx_report.py và PDF bằng scripts/build_report.py. Word có heading/table/list/page field và ảnh thật; không có tuyên bố đã kiểm tra phân trang trong Microsoft Word. Báo cáo rà soát cũ được giữ riêng để truy vết các phát hiện trước sửa.

```powershell
python scripts/build_docx_report.py --source docs/bao_cao_du_an.md --output bao_cao.docx
python scripts/build_report.py --source docs/bao_cao_du_an.md --output docs/Bao_Cao_Do_An_SOA.pdf --overwrite
```

Minh chứng mới gồm JUnit hồi quy, kết quả HTTP/transport, snapshot, log service, OpenAPI chụp, collection-results, kết quả Flutter engine/analysis và kiểm tra Chrome. source-sha256.json ghi nhận nguồn ứng dụng/test lúc chốt. Các tệp trong docs/kiem_chung_2026-11-26 là lịch sử trước sửa, không được dùng thay kết quả phiên bản mới.


## 12.1. Ảnh Flutter native của chức năng phục hồi

Ảnh được xuất từ Flutter engine thật; không phải ảnh Chrome và không thay kiểm thử E2E trình duyệt. Các kiểm tra DOM/HTML của skill không xác minh nội dung canvas Flutter.

![PENDING và nút kiểm tra lại ở 1440 px](kiem_chung_hoan_thien_2026-11-26/recovery-pending-1440.png)

![INVENTORY_UNKNOWN trên 390 px, vùng thao tác đã cuộn tới nút](kiem_chung_hoan_thien_2026-11-26/recovery-inventory_unknown-390.png)

# Phụ lục A. Hợp đồng API chi tiết


Tài liệu mô tả giao diện REST/HTTP JSON. Đặc tả máy đọc đầy đủ theo từng dịch vụ nằm tại `/openapi.json`; giao diện tương tác tại `/docs`. Các schema đầu vào được tạo từ mô hình Pydantic của endpoint, schema đầu ra/lỗi/quyền/header được bổ sung trong `services/common/contracts.py`.

## 1. Phạm vi và địa chỉ

| Dịch vụ | Cổng local | Trách nhiệm và dữ liệu sở hữu |
| --- | --- | --- |
| Auth | 8000 | Tài khoản, mật khẩu băm, hồ sơ và cấp JWT trong `auth_db` |
| Menu & Inventory | 8001 | Món, đơn giá, suất ăn và bản giữ kho trong `inventory_db` |
| Order | 8002 | Đơn, dòng món, bước điều phối và key chống lặp trong `order_db` |
| Payment | 8003 | Giao dịch và kết quả đối soát trong `payment_db` |
| Mock Gateway | 8004 | Kết quả thanh toán/thông báo mô phỏng trong `gateway_db` |

Các đường dẫn dưới đây có tiền tố `/api/v1`, trừ các API Mock Gateway và `/health`. Mỗi service sở hữu dữ liệu riêng; service khác sử dụng chức năng qua API, không đọc DB chéo. Số tiền/đơn giá trong JSON là **số nguyên VNĐ**.

## 2. Header và kết quả lỗi chung

| Header | Điều kiện sử dụng |
| --- | --- |
| `Content-Type: application/json` | Request có JSON body |
| `Authorization: Bearer <JWT>` | API người dùng được bảo vệ; lấy token qua Auth.login |
| `X-Internal-Token: <token>` | API nội bộ Inventory/Payment/Gateway; giá trị theo `INTERNAL_TOKEN`, không thay bằng JWT |
| `X-Idempotency-Key` | Bắt buộc khi `POST /orders`, chuỗi dài 1–128. Gửi lại giữ nguyên key, khách và payload |
| `X-Mock-Mode` | Điều khiển demo `NORMAL`/`FAIL`/`TIMEOUT`, mặc định NORMAL; truyền theo quy trình khi thử lỗi |
| `X-Correlation-ID` | Tùy chọn; nếu thiếu, middleware sinh mã. Được trả qua header và truyền khi gọi service khác |

Security scheme trong Swagger là `BearerAuth` cho JWT và `InternalToken` cho header nội bộ. Vai trò yêu cầu được ghi trong mô tả thao tác và `x-required-role`.

Lỗi `HTTPException` thông thường:

```json
{"detail":"Thông báo nguyên nhân lỗi"}
```

Validation `422` dùng `detail` là danh sách lỗi với vị trí trường, thông báo và loại. `401` là thiếu/sai/hết hạn JWT; `403` là sai vai trò/chủ dữ liệu/token nội bộ; `404` là không có tài nguyên; `409` là xung đột nghiệp vụ/key/payload; `503` là dependency hoặc bước phục hồi chưa sẵn sàng. Không được xem mọi lỗi mạng là “hết hàng”.

**Ngoại lệ cần đọc đúng body:** Payment.charge trả `402` hoặc `504` với **giao dịch thanh toán**, không phải `ErrorDetail`. `201` từ Order.create chỉ có nghĩa đơn đã được tạo; cần đọc trường `status` để biết xác nhận, hủy hay chưa rõ kết quả.

## 3. Định nghĩa dữ liệu vào

| Kiểu | Trường và ràng buộc |
| --- | --- |
| Credentials | `username:string`, 3–60 ký tự; `password:string`, 3–200 |
| Registration | Credentials + `full_name:string`, 1–100. Vai trò tạo mới luôn CUSTOMER |
| ProfileUpdate | `full_name:string`, trim và dài 1–100; từ chối trường ngoài |
| PasswordUpdate | `current_password:string`, `new_password:string`, mỗi trường dài 3–200; từ chối trường ngoài; mới phải khác cũ |
| CreateOrder | `table_number:integer` từ 1 đến 100; `items:array` từ 1 đến 50 phần tử |
| Item request | `item_id:integer >0`, `quantity:integer` từ 1 đến 100 |
| Reservation | `order_id:string` dài 1–100 và `items` như CreateOrder |
| OrderRef | `order_id:string`; `reason:string` tùy chọn, mặc định rỗng |
| Stock | `available_quantity:integer` từ 0 đến 100000 |
| Status | `status:string`; service kiểm tra cặp chuyển trạng thái được phép |
| Payment Charge | `order_id:string`, `amount:integer >0` |
| Gateway Charge | `tx_id:string`, `amount:integer >0` |
| Notification | JSON object tự do; có thể có `order_id` |

## 4. Định nghĩa dữ liệu ra

| Kiểu | Các trường chính |
| --- | --- |
| PublicUser | `user_id:string`, `username:string`, `full_name:string`, `role:CUSTOMER/KITCHEN`; không trả password_hash |
| LoginResponse | `access_token:string`, `token_type:bearer`, `role`, `username`, `full_name`, `user:PublicUser` |
| JWTClaims | `user_id:string`, `role`, `exp:integer` Unix timestamp |
| MenuItemResult | `id:integer`, `name:string`, `price:integer`, `available_quantity:integer>=0`, `version:integer` |
| OrderLineResult | `item_id:integer`, `quantity:integer`, `item_name:string`, `unit_price:integer` |
| ReservationResult | `status:RESERVED/CONFIRMED/RELEASED`, `total_amount:integer`, `quantities:object<string,integer>`, `items:OrderLineResult[]`; `created_at` nếu đã lưu |
| OrderResult | `id`, `user_id`, `correlation_id`: string; `table_number`, `total_amount`: integer; `items:OrderLineResult[]`; `status:string`; `payment_tx_id:string/null`; có thể có `created_at`, `reason`, `requested_items`, `workflow_step` |
| PaymentTransactionResult | `tx_id:string`, `order_id:string`, `amount:integer`, `status:PENDING/SUCCESS/FAILED/UNKNOWN_TIMEOUT`; có thể có `gateway_ref_id`, `created_at`, `reason` |
| GatewayResult | `status:PENDING/SUCCESS/FAILED`; `amount:integer`, `ready_at:number`, `gateway_ref_id:string` khi đã có kết quả |
| NotificationResult | `status:DELIVERED`, `order_id` lấy từ JSON request (có thể null) |

Các schema kết quả cho phép trường bổ sung để giữ tương thích với dữ liệu được lưu trước đó. Các trường tùy chọn không có nghĩa API luôn trả `null`; có thể vắng mặt. `INVENTORY_UNKNOWN` chỉ trạng thái giữ kho chưa rõ, `PAYMENT_UNKNOWN` chỉ thanh toán chưa rõ, `COMPENSATION_PENDING` là hoàn kho bù trừ chưa xong.

## 5. Auth — cổng 8000

| Method / Path | Quyền | Đầu vào | Thành công | Lỗi và điều kiện |
| --- | --- | --- | --- | --- |
| POST `/auth/register` | Công khai | Registration | 201 `{username,role:CUSTOMER}` | 409 trùng tên; 422 dữ liệu sai |
| POST `/auth/login` | Công khai | Credentials | 200 LoginResponse | 401 thông tin không đúng; 422 |
| GET `/auth/me` | JWT | Không body | 200 PublicUser của chủ token | 401 token/tài khoản không hợp lệ |
| PATCH `/auth/me` | JWT | ProfileUpdate | 200 PublicUser mới | 401; 422 khi đổi field ngoài hoặc tên sai |
| POST `/auth/password` | JWT | PasswordUpdate | 200 `{status:UPDATED}` | 400 mật khẩu hiện tại sai/mới trùng cũ; 401; 422 |
| GET `/auth/verify` | JWT | Không body | 200 JWTClaims | 401. Đây không phải API bảo vệ bằng token nội bộ |

JWT được cấp có thời hạn 8 giờ. Đổi mật khẩu không tự thu hồi JWT đã cấp; các service vẫn xác minh đến hạn token. Đăng ký không cho tự cấp quyền bếp.

## 6. Menu & Inventory — cổng 8001

| Method / Path | Quyền | Đầu vào | Thành công | Lỗi và điều kiện |
| --- | --- | --- | --- | --- |
| GET `/menu` | Công khai | Không body | 200 MenuItemResult[] | Số lượng đọc từ DB của Inventory |
| PATCH `/menu/{item_id}/stock` | KITCHEN | Stock | 200 `{status:UPDATED}` | 401/403; 404 món không có; 422 |
| POST `/inventory/reserve` | Nội bộ | Reservation | 200 ReservationResult | 403; 409 thiếu món/không đủ suất/payload conflict; 422 |
| GET `/inventory/reservations/{order_id}` | Nội bộ | Mã đơn trong path | 200 ReservationResult | 403; 404 chưa có bản ghi; chỉ đọc |
| POST `/inventory/confirm` | Nội bộ | OrderRef | 200 ReservationResult | 403; 404 chưa giữ; 409 đã RELEASED; 422 |
| POST `/inventory/release` | Nội bộ | OrderRef | 200 ReservationResult | 403; 404 chưa giữ; 422; gửi lại RELEASED không tăng kho thêm |

Reserve dùng một transaction cho toàn bộ món và cập nhật có điều kiện phiên bản/số lượng. Cùng `order_id` và lượng món trả cùng bản giữ; payload khác trên cùng `order_id` bị409. Confirm chuyển RESERVED→CONFIRMED; release trả kho từ bản chưa RELEASED. API tra cứu bản giữ cho phép Order phục hồi khi phản hồi reserve bị mất mà không cần truy cập DB chéo.

## 7. Order — cổng 8002

| Method / Path | Quyền | Đầu vào | Thành công | Lỗi và điều kiện |
| --- | --- | --- | --- | --- |
| POST `/orders` | CUSTOMER + key | CreateOrder; header key/mode | 201 OrderResult; gửi lại 200 | 400 thiếu/key dài; 401/403; 409 key/payload/đang xử lý/kho; 422. Lỗi dependency trả đơn chưa rõ kết quả trong body |
| GET `/orders` | JWT | Không body | 200 OrderResult[] | 401. CUSTOMER chỉ xem đơn của mình; KITCHEN xem đơn bếp |
| GET `/orders/{oid}` | JWT | Mã đơn | 200 OrderResult | 401; 403 khác chủ đơn; 404 |
| PATCH `/orders/{oid}/status` | KITCHEN | Status | 200 OrderResult | 400 chuyển sai trạng thái; 401/403; 404; 422 |
| POST `/orders/{oid}/cancel` | CUSTOMER/chủ đơn | Không body | 200 OrderResult | 400 không thể hủy; 401/403; 404; 503 hoàn kho chưa xong; 504 timeout khi yêu cầu hoàn kho |
| POST `/orders/{oid}/reconcile` | CUSTOMER/chủ đơn | Không body; mode nếu tiếp tục demo | 200 OrderResult mới hoặc chưa đổi | 401/403; 404; Kết quả chưa rõ tiếp tục trả 200 với trạng thái và reason; chưa tự kết luận thất bại |

Quy trình thành công: giữ kho→thanh toán→xác nhận kho→CONFIRMED. Thanh toán FAILED→release→CANCELLED. Lỗi không rõ kết quả được lưu để tra cứu, không tự kết luận thất bại chỉ vì chậm phản hồi.

Hủy: CONFIRMED→CANCELLING→CANCELLED; gửi lại có thể tiếp tục CANCELLING, CANCELLED trả hiện trạng. Bếp chỉ chuyển CONFIRMED→PREPARING→COMPLETED. Không hủy khi đã PREPARING/COMPLETED. Bản demo hoàn kho, chưa hoàn tiền qua cổng thật.

Chống lặp: key được phân vùng theo người dùng và kiểm tra hash payload. Gửi lại cùng key/payload không tạo đơn/khoản thu thứ hai; không dùng key mới để “thử lại” khi kết quả cũ còn chưa rõ. Tham khảo hướng dẫn đối soát và dữ liệu nghiệp vụ trước/sau khi xử lý.

## 8. Payment — cổng 8003

| Method / Path | Quyền | Đầu vào | Kết quả | Điều kiện |
| --- | --- | --- | --- | --- |
| POST `/payments/charge` | Nội bộ | Payment Charge; mode | 200 SUCCESS; 402 FAILED; 504 UNKNOWN_TIMEOUT/PENDING, body đều PaymentTransactionResult | 403; 409 cùng order_id khác amount; 422. Mỗi order_id chỉ có một giao dịch |
| GET `/payments/transactions/{tx_id}/verify` | Nội bộ | Mã giao dịch | 200 PaymentTransactionResult | 403; 404 không có; lỗi gateway giữ trạng thái chưa rõ |
| GET `/payments/orders/{order_id}/verify` | Nội bộ | Mã đơn | 200 PaymentTransactionResult | 403; 404 Payment chưa ghi giao dịch cho đơn tại thời điểm đọc |

Charge gọi Gateway với timeout 3 giây. Verify chỉ đối soát giao dịch hiện có, không tự gọi charge. Tra cứu theo `order_id` xử lý trường hợp Order chưa nhận được `tx_id`; không được dùng 404 từ một hệ thống khác làm bằng chứng thanh toán đã thất bại nếu chưa kiểm tra quy trình đang chạy.

## 9. Mock Gateway — cổng 8004

Các path phần này **không có tiền tố `/api/v1`**.

| Method / Path | Quyền | Đầu vào | Kết quả | Điều kiện |
| --- | --- | --- | --- | --- |
| POST `/charge` | Nội bộ | Gateway Charge + mode | 200 GatewayResult;402 ErrorDetail | 403; 422. NORMAL≈0,2 giây;FAIL từ chối;TIMEOUT đợi 6 giây, kết quả tra được≈giây 4 |
| GET `/transactions/{tx_id}` | Nội bộ | Mã giao dịch | 200 GatewayResult | 403. Chưa có/chưa sẵn sàng trả PENDING |
| POST `/notifications` | Nội bộ | JSON object | 200 NotificationResult | 403; 422 nếu body không phải object hợp lệ. Chỉ mô phỏng phản hồi |

## 10. Health và mẫu request

Mỗi service có `GET /health` công khai, trả200 `{"status":"ok"}` và `X-Correlation-ID`. Đây là kiểm tra tiến trình, không khẳng định dependency hoặc toàn bộ DB đang sẵn sàng.

Ví dụ tạo đơn:

```http
POST http://localhost:8002/api/v1/orders
Authorization: Bearer <JWT khách>
X-Idempotency-Key: demo-order-001
X-Mock-Mode: NORMAL
X-Correlation-ID: demo-trace-001
Content-Type: application/json

{"table_number":1,"items":[{"item_id":1,"quantity":1}]}
```

Khi gửi lại, giữ nguyên key và payload. Đơn khác dùng key khác. Thử kịch bản Hủy và Bếp trên hai đơn khác nhau, không chuyển một đơn đã CANCELLED sang PREPARING.

## 11. Đồng bộ và kiểm tra hợp đồng

`install_contract(app, service_name)` được gọi sau khi đăng ký các route. Nó bổ sung metadata OpenAPI, không thay đổi xác thực, response serialization hoặc tác động dữ liệu. Endpoint lạ chưa có hợp đồng làm kiểm tra thất bại để tránh công bố thiếu. Kiểm thử trong `tests/test_api_contracts.py` kiểm tra schema, quyền, response, tham chiếu và header trên app thật với SQLite riêng:

```powershell
py -3.14 -m pytest tests/test_api_contracts.py -q -p no:cacheprovider
```

Việc công bố schema không thay thế kiểm thử nghiệp vụ. Các API vẫn phải kiểm tra quyền và điều kiện tại runtime. Nếu thêm trạng thái/field/endpoint, cập nhật hợp đồng và chạy lại kiểm thử.

# Phụ lục B. Hồ sơ nhóm — biểu mẫu chờ thông tin thực tế


Ngày 26/11/2026: **chưa được cung cấp thông tin thành viên/đóng góp thực tế**.
Tệp này hoàn thiện biểu mẫu và cách thu thập minh chứng, không xác nhận nhóm đã
hoàn tất sản phẩm số 5. Nhóm phải điền đúng trước khi nộp. Không suy ra tác giả
từ tên máy, đường dẫn người dùng hoặc người chạy công cụ.

## Thông tin nhóm

| Trường | Giá trị thực tế |
|---|---|
| Tên nhóm / Lớp / Giảng viên | Chưa cung cấp |
| Thành viên / MSSV | Chưa cung cấp |
| Kho mã nguồn / Nhánh nộp | Chưa cung cấp; bản thư mục không có lịch sử Git |
| Ngày chốt bản nộp | Nhóm điền khi chốt |

## Phân công và hoàn thành

Thêm/bớt dòng theo số người thực tế; dòng mẫu không xác nhận số thành viên hoặc
phân công đã xảy ra.

| Thành viên / MSSV | Công việc được giao | Phần hoàn thành | Minh chứng cụ thể | Người review | Ngày |
|---|---|---|---|---|---|
| Chưa cung cấp | Nhóm điền | Nhóm điền | Commit/PR/tệp/biên bản | Nhóm điền | Nhóm điền |

Nhóm phần việc để đối chiếu, không tự gán người: Auth/phân quyền; Inventory và
đồng thời; Order/điều phối/phục hồi; Payment/đối soát; Flutter; test; API/Postman;
báo cáo/triển khai demo.

## Minh chứng đóng góp

| Mã | Thành viên | Phần việc | Tệp/link/commit cụ thể | Nội dung chứng minh | Xác nhận |
|---|---|---|---|---|---|
| MC-01 (mẫu) | Chưa cung cấp | Nhóm điền | Không dùng link chung chung | Thay đổi và kết quả | Chưa xác nhận |

Liên kết được người, việc và thời điểm bằng commit/PR có diff, biên bản phân
công, review, kết quả test gắn phiên bản hoặc bản ghi demo có xác nhận. Test hệ
thống không tự chứng minh ai viết mã. Nếu dùng chung máy/không có Git, dùng
biên bản, nhật ký và diff thực tế; không tạo lịch sử commit giả.

## Tự đánh giá

| Thành viên | Mục tiêu và phần thực hiện | Kết quả / Hạn chế | Hỗ trợ người khác | Tự đánh giá theo thang lớp |
|---|---|---|---|---|
| Chưa cung cấp | Nhóm điền | Sự việc cụ thể | Nhóm điền | Chưa cung cấp |

## Kiểm tra trước khi nộp

- Tên/MSSV đúng; phân công, kết quả và bằng chứng khớp nhau.
- Minh chứng mở được trong gói nộp hoặc hệ thống giảng viên truy cập được.
- Nhóm xác nhận bảng và tự đánh giá, không tự gán phần trăm/điểm chưa thống nhất.
- Chỉ xóa nhãn “Chưa cung cấp” sau khi đã điền/kiểm chứng dữ liệu thực tế.
