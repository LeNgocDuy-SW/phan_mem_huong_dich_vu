# Cấu trúc dự án và hợp đồng API

Cập nhật ngày 26/11/2026 từ tệp thực tế. Monorepo chứa nhiều backend độc lập,
không phải một tiến trình monolith. Ba dịch vụ nghiệp vụ: Inventory, Order,
Payment; Auth/Mock Gateway là phần bổ trợ, không tính thay mức tối thiểu.

## Cấu trúc thực tế

```text
.
├── README.md / .env.example / bao_cao.docx
├── docker-compose.yml / Dockerfile / requirements.txt
├── services/
│   ├── common/{runtime.py,models.py,contracts.py}
│   ├── auth_service/app/main.py
│   ├── inventory_service/app/main.py
│   ├── order_service/app/main.py
│   ├── payment_service/app/main.py
│   └── mock_gateway/main.py
├── frontend_flutter/
│   ├── lib/                     # main, api_client, auth/menu/cart/orders/stock/profile/UI
│   ├── test/ / assets/
│   └── pubspec.yaml / Dockerfile / README.md
├── scripts/
│   ├── start_local.py           # Launcher, giữ dữ liệu hiện có
│   ├── reset_demo.py            # Phiên SQLite mới, từ chối ghi đè
│   ├── init-databases.sql       # Năm database PostgreSQL
│   └── build_report.py          # PDF từ nguồn Markdown được chỉ định
├── tests/
│   ├── test_soa_scenarios.py     # HTTP, cần backend, có thay kho
│   ├── test_backend_regressions.py / test_profile_api.py / test_start_local.py
│   ├── test_recovery.py / test_api_contracts.py / test_postman_collection.py
│   ├── test_reset_demo.py
│   └── seed_data.py              # Kiểm tra dữ liệu đã seed bởi service
└── docs/
    ├── api_contracts.md
    ├── postman_collection.json / postman_environment.json
    ├── sequence_diagrams/flows.md
    ├── verification.md / team_contributions.md
    └── kiem_chung_2026-11-26/     # Bằng chứng lịch sử
```

Không giả định mọi service có schemas.py/crud.py/orchestrator.py/Dockerfile riêng.
Không có Kitchen Service độc lập: bếp thuộc Order/Inventory. Mock Gateway mô
phỏng thanh toán/thông báo, không phải API Gateway truy cập tập trung.

## Hợp đồng API

Bản đầy đủ: [docs/api_contracts.md](docs/api_contracts.md), gồm trách nhiệm, phạm
vi dữ liệu, field/type đầu vào/ra, quyền, header, lỗi và điều kiện sử dụng.
Mỗi backend ở cổng 8000–8004 có Swagger `/docs`, JSON `/openapi.json`, health
`/health`. OpenAPI thực tế là nguồn đối chiếu cùng mã phiên bản được kiểm thử.

`/auth/verify` dùng JWT người dùng. Các API reserve/confirm/release, tra kho,
thanh toán, tra thanh toán và Mock Gateway dùng `X-Internal-Token`.

## Phối hợp và phục hồi

- Tạo: Order → Inventory.reserve → Payment.charge → Inventory.confirm/release.
- Hủy: Order kiểm tra chủ/trạng thái → Inventory.release; dùng đơn riêng với Bếp.
- Mất phản hồi kho: lưu requested_items và bước; tra theo order_id, tiếp tục
  cùng định danh/payload khi phù hợp.
- Mất phản hồi thanh toán: tra theo order_id khi thiếu tx_id; API tra theo tx_id
  vẫn tồn tại. Không thu lại tùy tiện.
- Lỗi409 nghiệp vụ tách khỏi5xx/kết nối; timeout không chứng minh chưa thực hiện.

Xem [sơ đồ](docs/sequence_diagrams/flows.md) và
[kiểm chứng](docs/verification.md). Không truy cập DB service khác từ ứng dụng.
