import logging

from app.models.database import Repository
from .masking import sanitize
from .security import now

logger = logging.getLogger(__name__)

MODULES = {
    "auth": "M1", "users": "M1", "departments": "M1", "roles": "M1", "data-permissions": "M1",
    "audit-logs": "M1", "data-sources": "M2", "etl-batches": "M2", "quality-issues": "M2",
    "archives": "M2", "agents": "M3", "knowledge-bases": "M3", "llm-configs": "M3",
    "workflows": "M3", "agent-tasks": "M3", "statement-templates": "M4", "account-mappings": "M4",
    "statement-versions": "M4", "indicators": "M5", "indicator-definitions": "M5",
    "indicator-runs": "M5", "alert-rules": "M6", "alerts": "M6", "risk-scores": "M6",
    "qa-sessions": "M7", "qa-messages": "M7", "peers": "M8", "benchmarks": "M8",
    "comparisons": "M8", "disclosure-checks": "M8", "report-templates": "M9", "reports": "M9",
    "companies": "M10", "overview": "M10",
}


def persist_audit(ctx, status, message=""):
    request = ctx.request
    route = request.scope["route"].path
    resource = route.split("/")[3]
    fields = dict(ctx.audit_fields)
    action = fields.pop("action_type", request.method.lower())
    company = fields.pop("company_id", None)
    if company is not None:
        fields["after_val"] = {"company_id": company, **(fields.get("after_val") or {})}
    reason = fields.get("change_reason") or ""
    if len(reason) > 255:
        fields["after_val"] = {**(fields.get("after_val") or {}), "full_change_reason": reason}
        fields["change_reason"] = reason[:255]
    uid, username = ctx.actor or (None, "anonymous")
    try:
        with ctx.db.session() as session:
            repo = Repository(ctx.db, session)
            repo.add("sys_audit_log", operator_id=uid, operator_name=username,
                     module_code=MODULES.get(resource, "M10"), action_type=action,
                     target_type=resource, target_name=route, source_ip=request.client.host if request.client else "",
                     result_status=int(status < 400), error_msg=message[:400], created_at=now(),
                     **sanitize(fields, ctx.policies))
            session.commit()
    except Exception:
        logger.exception("审计写入失败 request_id=%s", request.state.request_id)
        raise

