"""Published REST contracts for the restaurant services.

This module enriches the schema generated from the real FastAPI routes.  It does
not wrap endpoints or change response validation, authorization, or stored data.
The request-body schemas continue to come from each service's Pydantic models.
"""
from __future__ import annotations

from copy import deepcopy
from typing import Any, Literal

from fastapi import FastAPI
from pydantic import BaseModel, ConfigDict, Field


class Result(BaseModel):
    model_config = ConfigDict(extra="allow")


class ErrorDetail(Result):
    detail: str = Field(description="Nguyên nhân lỗi nghiệp vụ, xác thực hoặc kết nối.")


class HealthResult(Result):
    status: Literal["ok"]


class PublicUser(Result):
    user_id: str
    username: str
    full_name: str
    role: Literal["CUSTOMER", "KITCHEN"]


class RegistrationResult(Result):
    username: str
    role: Literal["CUSTOMER"]


class LoginResponse(Result):
    access_token: str = Field(description="JWT HS256, thời hạn hiện tại 8 giờ.")
    token_type: Literal["bearer"]
    role: Literal["CUSTOMER", "KITCHEN"]
    username: str
    full_name: str
    user: PublicUser


class JWTClaims(Result):
    user_id: str
    role: Literal["CUSTOMER", "KITCHEN"]
    exp: int = Field(description="Unix timestamp hết hạn token.")


class StatusUpdated(Result):
    status: Literal["UPDATED"]


class MenuItemResult(Result):
    id: int
    name: str
    price: int = Field(description="Giá một suất, đơn vị VNĐ.")
    available_quantity: int = Field(ge=0)
    version: int = Field(description="Phiên bản phục vụ cập nhật kho có điều kiện.")


class RequestedItem(Result):
    item_id: int
    quantity: int


class OrderLineResult(RequestedItem):
    item_name: str
    unit_price: int = Field(description="Đơn giá đã chốt từ Inventory, đơn vị VNĐ.")


class ReservationResult(Result):
    status: Literal["RESERVED", "CONFIRMED", "RELEASED"]
    total_amount: int
    quantities: dict[str, int] = Field(description="Ánh xạ item_id dạng chuỗi sang số suất đã giữ.")
    items: list[OrderLineResult]
    created_at: str | None = None


class OrderResult(Result):
    id: str
    user_id: str
    table_number: int
    items: list[OrderLineResult]
    total_amount: int = Field(description="Tổng tiền VNĐ; có thể bằng 0 nếu chưa xác định được kết quả giữ kho.")
    status: Literal[
        "PENDING", "INVENTORY_UNKNOWN", "PAYMENT_UNKNOWN", "COMPENSATION_PENDING",
        "CONFIRMED", "CANCELLING", "CANCELLED", "PREPARING", "COMPLETED",
    ]
    payment_tx_id: str | None
    correlation_id: str
    created_at: str | None = None
    reason: str | None = None
    requested_items: list[RequestedItem] | None = Field(default=None, description="Dữ liệu yêu cầu đã lưu để phục hồi bước giữ kho.")
    workflow_step: str | None = Field(default=None, description="Bước xử lý đã lưu; dùng khi đối soát hoặc tiếp tục có kiểm soát.")


class TableResult(Result):
    number: int = Field(ge=1, le=100)
    status: Literal['EMPTY', 'OCCUPIED']
    can_order: bool
    is_yours: bool
    active_orders: int = Field(ge=0)
    can_release: bool


class PaymentTransactionResult(Result):
    tx_id: str
    order_id: str
    amount: int
    status: Literal["PENDING", "SUCCESS", "FAILED", "UNKNOWN_TIMEOUT"]
    gateway_ref_id: str | None = None
    created_at: str | None = None
    reason: str | None = None


class GatewayResult(Result):
    status: Literal["PENDING", "SUCCESS", "FAILED"]
    amount: int | None = None
    ready_at: float | None = Field(default=None, description="Unix timestamp kết quả mô phỏng có thể được tra cứu.")
    gateway_ref_id: str | None = None


class NotificationResult(Result):
    status: Literal["DELIVERED"]
    order_id: Any = Field(default=None, description="Giá trị order_id từ body; endpoint mô phỏng hiện nhận JSON object tự do.")


RESPONSE_MODELS = (
    ErrorDetail, HealthResult, PublicUser, RegistrationResult, LoginResponse,
    JWTClaims, StatusUpdated, MenuItemResult, ReservationResult, OrderResult,
    PaymentTransactionResult, GatewayResult, NotificationResult, TableResult,
)


def ref(name: str) -> dict:
    return {"$ref": "#/components/schemas/" + name}


def array_of(name: str) -> dict:
    return {"type": "array", "items": ref(name)}


ERRORS = {
    "400": "Yêu cầu không phù hợp quy tắc hiện tại: thiếu key, mật khẩu sai hoặc chuyển/hủy sai trạng thái.",
    "401": "Thiếu JWT, token không hợp lệ/hết hạn hoặc thông tin đăng nhập không đúng.",
    "403": "Sai vai trò, không phải chủ dữ liệu hoặc token nội bộ không hợp lệ.",
    "404": "Không tìm thấy tài khoản, đơn, món, giao dịch hoặc bản giữ kho cần tra cứu.",
    "409": "Xung đột nghiệp vụ: thiếu suất, payload khác trên cùng key hoặc thao tác đang xử lý.",
    "503": "Dịch vụ phụ thuộc chưa sẵn sàng hoặc bước xử lý chưa hoàn tất. Tra cứu kết quả trước khi quyết định thao tác tiếp.",
    "504": "Dịch vụ phụ thuộc phản hồi quá thời hạn; thao tác có thể đã thực hiện. Tra cứu trạng thái trước khi gửi thao tác khác.",
}


def operation(summary: str, model: str | dict, *, auth: str | None = None,
              role: str | None = None, code: str = "200", errors: tuple[str, ...] = (),
              description: str = "", mock: bool = False, idempotency: bool = False) -> dict:
    return {"summary": summary, "schema": ref(model) if isinstance(model, str) else model,
            "auth": auth, "role": role, "code": code, "errors": errors,
            "description": description, "mock": mock, "idempotency": idempotency}


CONTRACTS = {
    "auth": {
        ("/api/v1/auth/register", "post"): operation(
            "Đăng ký tài khoản khách", "RegistrationResult", code="201", errors=("409",),
            description="Chỉ tạo CUSTOMER. Không cho người đăng ký tự cấp quyền KITCHEN; tên đăng nhập phải duy nhất."),
        ("/api/v1/auth/login", "post"): operation(
            "Đăng nhập và nhận JWT", "LoginResponse", errors=("401",),
            description="Xác minh mật khẩu băm; trả JWT thời hạn 8 giờ và các trường công khai của tài khoản."),
        ("/api/v1/auth/me", "get"): operation(
            "Xem hồ sơ tài khoản hiện tại", "PublicUser", auth="BearerAuth", errors=("401",),
            description="Chỉ trả hồ sơ của chủ token, không trả password_hash."),
        ("/api/v1/auth/me", "patch"): operation(
            "Sửa họ tên của tài khoản hiện tại", "PublicUser", auth="BearerAuth", errors=("401",),
            description="Trim họ tên, không được thay username, user_id hoặc role. Trường ngoài bị từ chối với 422."),
        ("/api/v1/auth/password", "post"): operation(
            "Đổi mật khẩu", "StatusUpdated", auth="BearerAuth", errors=("400", "401"),
            description="Phải đúng mật khẩu hiện tại và mật khẩu mới khác mật khẩu cũ. JWT đã cấp vẫn theo thời hạn ban đầu."),
        ("/api/v1/auth/verify", "get"): operation(
            "Xác minh JWT người dùng", "JWTClaims", auth="BearerAuth", errors=("401",),
            description="Dùng Authorization Bearer, không dùng X-Internal-Token. Trả claims của JWT hợp lệ."),
    },
    "inventory": {
        ("/api/v1/menu", "get"): operation("Lấy thực đơn và số suất còn lại", array_of("MenuItemResult")),
        ("/api/v1/menu/{item_id}/stock", "patch"): operation(
            "Bếp cập nhật số suất", "StatusUpdated", auth="BearerAuth", role="KITCHEN", errors=("401", "403", "404"),
            description="Gán số suất trong khoảng 0–100000 và tăng version; CUSTOMER không được gọi."),
        ("/api/v1/inventory/reserve", "post"): operation(
            "Giữ suất cho đơn", "ReservationResult", auth="InternalToken", errors=("403", "409"),
            description="Một transaction giữ tất cả món hoặc rollback toàn bộ. Cùng order_id và cùng lượng giữ trả bản cũ; payload khác trả 409. Dùng version để tránh tranh suất cuối."),
        ("/api/v1/inventory/reservations/{order_id}", "get"): operation(
            "Tra cứu bản giữ kho theo đơn", "ReservationResult", auth="InternalToken", errors=("403", "404"),
            description="Chỉ đọc dữ liệu đã lưu. Dùng khi Order mất phản hồi reserve; không thay đổi kho."),
        ("/api/v1/inventory/confirm", "post"): operation(
            "Xác nhận suất đã giữ", "ReservationResult", auth="InternalToken", errors=("403", "404", "409"),
            description="Xác nhận RESERVED thành CONFIRMED; gửi lại trả trạng thái hiện có. Bản giữ đã RELEASED không được xác nhận lại."),
        ("/api/v1/inventory/release", "post"): operation(
            "Trả suất đã giữ", "ReservationResult", auth="InternalToken", errors=("403", "404"),
            description="Hoàn kho tối đa một lần theo order_id, dùng khi hủy đơn hoặc bù trừ thanh toán thất bại. Gửi lại bản RELEASED không tăng kho lần nữa."),
    },
    "order": {
        ("/api/v1/tables", "get"): operation(
            "Xem sơ đồ và trạng thái bàn", array_of("TableResult"), auth="BearerAuth", errors=("401",),
            description="Trạng thái tổng hợp mọi tài khoản, không công khai thông tin khách hay đơn. Bàn có đơn hoàn tất vẫn đang dùng cho tới khi nhân viên trả bàn."),
        ("/api/v1/tables/{number}", "patch"): operation(
            "Nhân viên cập nhật bàn", "TableResult", auth="BearerAuth", role="KITCHEN", errors=("401", "403", "409"),
            description="EMPTY trả bàn; OCCUPIED đánh dấu khách đang dùng. Không trả bàn khi còn đơn chưa hoàn tất hoặc chưa đối soát."),
        ("/api/v1/orders", "post"): operation(
            "Tạo đơn và điều phối kho–thanh toán", "OrderResult", auth="BearerAuth", role="CUSTOMER", code="201",
            errors=("400", "401", "403", "409"), mock=True, idempotency=True,
            description="Giữ kho, thanh toán rồi confirm/release. 201 xác nhận đã tạo tài nguyên đơn; phải đọc status nghiệp vụ (có thể chưa rõ kết quả). Gửi lại cùng key/payload không tạo đơn hay khoản thu mới; payload khác cùng key trả 409. Trước khi gửi một đơn mới, dùng đối soát cho đơn chưa rõ."),
        ("/api/v1/orders", "get"): operation(
            "Liệt kê đơn trong phạm vi được phép", array_of("OrderResult"), auth="BearerAuth", errors=("401",),
            description="CUSTOMER chỉ nhận đơn của mình; KITCHEN nhận danh sách đơn để chế biến."),
        ("/api/v1/orders/{oid}", "get"): operation(
            "Xem chi tiết đơn", "OrderResult", auth="BearerAuth", errors=("401", "403", "404"),
            description="CUSTOMER phải là chủ đơn; KITCHEN được xem đơn để thực hiện nghiệp vụ bếp."),
        ("/api/v1/orders/{oid}/status", "patch"): operation(
            "Bếp chuyển trạng thái chế biến", "OrderResult", auth="BearerAuth", role="KITCHEN", errors=("400", "401", "403", "404"),
            description="Chỉ cho CONFIRMED → PREPARING → COMPLETED. Các cặp chuyển khác trả 400."),
        ("/api/v1/orders/{oid}/cancel", "post"): operation(
            "Khách hủy đơn trước chế biến", "OrderResult", auth="BearerAuth", role="CUSTOMER", errors=("400", "401", "403", "404", "503", "504"),
            description="Phải là chủ đơn. CONFIRMED → CANCELLING → CANCELLED; có thể tiếp tục CANCELLING, hủy lại CANCELLED không trả kho trùng. Không hủy khi PREPARING/COMPLETED. Bản demo hoàn kho, không hoàn tiền thật."),
        ("/api/v1/orders/{oid}/reconcile", "post"): operation(
            "Tra cứu và phục hồi kết quả đơn", "OrderResult", auth="BearerAuth", role="CUSTOMER", errors=("401", "403", "404"), mock=True,
            description="Chủ đơn tra cứu bước kho hoặc giao dịch theo mã đơn/tx_id đã lưu; không quyết định thất bại chỉ từ timeout. Có thể cần gọi lại nếu dependency vẫn chưa có kết quả; đọc status trong phản hồi."),
    },
    "payment": {
        ("/api/v1/payments/charge", "post"): operation(
            "Tạo một giao dịch thanh toán cho đơn", "PaymentTransactionResult", auth="InternalToken", errors=("403", "409"), mock=True,
            description="order_id là khóa chống thu trùng, amount phải giữ nguyên. Gọi gateway với timeout 3 giây; nếu kết quả chưa rõ thì trả 504 cùng tx_id để tra cứu, không tự tạo khoản thu mới."),
        ("/api/v1/payments/transactions/{tx_id}/verify", "get"): operation(
            "Đối soát theo mã giao dịch", "PaymentTransactionResult", auth="InternalToken", errors=("403", "404"),
            description="Chỉ tra cứu giao dịch hiện có. Nếu gateway chưa rõ hoặc không kết nối được, giữ trạng thái chưa rõ; không gọi charge lại."),
        ("/api/v1/payments/orders/{order_id}/verify", "get"): operation(
            "Đối soát giao dịch theo mã đơn", "PaymentTransactionResult", auth="InternalToken", errors=("403", "404"),
            description="Dùng khi Order mất phản hồi trước khi nhận tx_id. Chỉ đọc/đối soát giao dịch đã có, không tạo khoản thu. 404 nghĩa Payment chưa có bản ghi cho order_id tại thời điểm tra cứu."),
    },
    "gateway": {
        ("/charge", "post"): operation(
            "Mô phỏng cổng thanh toán", "GatewayResult", auth="InternalToken", errors=("403",), mock=True,
            description="NORMAL thành công sau khoảng 0,2 giây. FAIL trả 402. TIMEOUT chờ 6 giây nhưng kết quả có thể được tra sau khoảng 4 giây. Cùng tx_id dùng kết quả đã lưu."),
        ("/transactions/{tx_id}", "get"): operation(
            "Tra cứu kết quả thanh toán mô phỏng", "GatewayResult", auth="InternalToken", errors=("403",),
            description="Trả PENDING khi chưa có/chưa sẵn sàng, hoặc SUCCESS/FAILED cùng dữ liệu đã lưu."),
        ("/notifications", "post"): operation(
            "Mô phỏng phản hồi thông báo bếp", "NotificationResult", auth="InternalToken", errors=("403",),
            description="Nhận JSON object và phản hồi DELIVERED với order_id; không gửi thông báo thật ra ngoài hệ thống."),
    },
}


def _schema_components() -> dict:
    components = {}
    for model in RESPONSE_MODELS:
        generated = model.model_json_schema(ref_template="#/components/schemas/{model}")
        components.update(generated.pop("$defs", {}))
        components[model.__name__] = generated
    return components


def _header(name: str, description: str, *, required: bool = False, schema: dict | None = None) -> dict:
    return {"name": name, "in": "header", "required": required, "description": description,
            "schema": schema or {"type": "string"}}


def _response(schema: dict, description: str) -> dict:
    return {
        "description": description,
        "content": {"application/json": {"schema": deepcopy(schema)}},
        "headers": {"X-Correlation-ID": {"description": "Mã truy vết của lần gọi.", "schema": {"type": "string"}}},
    }


def install_contract(app: FastAPI, service_name: str) -> None:
    """Enrich the actual routes' OpenAPI after a service registers its endpoints.

    Call once at the bottom of the service module. Repeated calls for the same
    service are harmless. Unknown/undocumented application routes fail schema
    generation rather than silently publishing incomplete output contracts.
    """
    service_name = {"mock_gateway": "gateway", "auth_service": "auth", "inventory_service": "inventory",
                    "order_service": "order", "payment_service": "payment"}.get(service_name, service_name)
    if service_name not in CONTRACTS:
        raise ValueError("Unknown contract service: " + service_name)
    if getattr(app.state, "contract_service", None) == service_name:
        return
    original_openapi = app.openapi
    app.state.contract_service = service_name
    app.openapi_schema = None

    def documented_openapi() -> dict:
        if app.openapi_schema is not None:
            return app.openapi_schema
        schema = original_openapi()
        # FastAPI caches its base document before our coverage checks. Publish
        # only after enrichment succeeds; otherwise a second request could
        # bypass the missing-contract error and expose the incomplete schema.
        app.openapi_schema = None
        schemas = schema.setdefault("components", {}).setdefault("schemas", {})
        schemas.update(_schema_components())
        security_schemes = schema["components"].setdefault("securitySchemes", {})
        security_schemes.update({
            "BearerAuth": {"type": "http", "scheme": "bearer", "bearerFormat": "JWT",
                           "description": "Đăng nhập Auth để nhận JWT; API kiểm tra vai trò và chủ dữ liệu."},
            "InternalToken": {"type": "apiKey", "in": "header", "name": "X-Internal-Token",
                              "description": "Token giữa các dịch vụ từ INTERNAL_TOKEN. Không dùng JWT thay token nội bộ."},
        })
        contracts = CONTRACTS[service_name]
        for path, path_item in schema["paths"].items():
            for method, value in path_item.items():
                if method not in {"get", "post", "patch", "put", "delete", "head", "options"}:
                    continue
                if path == "/health":
                    spec = operation("Kiểm tra tiến trình dịch vụ", "HealthResult",
                                     description="Healthcheck nhẹ; không khẳng định các dịch vụ phụ thuộc đều sẵn sàng.")
                else:
                    spec = contracts.get((path, method))
                    if spec is None:
                        raise RuntimeError(f"Missing published contract for {service_name} {method.upper()} {path}")
                value["summary"] = spec["summary"]
                value["description"] = spec["description"]
                value["tags"] = ["Health" if path == "/health" else service_name.title()]
                value["security"] = [{spec["auth"]: []}] if spec["auth"] else []
                if spec["role"]:
                    value["x-required-role"] = spec["role"]
                    value["description"] += " Vai trò bắt buộc: " + spec["role"] + "."
                parameters = value.setdefault("parameters", [])
                parameters.append(_header("X-Correlation-ID", "Tùy chọn. Nếu thiếu, dịch vụ sinh mã và trả trong response header; truyền tiếp khi gọi dịch vụ khác."))
                if spec["idempotency"]:
                    parameters.append(_header(
                        "X-Idempotency-Key", "Bắt buộc. Giữ nguyên key và payload khi gửi lại; thiếu/key dài quá 128 ký tự trả 400.",
                        required=True, schema={"type": "string", "minLength": 1, "maxLength": 128}))
                if spec["mock"]:
                    parameters.append(_header(
                        "X-Mock-Mode", "Chế độ demo được hỗ trợ. Dùng cùng chế độ khi tiếp tục một đơn chưa rõ kết quả.",
                        schema={"type": "string", "enum": ["NORMAL", "FAIL", "TIMEOUT"], "default": "NORMAL"}))
                responses = value.setdefault("responses", {})
                responses[spec["code"]] = _response(spec["schema"], "Kết quả nghiệp vụ; xem các trường status trong body.")
                for error_code in spec["errors"]:
                    responses[error_code] = _response(ref("ErrorDetail"), ERRORS[error_code])
                if path == "/api/v1/orders" and method == "post":
                    responses["200"] = _response(ref("OrderResult"), "Yêu cầu gửi lại cùng key/payload; trả đơn đã ghi nhận, không thu hay trừ kho trùng.")
                if service_name == "payment" and path == "/api/v1/payments/charge":
                    responses["402"] = _response(ref("PaymentTransactionResult"), "Thanh toán bị từ chối; body là giao dịch FAILED, không phải ErrorDetail.")
                    responses["504"] = _response(ref("PaymentTransactionResult"), "Kết quả chưa rõ hoặc giao dịch đang PENDING; giữ tx_id/order_id để đối soát trước khi thao tác tiếp.")
                if service_name == "gateway" and path == "/charge":
                    responses["402"] = _response(ref("ErrorDetail"), "Payment declined: kịch bản FAIL từ chối thanh toán.")
                for response in responses.values():
                    response.setdefault("headers", {})["X-Correlation-ID"] = {
                        "description": "Mã truy vết của lần gọi.", "schema": {"type": "string"}}
        schema["info"]["description"] = (
            "Bếp Nhà — hợp đồng REST/JSON của dịch vụ " + service_name + ". "
            "Kiểu dữ liệu đầu vào lấy từ mô hình endpoint; đầu ra, lỗi, quyền và header được công bố trong services/common/contracts.py. "
            "Các dữ liệu thuộc phạm vi service; gọi chức năng service khác qua API. Đơn vị giá và số tiền là VNĐ."
        )
        app.openapi_schema = schema
        return schema

    app.openapi = documented_openapi
