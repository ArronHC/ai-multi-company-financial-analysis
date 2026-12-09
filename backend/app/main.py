from contextlib import asynccontextmanager
from uuid import uuid4

from fastapi import FastAPI, Request
from fastapi.middleware.cors import CORSMiddleware
from starlette.exceptions import HTTPException

from app.api.base import failure, ok
from app.core.config import Settings
from app.models.database import Database


def create_app(settings: Settings | None = None):
    from app.api import administration, agents, finance, intelligence, portal, sources, statements
    from app.services.sources import scheduler

    settings = settings or Settings()

    @asynccontextmanager
    async def lifespan(application):
        db = Database(settings.database_url)
        db.initialize()
        application.state.db = db
        try:
            async with scheduler(db, settings):
                yield
        finally:
            db.engine.dispose()

    application = FastAPI(title="上市公司财务分析与总览系统", version="2.0", lifespan=lifespan)
    application.state.settings = settings
    application.add_middleware(CORSMiddleware, allow_origins=list(settings.cors_origins),
                               allow_methods=["GET", "POST", "PUT", "OPTIONS"],
                               allow_headers=["Authorization", "Content-Type"], expose_headers=["X-Request-Id"])

    @application.middleware("http")
    async def request_identity(request: Request, call_next):
        request.state.request_id = uuid4().hex
        try:
            response = await call_next(request)
        except Exception:
            response = failure(500, "服务器处理请求时发生错误")
        response.headers["X-Request-Id"] = request.state.request_id
        return response

    @application.exception_handler(HTTPException)
    async def http_error(_request, error):
        return failure(error.status_code, "接口不存在" if error.status_code == 404 else "请求方法不受支持")

    @application.get("/health")
    def health():
        return ok({"status": "healthy"})

    for module in (administration, sources, agents, statements, finance, intelligence, portal):
        application.include_router(module.routes, prefix="/api/v1")
    return application


app = create_app()

