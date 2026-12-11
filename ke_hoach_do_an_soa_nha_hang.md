# KẾ HOẠCH TRIỂN KHAI ĐỒ ÁN MÔN HỌC: PHÁT TRIỂN PHẦN MỀM HƯỚNG DỊCH VỤ (SOA)

**Đề tài:** Hệ thống Đặt món và Xử lý đơn tại Nhà hàng (Restaurant Ordering & Processing System)  
**Ngăn xếp công nghệ (Tech Stack):**
* **Giao thức giao tiếp:** REST/HTTP (JSON) kèm chuẩn OpenAPI 3.0 (Swagger UI)
* **Backend:** Python 3.11+ & **FastAPI** (kết hợp `SQLAlchemy` / `SQLModel`, `Pydantic`, `httpx` cho giao tiếp bất đồng bộ giữa các dịch vụ)
* **Cơ sở dữ liệu:** **PostgreSQL** (mỗi dịch vụ sở hữu một Database/Schema độc lập)
* **Frontend:** **Flutter** (Web/Desktop/Mobile App minh họa quy trình đặt món, bếp và kiểm thử lỗi)
* **Kiểm thử & Triển khai:** `pytest` (tự động hóa kiểm thử tích hợp), Docker & Docker Compose (để giảng viên dễ dàng chạy lại toàn bộ hệ thống bằng 1 lệnh).

---

## PHẦN 1: KIẾN TRÚC HỆ THỐNG & PHÂN CHIA DỊCH VỤ

Hệ thống gồm **4 dịch vụ Python độc lập** (chạy trên 4 tiến trình/port riêng) và **1 dịch vụ mô phỏng bên ngoài**:

### 1. Các dịch vụ cốt lõi
1. **Identity & Auth Service (Dịch vụ Xác thực - Bổ trợ) - Port `8000`**
   * **Trách nhiệm:** Đăng ký, đăng nhập, cấp phát `JWT Access Token`, xác thực và phân quyền (RBAC).
   * **Vai trò (2 vai trò chính):**
     * `CUSTOMER` (Khách hàng tại bàn): Xem thực đơn, đặt món, thanh toán, hủy đơn (khi chưa chế biến), tra cứu trạng thái thanh toán.
     * `KITCHEN` (Nhân viên Bếp / Quản lý): Cập nhật số lượng suất ăn trong ngày, cập nhật trạng thái chế biến đơn hàng (`PREPARING`, `COMPLETED`).
   * **Database (`auth_db`):** Bảng `users` (`id`, `username`, `password_hash`, `role`, `full_name`).

2. **Menu & Inventory Service (Dịch vụ Thực đơn & Kho suất ăn) - Port `8001`**
   * **Trách nhiệm:** Quản lý danh mục món ăn, giá bán và **số lượng suất ăn còn lại (tồn kho)**.
   * **Database (`inventory_db`):** 
     * `menu_items` (`id`, `name`, `price`, `available_quantity`, `version` - dùng cho Optimistic Locking).
     * `inventory_reservations` (`id`, `order_id`, `item_id`, `quantity`, `status`: `RESERVED` | `RELEASED` | `CONFIRMED`, `created_at`).
   * **Tính tái sử dụng (2 quy trình):**
     * *Quy trình 1 (Tạo đơn):* Giữ/trừ số lượng suất ăn (`POST /api/v1/inventory/reserve`).
     * *Quy trình 2 (Hủy đơn / Bù trừ lỗi):* Hoàn trả số lượng suất ăn đã giữ (`POST /api/v1/inventory/release`).

3. **Order Service (Dịch vụ Quản lý Đơn hàng - Orchestrator) - Port `8002`**
   * **Trách nhiệm:** Điều phối quy trình đặt món qua các dịch vụ khác, quản lý vòng đời trạng thái đơn hàng, chống trùng lặp yêu cầu (`Idempotency`) và lưu vết xử lý (`Correlation-ID`).
   * **Database (`order_db`):**
     * `orders` (`id`, `user_id`, `table_number`, `total_amount`, `status`, `payment_tx_id`, `correlation_id`, `created_at`).
     * `order_items` (`id`, `order_id`, `item_id`, `item_name`, `quantity`, `unit_price`).
     * `idempotency_keys` (`key`, `request_hash`, `response_status`, `response_body`, `created_at`).

4. **Payment & Billing Service (Dịch vụ Thanh toán & Hóa đơn) - Port `8003`**
   * **Trách nhiệm:** Tạo giao dịch thanh toán, gọi sang Cổng thanh toán mô phỏng với giới hạn thời gian chờ (`timeout=3.0s`), lưu trạng thái giao dịch và hỗ trợ đối soát.
   * **Database (`payment_db`):**
     * `transactions` (`id`, `order_id`, `amount`, `status`: `PENDING` | `SUCCESS` | `FAILED` | `UNKNOWN_TIMEOUT`, `gateway_ref_id`, `created_at`).

5. **Mock External Gateway (Dịch vụ Mô phỏng Bên ngoài) - Port `8004`**
   * **Trách nhiệm:** Giả lập Cổng thanh toán (VNPay/MoMo) và Hệ thống thông báo Bếp.
   * **Cơ chế điều khiển kiểm thử:** Đọc header `X-Mock-Mode` từ request:
     * `NORMAL`: Phản hồi thành công sau 0.2s.
     * `FAIL`: Trả về lỗi từ chối thanh toán (`402 Payment Required` - Thẻ không đủ số dư).
     * `TIMEOUT`: Cố tình `await asyncio.sleep(6)` (vượt mức timeout 3s của Payment Service), nhưng ở giây thứ 4 vẫn âm thầm ghi nhận giao dịch thành công trong bộ nhớ để phục vụ bài test **Tra cứu/Đối soát sau Timeout**.

---

## PHẦN 2: GIẢI PHÁP KỸ THUẬT CHO CÁC VẤN ĐỀ ĐẶC THÙ

### 1. Truy vết xuyên suốt (Distributed Tracing)
* Mọi request từ Flutter đều gắn Header `X-Correlation-ID` (UUID).
* Khi `Order Service` gọi sang `Inventory Service` và `Payment Service` bằng thư viện `httpx`, header này được truyền tiếp và ghi vào log của cả 4 dịch vụ giúp dễ dàng chứng minh luồng chạy trước giảng viên.

### 2. Giải quyết 3 vấn đề nâng cao (Vượt mức tối thiểu 2 vấn đề)
* **Vấn đề 1: Yêu cầu đồng thời (Concurrency Control)**
  * *Kỹ thuật:* Trong PostgreSQL (`inventory_db`), sử dụng câu lệnh cập nhật có điều kiện phiên bản (**Optimistic Locking**):
    `UPDATE menu_items SET available_quantity = available_quantity - :qty, version = version + 1 WHERE id = :id AND version = :current_version AND available_quantity >= :qty`
  * Nếu `rowcount == 0`, dịch vụ trả về `409 Conflict` (Món vừa hết hoặc có người khác vừa đặt trước 1 tích tắc).
* **Vấn đề 2: Yêu cầu lặp (Idempotency)**
  * *Kỹ thuật:* Flutter tạo một `X-Idempotency-Key` (UUID v4) ngay khi người dùng mở màn hình xác nhận đặt món. Nếu người dùng bấm nút "Đặt món" 5 lần liên tiếp do lag, `Order Service` kiểm tra bảng `idempotency_keys`: lần 1 xử lý và lưu kết quả JSON; các lần 2, 3, 4, 5 trả về ngay JSON đã lưu với HTTP `200 OK` mà không gọi lại kho hay thanh toán.
* **Vấn đề 3: Lỗi giữa quy trình & Chậm phản hồi (Saga Compensation & Timeout Handling)**
  * *Lỗi thanh toán:* Kho đã trừ (`RESERVED`), nhưng Payment trả về `FAILED` -> `Order Service` tự động gọi API `/release` của Inventory để cộng lại suất ăn (Bù trừ - Compensation) và chuyển đơn thành `CANCELLED`.
  * *Chậm phản hồi (Timeout):* Payment gọi Mock Gateway quá `3.0s` bị ngắt kết nối (`httpx.TimeoutException`). Payment lưu trạng thái `UNKNOWN_TIMEOUT`, Order chuyển thành `PAYMENT_UNKNOWN` (**tuyệt đối chưa hoàn kho** vì tiền có thể đã trừ ở cổng thanh toán). Trên giao diện Flutter (hoặc API), người dùng/thu ngân bấm nút **"Kiểm tra kết quả thanh toán"** -> gọi API đối soát -> nếu Gateway xác nhận đã trừ tiền thì cập nhật đơn thành `CONFIRMED` và chốt kho (`CONFIRMED`).

---

## PHẦN 3: GIAO DIỆN FLUTTER MINH HỌA (CLIENT APP)

Ứng dụng Flutter (có thể chạy trực tiếp dưới dạng **Flutter Web** hoặc **Windows/macOS Desktop** cho tiện demo trên laptop) gồm 4 màn hình chính:
1. **Màn hình Đăng nhập (Login Screen):** Có nút chọn nhanh tài khoản mẫu (`Khách Bàn 01` hoặc `Đầu Bếp`).
2. **Màn hình Đặt món (Customer Menu & Cart):**
   * Hiển thị danh sách món ăn và số lượng suất còn lại theo thời gian thực.
   * **Bảng điều khiển Giả lập Lỗi (Developer/Test Panel):** Cho phép chọn chế độ thanh toán (`Bình thường`, `Giả lập Thất bại`, `Giả lập Mạng chậm/Timeout`) và nút **"Gửi 2 request trùng lặp (Test Idempotency)"** ngay trên UI để demo trực quan cho thầy.
3. **Màn hình Theo dõi Đơn hàng & Đối soát (Order Tracking):**
   * Xem trạng thái đơn (`PENDING`, `CONFIRMED`, `PAYMENT_UNKNOWN`, `CANCELLED`).
   * Hiển thị nút **"Hủy đơn"** (chỉ sáng khi đơn chưa nấu) và nút **"Đối soát thanh toán"** (hiện lên khi đơn bị `PAYMENT_UNKNOWN`).
4. **Màn hình Bếp (Kitchen Dashboard - Role `KITCHEN`):**
   * Nhận danh sách đơn đã xác nhận, bấm chuyển trạng thái sang `PREPARING` (Đang nấu - lúc này khách không thể hủy đơn được nữa) và `COMPLETED`.

---

## PHẦN 4: LỘ TRÌNH THỰC HIỆN CHI TIẾT (4 TUẦN)

* **Tuần 1: Khởi tạo dự án, Database & Hợp đồng API**
  * Thiết lập `docker-compose.yml` chạy PostgreSQL (4 database riêng) và cấu trúc thư mục 4 dịch vụ FastAPI.
  * Viết đặc tả OpenAPI/Swagger và script khởi tạo dữ liệu mẫu (`seed.py`).
* **Tuần 2: Phát triển 4 dịch vụ Backend & Luồng phối hợp chính**
  * Code *Auth Service* (JWT) và *Menu & Inventory Service* (kèm Optimistic Locking).
  * Code *Payment Service*, *Mock Gateway* và *Order Service* (điều phối luồng thành công & Idempotency).
* **Tuần 3: Hoàn thiện Xử lý lỗi nâng cao & App Flutter**
  * Cài đặt luồng bù trừ hoàn kho (Saga), xử lý Timeout & API đối soát.
  * Xây dựng ứng dụng Flutter kết nối với 4 dịch vụ qua REST API.
* **Tuần 4: Kiểm thử tự động (Pytest) & Viết báo cáo**
  * Viết bộ test tự động bằng `pytest` + `asyncio` (chạy đồng thời 10 luồng tranh 1 suất ăn cuối cùng, test trùng lặp, test timeout...).
  * Vẽ sơ đồ Sequence Diagram (Mermaid/Draw.io), xuất tài liệu báo cáo PDF và đóng gói hướng dẫn chạy.