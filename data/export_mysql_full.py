"""Export the complete V2.0 MySQL 8.0 DDL + full 90-statement real financial dataset
from `docs/db_design/sql/ai_fas_mysql.sql` and `data/ai_fas_real.db`
into `docs/db_design/sql/ai_fas_mysql_full.sql`.
"""
from __future__ import annotations

import sqlite3
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
MYSQL_DDL_PATH = ROOT / "docs" / "db_design" / "sql" / "ai_fas_mysql.sql"
SQLITE_DB_PATH = ROOT / "data" / "ai_fas_real.db"
OUTPUT_PATH = ROOT / "docs" / "db_design" / "sql" / "ai_fas_mysql_full.sql"

TABLE_ORDER = [
    "org_department",
    "sys_role",
    "sys_user",
    "fin_company",
    "sys_user_scope",
    "data_source",
    "sys_data_permission",
    "etl_batch",
    "etl_quality_issue",
    "etl_archive_file",
    "ai_llm_config",
    "ai_knowledge_base",
    "ai_agent",
    "agent_workflow",
    "agent_workflow_run",
    "agent_task",
    "fin_account",
    "fin_stmt_template",
    "fin_account_mapping",
    "fin_statement_header",
    "fin_statement",
    "fin_reconciliation",
    "fin_indicator_def",
    "fin_indicator",
    "risk_alert_rule",
    "risk_alert",
    "risk_alert_event",
    "risk_score_record",
    "qa_session",
    "qa_message",
    "peer_company",
    "peer_disclosure_check",
    "report_template",
    "report_doc",
    "report_review_log",
    "sys_announcement",
    "sys_announcement_read",
    "sys_param",
    "sys_dict_item",
    "sys_audit_log",
]


def sql_literal(val: object) -> str:
    if val is None:
        return "NULL"
    if isinstance(val, bool):
        return "1" if val else "0"
    if isinstance(val, int):
        return str(val)
    if isinstance(val, float):
        return repr(val)
    text = str(val)
    escaped = (
        text.replace("\\", "\\\\")
        .replace("'", "\\'")
        .replace("\r", "\\r")
        .replace("\n", "\\n")
        .replace("\x00", "")
    )
    return f"'{escaped}'"


def main() -> None:
    if not MYSQL_DDL_PATH.exists():
        raise FileNotFoundError(f"MySQL DDL not found: {MYSQL_DDL_PATH}")
    if not SQLITE_DB_PATH.exists():
        raise FileNotFoundError(f"SQLite DB not found: {SQLITE_DB_PATH}")

    ddl_text = MYSQL_DDL_PATH.read_text(encoding="utf-8-sig")
    marker = "-- V2.0 标准元数据初始化"
    idx = ddl_text.find(marker)
    if idx == -1:
        raise RuntimeError(f"Marker not found in {MYSQL_DDL_PATH}: {marker}")
    # Keep header comment + all 40 CREATE TABLE statements up to the marker's preceding divider
    section_start = ddl_text.rfind("-- =============", 0, idx)
    ddl_head = ddl_text[: section_start if section_start != -1 else idx].rstrip()

    conn = sqlite3.connect(SQLITE_DB_PATH)
    conn.row_factory = sqlite3.Row
    cur = conn.cursor()

    lines: list[str] = [
        ddl_head,
        "",
        "-- =============================================================================",
        "-- V2.0 全量真实业务数据导出（由 data/export_mysql_full.py 从 data/ai_fas_real.db 自动生成）",
        "-- 包含 40 张业务表结构与全量元数据、5 家 A 股真实上市公司、90 份生效合并财报、1,140 条明细、90 条勾稽与 420 条指标",
        "-- =============================================================================",
        "",
    ]

    summary: dict[str, int] = {}
    try:
        for table in TABLE_ORDER:
            cols = [r[1] for r in cur.execute(f'PRAGMA table_info("{table}")').fetchall()]
            rows = cur.execute(f'SELECT * FROM "{table}"').fetchall()
            summary[table] = len(rows)
            if not rows:
                continue
            col_sql = ", ".join(f"`{c}`" for c in cols)
            lines.append(f"-- Table: {table} ({len(rows)} rows)")
            batch_size = 50
            for start in range(0, len(rows), batch_size):
                chunk = rows[start : start + batch_size]
                values_sql = ",\n  ".join(
                    "(" + ", ".join(sql_literal(row[c]) for c in cols) + ")"
                    for row in chunk
                )
                lines.append(f"INSERT INTO `{table}` ({col_sql}) VALUES\n  {values_sql};")
            lines.append("")
    finally:
        conn.close()

    lines.append("SET FOREIGN_KEY_CHECKS = 1;")
    lines.append("")

    OUTPUT_PATH.write_text("\n".join(lines), encoding="utf-8")
    total_rows = sum(summary.values())
    print(
        f"Exported full MySQL dump: {OUTPUT_PATH} ({OUTPUT_PATH.stat().st_size:,} bytes)\n"
        f"  Tables exported: {len(TABLE_ORDER)}, Total rows: {total_rows}\n"
        f"  fin_company={summary['fin_company']}, fin_indicator_def={summary['fin_indicator_def']}, "
        f"fin_statement_header={summary['fin_statement_header']}, fin_statement={summary['fin_statement']}, "
        f"fin_reconciliation={summary['fin_reconciliation']}, fin_indicator={summary['fin_indicator']}"
    )


if __name__ == "__main__":
    main()
