import logging
from decimal import Decimal

from fastapi import APIRouter, Request
from fastapi.exceptions import RequestValidationError
from fastapi.responses import JSONResponse
from fastapi.routing import APIRoute
from sqlalchemy.exc import DataError, IntegrityError, OperationalError
from starlette.exceptions import HTTPException

from app.core.access import Context
from app.core.audit import persist_audit
from app.core.errors import DomainError
from app.schemas.common import Envelope

logger = logging.getLogger(__name__)


def api_numbers(value):
    if isinstance(value, Decimal):
        return float(value)
    if isinstance(value, dict):
        return {key: api_numbers(item) for key, item in value.items()}
    if isinstance(value, list):
        return [api_numbers(item) for item in value]
    return value


def ok(data=None):
    return Envelope(data=api_numbers(data))


def failure(status, message):
    return JSONResponse(status_code=status, content={"code": status, "message": message, "data": None})


class TransactionRoute(APIRoute):
    def get_route_handler(self):
        inner = super().get_route_handler()

        async def handler(request: Request):
            with request.app.state.db.session() as session:
                ctx = request.state.context = Context(request, session)
                try:
                    response = await inner(request)
                    session.commit()
                except DomainError as error:
                    session.rollback()
                    if error.status == 403 or request.method != "GET":
                        persist_audit(ctx, error.status, error.message)
                    return failure(error.status, error.message)
                except RequestValidationError:
                    session.rollback()
                    return failure(422, "请求参数缺失或格式不正确")
                except HTTPException as error:
                    session.rollback()
                    return failure(error.status_code, "请求不符合接口要求")
                except IntegrityError:
                    session.rollback()
                    persist_audit(ctx, 409, "数据冲突")
                    return failure(409, "数据已存在、已变更或存在关联冲突")
                except DataError:
                    session.rollback()
                    return failure(400, "字段长度或数值范围超出数据库允许范围")
                except OperationalError as error:
                    session.rollback()
                    if "locked" in str(error.orig).lower() or getattr(error.orig, "sqlstate", None) in {"40001", "40P01"}:
                        return failure(409, "数据正在更新，请刷新后重试")
                    logger.error("数据库操作失败 request_id=%s type=%s", request.state.request_id, type(error.orig).__name__)
                    return failure(500, "数据库操作失败")
                except Exception as error:
                    session.rollback()
                    logger.error("接口处理失败 request_id=%s type=%s", request.state.request_id, type(error).__name__)
                    return failure(500, "服务器处理请求时发生错误")
            if request.method != "GET" or ctx.audit_fields.get("action_type"):
                try:
                    persist_audit(ctx, response.status_code)
                except Exception:
                    logger.error("业务已提交但审计写入失败 request_id=%s", request.state.request_id)
            return response

        return handler


def router(*, tags):
    return APIRouter(route_class=TransactionRoute, tags=tags, responses={
        status: {"model": Envelope} for status in (400, 401, 403, 404, 409, 422, 429, 500)
    })


def data(ctx, value, **options):
    options.setdefault("company", ctx.audit_fields.get("company_id"))
    return ok(ctx.output(value, **options))

