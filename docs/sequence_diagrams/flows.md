# Sơ đồ phối hợp, bù trừ và phục hồi

Các mũi tên giữa backend là REST/HTTP JSON. Mỗi dịch vụ sở hữu DB riêng; sơ đồ
không biểu diễn truy cập chéo DB. Auth và Mock Gateway là bổ trợ, ba dịch vụ
nghiệp vụ là Order, Inventory và Payment.

## 1. Tạo đơn, thanh toán và bù trừ

```mermaid
sequenceDiagram
    participant C as Flutter / API client
    participant O as Order
    participant I as Inventory
    participant P as Payment
    participant G as Mock Gateway
    C->>O: POST /orders + JWT + key + correlation
    O->>O: Giữ key duy nhất + hash payload, lưu yêu cầu và bước
    O->>I: reserve(order_id, items)
    I-->>O: RESERVED + items + tổng tiền
    O->>P: charge(order_id, amount)
    P->>P: Tạo/giữ một transaction theo order_id
    P->>G: charge(tx_id), timeout 3 giây
    alt Thành công
        G-->>P: SUCCESS
        P-->>O: SUCCESS + tx_id
        O->>I: confirm(order_id)
        I-->>O: CONFIRMED
        O-->>C: Đơn CONFIRMED
        O->>G: Thông báo mô phỏng (không quyết định thanh toán)
    else Thanh toán bị từ chối
        G-->>P: 402 FAILED
        P-->>O: 402 + tx_id
        O->>I: release(order_id)
        I-->>O: RELEASED, hoàn suất một lần
        O-->>C: CANCELLED
    else Chưa biết kết quả
        P-->>O: UNKNOWN_TIMEOUT + tx_id nếu đã nhận được
        O-->>C: PAYMENT_UNKNOWN, giữ kho
        Note over C,G: Chậm phản hồi không chứng minh thanh toán chưa thực hiện
    end
```

Nếu việc hoàn kho chưa thành công sau khi Payment đã trả FAILED, Order phải giữ
trạng thái có thể đối soát/tiếp tục bù trừ, không tự ghi đã hoàn tất trả kho.

## 2. Hủy đơn và tái sử dụng Inventory

```mermaid
sequenceDiagram
    participant C as Khách
    participant O as Order
    participant I as Inventory
    C->>O: cancel(oid) + JWT
    O->>O: Kiểm tra chủ đơn và CONFIRMED/CANCELLING
    O->>O: Lưu CANCELLING
    O->>I: release(order_id)
    I->>I: Kiểm tra reservation, chỉ hoàn suất một lần
    I-->>O: RELEASED
    O->>O: Lưu CANCELLED
    O-->>C: CANCELLED
    C->>O: Gửi lại cancel cùng đơn
    O-->>C: CANCELLED, không hoàn kho thêm
    Note over C,I: PREPARING/COMPLETED không được hủy
```

Inventory được dùng trong ít nhất hai quy trình khác nhau: tạo đơn (reserve và
confirm), hủy đơn (release); còn được dùng trong bù trừ khi thanh toán thất bại.

## 3. Đối soát khi mất phản hồi thanh toán

```mermaid
sequenceDiagram
    participant C as Khách / API client
    participant O as Order
    participant P as Payment
    participant G as Mock Gateway
    participant I as Inventory
    Note over O,P: Order có thể chưa nhận được tx_id dù Payment đã thực hiện
    C->>O: reconcile(order_id) + JWT
    alt Order đã có tx_id
        O->>P: GET transactions/{tx_id}/verify
    else Chưa có tx_id
        O->>P: GET payments/orders/{order_id}/verify
    end
    P->>P: Đọc transaction đã lưu, không tự tạo khoản thu mới
    P->>G: GET transactions/{tx_id} nếu cần tra tiếp
    G-->>P: SUCCESS / FAILED / PENDING
    P-->>O: Transaction hiện tại hoặc 404 nếu chưa có
    alt Kết quả SUCCESS
        O->>I: confirm(order_id)
        O-->>C: CONFIRMED
    else Kết quả FAILED
        O->>I: release(order_id)
        O-->>C: CANCELLED hoặc bù trừ đang chờ
    else Chưa có transaction và đủ dữ liệu để tiếp tục cùng thao tác
        P-->>O: 404, không tạo transaction trong API tra cứu
        O->>P: Replay charge cùng order_id và amount đã lưu
        P->>P: Claim DB duy nhất ngăn khoản thu trùng, kể cả request cũ đến muộn
        P-->>O: Transaction hiện tại / kết quả chưa rõ
        O-->>C: Kết quả hiện tại hoặc tiếp tục chờ đối soát
    else PENDING hoặc không đủ dữ liệu phục hồi
        O-->>C: Giữ trạng thái chưa rõ, cho tra cứu lại có giới hạn
        Note over O,I: Không tạo order_id mới hoặc hoàn kho chỉ vì timeout
    end
```

Với đơn cũ thiếu dữ liệu yêu cầu, không được đoán lại payload. Một phản hồi “chưa
có” không chứng minh request khác không còn chạy. Chỉ replay sau tra cứu nếu còn
đủ requested_items/số tiền, dùng đúng order_id và amount đã lưu; Payment giữ claim
DB duy nhất trước lời gọi gateway nên request cũ đến muộn không tạo khoản thu
khác. Không đổi order_id để thay kết quả chưa rõ.

## 4. Mất phản hồi khi giữ kho

```mermaid
sequenceDiagram
    participant C as Khách / API client
    participant O as Order
    participant I as Inventory
    participant P as Payment
    Note over O,I: Mất phản hồi reserve; dữ liệu có thể đã thay đổi
    O->>O: Lưu INVENTORY_UNKNOWN + requested_items + bước xử lý
    C->>O: reconcile(oid)
    O->>I: GET reservations/{order_id}
    alt Reservation đã tồn tại
        I-->>O: Trạng thái + items + số tiền đã giữ
        O->>O: Dùng kết quả đã lưu, không trừ kho lần hai
    else Reservation chưa có và điều kiện cho phép tiếp tục
        I-->>O: 404
        O->>I: reserve lại cùng order_id và payload đã lưu
        I-->>O: Kết quả giữ kho có chặn lặp
    else Lỗi 5xx / kết nối
        O-->>C: Giữ INVENTORY_UNKNOWN, không ghi OUT_OF_STOCK
    end
    Note over O,P: Chỉ tiếp tục thanh toán sau khi xác minh kết quả giữ kho
```

Các lời gọi đều có timeout và mỗi lần đối soát là một lượt hữu hạn; không có
vòng retry thu tiền vô hạn. Chi tiết điều kiện theo phiên bản nguồn và hợp đồng
API tại [api_contracts.md](../api_contracts.md). Các sơ đồ là mô tả thiết kế, còn
kết quả chạy thật phải đọc ở [verification.md](../verification.md).
