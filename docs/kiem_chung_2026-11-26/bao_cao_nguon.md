BÁO CÁO DỰ ÁN VÀ ĐỐI CHIẾU YÊU CẦU

BẾP NHÀ

Hệ thống đặt món và xử lý đơn tại nhà hàng
Kiến trúc hướng dịch vụ SOA · FastAPI · Flutter

Ngày rà soát: 26/11/2026
Nguồn: mã nguồn trong thư mục dự án và bộ yêu cầu do người dùng cung cấp.

Tài liệu mô tả trạng thái thực tế, kết quả kiểm chứng mới và phần còn thiếu. Các đề xuất trong báo cáo chưa đồng nghĩa với việc mã nguồn đã được sửa.



| Thông tin nhóm | Trạng thái |
| --- | --- |
| Tên nhóm / Lớp / Giảng viên | Chưa được cung cấp — nhóm bổ sung trước khi nộp |
| Danh sách thành viên / MSSV | Chưa được cung cấp |
| Phân công / Minh chứng đóng góp / Tự đánh giá | Chưa tìm thấy trong bộ tài liệu đã rà soát |

Kết quả kiểm thử mới: 42 ca hồi quy đạt; 16 ca tích hợp HTTP đạt. Ba phép kiểm tra lỗi có kiểm soát phát hiện khoảng trống ở phục hồi và phân loại lỗi.

# 1. Kết luận rà soát và phạm vi đánh giá

Dự án có đúng ba dịch vụ nghiệp vụ độc lập: Menu & Inventory, Order và Payment. Auth là dịch vụ bổ trợ; Mock Gateway là hệ thống bên ngoài giả lập. Vì vậy dự án đạt mức tối thiểu ba dịch vụ nghiệp vụ mà không cần tính Auth hoặc Mock Gateway.

Quy trình tạo đơn phối hợp cả ba dịch vụ nghiệp vụ. Inventory được dùng lại khi tạo đơn, hủy đơn và bù trừ lỗi thanh toán. Hệ thống đã triển khai cả bốn nhóm tình huống nâng cao: cạnh tranh suất cuối, yêu cầu lặp, lỗi giữa quy trình và hủy theo trạng thái.

Chưa đủ cơ sở xác nhận toàn bộ sản phẩm nộp đã hoàn tất: hồ sơ nhóm chưa có; hợp đồng công bố và bộ Postman chưa đầy đủ; còn đường lỗi không thể đối soát khi thiếu mã giao dịch. Báo cáo này bổ sung mô tả và bảng kết quả kiểm thử, đồng thời giữ nguyên các phát hiện chưa sửa.



| Nhãn đánh giá | Ý nghĩa |
| --- | --- |
| Đã kiểm chứng | Đã thực thi trong lượt rà soát này; phạm vi và bằng chứng được ghi kèm. |
| Đã có | Có trong mã nguồn hoặc tài liệu; không đồng nghĩa mọi tình huống đã chạy đạt. |
| Chưa đầy đủ | Đã có một phần nhưng còn thiếu chi tiết hoặc có lỗi được chỉ rõ. |
| Chưa kiểm chứng | Chưa thực thi trên nền tảng được nêu; không kết luận chưa triển khai. |
| Chưa cung cấp | Chưa tìm thấy thông tin thực tế trong phạm vi tệp đã đọc. |

Phạm vi: services/, frontend_flutter/lib và test/, tests/, scripts/, README.md, docker-compose.yml, hợp đồng API, kế hoạch đồ án và docs/. Không suy diễn chức năng từ các thư mục skill. Không có lịch sử Git trong bản thư mục hiện tại để xác minh đóng góp cá nhân.

# 2. Đối chiếu yêu cầu và tiêu chí trong ảnh



| Tiêu chí | Đánh giá | Minh chứng / Việc còn lại |
| --- | --- | --- |
| Hợp đồng dịch vụ | Chưa đầy đủ | Có REST, Swagger, hợp đồng Markdown. Thiếu nhiều endpoint, schema đầu ra/lỗi và header bảo vệ trong OpenAPI. Báo cáo bổ sung bảng API ở mục 5; code OpenAPI vẫn cần sửa. |
| Phối hợp và tái sử dụng | Đã kiểm chứng luồng chính | Tạo đơn: Order → Inventory → Payment; Inventory dùng lại khi hủy và bù trừ. Có sơ đồ tương tác và ca tích hợp. |
| Quy tắc nghiệp vụ | Đã kiểm chứng các ca hiện có | Validation ở API; kho không âm; hủy trước chế biến; chuyển CONFIRMED → PREPARING → COMPLETED; kiểm tra chủ đơn. |
| Xác thực và phân quyền | Đã kiểm chứng | CUSTOMER/KITCHEN, JWT, chặn API nội bộ bằng token; ca 401/403, ownership và cập nhật hồ sơ. |
| Gọi dịch vụ và xử lý lỗi | Chưa đầy đủ | Có timeout, idempotency, bù trừ, đối soát theo tx_id. Còn kẹt UNKNOWN/null và gán lỗi Inventory 503 thành hết hàng; xem mục 8. |
| Trạng thái và nhật ký | Đã có; kiểm chứng một phần | Lưu DB riêng, trạng thái đơn/giao dịch/giữ kho, Correlation-ID trên log và header. Ca correlation chỉ assert header; log mới được lưu kèm. |
| Kiểm thử | Đạt số lượng; đã bổ sung bảng minh chứng | 16 ca tích hợp thực thi đạt, 42 ca hồi quy đạt. Mục 7 có đầu vào, mong đợi, thực tế; phát hiện bổ sung vẫn cần xử lý. |
| Khả năng chạy lại | Đã có; còn giới hạn kiểm chứng | Có launcher, seed, tài khoản mẫu, Compose, hướng dẫn. Chưa chạy Docker/PostgreSQL hoặc browser E2E trong lượt này. |

## 2.1. Đối chiếu sản phẩm phải nộp



| Sản phẩm | Hiện trạng |
| --- | --- |
| 1. Mã nguồn + giao diện + cấu hình mẫu | Đã có FastAPI, Flutter, requirements, Dockerfile, Compose. Compose đã có cấu hình mẫu; .env.example là bổ sung hữu ích, không phải điều kiện duy nhất. |
| 2. Báo cáo đầy đủ | Đã có PDF cũ nhưng nội dung chủ yếu ghép README và log. bao_cao.docx này bổ sung kiến trúc, dữ liệu, API, sơ đồ, lỗi và test; hồ sơ nhóm chưa thể điền thay. |
| 3. Dữ liệu ban đầu + tài khoản + request API + test | Có seed trong service, hai tài khoản, 12 request Postman và pytest. Collection cần tách luồng; minh chứng mới được lưu trong docs/kiem_chung_2026-11-26/. |
| 4. Hướng dẫn cài đặt, demo, tái hiện | README đã có; mục 9 bổ sung thứ tự demo và lưu ý khi kiểm tra dữ liệu. Chưa có reset dữ liệu thử nhất quán cho toàn bộ bộ test cũ. |
| 5. Phân công, đóng góp, tự đánh giá | Chưa cung cấp. Mục 10 là biểu mẫu chờ thông tin thực tế; không phải minh chứng đã hoàn thành. |

# 3. Kiến trúc, trách nhiệm và phạm vi dữ liệu

Cách mô tả phù hợp là kiến trúc hướng dịch vụ SOA, hiện thực bằng các service REST tách biệt, mang nhiều đặc điểm Microservices. SOA và Microservices không loại trừ nhau. Số service, việc dùng Docker hoặc có điều phối trung tâm không phải căn cứ duy nhất để phân biệt hai khái niệm.



| Dịch vụ / Cổng | Trách nhiệm | Dữ liệu sở hữu |
| --- | --- | --- |
| Auth · 8000<br>Bổ trợ | Đăng ký, đăng nhập, cấp JWT, hồ sơ cá nhân, đổi mật khẩu. | auth_db: users, records chứa snapshot tài khoản. |
| Menu & Inventory · 8001<br>Nghiệp vụ | Thực đơn, giá, suất còn lại; reserve, confirm, release; cập nhật kho bởi bếp. | inventory_db: menu_items, inventory_reservations, records giữ kho theo order_id. |
| Order · 8002<br>Nghiệp vụ / Điều phối | Tạo/xem/hủy đơn, idempotency, điều phối kho–thanh toán, trạng thái bếp và đối soát. | order_db: orders, order_items, idempotency_keys, records. |
| Payment · 8003<br>Nghiệp vụ | Giao dịch thanh toán, gọi gateway, lưu kết quả và tra cứu giao dịch. | payment_db: transactions, records tra theo order_id. |
| Mock Gateway · 8004<br>Mô phỏng | NORMAL/FAIL/TIMEOUT; tra cứu kết quả và phản hồi thông báo. | gateway_db: records theo tx_id, có status, amount, ready_at, gateway_ref_id. |

Tất cả backend chạy bằng Uvicorn trên tiến trình/cổng riêng. Flutter là client (web 8080). Docker dùng một instance PostgreSQL với năm database riêng; bản cục bộ mặc định dùng .runtime/auth.db, inventory.db, order.db, payment.db, gateway.db. Các service chia sẻ thư viện services/common nhưng không truy cập trực tiếp database của nhau.

Hình 1. Kiến trúc và các lời gọi chính theo mã nguồn hiện tại.

![Hình 1. Kiến trúc và các lời gọi chính theo mã nguồn hiện tại.](kien_truc.png)

Nguồn: docker-compose.yml; services/common/runtime.py:15–24; main.py của từng service. Mock Gateway không đóng vai trò cổng API truy cập tập trung; client gọi trực tiếp các backend tương ứng.

## 3.1. Dữ liệu nghiệp vụ và dữ liệu ban đầu



| Nhóm dữ liệu | Các trường chính và kiểu dữ liệu |
| --- | --- |
| users | Cột DB id, username, password_hash, full_name, role đều là chuỗi; password_hash là chuỗi băm có salt, role là CUSTOMER/KITCHEN. user_id thuộc snapshot records và dữ liệu API/JWT, không phải cột riêng của bảng users. |
| menu_items | id: số nguyên; name: chuỗi; price, available_quantity, version: số nguyên. Ràng buộc DB available_quantity ≥ 0. |
| orders / order_items | id, user_id, status, payment_tx_id, correlation_id, created_at: chuỗi (payment_tx_id có thể null); table_number, total_amount: số nguyên. Mỗi dòng món có item_id, item_name, quantity, unit_price. |
| inventory_reservations | order_id: chuỗi; item_id, quantity: số nguyên; status: RESERVED/CONFIRMED/RELEASED; created_at: chuỗi thời gian. |
| idempotency_keys | key: chuỗi duy nhất; request_hash: SHA-256; response_status: số nguyên hoặc null; response_body: JSON; created_at: thời gian. |
| transactions | id tương ứng tx_id: chuỗi; order_id: chuỗi duy nhất; amount: số nguyên; status: PENDING/SUCCESS/FAILED/UNKNOWN_TIMEOUT; gateway_ref_id có thể null; created_at: thời gian. |
| records | id: khóa chuỗi; data: JSON dưới dạng TEXT. Snapshot/khóa được cập nhật cùng transaction với bảng nghiệp vụ, không phải kho dữ liệu dùng chung giữa service. |



| Dữ liệu mẫu | Giá trị |
| --- | --- |
| Tài khoản khách | customer1 / 123 · CUSTOMER |
| Tài khoản bếp | kitchen1 / 123 · KITCHEN |
| Thực đơn | 1 Phở bò 75.000đ; 2 Cơm tấm 60.000đ; 3 Burger bò 69.000đ; 4 Khoai tây chiên 29.000đ; 5 Trà đào 35.000đ; 6 Kem vani 25.000đ. |
| Khởi tạo | Mỗi món có 30 suất, version=1 khi database trống. Seed chỉ thêm dữ liệu chưa có; không reset tồn kho đã thay đổi. tests/seed_data.py chủ yếu đọc kiểm tra menu. |

Nguồn cấu trúc bảng: services/common/models.py; menu_items và seed trong services/inventory_service/app/main.py:7–13; tài khoản mẫu trong services/auth_service/app/main.py:9–11.

# 4. Quy trình và quy tắc nghiệp vụ

## 4.1. Tạo đơn, thanh toán và bù trừ

Khách gửi bàn và danh sách món cùng X-Idempotency-Key. Order giữ khóa theo cặp khách–key và băm payload, tạo đơn PENDING, gọi Inventory.reserve để giữ suất và lấy giá từ kho. Sau đó Order gọi Payment. Payment chỉ tạo một giao dịch cho mỗi order_id và gọi Mock Gateway với timeout 3 giây.

Thanh toán SUCCESS dẫn tới Inventory.confirm rồi CONFIRMED. Thanh toán FAILED dẫn tới Inventory.release rồi CANCELLED; nếu trả kho không thành công, có trạng thái COMPENSATION_PENDING ở nhánh phản hồi lỗi. Nếu kết quả thanh toán chưa rõ, giữ kho và chuyển PAYMENT_UNKNOWN. Khi đã có tx_id, khách đối soát để truy vấn Payment và Gateway rồi xác nhận hoặc hoàn kho.

Hình 2. Tạo đơn, nhánh bù trừ và đối soát theo tx_id.

![Hình 2. Tạo đơn, nhánh bù trừ và đối soát theo tx_id.](luong_tao_don.png)

## 4.2. Hủy đơn và quy trình bếp

Khách chỉ thao tác trên đơn của mình. Hủy hợp lệ khi CONFIRMED hoặc tiếp tục lần hủy đang CANCELLING; Order chuyển CANCELLING, yêu cầu Inventory.release rồi CANCELLED. Gửi lại hủy đơn đã CANCELLED trả lại trạng thái hiện có. Inventory.release không hoàn kho hai lần.

Quy trình bếp: CONFIRMED → PREPARING → COMPLETED. Khi PREPARING, khách không còn được hủy. Bếp có quyền xem các đơn và điều chỉnh suất ăn, khách không có các quyền này. Chính sách hiện tại chỉ hoàn suất khi hủy; chưa hoàn tiền qua gateway, và giới hạn này đã hiện trong giao diện. Nếu đề tài/giảng viên yêu cầu hoàn tiền thì cần bổ sung, không tự suy diễn là yêu cầu mặc định.

## 4.3. Bốn vấn đề nâng cao đã triển khai



| Vấn đề | Cách xử lý hiện tại | Giới hạn |
| --- | --- | --- |
| Yêu cầu đồng thời | UPDATE theo version và số lượng đủ; nhiều món cùng transaction; ca 10 người tranh một suất. | Đã kiểm chứng SQLite; chưa xác nhận trên PostgreSQL. |
| Yêu cầu lặp | Khóa DB duy nhất + hash payload; cùng key trả kết quả cũ; payload khác cùng key trả 409; reserve/release/charge có chặn lặp. | Lưu key đang xử lý không tự hết hạn; kết quả cũ không phải luôn là trạng thái đơn mới nhất. |
| Lỗi giữa quy trình | Thanh toán thất bại hoàn kho; kết quả chưa rõ giữ kho và cho đối soát. | Mất phản hồi trước khi nhận tx_id có thể kẹt; lỗi 5xx của kho bị phân loại sai. |
| Hủy theo trạng thái | Chỉ hủy trước chế biến; khóa trạng thái đơn và trả kho chống lặp. | Chưa có hoàn tiền thật; cần giữ nhất quán quy tắc đã công bố. |

# 5. Hợp đồng API đối chiếu từ mã nguồn

Các bảng sau bổ sung thông tin cho báo cáo, không thay thế việc sửa OpenAPI trong code. Đường dẫn bắt đầu bằng /api/v1 trừ Mock Gateway. Mọi backend có GET /health → 200 {status: ok}. Swagger tại /docs, đặc tả JSON tại /openapi.json. Bản OpenAPI được chụp trong lượt này có version 3.1.0.

## 5.1. Quy ước chung



| Thành phần | Quy ước thực tế |
| --- | --- |
| Body | JSON, Content-Type: application/json. Số tiền là số nguyên theo dữ liệu giá VNĐ hiện có. |
| JWT | Authorization: Bearer <token>. CUSTOMER hoặc KITCHEN theo endpoint; token đăng nhập có thời hạn 8 giờ. |
| Gọi nội bộ | X-Internal-Token đúng cấu hình. Không có/không đúng: 403. /auth/verify dùng JWT người dùng, không phải token nội bộ như tài liệu cũ ghi. |
| Chống lặp | X-Idempotency-Key bắt buộc khi tạo đơn, dài 1–128 ký tự. Gửi lại giữ nguyên key và payload; đổi payload cùng key trả 409. |
| Mô phỏng | X-Mock-Mode: NORMAL/FAIL/TIMEOUT được truyền từ Order sang Payment và Gateway. Đây là điều khiển demo; giá trị không được kiểm tra enum chặt ở backend. |
| Theo dõi | X-Correlation-ID được tạo khi thiếu, trả trong header và truyền qua lời gọi nội bộ. Không đồng nhất với idempotency key. |
| Lỗi | HTTPException thường trả {detail: chuỗi}; validation trả 422 với detail là danh sách lỗi. 201 tạo đơn có thể chứa CANCELLED hoặc PAYMENT_UNKNOWN; cần đọc status nghiệp vụ. |

## 5.2. Kiểu dữ liệu đầu vào



| Payload | Trường và ràng buộc |
| --- | --- |
| Credentials / Registration | username: string 3–60; password: string 3–200; đăng ký thêm full_name: string 1–100. Role đăng ký luôn CUSTOMER. |
| ProfileUpdate / PasswordUpdate | full_name: string trim, 1–100, không cho field ngoài. current_password/new_password: string 3–200; mật khẩu mới khác cũ, phải xác thực mật khẩu hiện tại. |
| CreateOrder | table_number: integer 1–100; items: array 1–50; mỗi phần tử item_id: integer >0, quantity: integer 1–100. |
| Reservation / OrderRef | reserve có order_id: string 1–100 và items như trên. confirm/release có order_id: string; reason: string, mặc định rỗng. |
| Stock / Status | available_quantity: integer 0–100000. status: string, được kiểm tra cặp chuyển trạng thái tại service (không khai enum Pydantic). |
| Payment charge / Gateway charge | Payment: order_id:string, amount:integer >0. Gateway: tx_id:string, amount:integer >0. Notifications nhận JSON object, dùng order_id nếu có. |

## 5.3. Cấu trúc kết quả chính



| Kết quả | Các trường chính |
| --- | --- |
| Login / PublicUser | Login: access_token, token_type, role, username, full_name và user. user: user_id, username, full_name, role; không trả password_hash. |
| MenuItem | id:int, name:string, price:int, available_quantity:int, version:int. GET menu trả array. |
| Order | id:string, user_id:string, table_number:int, items:array, total_amount:int, status:string, payment_tx_id:string/null, correlation_id:string, created_at:string; reason tùy nhánh. item có item_id, item_name, quantity, unit_price. |
| Reservation | status:string, total_amount:int, quantities:object với khóa item_id dạng chuỗi và giá trị số nguyên, items:array; created_at khi đã ghi snapshot. |
| Payment transaction | tx_id:string, order_id:string, amount:int, status:string, gateway_ref_id tùy kết quả, created_at:string. |
| Gateway result / Notification | Giao dịch: status, amount, ready_at, gateway_ref_id; khi chưa sẵn sàng tra cứu trả {status:PENDING}. Thông báo trả status=DELIVERED và order_id (có thể null). |

## Auth :8000



| Thao tác / Quyền | Đầu vào | Kết quả | Lỗi / Điều kiện |
| --- | --- | --- | --- |
| POST /auth/register<br>Công khai | Registration | 201: username, role=CUSTOMER | 409 trùng tên; 422 dữ liệu sai. |
| POST /auth/login<br>Công khai | Credentials | 200: token và thông tin công khai | 401 sai thông tin; 422 dữ liệu sai. |
| GET /auth/me<br>JWT | Không body | 200: PublicUser hiện tại | 401 token sai/hết hạn/tài khoản không có. |
| PATCH /auth/me<br>JWT | ProfileUpdate | 200: PublicUser đã cập nhật | 401; 422 tên không hợp lệ hoặc sửa field ngoài. |
| POST /auth/password<br>JWT | PasswordUpdate | 200: status=UPDATED | 400 mật khẩu cũ sai hoặc mới trùng; 401; 422. |
| GET /auth/verify<br>JWT | Không body | 200: claims JWT | 401 token không hợp lệ. Không dùng X-Internal-Token. |

## Menu & Inventory :8001



| Thao tác / Quyền | Đầu vào | Kết quả | Lỗi / Điều kiện |
| --- | --- | --- | --- |
| GET /menu<br>Công khai | Không body | 200: array MenuItem | Đọc menu từ DB của Inventory. |
| PATCH /menu/{item_id}/stock<br>KITCHEN | Stock | 200: status=UPDATED | 401/403; 404 không có món; 422 số lượng sai. |
| POST /inventory/reserve<br>Nội bộ | Reservation | 200: Reservation RESERVED hoặc replay | 403; 409 thiếu món/không đủ suất/payload conflict; 422. |
| POST /inventory/confirm<br>Nội bộ | OrderRef | 200: Reservation CONFIRMED hoặc replay | 403; 404 chưa giữ; 409 đã RELEASED; 422. |
| POST /inventory/release<br>Nội bộ | OrderRef | 200: Reservation RELEASED hoặc replay | 403; 404 chưa giữ; 422. Hoàn kho một lần. |

## Order :8002



| Thao tác / Quyền | Đầu vào | Kết quả | Lỗi / Điều kiện |
| --- | --- | --- | --- |
| POST /orders<br>CUSTOMER + key | CreateOrder | 201: Order; replay 200 (hoặc mã lỗi đã lưu) | 400 key thiếu/quá dài; 401/403; 409 key/payload/đang xử lý/kho; 422; 503 dependency. Xem giới hạn lỗi mục 8. |
| GET /orders<br>JWT | Không body | 200: array Order | 401; CUSTOMER chỉ xem đơn mình, KITCHEN xem các đơn. |
| GET /orders/{oid}<br>JWT | Không body | 200: Order | 401; 403 sai chủ đơn; 404 không có đơn. |
| PATCH /orders/{oid}/status<br>KITCHEN | Status | 200: Order mới | 400 chuyển sai trạng thái; 401/403; 404; 422. |
| POST /orders/{oid}/cancel<br>CUSTOMER/chủ đơn | Không body | 200: Order CANCELLED hoặc replay | 400 không thể hủy; 401/403; 404; 503 hoàn kho chưa xong. Cho tiếp tục CANCELLING. |
| POST /orders/{oid}/reconcile<br>CUSTOMER/chủ đơn | Không body | 200: Order mới hoặc chưa đổi | 401/403; 404; 503 khi dependency chưa đáp ứng. Hiện cần payment_tx_id để tra cứu. |

## Payment :8003



| Thao tác / Quyền | Đầu vào | Kết quả | Lỗi / Điều kiện |
| --- | --- | --- | --- |
| POST /payments/charge<br>Nội bộ | order_id, amount | 200: transaction SUCCESS | 402 FAILED; 504 UNKNOWN_TIMEOUT/PENDING replay; 403; 409 amount khác; 422. |
| GET /payments/transactions/{tx_id}/verify<br>Nội bộ | Không body | 200: transaction hiện tại | 403; 404 tx không có; kết nối gateway lỗi thì giữ trạng thái đã biết. |

## Mock Gateway :8004 (không có /api/v1)



| Thao tác / Quyền | Đầu vào | Kết quả | Lỗi / Điều kiện |
| --- | --- | --- | --- |
| POST /charge<br>Nội bộ | tx_id, amount | 200: SUCCESS | 402 nếu FAIL; 403; 422. TIMEOUT chờ 6 giây, có thể tra kết quả sau khoảng 4 giây. |
| GET /transactions/{tx_id}<br>Nội bộ | Không body | 200: kết quả hoặc PENDING | 403. Không có/chưa sẵn sàng đều trả PENDING. |
| POST /notifications<br>Nội bộ | JSON object | 200: DELIVERED, order_id | 403; lỗi validation nếu body không hợp lệ. Chỉ mô phỏng phản hồi. |

Ví dụ tạo đơn hợp lệ (mẫu request, không phải một kết quả test bổ sung):

```text
POST http://localhost:8002/api/v1/orders
Authorization: Bearer <token khách>
X-Idempotency-Key: demo-order-001
X-Mock-Mode: NORMAL
X-Correlation-ID: demo-trace-001
Content-Type: application/json

{"table_number":1,"items":[{"item_id":1,"quantity":1}]}
```

# 6. Xử lý lỗi, trạng thái và nhật ký

Order gọi dependency bằng httpx với timeout 10 giây; Payment gọi gateway với timeout 3 giây; Flutter chờ tối đa 20 giây. Order gộp httpx.RequestError thành HTTPException 503. Payment hiện gộp lỗi request và nhiều phản hồi gateway chưa xác định vào UNKNOWN_TIMEOUT; cách đặt tên trạng thái chưa thể hiện rõ nguyên nhân.

Không có tự động thu lại tiền sau timeout. Order có vòng chờ tối đa 150 lần × 0,1 giây để chờ kết quả của yêu cầu trùng đang xử lý; đây là chờ kết quả cùng key, không phải 150 lần gọi charge. Người dùng có thể kiểm tra lại bằng đối soát khi tx_id đã được lưu.

Log middleware ghi tên dịch vụ, correlation, method, path, status và trả X-Correlation-ID. Trong lượt rà soát có log của cả năm tiến trình riêng. Ca test_correlation assert header trả lại đúng test-trace; không tự nó chứng minh một trace đầy đủ từ Flutter qua mọi service. Cần chọn cùng correlation trong log khi trình diễn.

Giới hạn: tiến trình chết giữa các bước có thể để key đang xử lý hoặc giao dịch PENDING. Chưa có worker phục hồi tự động. Đề bài không bắt buộc worker, ESB, message broker hoặc API Gateway; cần cơ chế tra cứu/phục hồi có kiểm soát phù hợp nếu muốn xử lý các tình huống này.

# 7. Kết quả kiểm thử và minh chứng

## 7.1. Môi trường và cách thực thi

Ngày chạy 26/11/2026, Windows, Python 3.14. Nhóm hồi quy dùng TestClient/SQLite riêng và các mô phỏng trong test. Nhóm tích hợp chạy năm tiến trình Uvicorn thật trên loopback và cổng riêng, mỗi service có SQLite riêng; ánh xạ hàm URL trong pytest vào các cổng này, không sửa mã test hay endpoint ứng dụng.

Các phép kiểm tra chẩn đoán ở mục 8 dùng TestClient và giả lập dependency tại Order.call để kiểm soát đường lỗi. Đây là kiểm tra nhánh xử lý của Order; không mô phỏng đứt mạng thật giữa các tiến trình, không phải kết quả PostgreSQL/E2E UI.



| Nhóm kiểm tra | Kết quả mới | Thời gian / Bằng chứng |
| --- | --- | --- |
| Hồi quy backend, launcher, profile | 42 đạt; 0 fail, 0 error | 33.89 giây · unit-results.xml |
| Tích hợp qua HTTP đến 5 service | 16 đạt; 0 fail, 0 error | 188.12 giây · integration-results.xml / integration-summary.json |
| Healthcheck riêng | 5/5 HTTP 200 | Các tiến trình do harness khởi tạo đã được dừng sau khi chạy. |
| Kiểm tra đường lỗi có kiểm soát | 3 tình huống phát hiện gap | backend-probes.json và backend_probes.py. Không cộng vào 58 ca đạt. |
| OpenAPI | Đã lấy JSON từ 5 backend | *-openapi.json; xác nhận /orders thiếu schema đầu ra/header/security. |
| Docker/PostgreSQL | Chưa kiểm chứng trong lượt này | Không tìm thấy lệnh docker trong môi trường hiện tại; không suy ra cấu hình chắc chắn chạy đạt. |
| Flutter / trình duyệt | Không chạy lại trong lượt này | Tài liệu 25/11 ghi engine 18/18 và 9/9; browser chưa kiểm chứng. Đây là lịch sử, không cộng vào kết quả mới. |

```text
py -3.14 -m pytest tests/test_backend_regressions.py tests/test_start_local.py tests/test_profile_api.py -q -p no:cacheprovider --junitxml=.runtime/audit-20261126/unit-results.xml

py -3.14 .runtime/audit-20261126/run_integration_audit.py
py -3.14 .runtime/audit-20261126/backend_probes.py
```

Bản sao hai script audit và kết quả nằm trong docs/kiem_chung_2026-11-26/. Các script dùng thư mục dự án tính từ vị trí tệp; nếu chạy bản sao ở đây, kết quả được ghi trong cùng thư mục audit, riêng dữ liệu tạm của backend_probes được tự dọn. Không chạy bộ tích hợp lên dữ liệu đang dùng để demo nếu muốn giữ nguyên tồn kho.

## 7.2. Bảng 16 ca tích hợp: dữ liệu – mong đợi – thực tế



| Mã / Ca | Dữ liệu / Thao tác | Mong đợi | Thực tế mới |
| --- | --- | --- | --- |
| TC01<br>test_invalid_login | customer1, mật khẩu bad | HTTP 401 | Đạt — 401 |
| TC02<br>test_missing_auth | GET /orders không JWT | HTTP 401 | Đạt — 401 |
| TC03<br>test_rbac | CUSTOMER PATCH kho món 1=20 | HTTP 403 | Đạt — 403 |
| TC04<br>test_internal_guard | release(order_id=x), thiếu token nội bộ | HTTP 403 | Đạt — 403 |
| TC05<br>test_stock | KITCHEN cập nhật món 1=100 | HTTP 200 | Đạt — 200 |
| TC06<br>test_validation | Đặt món với quantity=-1 | HTTP 422 | Đạt — 422 |
| TC07<br>test_idempotency_concurrent | 2 request đồng thời cùng key, món 1×1; sau đó đổi qty=2 | Một đơn; mã 200/201; payload khác 409 | Đạt — Mã [200,201], id trùng; request đổi payload 409 |
| TC08<br>test_failed_compensates | Đặt món 1×1, X-Mock-Mode=FAIL | CANCELLED; kho sau = trước | Đạt — CANCELLED; tồn kho không đổi sau bù trừ |
| TC09<br>test_timeout_reconcile | Đặt 1×1, TIMEOUT; chờ thêm 1,3 giây rồi reconcile | PAYMENT_UNKNOWN, kho giảm 1; sau đối soát CONFIRMED | Đạt — Đạt cả ba assert trạng thái/kho/đối soát |
| TC10<br>test_kitchen_lifecycle | Tạo đơn NORMAL; bếp PREPARING; khách hủy; bếp COMPLETED | 200 chuẩn bị; hủy 400; hoàn tất 200 | Đạt — Các mã lần lượt 200,400,200 |
| TC11<br>test_cancel_idempotent | Tạo NORMAL rồi hủy cùng đơn hai lần | Hai lần đều trả CANCELLED | Đạt — CANCELLED ở cả hai phản hồi |
| TC12<br>test_last_portion_concurrency | Món 6 có 1 suất; 10 reserve đồng thời, order_id khác nhau | 1 thành công, 9 xung đột | Đạt — 1 HTTP 200, 9 HTTP 409 |
| TC13<br>test_correlation | GET /orders, X-Correlation-ID=test-trace | Header phản hồi giữ đúng ID | Đạt — X-Correlation-ID=test-trace |
| TC14<br>test_ownership | Đăng ký khách khác; đọc đơn của customer1 | HTTP 403 | Đạt — 403 |
| TC15<br>test_reserve_atomic_rollback | reserve món 1×1 + món 99999×1 | HTTP 409; kho món 1 không đổi | Đạt — 409; rollback giữ nguyên tồn kho trước |
| TC16<br>test_reservation_replay_and_release_once | 2 reserve đồng thời cùng order_id, rồi 2 release | Reserve giảm 1; release tăng 1; các phản hồi 200 | Đạt — Đạt assert giảm một lần, trả đúng một lần, HTTP 200 |

Thực tế trong bảng được diễn giải từ các assert đã chạy đạt của từng ca; không phải bản ghi đầy đủ mọi request/response. JUnit lưu tên và thời gian từng ca; integration-summary.json lưu menu ban đầu/cuối và các đơn tạo ra. Các lượng trước/sau riêng từng ca bù trừ/rollback/replay được kiểm tra bằng assert trong tests/test_soa_scenarios.py.

## 7.3. Snapshot dữ liệu trước và sau bộ tích hợp



| Món | Trước toàn bộ bộ test | Sau toàn bộ bộ test |
| --- | --- | --- |
| 1 · Phở bò | 30 | 96 |
| 2 · Cơm tấm | 30 | 30 |
| 3 · Burger bò | 30 | 30 |
| 4 · Khoai tây chiên | 30 | 30 |
| 5 · Trà đào | 30 | 30 |
| 6 · Kem vani | 30 | 0 |

Bộ test có bước chủ động đổi món 1 thành 100 suất, món 6 thành 1 suất; do đó không suy diễn chênh lệch toàn bộ bằng riêng số đơn bán ra. Snapshot cuối các đơn của customer1: CANCELLED: 2; COMPLETED: 1; CONFIRMED: 3.

Bằng chứng đã được đưa vào docs/ để có thể nộp cùng mã nguồn. Không phụ thuộc việc thư mục .runtime/ được đưa lên Git vì .gitignore loại thư mục đó. source-sha256.json nhận diện phiên bản nguồn dùng khi rà soát.

# 8. Các phần còn thiếu, lỗi và thứ tự hoàn thiện

## 8.1. Các lỗi đã tái hiện, chưa sửa trong lượt này



| Mã / Ưu tiên | Phát hiện và thực tế | Cách hoàn thiện / Tiêu chí xác nhận |
| --- | --- | --- |
| L01 · Cao | Mất phản hồi khi Order gọi Payment: tạo đơn 201 PAYMENT_UNKNOWN với payment_tx_id=null; reconcile 200 và replay 200 đều giữ nguyên, không có cuộc gọi phục hồi. Order main.py:68–79,118,56. | Lưu mã ổn định hoặc tra cứu Payment bằng order_id; chỉ quyết định tiếp sau khi xác định kết quả. Test mất phản hồi trước khi Order nhận tx_id phải phục hồi được và không thu trùng. |
| L02 · Cao | Mất phản hồi ở bước Inventory.reserve cũng thành PAYMENT_UNKNOWN, items=[], total_amount=0, tx_id=null; đối soát/replay không tiếp tục. Order main.py:62,77–79,118. | Lưu bước nghiệp vụ và dữ liệu yêu cầu; tra cứu/tiếp tục reserve theo order_id an toàn. Không coi lỗi kho là kết quả thanh toán; kiểm chứng tồn kho trước/sau khi phản hồi bị mất. |
| L03 · Cao | Inventory trả HTTP 503 bị Order ghi CANCELLED/OUT_OF_STOCK và trả 503 {detail: Stock unavailable}. Mọi phản hồi reserve không thành công bị gộp ở main.py:63–66. | Tách 409 nghiệp vụ khỏi 5xx, kết nối và timeout; ghi nguyên nhân phù hợp và đường phục hồi an toàn. API/giao diện không được hiểu lỗi hạ tầng là hết hàng. |

Bằng chứng: backend-probes.json. Dependency trong ba phép kiểm tra được mô phỏng có kiểm soát; các kết quả xác nhận hành vi hiện tại của Order, không khẳng định đã tái hiện được tác động thanh toán thật hoặc mất gói mạng thật.

## 8.2. Hồ sơ và bộ công cụ cần bổ sung



| Việc còn lại | Mức độ / Hành động |
| --- | --- |
| Hồ sơ nhóm | Bắt buộc theo sản phẩm số 5: điền tên/MSSV, phân công thực tế, minh chứng commit/PR/tệp/biên bản và tự đánh giá. Không dùng biểu mẫu trống thay minh chứng. |
| Hợp đồng API công bố | Bắt buộc theo rubric: bổ sung endpoint thiếu, field/type đầu ra, lỗi, header và điều kiện. Có thể hoàn thiện OpenAPI bằng response_model/responses và Security/Header trong FastAPI; đề không bắt buộc kỹ thuật cụ thể này. Swagger hiện POST /orders chỉ có201/422, schema201={}, không khai security/parameters. |
| Bộ Postman | Đã có 12 request nhưng thiếu kịch bản độc lập. Cùng order_id bị ghi đè bởi NORMAL/FAIL/TIMEOUT; Cancel xong còn dùng đơn đó cho PREPARING. Cần tách folder và ID, chờ/poll đối soát, key cố định cho replay và assert pm.test. |
| Tài liệu cũ | Cây thư mục còn tệp dự kiến chưa tồn tại; /auth/verify bị ghi Internal; verification/flows/script PDF có ký tự mất dấu. PDF cũ ghép nguồn Mermaid thành văn bản. Báo cáo mới đã có sơ đồ ảnh và mô tả chính xác hơn, nhưng nguồn cũ chưa sửa. |
| Minh chứng nộp | Bảng kết quả 16 ca và evidence mới đã được bổ sung cùng báo cáo này. Ảnh/log Flutter cũ vẫn ở .runtime; chọn và đưa vào gói nộp nếu cần minh chứng UI. |
| Chạy lại nền tảng demo | Docker/PostgreSQL và browser UI chưa được xác nhận trong lượt này. Cần chạy đúng nền tảng nhóm chọn để demo, lưu lệnh/kết quả và ảnh thật; không thay bằng tuyên bố từ cấu hình hoặc DOM cho canvas Flutter. |
| Trải nghiệm chạy lại | Có seed nhưng không reset stock tự động; thêm hướng dẫn dùng database thử mới hoặc reset có kiểm soát. .env.example/Postman environment giúp dễ chạy, là khuyến nghị bổ sung. |

## 8.3. Giới hạn cần công bố, không tự xem là thiếu bắt buộc

• Chưa có worker tự phục hồi khi tiến trình chết; có thể kẹt key/giao dịch PENDING. Có thể dùng quy trình xử lý thủ công có kiểm soát nếu thiết kế và minh chứng đầy đủ.

• Không có ESB, broker hay API Gateway; đề bài cho phép REST/HTTP giữa tiến trình riêng nên không yêu cầu thêm những thành phần này.

• Thanh toán và thông báo là mô phỏng được phép. Thông báo trả DELIVERED không đồng nghĩa gửi thật ra bên ngoài.

• JWT đã cấp vẫn có hiệu lực đến hạn sau đổi mật khẩu; đây là chính sách hiện tại cần nêu rõ, không tự gán thành yêu cầu còn thiếu nếu đề không đòi thu hồi token.

# 9. Hướng dẫn cài đặt, trình diễn và kiểm tra dữ liệu

## 9.1. Chạy cục bộ

```text
python -m pip install -r requirements.txt
python scripts/start_local.py

cd frontend_flutter
flutter pub get
flutter run -d chrome --web-port 8080
```

Dùng cùng interpreter để cài và chạy. Máy rà soát hiện có thư viện ở py -3.14; python mặc định trỏ 3.12 và có thể thiếu thư viện. Launcher kiểm tra cổng 8000–8004 và chờ health của cả năm backend. Dừng bằng python scripts/start_local.py --stop với interpreter tương ứng.

Nếu chọn Docker: cài Docker Desktop rồi chạy docker compose up --build từ root, mở http://localhost:8080. Đây là hướng dẫn theo cấu hình, chưa phải kết quả thực thi trong lượt rà soát. PostgreSQL init SQL chỉ tạo database khi volume trống.

## 9.2. Cấu hình mẫu hiện có



| Biến | Ý nghĩa / Mẫu |
| --- | --- |
| DATABASE_URL | Riêng từng service. Local mặc định sqlite:///.runtime/{name}.db; Docker dùng postgresql+psycopg://.../auth_db, inventory_db, order_db, payment_db, gateway_db. |
| JWT_SECRET / INTERNAL_TOKEN | Lấy từ môi trường; Compose có giá trị demo mặc định. Cùng secret để xác minh JWT và cùng token nội bộ giữa các service thử. |
| INVENTORY_URL / PAYMENT_URL / GATEWAY_URL | Local http://localhost:8001 / :8003 / :8004; Docker dùng tên service tương ứng. |
| Flutter API_HOST | Giá trị là URL gốc có scheme, không gồm cổng, ví dụ http://localhost. Code nối thêm :port; ví dụ flutter run --dart-define=API_HOST=http://localhost. |
| TEST_HOST | URL gốc cho test tích hợp tiêu chuẩn; mặc định http://localhost. Bộ test thêm cổng cố định 8000–8004. |

## 9.3. Kịch bản trình diễn đề xuất



| Bước | Thao tác và điều cần chứng minh |
| --- | --- |
| 1. Chuẩn bị | Khởi động backend, kiểm tra /health và /docs; đăng nhập hai vai trò; ghi số suất ban đầu bằng GET /menu. |
| 2. Thành công | Khách đặt một món NORMAL; kiểm tra Order CONFIRMED, kho giảm, Payment SUCCESS. Ghi order_id và correlation_id. |
| 3. Bù trừ | Đặt đơn mới FAIL; kiểm tra CANCELLED và kho trở lại số trước chính request đó. |
| 4. Timeout / Đối soát | Đặt đơn mới TIMEOUT; kiểm tra PAYMENT_UNKNOWN và kho vẫn giữ; chờ kết quả rồi đối soát, không charge lại một đơn mới. |
| 5. Idempotency | Giữ nguyên key và payload, gửi hai lần; kiểm tra một order_id. Đổi payload cùng key nhận409. |
| 6. Hủy | Tạo một đơn mới riêng; hủy trước chế biến và gửi lại hủy; kiểm tra trả kho một lần. |
| 7. Bếp | Dùng đơn NORMAL khác chưa hủy: PREPARING; khách thử hủy bị từ chối; bếp COMPLETED. |
| 8. Phân quyền / Tranh suất | Khách sửa kho bị403; khách khác đọc đơn bị403; chạy ca10 request tranh suất cuối trên dữ liệu thử riêng. |

Không chạy toàn bộ collection hiện tại như một chuỗi tuyến tính rồi coi mọi request phải200: ID của đơn bị dùng lại giữa các kịch bản loại trừ nhau. Tạo đơn riêng cho Hủy và Bếp. Trước/sau mỗi ca lưu JSON /menu, /orders/{id}, giao dịch và bản ghi reserve tương ứng.

## 9.4. Kiểm tra dữ liệu đã lưu

Qua API: GET /menu, GET /orders, GET /orders/{id}; nội bộ Payment.verify theo tx_id. Qua DB khi nghiệm thu: truy vấn trực tiếp từng database của đúng service để đối chiếu, không thêm truy cập chéo DB vào ứng dụng. Ví dụ SQL chỉ đọc:

```text
-- inventory_db / inventory.db
SELECT id,name,available_quantity,version FROM menu_items;
SELECT order_id,item_id,quantity,status FROM inventory_reservations;
-- order_db / order.db
SELECT id,status,total_amount,payment_tx_id,correlation_id FROM orders;
-- payment_db / payment.db
SELECT id,order_id,amount,status FROM transactions;
```

Giữ bản snapshot trước mỗi thao tác, ghi lại order_id và thời gian, rồi lấy snapshot sau. Không xóa volume hay database demo khi chưa chủ động sao lưu. Có thể dùng bộ audit kèm theo để chạy trên dữ liệu thử riêng.

# 10. Phân công, đóng góp và tự đánh giá

Chưa có thông tin thực tế để lập bảng thành viên. Bảng sau là biểu mẫu; nhóm phải điền đúng người, công việc và bằng chứng trước khi nộp. Không gán tỷ lệ đóng góp hoặc điểm tự đánh giá khi chưa được cung cấp.



| Thành viên / MSSV | Công việc đã làm | Minh chứng | Tự đánh giá |
| --- | --- | --- | --- |
| [Nhóm điền] | [Auth / API / ... theo thực tế] | [Commit/PR/tệp/biên bản cụ thể] | [Mức hoàn thành, vấn đề, đóng góp] |
| [Nhóm điền] | [Inventory / DB / ...] | [Nhóm bổ sung] | [Nhóm bổ sung] |
| [Nhóm điền] | [Order / Payment / ...] | [Nhóm bổ sung] | [Nhóm bổ sung] |
| [Thêm/bớt dòng theo nhóm] | [Flutter / test / báo cáo / ...] | [Nhóm bổ sung] | [Nhóm bổ sung] |

Minh chứng nên liên kết được người với phần việc và thời điểm: lịch sử commit/PR, thay đổi tệp, kết quả review, biên bản phân công hoặc bản ghi demo có xác nhận. Thư mục hiện tại không có lịch sử Git để tự trích xuất.

# 11. Danh mục minh chứng và nguồn đối chiếu



| Nguồn | Nội dung dùng trong báo cáo |
| --- | --- |
| README.md; docker-compose.yml | Cách chạy, cổng, cấu hình, DB riêng, giới hạn đã công bố. |
| ke_hoach_do_an_soa_nha_hang.md | Định hướng SOA, phạm vi đặt món/đơn/bếp/thanh toán. |
| cau_truc_du_an_va_hop_dong_api.md | Hợp đồng ban đầu, so sánh endpoint và cấu trúc thực tế. |
| services/*/app/main.py; services/mock_gateway/main.py | Trách nhiệm dịch vụ, API, validation, điều phối và trạng thái. |
| services/common/runtime.py; models.py | CSDL, xác thực, header/log và cấu trúc bảng. |
| tests/test_soa_scenarios.py | 16 ca tích hợp, đầu vào và assert mong đợi. |
| tests/test_backend_regressions.py; test_start_local.py; test_profile_api.py | 42 ca hồi quy sau tham số hóa. |
| docs/postman_collection.json; sequence_diagrams/flows.md | Request demo và sơ đồ ban đầu; các khoảng trống đã ghi ở mục8. |
| docs/profile-verification.md; bugfix-verification.md | Kết quả lịch sử 25/11 và giới hạn Flutter/browser/PostgreSQL, không coi là lệnh vừa chạy. |
| docs/kiem_chung_2026-11-26/ | JUnit, summary snapshot, chẩn đoán lỗi, OpenAPI chụp, log5service, sơ đồ, hash nguồn và script tái hiện. |

Báo cáo không đưa ra điểm số dự đoán. Quyết định đạt cuối cùng phụ thuộc quy định đề tài cụ thể, kết quả demo trên môi trường nộp và phần hồ sơ nhóm còn phải cung cấp.
