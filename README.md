# Bếp Nhà — Hệ thống đặt món theo kiến trúc SOA

Ứng dụng có **ba dịch vụ nghiệp vụ**: Menu & Inventory, Order và Payment. Auth là
dịch vụ bổ trợ; Mock Gateway mô phỏng hệ thống bên ngoài. Backend FastAPI chạy
thành tiến trình riêng, giao tiếp REST/HTTP JSON; Flutter phục vụ khách và bếp.

| Thành phần | Cổng | Dữ liệu riêng |
|---|---:|---|
| Auth | 8000 | users |
| Menu & Inventory | 8001 | menu_items, inventory_reservations |
| Order (điều phối) | 8002 | orders, order_items, idempotency_keys |
| Payment | 8003 | transactions |
| Mock Gateway | 8004 | trạng thái giao dịch mô phỏng |
| Flutter Web | 8080 | trạng thái phiên giao diện |

Mỗi backend có `/health`, `/docs`, `/openapi.json`. Local dùng năm SQLite riêng;
Docker dùng một PostgreSQL chứa năm database riêng. Service không đọc DB của
nhau. `services/common/` là thư viện chung, không phải dịch vụ bổ sung.

## Cài đặt và chạy cục bộ

Cài Python 3.11+ và Flutter. Dùng **cùng interpreter** để cài thư viện và chạy:

```powershell
python -m pip install -r requirements.txt
python scripts/start_local.py
```

Launcher kiểm tra thư viện, cổng 8000–8004 và health cả năm backend trước khi báo
thành công. Log/PID ở `.runtime/`. Dừng đúng tiến trình đã xác minh:

```powershell
python scripts/start_local.py --stop
```

Máy rà soát có thư viện trong `py -3.14`; nếu `python` trỏ bản khác, thay nhất
quán bằng interpreter đã cài thư viện. Không bắt buộc Python 3.14 trên mọi máy.
Không đặt một `DATABASE_URL` dùng chung cho cả năm service.

Trong terminal khác:

```powershell
cd frontend_flutter
flutter pub get
flutter run -d chrome --web-port 8080
```

`API_HOST` là URL gốc **có scheme, không có cổng**, mặc định `http://localhost`;
client nối thêm cổng. Ví dụ `--dart-define=API_HOST=http://127.0.0.1`.

## Docker

```powershell
Copy-Item .env.example .env
# Có thể thay JWT_SECRET và INTERNAL_TOKEN cho môi trường của nhóm.
docker compose up --build
```

Mở `http://localhost:8080`. PostgreSQL 16 tạo `auth_db`, `inventory_db`, `order_db`,
`payment_db`, `gateway_db`; volume `pgdata` giữ dữ liệu. Init SQL chỉ chạy khi
volume trống. Không dùng `docker compose down -v` để reset dữ liệu cần giữ.
Đây là hướng dẫn theo cấu hình; tình trạng chạy thật xem
[kiểm chứng](docs/verification.md), không suy ra từ việc có Compose.

## Dữ liệu và tài khoản mẫu

- `customer1 / 123` — CUSTOMER: đặt/xem/hủy/đối soát đơn của mình.
- `kitchen1 / 123` — KITCHEN: xem đơn bếp, cập nhật trạng thái và tồn kho.
- Đăng ký mới luôn là CUSTOMER, không tự cấp vai trò bếp.
- DB trống được từng service tự seed: sáu món, mỗi món 30 suất. Seed giữ dữ liệu
  đã có; `tests/seed_data.py` chỉ đọc kiểm tra menu.
- Hồ sơ cho sửa họ tên, đổi mật khẩu; không sửa username/role. JWT đã cấp giữ
  thời hạn hiện tại sau đổi mật khẩu. Giảm chuyển động là tùy chọn trong phiên.

## Chạy lại với dữ liệu sạch, giữ nguyên demo hiện có

Chuẩn bị một **thư mục phiên mới**, không xóa hoặc ghi đè DB cũ:

```powershell
python scripts/reset_demo.py --target-dir .runtime/demo-sessions/demo-01
```

Công cụ tạo năm SQLite riêng và `HUONG_DAN.txt`. Mở năm terminal tại root, mỗi
terminal chạy **một** lệnh:

```powershell
python scripts/reset_demo.py --target-dir .runtime/demo-sessions/demo-01 --serve auth
python scripts/reset_demo.py --target-dir .runtime/demo-sessions/demo-01 --serve inventory
python scripts/reset_demo.py --target-dir .runtime/demo-sessions/demo-01 --serve order
python scripts/reset_demo.py --target-dir .runtime/demo-sessions/demo-01 --serve payment
python scripts/reset_demo.py --target-dir .runtime/demo-sessions/demo-01 --serve gateway
```

Dừng bằng Ctrl+C trong từng terminal. Trước khi dùng cổng 8000–8004 phải dừng
backend cũ bằng đúng cách đã khởi động. Muốn làm lại từ đầu, dùng tên `demo-02`;
công cụ **từ chối mọi thư mục đã tồn tại**, kể cả thư mục trống. Không tự dừng
dịch vụ, xóa dữ liệu hay reset PostgreSQL.

`--base-port 9100` tạo cổng 9100–9104 cho thử riêng; UI và test cũ mặc định
8000–8004, nên dùng base 8000 để demo UI. `reset_demo.py --serve` gán đúng DB
riêng, không yêu cầu đặt `DATABASE_URL` chung.

## Trình diễn nghiệp vụ

Mỗi kịch bản dùng **đơn mới**, giữ order_id/key/correlation riêng:

1. NORMAL → giữ kho → thanh toán → CONFIRMED, kho giảm.
2. FAIL → hoàn kho → CANCELLED, kho bằng trước thao tác.
3. TIMEOUT → PAYMENT_UNKNOWN, chưa hoàn kho. Chờ rồi đối soát; không tạo đơn mới
   để thu lại khoản chưa rõ kết quả.
4. Hai request cùng key/payload → một đơn; đổi payload cùng key → 409. Gửi lại
   giữ key, không sinh key mới.
5. Hủy đơn CONFIRMED riêng hai lần → trả kho một lần.
6. Dùng đơn CONFIRMED khác cho bếp: PREPARING → không thể hủy → COMPLETED.
7. Khách sửa kho hoặc đọc đơn người khác bị từ chối.
8. Mất phản hồi: lưu bước xử lý; tra kho bằng order_id, tra thanh toán bằng
   order_id khi thiếu tx_id; đối soát trước khi tiếp tục hoặc bù trừ.

`INVENTORY_UNKNOWN` phân biệt chưa biết kết quả giữ kho với `PAYMENT_UNKNOWN`.
Lỗi 5xx/kết nối không đồng nghĩa hết hàng. Phục hồi kho dùng cùng order_id và
payload đã lưu; phục hồi thanh toán ưu tiên tra cứu, không charge lại tùy tiện.
Không có worker nền tự phục hồi; xem [sơ đồ](docs/sequence_diagrams/flows.md).

## Dữ liệu trước/sau và log

Lưu JSON `GET /api/v1/menu` trước thao tác và `GET /api/v1/orders/{id}` sau xử lý.
API nội bộ tra kho: `GET /api/v1/inventory/reservations/{order_id}`; tra thanh
toán: `GET /api/v1/payments/orders/{order_id}/verify`. Cần `X-Internal-Token`.
Khi nghiệm thu có thể dùng SQL chỉ đọc trong đúng DB của từng service:

```sql
-- inventory_db / inventory.db
SELECT id,name,available_quantity,version FROM menu_items;
SELECT order_id,item_id,quantity,status FROM inventory_reservations;
-- order_db / order.db
SELECT id,status,total_amount,payment_tx_id,correlation_id FROM orders;
-- payment_db / payment.db
SELECT id,order_id,amount,status FROM transactions;
```

Đây là kiểm tra ngoài ứng dụng, không thêm truy cập chéo DB vào service.
`records` lưu snapshot/khóa cùng transaction với bảng nghiệp vụ. Theo
`X-Correlation-ID` trong response và log từng backend để liên kết lượt xử lý;
correlation ID khác idempotency key.

## Request API và kiểm thử

Import [Postman collection](docs/postman_collection.json) và
[environment](docs/postman_environment.json), chọn đúng môi trường rồi chạy
folder kịch bản. Collection tạo dữ liệu thử/thay kho: không dùng dữ liệu cần
giữ nguyên. Hợp đồng đầy đủ: [docs/api_contracts.md](docs/api_contracts.md).

Collection có 73 request trong 9 kịch bản độc lập. Có thể chạy chính các script
`pm.test` qua runner Node của dự án (không phải Newman/Postman Runtime):

```powershell
node scripts/run_postman_collection.js --check
node scripts/run_postman_collection.js --env docs/postman_environment.json --out .runtime/postman-results.json
```

Hồi quy dùng DB riêng, không cần backend đang chạy:

```powershell
python -m pytest tests/test_backend_regressions.py tests/test_start_local.py tests/test_profile_api.py tests/test_recovery.py tests/test_api_contracts.py tests/test_postman_collection.py tests/test_reset_demo.py -q -p no:cacheprovider
```

Bộ HTTP cũ cần năm backend và thay đổi kho, nên dùng phiên dữ liệu mới:

```powershell
python -m pytest tests/test_soa_scenarios.py -q -p no:cacheprovider
```

Hoặc tự động tạo năm tiến trình/cổng/SQLite riêng, chạy 16 ca HTTP và ba tình
huống mất phản hồi/lỗi hạ tầng qua proxy rồi dừng các tiến trình do công cụ tạo:

```powershell
python scripts/verify_system.py --output .runtime/verification-session-moi
```

Thư mục output phải mới và nằm trong dự án; dữ liệu demo hiện có được giữ nguyên.

Trong `frontend_flutter/`: `flutter analyze`, `flutter test`, `flutter build web`.
Đây là hướng dẫn chạy lại; kết quả thực thi xem [kiểm chứng](docs/verification.md).
Widget test/ảnh Flutter engine không thay browser; DOM/HTML gate không xác minh
nội dung canvas Flutter.

## Hồ sơ nộp và giới hạn

- `bao_cao.docx`: báo cáo chính, cập nhật theo kết quả thực thi được ghi rõ.
- [Cấu trúc và API](cau_truc_du_an_va_hop_dong_api.md),
  [sơ đồ](docs/sequence_diagrams/flows.md), [kiểm chứng](docs/verification.md).
- [Phân công/đóng góp/tự đánh giá](docs/team_contributions.md) cần nhóm điền thông
  tin thực tế; không coi biểu mẫu là minh chứng đã hoàn tất.
- `docs/kiem_chung_2026-11-26/` chứa minh chứng lịch sử, không tự chứng minh bản
  nguồn mới đạt nếu chưa chạy lại.
- `docs/Bao_Cao_Do_An_SOA.pdf` và `bao_cao.docx` đã được cập nhật từ
  [nguồn báo cáo](docs/bao_cao_du_an.md); bản trước sửa giữ trong thư mục minh chứng.
- `docs/kiem_chung_hoan_thien_2026-11-26/` lưu kết quả sau sửa: 92 ca hồi quy,
  16 ca HTTP, ba tình huống transport, 73 request/225 assertion và Flutter native.
- Tái tạo Word: `python scripts/build_docx_report.py`; tái tạo PDF:
  `python scripts/build_report.py --source docs/bao_cao_du_an.md --output docs/Bao_Cao_Do_An_SOA.pdf --overwrite`.
- Gateway/thông báo được mô phỏng; hủy hoàn suất, chưa hoàn tiền thật.
- Tiến trình chết giữa saga có thể cần xử lý có kiểm soát; không tuyên bố đã
  xử lý mọi sự cố tiến trình. Docker/PostgreSQL/browser chỉ được ghi đạt khi chạy.
- Một phần ảnh UI tải từ Unsplash, cần Internet.
