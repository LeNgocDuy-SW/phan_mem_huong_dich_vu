# Hợp đồng API công bố — Bếp Nhà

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
