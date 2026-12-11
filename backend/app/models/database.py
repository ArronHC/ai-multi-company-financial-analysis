import json
from datetime import date, datetime
from decimal import Decimal
from hashlib import sha256

from sqlalchemy import (
    JSON, Column, MetaData, String, Table, create_engine, event, inspect, select, text
)
from sqlalchemy.engine import make_url
from sqlalchemy.orm import Session, registry, sessionmaker

# The baseline already owns the 40 domain tables. Keep their column types,
# constraints and defaults from the deployed schema on both dialects.
BASE_TABLES = """
org_department sys_role sys_user fin_company sys_data_permission sys_audit_log
data_source etl_batch etl_quality_issue ai_llm_config ai_knowledge_base ai_agent
agent_workflow agent_task fin_account fin_stmt_template fin_account_mapping
fin_statement_header fin_statement fin_reconciliation fin_indicator_def fin_indicator
risk_alert_rule risk_alert risk_score_record qa_session qa_message peer_company
report_template report_doc report_review_log sys_announcement sys_param sys_dict_item
sys_user_scope sys_announcement_read etl_archive_file agent_workflow_run risk_alert_event
peer_disclosure_check
""".split()

JSON_FIELDS = set("""
permissions conn_config field_map raw_payload tools dag_nodes dag_edges structure_config
related_headers ref_accounts calc_detail source_snapshot attribution dimension_detail
controlled_query_spec chart_data citations calc_process fin_summary sections_config
snapshot_meta dag_snapshot trace_log before_val after_val company_ids_json
""".split())


def json_value(value):
    if isinstance(value, Decimal):
        return float(value)
    if isinstance(value, (date, datetime)):
        return value.isoformat()
    raise TypeError(f"Unsupported JSON value {type(value).__name__}")


class Database:
    def __init__(self, database_url):
        url = make_url(database_url)
        if url.drivername in ("postgres", "postgresql"):
            url = url.set(drivername="postgresql+psycopg")
        self.sqlite = url.get_backend_name() == "sqlite"
        self.engine = create_engine(url, pool_pre_ping=True, hide_parameters=True,
                                    json_serializer=lambda value: json.dumps(
                                        value, ensure_ascii=False, allow_nan=False, default=json_value))
        if self.sqlite:
            event.listen(self.engine, "connect", self._sqlite_pragmas)
        self.session = sessionmaker(self.engine, expire_on_commit=False)
        self.mapping = registry()
        self.models = {}

    @staticmethod
    def _sqlite_pragmas(connection, _record):
        connection.execute("PRAGMA foreign_keys = ON")
        connection.execute("PRAGMA busy_timeout = 10000")

    def initialize(self):
        metadata = self.mapping.metadata
        metadata.reflect(self.engine, only=BASE_TABLES)
        if "token_version" not in metadata.tables["sys_user"].c:
            raise RuntimeError("数据库不是 V1.1 基线，请先执行对应的建库脚本")
        # Operational records that have no table in the contractual baseline.
        # Create them in the selected database without altering baseline tables.
        extra = MetaData()
        state = Table("fas_runtime_state", extra,
            Column("kind", String(40), primary_key=True),
            Column("key", String(180), primary_key=True),
            Column("value", JSON, nullable=False),
        )
        with self.engine.begin() as connection:
            if self.sqlite:
                connection.exec_driver_sql("BEGIN IMMEDIATE")
            else:
                connection.execute(text("SELECT pg_advisory_xact_lock(1651342198)"))
            extra.create_all(connection)
        for table in [*metadata.tables.values(), state]:
            model = type("".join(part.title() for part in table.name.split("_")), (), {})
            self.mapping.map_imperatively(model, table)
            self.models[table.name] = model
        from app.services import finance

        finance.migrate_legacy_risk_defaults(self)

    def lock(self, session: Session, namespace: str):
        """Serialize related writes across threads and application processes."""
        if self.sqlite:
            if "write_lock" not in session.info:
                session.connection().exec_driver_sql("BEGIN IMMEDIATE")
                session.info["write_lock"] = True
        else:
            key = int.from_bytes(sha256(namespace.encode()).digest()[:8], "big", signed=True)
            session.execute(text("SELECT pg_advisory_xact_lock(:key)"), {"key": key})


def encode(column, value):
    if value is None or isinstance(column.type, JSON):
        return value
    if isinstance(value, (dict, list)):
        return json.dumps(value, ensure_ascii=False, allow_nan=False, default=json_value)
    if isinstance(value, datetime):
        kind = column.type.python_type
        if kind is str:
            return value.isoformat(sep=" ", timespec="seconds")
        if kind is date:
            return value.date()
        return value
    if isinstance(value, date):
        return value.isoformat() if column.type.python_type is str else value
    if isinstance(value, str) and column.type.python_type is date:
        return date.fromisoformat(value)
    if isinstance(value, str) and column.type.python_type is datetime:
        return datetime.fromisoformat(value)
    return value


def as_dict(row):
    result = {}
    for column in inspect(type(row)).columns:
        value = getattr(row, column.key)
        if column.key in JSON_FIELDS and isinstance(value, str):
            try:
                value = json.loads(value)
            except ValueError:
                pass
        result[column.key] = value
    return result


class Repository:
    def __init__(self, db, session):
        self.db = db
        self.session = session

    def table(self, name):
        return self.db.models[name]

    def query(self, name, **filters):
        model = self.table(name)
        return select(model).filter_by(**filters)

    def all(self, name, **filters):
        return self.session.scalars(self.query(name, **filters)).all()

    def one(self, name, **filters):
        return self.session.scalars(self.query(name, **filters).limit(1)).first()

    def get(self, name, identity):
        return self.session.get(self.table(name), identity)

    @staticmethod
    def fields(model, values):
        columns = inspect(model).columns
        return {key: encode(columns[key], value) for key, value in values.items()}

    def add(self, name, **values):
        model = self.table(name)
        row = model(**self.fields(model, values))
        self.session.add(row)
        self.session.flush()
        return row

    def change(self, row, **values):
        for key, value in self.fields(type(row), values).items():
            setattr(row, key, value)
        self.session.flush()
        return row

    def state(self, kind, key):
        row = self.get("fas_runtime_state", (kind, str(key)))
        return row.value if row else None

    def save_state(self, kind, key, value):
        row = self.get("fas_runtime_state", (kind, str(key)))
        if row:
            return self.change(row, value=value)
        return self.add("fas_runtime_state", kind=kind, key=str(key), value=value)

    def delete_state(self, kind, key):
        row = self.get("fas_runtime_state", (kind, str(key)))
        if row:
            self.session.delete(row)

    def lock(self, namespace):
        self.db.lock(self.session, namespace)

