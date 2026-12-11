-- =============================================================================
-- 《基于AI智能体的多上市公司财务报表总览与分析系统》SQLite 3 建表与初始化脚本 (V2.0)
-- 基准依据：SRS V2.0 + CR-01（部分唯一索引约束）+ CR-02（多真实上市公司总览分析）
-- 表数量：40 张 | 可由 Python sqlite3 零错误一次性建表并通过完整性与外键校验
-- =============================================================================

PRAGMA foreign_keys = OFF;
BEGIN TRANSACTION;

DROP TABLE IF EXISTS "peer_disclosure_check";
DROP TABLE IF EXISTS "risk_alert_event";
DROP TABLE IF EXISTS "agent_workflow_run";
DROP TABLE IF EXISTS "etl_archive_file";
DROP TABLE IF EXISTS "sys_announcement_read";
DROP TABLE IF EXISTS "sys_user_scope";
DROP TABLE IF EXISTS "sys_dict_item";
DROP TABLE IF EXISTS "sys_param";
DROP TABLE IF EXISTS "sys_announcement";
DROP TABLE IF EXISTS "report_review_log";
DROP TABLE IF EXISTS "report_doc";
DROP TABLE IF EXISTS "report_template";
DROP TABLE IF EXISTS "peer_company";
DROP TABLE IF EXISTS "qa_message";
DROP TABLE IF EXISTS "qa_session";
DROP TABLE IF EXISTS "risk_score_record";
DROP TABLE IF EXISTS "risk_alert";
DROP TABLE IF EXISTS "risk_alert_rule";
DROP TABLE IF EXISTS "fin_indicator";
DROP TABLE IF EXISTS "fin_indicator_def";
DROP TABLE IF EXISTS "fin_reconciliation";
DROP TABLE IF EXISTS "fin_statement";
DROP TABLE IF EXISTS "fin_statement_header";
DROP TABLE IF EXISTS "fin_account_mapping";
DROP TABLE IF EXISTS "fin_stmt_template";
DROP TABLE IF EXISTS "fin_account";
DROP TABLE IF EXISTS "agent_task";
DROP TABLE IF EXISTS "agent_workflow";
DROP TABLE IF EXISTS "ai_agent";
DROP TABLE IF EXISTS "ai_knowledge_base";
DROP TABLE IF EXISTS "ai_llm_config";
DROP TABLE IF EXISTS "etl_quality_issue";
DROP TABLE IF EXISTS "etl_batch";
DROP TABLE IF EXISTS "sys_data_permission";
DROP TABLE IF EXISTS "data_source";
DROP TABLE IF EXISTS "sys_audit_log";
DROP TABLE IF EXISTS "fin_company";
DROP TABLE IF EXISTS "sys_user";
DROP TABLE IF EXISTS "sys_role";
DROP TABLE IF EXISTS "org_department";

-- [M1 用户与权限管理] 组织架构表 (org_department)
CREATE TABLE "org_department" (
  "dept_id" INTEGER PRIMARY KEY AUTOINCREMENT,
  "dept_code" TEXT NOT NULL,
  "dept_name" TEXT NOT NULL,
  "parent_id" INTEGER DEFAULT NULL,
  "manager_id" INTEGER DEFAULT NULL,
  "level" INTEGER NOT NULL DEFAULT 1,
  "status" INTEGER NOT NULL DEFAULT 1,
  "is_deleted" INTEGER NOT NULL DEFAULT 0,
  "created_at" TEXT NOT NULL DEFAULT (datetime('now', 'localtime')),
  "updated_at" TEXT NOT NULL DEFAULT (datetime('now', 'localtime')),
  CONSTRAINT "uq_org_dept_code" UNIQUE ("dept_code"),
  CONSTRAINT "fk_org_department_parent_id" FOREIGN KEY ("parent_id") REFERENCES "org_department" ("dept_id") ON DELETE SET NULL,
  CONSTRAINT "fk_org_department_manager_id" FOREIGN KEY ("manager_id") REFERENCES "sys_user" ("user_id") ON DELETE SET NULL
);
CREATE INDEX "idx_org_dept_parent" ON "org_department" ("parent_id");

-- [M1 用户与权限管理] 角色权限表 (sys_role)
CREATE TABLE "sys_role" (
  "role_id" INTEGER PRIMARY KEY AUTOINCREMENT,
  "role_code" TEXT NOT NULL,
  "role_name" TEXT NOT NULL,
  "description" TEXT,
  "permissions" TEXT DEFAULT NULL,
  "status" INTEGER NOT NULL DEFAULT 1,
  "created_at" TEXT NOT NULL DEFAULT (datetime('now', 'localtime')),
  "updated_at" TEXT NOT NULL DEFAULT (datetime('now', 'localtime')),
  CONSTRAINT "uq_sys_role_code" UNIQUE ("role_code")
);

-- [M1 用户与权限管理] 用户表 (sys_user)
CREATE TABLE "sys_user" (
  "user_id" INTEGER PRIMARY KEY AUTOINCREMENT,
  "username" TEXT NOT NULL,
  "real_name" TEXT NOT NULL,
  "email" TEXT DEFAULT NULL,
  "password_hash" TEXT NOT NULL,
  "salt" TEXT NOT NULL,
  "role_id" INTEGER NOT NULL,
  "role_code" TEXT NOT NULL,
  "dept_id" INTEGER DEFAULT NULL,
  "job_title" TEXT,
  "status" INTEGER NOT NULL DEFAULT 1,
  "fail_count" INTEGER NOT NULL DEFAULT 0,
  "locked_until" TEXT DEFAULT NULL,
  "last_login_at" TEXT DEFAULT NULL,
  "token_version" INTEGER NOT NULL DEFAULT 1,
  "is_deleted" INTEGER NOT NULL DEFAULT 0,
  "created_at" TEXT NOT NULL DEFAULT (datetime('now', 'localtime')),
  "updated_at" TEXT NOT NULL DEFAULT (datetime('now', 'localtime')),
  CONSTRAINT "uq_sys_user_username" UNIQUE ("username"),
  CONSTRAINT "uq_sys_user_email" UNIQUE ("email"),
  CONSTRAINT "fk_sys_user_role_id" FOREIGN KEY ("role_id") REFERENCES "sys_role" ("role_id") ON DELETE RESTRICT,
  CONSTRAINT "fk_sys_user_dept_id" FOREIGN KEY ("dept_id") REFERENCES "org_department" ("dept_id") ON DELETE SET NULL
);
CREATE INDEX "idx_sys_user_dept" ON "sys_user" ("dept_id");
CREATE INDEX "idx_sys_user_role" ON "sys_user" ("role_code");

-- [M1 用户与权限管理] 上市公司主体与档案表 (fin_company)
CREATE TABLE "fin_company" (
  "company_id" INTEGER PRIMARY KEY AUTOINCREMENT,
  "company_code" TEXT NOT NULL,
  "company_name" TEXT NOT NULL,
  "stock_code" TEXT,
  "industry_code" TEXT NOT NULL,
  "base_currency" TEXT NOT NULL DEFAULT 'CNY',
  "is_demo" INTEGER NOT NULL DEFAULT 0,
  "status" INTEGER NOT NULL DEFAULT 1,
  "exchange" TEXT DEFAULT NULL,
  "industry_name" TEXT DEFAULT NULL,
  "market_segment" TEXT DEFAULT NULL,
  "is_watchlist" INTEGER NOT NULL DEFAULT 1,
  "data_provider" TEXT NOT NULL DEFAULT 'eastmoney',
  "company_profile" TEXT DEFAULT NULL,
  "created_at" TEXT NOT NULL DEFAULT (datetime('now', 'localtime')),
  "updated_at" TEXT NOT NULL DEFAULT (datetime('now', 'localtime')),
  CONSTRAINT "uq_fin_company_code" UNIQUE ("company_code")
);

-- [M1 用户与权限管理] 操作审计日志表 (sys_audit_log)
CREATE TABLE "sys_audit_log" (
  "log_id" INTEGER PRIMARY KEY AUTOINCREMENT,
  "operator_id" INTEGER DEFAULT NULL,
  "operator_name" TEXT NOT NULL,
  "module_code" TEXT NOT NULL,
  "action_type" TEXT NOT NULL,
  "target_type" TEXT,
  "target_id" TEXT,
  "target_name" TEXT,
  "prompt_summary" TEXT DEFAULT NULL,
  "output_summary" TEXT DEFAULT NULL,
  "before_val" TEXT DEFAULT NULL,
  "after_val" TEXT DEFAULT NULL,
  "change_reason" TEXT,
  "source_ip" TEXT,
  "result_status" INTEGER NOT NULL DEFAULT 1,
  "error_msg" TEXT,
  "created_at" TEXT NOT NULL DEFAULT (datetime('now', 'localtime')),
  CONSTRAINT "fk_sys_audit_log_operator_id" FOREIGN KEY ("operator_id") REFERENCES "sys_user" ("user_id") ON DELETE SET NULL
);
CREATE INDEX "idx_audit_operator_time" ON "sys_audit_log" ("operator_id", "created_at");
CREATE INDEX "idx_audit_module" ON "sys_audit_log" ("module_code", "created_at");

-- [M2 财务数据采集与接入管理] 数据源配置表 (data_source)
CREATE TABLE "data_source" (
  "source_id" INTEGER PRIMARY KEY AUTOINCREMENT,
  "source_code" TEXT NOT NULL,
  "source_name" TEXT NOT NULL,
  "source_type" TEXT NOT NULL,
  "company_id" INTEGER NOT NULL,
  "conn_config" TEXT NOT NULL,
  "extract_freq" TEXT,
  "retry_times" INTEGER NOT NULL DEFAULT 3,
  "retry_interval_sec" INTEGER NOT NULL DEFAULT 60,
  "field_map" TEXT DEFAULT NULL,
  "clean_strategy" TEXT DEFAULT 'standard',
  "status" INTEGER NOT NULL DEFAULT 0,
  "last_sync_at" TEXT DEFAULT NULL,
  "quality_score" NUMERIC DEFAULT NULL,
  "operator_id" INTEGER DEFAULT NULL,
  "is_deleted" INTEGER NOT NULL DEFAULT 0,
  "created_at" TEXT NOT NULL DEFAULT (datetime('now', 'localtime')),
  "updated_at" TEXT NOT NULL DEFAULT (datetime('now', 'localtime')),
  CONSTRAINT "uq_data_source_code" UNIQUE ("source_code"),
  CONSTRAINT "fk_data_source_company_id" FOREIGN KEY ("company_id") REFERENCES "fin_company" ("company_id") ON DELETE RESTRICT,
  CONSTRAINT "fk_data_source_operator_id" FOREIGN KEY ("operator_id") REFERENCES "sys_user" ("user_id") ON DELETE SET NULL
);
CREATE INDEX "idx_data_source_company" ON "data_source" ("company_id");

-- [M1 用户与权限管理] 数据源权限与脱敏策略表 (sys_data_permission)
CREATE TABLE "sys_data_permission" (
  "perm_id" INTEGER PRIMARY KEY AUTOINCREMENT,
  "role_code" TEXT NOT NULL,
  "company_id" INTEGER NOT NULL,
  "source_id" INTEGER DEFAULT NULL,
  "dept_id" INTEGER DEFAULT NULL,
  "field_name" TEXT NOT NULL,
  "mask_rule" TEXT NOT NULL,
  "access_scope" TEXT NOT NULL DEFAULT 'read',
  "status" INTEGER NOT NULL DEFAULT 1,
  "updated_by" INTEGER DEFAULT NULL,
  "created_at" TEXT NOT NULL DEFAULT (datetime('now', 'localtime')),
  "updated_at" TEXT NOT NULL DEFAULT (datetime('now', 'localtime')),
  CONSTRAINT "fk_sys_data_permission_company_id" FOREIGN KEY ("company_id") REFERENCES "fin_company" ("company_id") ON DELETE RESTRICT,
  CONSTRAINT "fk_sys_data_permission_source_id" FOREIGN KEY ("source_id") REFERENCES "data_source" ("source_id") ON DELETE SET NULL,
  CONSTRAINT "fk_sys_data_permission_dept_id" FOREIGN KEY ("dept_id") REFERENCES "org_department" ("dept_id") ON DELETE SET NULL,
  CONSTRAINT "fk_sys_data_permission_updated_by" FOREIGN KEY ("updated_by") REFERENCES "sys_user" ("user_id") ON DELETE SET NULL
);
CREATE INDEX "idx_perm_role_company" ON "sys_data_permission" ("role_code", "company_id");

-- [M2 财务数据采集与接入管理] 数据抽取与归档批次表 (etl_batch)
CREATE TABLE "etl_batch" (
  "batch_id" INTEGER PRIMARY KEY AUTOINCREMENT,
  "batch_no" TEXT NOT NULL,
  "source_id" INTEGER NOT NULL,
  "trigger_type" TEXT NOT NULL DEFAULT 'manual',
  "trigger_user_id" INTEGER DEFAULT NULL,
  "upstream_batch_id" INTEGER DEFAULT NULL,
  "total_rows" INTEGER NOT NULL DEFAULT 0,
  "success_rows" INTEGER NOT NULL DEFAULT 0,
  "error_rows" INTEGER NOT NULL DEFAULT 0,
  "missing_rate" NUMERIC NOT NULL DEFAULT 0.00,
  "quality_score" NUMERIC DEFAULT NULL,
  "is_blocked" INTEGER NOT NULL DEFAULT 0,
  "archive_status" INTEGER NOT NULL DEFAULT 1,
  "retain_until" TEXT DEFAULT NULL,
  "status" INTEGER NOT NULL DEFAULT 0,
  "started_at" TEXT DEFAULT NULL,
  "finished_at" TEXT DEFAULT NULL,
  "next_run_at" TEXT DEFAULT NULL,
  "error_msg" TEXT,
  "created_at" TEXT NOT NULL DEFAULT (datetime('now', 'localtime')),
  CONSTRAINT "uq_etl_batch_no" UNIQUE ("batch_no"),
  CONSTRAINT "fk_etl_batch_source_id" FOREIGN KEY ("source_id") REFERENCES "data_source" ("source_id") ON DELETE RESTRICT,
  CONSTRAINT "fk_etl_batch_trigger_user_id" FOREIGN KEY ("trigger_user_id") REFERENCES "sys_user" ("user_id") ON DELETE SET NULL,
  CONSTRAINT "fk_etl_batch_upstream_batch_id" FOREIGN KEY ("upstream_batch_id") REFERENCES "etl_batch" ("batch_id") ON DELETE SET NULL
);
CREATE INDEX "idx_etl_batch_source" ON "etl_batch" ("source_id", "created_at");

-- [M2 财务数据采集与接入管理] 数据质量问题明细表 (etl_quality_issue)
CREATE TABLE "etl_quality_issue" (
  "issue_id" INTEGER PRIMARY KEY AUTOINCREMENT,
  "batch_id" INTEGER NOT NULL,
  "row_no" INTEGER NOT NULL,
  "account_name" TEXT,
  "raw_payload" TEXT DEFAULT NULL,
  "issue_type" TEXT NOT NULL,
  "issue_desc" TEXT NOT NULL,
  "severity" INTEGER NOT NULL DEFAULT 1,
  "handle_status" INTEGER NOT NULL DEFAULT 0,
  "handler_id" INTEGER DEFAULT NULL,
  "created_at" TEXT NOT NULL DEFAULT (datetime('now', 'localtime')),
  "updated_at" TEXT NOT NULL DEFAULT (datetime('now', 'localtime')),
  CONSTRAINT "fk_etl_quality_issue_batch_id" FOREIGN KEY ("batch_id") REFERENCES "etl_batch" ("batch_id") ON DELETE CASCADE,
  CONSTRAINT "fk_etl_quality_issue_handler_id" FOREIGN KEY ("handler_id") REFERENCES "sys_user" ("user_id") ON DELETE SET NULL
);
CREATE INDEX "idx_quality_batch" ON "etl_quality_issue" ("batch_id", "handle_status");

-- [M3 AI智能体管理与编排] 大模型服务配置表 (ai_llm_config)
CREATE TABLE "ai_llm_config" (
  "llm_id" INTEGER PRIMARY KEY AUTOINCREMENT,
  "provider_code" TEXT NOT NULL,
  "provider_name" TEXT NOT NULL,
  "model_name" TEXT NOT NULL,
  "api_endpoint" TEXT,
  "api_key_enc" TEXT,
  "is_primary" INTEGER NOT NULL DEFAULT 0,
  "fallback_llm_id" INTEGER DEFAULT NULL,
  "timeout_ms" INTEGER NOT NULL DEFAULT 30000,
  "connectivity_status" INTEGER NOT NULL DEFAULT 1,
  "status" INTEGER NOT NULL DEFAULT 1,
  "operator_id" INTEGER DEFAULT NULL,
  "created_at" TEXT NOT NULL DEFAULT (datetime('now', 'localtime')),
  "updated_at" TEXT NOT NULL DEFAULT (datetime('now', 'localtime')),
  CONSTRAINT "uq_llm_provider_model" UNIQUE ("provider_code", "model_name"),
  CONSTRAINT "fk_ai_llm_config_fallback_llm_id" FOREIGN KEY ("fallback_llm_id") REFERENCES "ai_llm_config" ("llm_id") ON DELETE SET NULL,
  CONSTRAINT "fk_ai_llm_config_operator_id" FOREIGN KEY ("operator_id") REFERENCES "sys_user" ("user_id") ON DELETE SET NULL
);

-- [M3 AI智能体管理与编排] 领域知识库与文档表 (ai_knowledge_base)
CREATE TABLE "ai_knowledge_base" (
  "kb_id" INTEGER PRIMARY KEY AUTOINCREMENT,
  "kb_code" TEXT NOT NULL,
  "kb_name" TEXT NOT NULL,
  "doc_title" TEXT NOT NULL,
  "doc_file_name" TEXT,
  "doc_content" TEXT DEFAULT NULL,
  "top_k" INTEGER NOT NULL DEFAULT 5,
  "index_status" INTEGER NOT NULL DEFAULT 0,
  "version" TEXT NOT NULL DEFAULT 'V1.0',
  "indexed_at" TEXT DEFAULT NULL,
  "operator_id" INTEGER DEFAULT NULL,
  "is_deleted" INTEGER NOT NULL DEFAULT 0,
  "created_at" TEXT NOT NULL DEFAULT (datetime('now', 'localtime')),
  "updated_at" TEXT NOT NULL DEFAULT (datetime('now', 'localtime')),
  CONSTRAINT "uq_kb_code" UNIQUE ("kb_code"),
  CONSTRAINT "fk_ai_knowledge_base_operator_id" FOREIGN KEY ("operator_id") REFERENCES "sys_user" ("user_id") ON DELETE SET NULL
);

-- [M3 AI智能体管理与编排] AI智能体表 (ai_agent)
CREATE TABLE "ai_agent" (
  "agent_id" INTEGER PRIMARY KEY AUTOINCREMENT,
  "agent_code" TEXT NOT NULL,
  "agent_name" TEXT NOT NULL,
  "agent_type" TEXT NOT NULL,
  "llm_id" INTEGER DEFAULT NULL,
  "model_provider" TEXT,
  "model_name" TEXT,
  "tools" TEXT DEFAULT NULL,
  "prompt_tpl" TEXT DEFAULT NULL,
  "prompt_version" TEXT NOT NULL DEFAULT 'V1.0',
  "kb_id" INTEGER DEFAULT NULL,
  "status" INTEGER NOT NULL DEFAULT 0,
  "timeout_ms" INTEGER NOT NULL DEFAULT 60000,
  "operator_id" INTEGER DEFAULT NULL,
  "is_deleted" INTEGER NOT NULL DEFAULT 0,
  "created_at" TEXT NOT NULL DEFAULT (datetime('now', 'localtime')),
  "updated_at" TEXT NOT NULL DEFAULT (datetime('now', 'localtime')),
  CONSTRAINT "uq_ai_agent_code" UNIQUE ("agent_code"),
  CONSTRAINT "fk_ai_agent_llm_id" FOREIGN KEY ("llm_id") REFERENCES "ai_llm_config" ("llm_id") ON DELETE SET NULL,
  CONSTRAINT "fk_ai_agent_kb_id" FOREIGN KEY ("kb_id") REFERENCES "ai_knowledge_base" ("kb_id") ON DELETE SET NULL,
  CONSTRAINT "fk_ai_agent_operator_id" FOREIGN KEY ("operator_id") REFERENCES "sys_user" ("user_id") ON DELETE SET NULL
);
CREATE INDEX "idx_ai_agent_type" ON "ai_agent" ("agent_type", "status");

-- [M3 AI智能体管理与编排] 智能体编排工作流表 (agent_workflow)
CREATE TABLE "agent_workflow" (
  "workflow_id" INTEGER PRIMARY KEY AUTOINCREMENT,
  "workflow_code" TEXT NOT NULL,
  "workflow_name" TEXT NOT NULL,
  "trigger_mode" TEXT NOT NULL DEFAULT 'manual',
  "dag_nodes" TEXT NOT NULL,
  "dag_edges" TEXT NOT NULL,
  "is_acyclic_verified" INTEGER NOT NULL DEFAULT 0,
  "revision" INTEGER NOT NULL DEFAULT 1,
  "status" INTEGER NOT NULL DEFAULT 1,
  "operator_id" INTEGER DEFAULT NULL,
  "created_at" TEXT NOT NULL DEFAULT (datetime('now', 'localtime')),
  "updated_at" TEXT NOT NULL DEFAULT (datetime('now', 'localtime')),
  CONSTRAINT "uq_workflow_code" UNIQUE ("workflow_code"),
  CONSTRAINT "fk_agent_workflow_operator_id" FOREIGN KEY ("operator_id") REFERENCES "sys_user" ("user_id") ON DELETE SET NULL
);

-- [M3 AI智能体管理与编排] 智能体任务执行日志表 (agent_task)
CREATE TABLE "agent_task" (
  "task_id" INTEGER PRIMARY KEY AUTOINCREMENT,
  "task_no" TEXT NOT NULL,
  "agent_id" INTEGER NOT NULL,
  "workflow_id" INTEGER DEFAULT NULL,
  "run_id" INTEGER DEFAULT NULL,
  "node_id" TEXT DEFAULT NULL,
  "attempt_no" INTEGER NOT NULL DEFAULT 1,
  "parent_task_id" INTEGER DEFAULT NULL,
  "agent_version" TEXT DEFAULT 'V1.0',
  "input_summary" TEXT DEFAULT NULL,
  "output_summary" TEXT DEFAULT NULL,
  "status" INTEGER NOT NULL DEFAULT 0,
  "cost_tokens" INTEGER NOT NULL DEFAULT 0,
  "elapsed_ms" INTEGER NOT NULL DEFAULT 0,
  "actual_model" TEXT DEFAULT NULL,
  "exec_mode" TEXT NOT NULL DEFAULT 'llm',
  "fallback_reason" TEXT DEFAULT NULL,
  "error_msg" TEXT,
  "trace_log" TEXT DEFAULT NULL,
  "operator_id" INTEGER DEFAULT NULL,
  "created_at" TEXT NOT NULL DEFAULT (datetime('now', 'localtime')),
  "finished_at" TEXT DEFAULT NULL,
  CONSTRAINT "uq_agent_task_no" UNIQUE ("task_no"),
  CONSTRAINT "fk_agent_task_agent_id" FOREIGN KEY ("agent_id") REFERENCES "ai_agent" ("agent_id") ON DELETE RESTRICT,
  CONSTRAINT "fk_agent_task_workflow_id" FOREIGN KEY ("workflow_id") REFERENCES "agent_workflow" ("workflow_id") ON DELETE SET NULL,
  CONSTRAINT "fk_agent_task_parent_task_id" FOREIGN KEY ("parent_task_id") REFERENCES "agent_task" ("task_id") ON DELETE SET NULL,
  CONSTRAINT "fk_agent_task_operator_id" FOREIGN KEY ("operator_id") REFERENCES "sys_user" ("user_id") ON DELETE SET NULL
);
CREATE INDEX "idx_agent_task_agent" ON "agent_task" ("agent_id", "created_at");
CREATE INDEX "idx_agent_task_wf" ON "agent_task" ("workflow_id");

-- [M4 财务报表智能解析] 会计科目表 (fin_account)
CREATE TABLE "fin_account" (
  "account_id" INTEGER PRIMARY KEY AUTOINCREMENT,
  "account_code" TEXT NOT NULL,
  "account_name" TEXT NOT NULL,
  "std_code" TEXT,
  "category" TEXT,
  "direction" INTEGER NOT NULL DEFAULT 1,
  "is_leaf" INTEGER NOT NULL DEFAULT 1,
  "parent_code" TEXT,
  "status" INTEGER NOT NULL DEFAULT 1,
  "created_at" TEXT NOT NULL DEFAULT (datetime('now', 'localtime')),
  "updated_at" TEXT NOT NULL DEFAULT (datetime('now', 'localtime')),
  CONSTRAINT "uq_fin_account_code" UNIQUE ("account_code")
);
CREATE INDEX "idx_fin_account_std" ON "fin_account" ("std_code");

-- [M4 财务报表智能解析] 财务报表模板表 (fin_stmt_template)
CREATE TABLE "fin_stmt_template" (
  "template_id" INTEGER PRIMARY KEY AUTOINCREMENT,
  "template_code" TEXT NOT NULL,
  "template_name" TEXT NOT NULL,
  "stmt_type" INTEGER NOT NULL DEFAULT 0,
  "version" TEXT NOT NULL DEFAULT 'V1.0',
  "structure_config" TEXT DEFAULT NULL,
  "status" INTEGER NOT NULL DEFAULT 1,
  "created_by" INTEGER DEFAULT NULL,
  "created_at" TEXT NOT NULL DEFAULT (datetime('now', 'localtime')),
  "updated_at" TEXT NOT NULL DEFAULT (datetime('now', 'localtime')),
  CONSTRAINT "uq_stmt_tpl_code" UNIQUE ("template_code"),
  CONSTRAINT "fk_fin_stmt_template_created_by" FOREIGN KEY ("created_by") REFERENCES "sys_user" ("user_id") ON DELETE SET NULL
);

-- [M4 财务报表智能解析] 报表科目映射表 (fin_account_mapping)
CREATE TABLE "fin_account_mapping" (
  "mapping_id" INTEGER PRIMARY KEY AUTOINCREMENT,
  "template_id" INTEGER NOT NULL,
  "source_account_name" TEXT NOT NULL,
  "std_account_id" INTEGER NOT NULL,
  "std_code" TEXT NOT NULL,
  "map_status" INTEGER NOT NULL DEFAULT 1,
  "created_at" TEXT NOT NULL DEFAULT (datetime('now', 'localtime')),
  "updated_at" TEXT NOT NULL DEFAULT (datetime('now', 'localtime')),
  CONSTRAINT "uq_tpl_std_code" UNIQUE ("template_id", "std_code"),
  CONSTRAINT "fk_fin_account_mapping_template_id" FOREIGN KEY ("template_id") REFERENCES "fin_stmt_template" ("template_id") ON DELETE CASCADE,
  CONSTRAINT "fk_fin_account_mapping_std_account_id" FOREIGN KEY ("std_account_id") REFERENCES "fin_account" ("account_id") ON DELETE CASCADE
);
CREATE INDEX "idx_map_account" ON "fin_account_mapping" ("std_account_id");

-- [M4 财务报表智能解析] 财务报表版本头表 (fin_statement_header)
CREATE TABLE "fin_statement_header" (
  "header_id" INTEGER PRIMARY KEY AUTOINCREMENT,
  "company_id" INTEGER NOT NULL,
  "stmt_type" INTEGER NOT NULL,
  "period" TEXT NOT NULL,
  "version" TEXT NOT NULL DEFAULT 'V1.0',
  "version_num" INTEGER NOT NULL DEFAULT 1,
  "template_id" INTEGER DEFAULT NULL,
  "batch_id" INTEGER DEFAULT NULL,
  "source_file_name" TEXT,
  "currency" TEXT NOT NULL DEFAULT 'CNY',
  "unit" TEXT NOT NULL DEFAULT '万元',
  "is_reviewed" INTEGER NOT NULL DEFAULT 0,
  "review_note" TEXT,
  "reviewer_id" INTEGER DEFAULT NULL,
  "reviewed_at" TEXT DEFAULT NULL,
  "is_reconciled" INTEGER NOT NULL DEFAULT 0,
  "parse_status" TEXT NOT NULL DEFAULT 'parsed',
  "is_active" INTEGER NOT NULL DEFAULT 0,
  "revision" INTEGER NOT NULL DEFAULT 1,
  "activated_by" INTEGER DEFAULT NULL,
  "activated_at" TEXT DEFAULT NULL,
  "adjust_reason" TEXT,
  "created_by" INTEGER DEFAULT NULL,
  "report_type" TEXT NOT NULL DEFAULT 'FY',
  "report_date" TEXT DEFAULT NULL,
  "disclosure_date" TEXT DEFAULT NULL,
  "accounting_standard" TEXT NOT NULL DEFAULT 'CAS',
  "source_name" TEXT DEFAULT NULL,
  "source_url" TEXT DEFAULT NULL,
  "created_at" TEXT NOT NULL DEFAULT (datetime('now', 'localtime')),
  "updated_at" TEXT NOT NULL DEFAULT (datetime('now', 'localtime')),
  CONSTRAINT "chk_stmt_active_gate" CHECK ("is_active" = 0 OR ("is_reviewed" = 1 AND "is_reconciled" = 1)),
  CONSTRAINT "uq_stmt_header_ver" UNIQUE ("company_id", "stmt_type", "period", "version"),
  CONSTRAINT "fk_fin_statement_header_company_id" FOREIGN KEY ("company_id") REFERENCES "fin_company" ("company_id") ON DELETE RESTRICT,
  CONSTRAINT "fk_fin_statement_header_template_id" FOREIGN KEY ("template_id") REFERENCES "fin_stmt_template" ("template_id") ON DELETE SET NULL,
  CONSTRAINT "fk_fin_statement_header_batch_id" FOREIGN KEY ("batch_id") REFERENCES "etl_batch" ("batch_id") ON DELETE SET NULL,
  CONSTRAINT "fk_fin_statement_header_reviewer_id" FOREIGN KEY ("reviewer_id") REFERENCES "sys_user" ("user_id") ON DELETE SET NULL,
  CONSTRAINT "fk_fin_statement_header_created_by" FOREIGN KEY ("created_by") REFERENCES "sys_user" ("user_id") ON DELETE SET NULL
);
CREATE INDEX "idx_stmt_header_active" ON "fin_statement_header" ("company_id", "period", "stmt_type", "is_active");
CREATE UNIQUE INDEX "uq_stmt_header_one_active" ON "fin_statement_header" ("company_id", "stmt_type", "period") WHERE is_active = 1;

-- [M4 财务报表智能解析] 财务报表明细表 (fin_statement)
CREATE TABLE "fin_statement" (
  "stmt_id" INTEGER PRIMARY KEY AUTOINCREMENT,
  "header_id" INTEGER NOT NULL,
  "company_id" INTEGER NOT NULL,
  "stmt_type" INTEGER NOT NULL,
  "period" TEXT NOT NULL,
  "account_id" INTEGER DEFAULT NULL,
  "account_code" TEXT NOT NULL,
  "account_name" TEXT NOT NULL,
  "amount" NUMERIC NOT NULL DEFAULT 0.00,
  "currency" TEXT NOT NULL DEFAULT 'CNY',
  "version" INTEGER NOT NULL DEFAULT 1,
  "is_active" INTEGER NOT NULL DEFAULT 0,
  "parse_confidence" NUMERIC DEFAULT 100.00,
  "review_status" INTEGER NOT NULL DEFAULT 1,
  "line_no" INTEGER NOT NULL DEFAULT 0,
  "created_at" TEXT NOT NULL DEFAULT (datetime('now', 'localtime')),
  "updated_at" TEXT NOT NULL DEFAULT (datetime('now', 'localtime')),
  CONSTRAINT "uq_fin_stmt_line" UNIQUE ("header_id", "account_code"),
  CONSTRAINT "fk_fin_statement_header_id" FOREIGN KEY ("header_id") REFERENCES "fin_statement_header" ("header_id") ON DELETE CASCADE,
  CONSTRAINT "fk_fin_statement_company_id" FOREIGN KEY ("company_id") REFERENCES "fin_company" ("company_id") ON DELETE CASCADE,
  CONSTRAINT "fk_fin_statement_account_id" FOREIGN KEY ("account_id") REFERENCES "fin_account" ("account_id") ON DELETE SET NULL
);
CREATE INDEX "idx_fin_stmt_query" ON "fin_statement" ("company_id", "stmt_type", "period", "is_active");

-- [M4 财务报表智能解析] 三大报表勾稽校验表 (fin_reconciliation)
CREATE TABLE "fin_reconciliation" (
  "recon_id" INTEGER PRIMARY KEY AUTOINCREMENT,
  "company_id" INTEGER NOT NULL,
  "period" TEXT NOT NULL,
  "header_id" INTEGER NOT NULL,
  "recon_run_id" TEXT DEFAULT NULL,
  "related_headers" TEXT DEFAULT NULL,
  "rule_code" TEXT NOT NULL,
  "rule_version" TEXT NOT NULL DEFAULT 'V1.0',
  "rule_name" TEXT NOT NULL,
  "left_value" NUMERIC NOT NULL DEFAULT 0.00,
  "right_value" NUMERIC NOT NULL DEFAULT 0.00,
  "diff_value" NUMERIC NOT NULL DEFAULT 0.00,
  "threshold" NUMERIC NOT NULL DEFAULT 0.01,
  "check_status" INTEGER NOT NULL DEFAULT 1,
  "review_note" TEXT,
  "reviewer_id" INTEGER DEFAULT NULL,
  "checked_at" TEXT NOT NULL DEFAULT (datetime('now', 'localtime')),
  "created_at" TEXT NOT NULL DEFAULT (datetime('now', 'localtime')),
  CONSTRAINT "fk_fin_reconciliation_company_id" FOREIGN KEY ("company_id") REFERENCES "fin_company" ("company_id") ON DELETE CASCADE,
  CONSTRAINT "fk_fin_reconciliation_header_id" FOREIGN KEY ("header_id") REFERENCES "fin_statement_header" ("header_id") ON DELETE CASCADE,
  CONSTRAINT "fk_fin_reconciliation_reviewer_id" FOREIGN KEY ("reviewer_id") REFERENCES "sys_user" ("user_id") ON DELETE SET NULL
);
CREATE INDEX "idx_recon_header" ON "fin_reconciliation" ("header_id", "check_status");

-- [M5 财务指标计算与比率分析] 财务指标定义与公式库表 (fin_indicator_def)
CREATE TABLE "fin_indicator_def" (
  "ind_def_id" INTEGER PRIMARY KEY AUTOINCREMENT,
  "ind_code" TEXT NOT NULL,
  "ind_name" TEXT NOT NULL,
  "ind_category" TEXT NOT NULL,
  "formula_expr" TEXT NOT NULL,
  "formula_desc" TEXT,
  "ref_accounts" TEXT DEFAULT NULL,
  "unit" TEXT NOT NULL DEFAULT '%',
  "is_external_visible" INTEGER NOT NULL DEFAULT 1,
  "status" INTEGER NOT NULL DEFAULT 1,
  "operator_id" INTEGER DEFAULT NULL,
  "created_at" TEXT NOT NULL DEFAULT (datetime('now', 'localtime')),
  "updated_at" TEXT NOT NULL DEFAULT (datetime('now', 'localtime')),
  CONSTRAINT "uq_ind_def_code" UNIQUE ("ind_code"),
  CONSTRAINT "fk_fin_indicator_def_operator_id" FOREIGN KEY ("operator_id") REFERENCES "sys_user" ("user_id") ON DELETE SET NULL
);
CREATE INDEX "idx_ind_def_cat" ON "fin_indicator_def" ("ind_category");

-- [M5 财务指标计算与比率分析] 财务指标计算结果表 (fin_indicator)
CREATE TABLE "fin_indicator" (
  "ind_id" INTEGER PRIMARY KEY AUTOINCREMENT,
  "company_id" INTEGER NOT NULL,
  "ind_def_id" INTEGER NOT NULL,
  "ind_code" TEXT NOT NULL,
  "ind_name" TEXT NOT NULL,
  "period" TEXT NOT NULL,
  "value" NUMERIC DEFAULT NULL,
  "unit" TEXT,
  "formula" TEXT,
  "calc_detail" TEXT DEFAULT NULL,
  "compare_yoy" NUMERIC DEFAULT NULL,
  "compare_mom" NUMERIC DEFAULT NULL,
  "benchmark" NUMERIC DEFAULT NULL,
  "calc_run_id" TEXT DEFAULT NULL,
  "source_snapshot" TEXT DEFAULT NULL,
  "source_stmt_id" INTEGER DEFAULT NULL,
  "header_id" INTEGER DEFAULT NULL,
  "created_at" TEXT NOT NULL DEFAULT (datetime('now', 'localtime')),
  CONSTRAINT "uq_fin_ind_period" UNIQUE ("company_id", "ind_code", "period"),
  CONSTRAINT "fk_fin_indicator_company_id" FOREIGN KEY ("company_id") REFERENCES "fin_company" ("company_id") ON DELETE RESTRICT,
  CONSTRAINT "fk_fin_indicator_ind_def_id" FOREIGN KEY ("ind_def_id") REFERENCES "fin_indicator_def" ("ind_def_id") ON DELETE RESTRICT,
  CONSTRAINT "fk_fin_indicator_source_stmt_id" FOREIGN KEY ("source_stmt_id") REFERENCES "fin_statement" ("stmt_id") ON DELETE SET NULL,
  CONSTRAINT "fk_fin_indicator_header_id" FOREIGN KEY ("header_id") REFERENCES "fin_statement_header" ("header_id") ON DELETE SET NULL
);
CREATE INDEX "idx_fin_ind_query" ON "fin_indicator" ("company_id", "period", "ind_code");

-- [M6 智能预警与风险识别] 预警规则配置表 (risk_alert_rule)
CREATE TABLE "risk_alert_rule" (
  "rule_id" INTEGER PRIMARY KEY AUTOINCREMENT,
  "rule_code" TEXT NOT NULL,
  "rule_name" TEXT NOT NULL,
  "rule_category" TEXT NOT NULL DEFAULT 'indicator',
  "ind_code" TEXT,
  "condition_expr" TEXT NOT NULL,
  "alert_level" INTEGER NOT NULL DEFAULT 2,
  "owner_id" INTEGER DEFAULT NULL,
  "rule_source" TEXT,
  "is_active" INTEGER NOT NULL DEFAULT 1,
  "created_by" INTEGER DEFAULT NULL,
  "created_at" TEXT NOT NULL DEFAULT (datetime('now', 'localtime')),
  "updated_at" TEXT NOT NULL DEFAULT (datetime('now', 'localtime')),
  CONSTRAINT "uq_alert_rule_code" UNIQUE ("rule_code"),
  CONSTRAINT "fk_risk_alert_rule_owner_id" FOREIGN KEY ("owner_id") REFERENCES "sys_user" ("user_id") ON DELETE SET NULL,
  CONSTRAINT "fk_risk_alert_rule_created_by" FOREIGN KEY ("created_by") REFERENCES "sys_user" ("user_id") ON DELETE SET NULL
);
CREATE INDEX "idx_alert_rule_ind" ON "risk_alert_rule" ("ind_code", "is_active");

-- [M6 智能预警与风险识别] 风险预警记录表 (risk_alert)
CREATE TABLE "risk_alert" (
  "alert_id" INTEGER PRIMARY KEY AUTOINCREMENT,
  "alert_no" TEXT NOT NULL,
  "rule_id" INTEGER NOT NULL,
  "company_id" INTEGER NOT NULL,
  "period" TEXT NOT NULL,
  "ind_code" TEXT,
  "alert_level" INTEGER NOT NULL DEFAULT 1,
  "deviation" NUMERIC DEFAULT NULL,
  "content" TEXT NOT NULL,
  "attribution" TEXT DEFAULT NULL,
  "trigger_count" INTEGER NOT NULL DEFAULT 1,
  "owner_id" INTEGER DEFAULT NULL,
  "confirmer_id" INTEGER DEFAULT NULL,
  "status" INTEGER NOT NULL DEFAULT 0,
  "handle_note" TEXT,
  "due_at" TEXT DEFAULT NULL,
  "escalated_at" TEXT DEFAULT NULL,
  "closed_at" TEXT DEFAULT NULL,
  "created_at" TEXT NOT NULL DEFAULT (datetime('now', 'localtime')),
  "updated_at" TEXT NOT NULL DEFAULT (datetime('now', 'localtime')),
  CONSTRAINT "uq_risk_alert_no" UNIQUE ("alert_no"),
  CONSTRAINT "fk_risk_alert_rule_id" FOREIGN KEY ("rule_id") REFERENCES "risk_alert_rule" ("rule_id") ON DELETE RESTRICT,
  CONSTRAINT "fk_risk_alert_company_id" FOREIGN KEY ("company_id") REFERENCES "fin_company" ("company_id") ON DELETE RESTRICT,
  CONSTRAINT "fk_risk_alert_owner_id" FOREIGN KEY ("owner_id") REFERENCES "sys_user" ("user_id") ON DELETE SET NULL,
  CONSTRAINT "fk_risk_alert_confirmer_id" FOREIGN KEY ("confirmer_id") REFERENCES "sys_user" ("user_id") ON DELETE SET NULL
);
CREATE INDEX "idx_risk_alert_status" ON "risk_alert" ("status", "alert_level", "owner_id");

-- [M6 智能预警与风险识别] 财务风险综合评分记录表 (risk_score_record)
CREATE TABLE "risk_score_record" (
  "score_id" INTEGER PRIMARY KEY AUTOINCREMENT,
  "company_id" INTEGER NOT NULL,
  "period" TEXT NOT NULL,
  "total_score" NUMERIC NOT NULL,
  "risk_level" TEXT NOT NULL,
  "dimension_detail" TEXT NOT NULL,
  "formula_trace" TEXT DEFAULT NULL,
  "created_at" TEXT NOT NULL DEFAULT (datetime('now', 'localtime')),
  CONSTRAINT "uq_risk_score_period" UNIQUE ("company_id", "period"),
  CONSTRAINT "fk_risk_score_record_company_id" FOREIGN KEY ("company_id") REFERENCES "fin_company" ("company_id") ON DELETE RESTRICT
);

-- [M7 智能财务问答与对话分析] 财务问答会话表 (qa_session)
CREATE TABLE "qa_session" (
  "session_id" INTEGER PRIMARY KEY AUTOINCREMENT,
  "session_code" TEXT NOT NULL,
  "user_id" INTEGER NOT NULL,
  "company_id" INTEGER NOT NULL,
  "period" TEXT,
  "title" TEXT NOT NULL,
  "context_summary" TEXT DEFAULT NULL,
  "status" INTEGER NOT NULL DEFAULT 1,
  "scope_type" TEXT NOT NULL DEFAULT 'single',
  "company_ids_json" TEXT DEFAULT NULL,
  "created_at" TEXT NOT NULL DEFAULT (datetime('now', 'localtime')),
  "updated_at" TEXT NOT NULL DEFAULT (datetime('now', 'localtime')),
  CONSTRAINT "uq_qa_session_code" UNIQUE ("session_code"),
  CONSTRAINT "fk_qa_session_user_id" FOREIGN KEY ("user_id") REFERENCES "sys_user" ("user_id") ON DELETE RESTRICT,
  CONSTRAINT "fk_qa_session_company_id" FOREIGN KEY ("company_id") REFERENCES "fin_company" ("company_id") ON DELETE RESTRICT
);
CREATE INDEX "idx_qa_session_user" ON "qa_session" ("user_id", "company_id");

-- [M7 智能财务问答与对话分析] 财务问答消息与溯源审计表 (qa_message)
CREATE TABLE "qa_message" (
  "msg_id" INTEGER PRIMARY KEY AUTOINCREMENT,
  "msg_code" TEXT NOT NULL,
  "session_id" INTEGER NOT NULL,
  "user_id" INTEGER NOT NULL,
  "question_text" TEXT NOT NULL,
  "intent_type" TEXT,
  "controlled_query_spec" TEXT DEFAULT NULL,
  "answer_text" TEXT NOT NULL,
  "chart_data" TEXT DEFAULT NULL,
  "citations" TEXT NOT NULL,
  "calc_process" TEXT DEFAULT NULL,
  "agent_id" INTEGER DEFAULT NULL,
  "agent_version" TEXT DEFAULT 'V1.0',
  "task_id" INTEGER DEFAULT NULL,
  "feedback_score" TEXT,
  "feedback_note" TEXT,
  "feedback_at" TEXT DEFAULT NULL,
  "created_at" TEXT NOT NULL DEFAULT (datetime('now', 'localtime')),
  CONSTRAINT "uq_qa_msg_code" UNIQUE ("msg_code"),
  CONSTRAINT "fk_qa_message_session_id" FOREIGN KEY ("session_id") REFERENCES "qa_session" ("session_id") ON DELETE CASCADE,
  CONSTRAINT "fk_qa_message_user_id" FOREIGN KEY ("user_id") REFERENCES "sys_user" ("user_id") ON DELETE CASCADE,
  CONSTRAINT "fk_qa_message_agent_id" FOREIGN KEY ("agent_id") REFERENCES "ai_agent" ("agent_id") ON DELETE SET NULL,
  CONSTRAINT "fk_qa_message_task_id" FOREIGN KEY ("task_id") REFERENCES "agent_task" ("task_id") ON DELETE SET NULL
);
CREATE INDEX "idx_qa_msg_session" ON "qa_message" ("session_id", "created_at");

-- [M8 行业对标与同业分析] 对标企业库表 (peer_company)
CREATE TABLE "peer_company" (
  "peer_id" INTEGER PRIMARY KEY AUTOINCREMENT,
  "company_code" TEXT NOT NULL,
  "company_name" TEXT NOT NULL,
  "industry_code" TEXT NOT NULL,
  "audit_status" INTEGER NOT NULL DEFAULT 0,
  "fin_summary" TEXT DEFAULT NULL,
  "valuation_pe" NUMERIC DEFAULT NULL,
  "valuation_pb" NUMERIC DEFAULT NULL,
  "valuation_date" TEXT DEFAULT NULL,
  "source" TEXT NOT NULL,
  "is_active" INTEGER NOT NULL DEFAULT 1,
  "operator_id" INTEGER DEFAULT NULL,
  "auditor_id" INTEGER DEFAULT NULL,
  "created_at" TEXT NOT NULL DEFAULT (datetime('now', 'localtime')),
  "updated_at" TEXT NOT NULL DEFAULT (datetime('now', 'localtime')),
  CONSTRAINT "uq_peer_company_code" UNIQUE ("company_code"),
  CONSTRAINT "fk_peer_company_operator_id" FOREIGN KEY ("operator_id") REFERENCES "sys_user" ("user_id") ON DELETE SET NULL,
  CONSTRAINT "fk_peer_company_auditor_id" FOREIGN KEY ("auditor_id") REFERENCES "sys_user" ("user_id") ON DELETE SET NULL
);
CREATE INDEX "idx_peer_industry_audit" ON "peer_company" ("industry_code", "audit_status");

-- [M9 智能报告生成与解读] 报告模板表 (report_template)
CREATE TABLE "report_template" (
  "template_id" INTEGER PRIMARY KEY AUTOINCREMENT,
  "template_code" TEXT NOT NULL,
  "template_name" TEXT NOT NULL,
  "template_type" TEXT NOT NULL,
  "sections_config" TEXT NOT NULL,
  "is_external_caliber" INTEGER NOT NULL DEFAULT 0,
  "status" INTEGER NOT NULL DEFAULT 1,
  "operator_id" INTEGER DEFAULT NULL,
  "created_at" TEXT NOT NULL DEFAULT (datetime('now', 'localtime')),
  "updated_at" TEXT NOT NULL DEFAULT (datetime('now', 'localtime')),
  CONSTRAINT "uq_report_tpl_code" UNIQUE ("template_code"),
  CONSTRAINT "uq_report_tpl_name" UNIQUE ("template_name"),
  CONSTRAINT "fk_report_template_operator_id" FOREIGN KEY ("operator_id") REFERENCES "sys_user" ("user_id") ON DELETE SET NULL
);

-- [M9 智能报告生成与解读] 分析报告表 (report_doc)
CREATE TABLE "report_doc" (
  "report_id" INTEGER PRIMARY KEY AUTOINCREMENT,
  "company_id" INTEGER NOT NULL,
  "report_type" TEXT NOT NULL,
  "title" TEXT NOT NULL,
  "period" TEXT,
  "scope_desc" TEXT,
  "template_id" INTEGER DEFAULT NULL,
  "content" TEXT DEFAULT NULL,
  "citations" TEXT DEFAULT NULL,
  "is_external_caliber" INTEGER NOT NULL DEFAULT 0,
  "series_id" TEXT DEFAULT NULL,
  "parent_report_id" INTEGER DEFAULT NULL,
  "version" INTEGER NOT NULL DEFAULT 1,
  "revision" INTEGER NOT NULL DEFAULT 1,
  "snapshot_meta" TEXT DEFAULT NULL,
  "status" INTEGER NOT NULL DEFAULT 0,
  "author_id" INTEGER DEFAULT NULL,
  "reviewer_id" INTEGER DEFAULT NULL,
  "review_note" TEXT,
  "reviewed_at" TEXT DEFAULT NULL,
  "published_at" TEXT DEFAULT NULL,
  "is_deleted" INTEGER NOT NULL DEFAULT 0,
  "scope_type" TEXT NOT NULL DEFAULT 'single',
  "company_ids_json" TEXT DEFAULT NULL,
  "created_at" TEXT NOT NULL DEFAULT (datetime('now', 'localtime')),
  "updated_at" TEXT NOT NULL DEFAULT (datetime('now', 'localtime')),
  CONSTRAINT "fk_report_doc_company_id" FOREIGN KEY ("company_id") REFERENCES "fin_company" ("company_id") ON DELETE RESTRICT,
  CONSTRAINT "fk_report_doc_template_id" FOREIGN KEY ("template_id") REFERENCES "report_template" ("template_id") ON DELETE SET NULL,
  CONSTRAINT "fk_report_doc_author_id" FOREIGN KEY ("author_id") REFERENCES "sys_user" ("user_id") ON DELETE SET NULL,
  CONSTRAINT "fk_report_doc_reviewer_id" FOREIGN KEY ("reviewer_id") REFERENCES "sys_user" ("user_id") ON DELETE SET NULL
);
CREATE INDEX "idx_report_doc_query" ON "report_doc" ("company_id", "report_type", "period", "status");

-- [M9 智能报告生成与解读] 报告审核链留痕表 (report_review_log)
CREATE TABLE "report_review_log" (
  "review_id" INTEGER PRIMARY KEY AUTOINCREMENT,
  "report_id" INTEGER NOT NULL,
  "action" TEXT NOT NULL,
  "actor_id" INTEGER NOT NULL,
  "from_status" INTEGER NOT NULL,
  "to_status" INTEGER NOT NULL,
  "review_note" TEXT,
  "created_at" TEXT NOT NULL DEFAULT (datetime('now', 'localtime')),
  CONSTRAINT "fk_report_review_log_report_id" FOREIGN KEY ("report_id") REFERENCES "report_doc" ("report_id") ON DELETE CASCADE,
  CONSTRAINT "fk_report_review_log_actor_id" FOREIGN KEY ("actor_id") REFERENCES "sys_user" ("user_id") ON DELETE CASCADE
);
CREATE INDEX "idx_review_log_report" ON "report_review_log" ("report_id", "created_at");

-- [M10 看板与系统参数] 公告与站内消息通知表 (sys_announcement)
CREATE TABLE "sys_announcement" (
  "notice_id" INTEGER PRIMARY KEY AUTOINCREMENT,
  "notice_type" TEXT NOT NULL,
  "title" TEXT NOT NULL,
  "content" TEXT NOT NULL,
  "target_scope" TEXT NOT NULL DEFAULT 'all',
  "target_dept_id" INTEGER DEFAULT NULL,
  "target_user_id" INTEGER DEFAULT NULL,
  "valid_from" TEXT DEFAULT NULL,
  "valid_to" TEXT DEFAULT NULL,
  "status" INTEGER NOT NULL DEFAULT 1,
  "is_read" INTEGER NOT NULL DEFAULT 0,
  "publisher_id" INTEGER DEFAULT NULL,
  "published_at" TEXT DEFAULT NULL,
  "created_at" TEXT NOT NULL DEFAULT (datetime('now', 'localtime')),
  CONSTRAINT "fk_sys_announcement_target_dept_id" FOREIGN KEY ("target_dept_id") REFERENCES "org_department" ("dept_id") ON DELETE SET NULL,
  CONSTRAINT "fk_sys_announcement_target_user_id" FOREIGN KEY ("target_user_id") REFERENCES "sys_user" ("user_id") ON DELETE SET NULL,
  CONSTRAINT "fk_sys_announcement_publisher_id" FOREIGN KEY ("publisher_id") REFERENCES "sys_user" ("user_id") ON DELETE SET NULL
);
CREATE INDEX "idx_notice_scope" ON "sys_announcement" ("notice_type", "status", "target_user_id");

-- [M10 看板与系统参数] 系统运行参数配置表 (sys_param)
CREATE TABLE "sys_param" (
  "param_id" INTEGER PRIMARY KEY AUTOINCREMENT,
  "param_code" TEXT NOT NULL,
  "param_name" TEXT NOT NULL,
  "param_value" TEXT NOT NULL,
  "value_range" TEXT,
  "unit" TEXT,
  "description" TEXT,
  "updated_by" INTEGER DEFAULT NULL,
  "created_at" TEXT NOT NULL DEFAULT (datetime('now', 'localtime')),
  "updated_at" TEXT NOT NULL DEFAULT (datetime('now', 'localtime')),
  CONSTRAINT "uq_sys_param_code" UNIQUE ("param_code"),
  CONSTRAINT "fk_sys_param_updated_by" FOREIGN KEY ("updated_by") REFERENCES "sys_user" ("user_id") ON DELETE SET NULL
);

-- [M10 看板与系统参数] 统一数据字典表 (sys_dict_item)
CREATE TABLE "sys_dict_item" (
  "dict_id" INTEGER PRIMARY KEY AUTOINCREMENT,
  "dict_type" TEXT NOT NULL,
  "item_code" TEXT NOT NULL,
  "item_name" TEXT NOT NULL,
  "sort_order" INTEGER NOT NULL DEFAULT 10,
  "status" INTEGER NOT NULL DEFAULT 1,
  "remark" TEXT,
  "created_at" TEXT NOT NULL DEFAULT (datetime('now', 'localtime')),
  "updated_at" TEXT NOT NULL DEFAULT (datetime('now', 'localtime')),
  CONSTRAINT "uq_dict_type_item" UNIQUE ("dict_type", "item_code")
);
CREATE INDEX "idx_dict_type_status" ON "sys_dict_item" ("dict_type", "status", "sort_order");

-- [M1 用户与权限管理] 用户数据范围授权表 (sys_user_scope)
CREATE TABLE "sys_user_scope" (
  "scope_id" INTEGER PRIMARY KEY AUTOINCREMENT,
  "user_id" INTEGER NOT NULL,
  "company_id" INTEGER NOT NULL,
  "dept_id" INTEGER DEFAULT NULL,
  "account_scope" TEXT DEFAULT '*',
  "indicator_scope" TEXT DEFAULT '*',
  "status" INTEGER NOT NULL DEFAULT 1,
  "created_at" TEXT NOT NULL DEFAULT (datetime('now', 'localtime')),
  CONSTRAINT "uq_user_company_scope" UNIQUE ("user_id", "company_id"),
  CONSTRAINT "fk_user_scope_user" FOREIGN KEY ("user_id") REFERENCES "sys_user" ("user_id") ON DELETE CASCADE,
  CONSTRAINT "fk_user_scope_company" FOREIGN KEY ("company_id") REFERENCES "fin_company" ("company_id") ON DELETE CASCADE,
  CONSTRAINT "fk_user_scope_dept" FOREIGN KEY ("dept_id") REFERENCES "org_department" ("dept_id") ON DELETE SET NULL
);

-- [M10 看板与系统参数] 公告消息已读记录表 (sys_announcement_read)
CREATE TABLE "sys_announcement_read" (
  "read_id" INTEGER PRIMARY KEY AUTOINCREMENT,
  "notice_id" INTEGER NOT NULL,
  "user_id" INTEGER NOT NULL,
  "read_at" TEXT NOT NULL DEFAULT (datetime('now', 'localtime')),
  CONSTRAINT "uq_notice_user_read" UNIQUE ("notice_id", "user_id"),
  CONSTRAINT "fk_notice_read_notice" FOREIGN KEY ("notice_id") REFERENCES "sys_announcement" ("notice_id") ON DELETE CASCADE,
  CONSTRAINT "fk_notice_read_user" FOREIGN KEY ("user_id") REFERENCES "sys_user" ("user_id") ON DELETE CASCADE
);

-- [M2 财务数据采集与接入管理] 原始数据归档元数据表 (etl_archive_file)
CREATE TABLE "etl_archive_file" (
  "archive_id" INTEGER PRIMARY KEY AUTOINCREMENT,
  "batch_id" INTEGER NOT NULL,
  "file_name" TEXT NOT NULL,
  "storage_key" TEXT NOT NULL,
  "file_hash" TEXT NOT NULL,
  "row_count" INTEGER NOT NULL DEFAULT 0,
  "retain_until" TEXT DEFAULT NULL,
  "created_at" TEXT NOT NULL DEFAULT (datetime('now', 'localtime')),
  CONSTRAINT "fk_archive_batch" FOREIGN KEY ("batch_id") REFERENCES "etl_batch" ("batch_id") ON DELETE CASCADE
);

-- [M3 AI智能体管理与编排] 工作流运行实例表 (agent_workflow_run)
CREATE TABLE "agent_workflow_run" (
  "run_id" INTEGER PRIMARY KEY AUTOINCREMENT,
  "run_no" TEXT NOT NULL,
  "workflow_id" INTEGER NOT NULL,
  "is_dry_run" INTEGER NOT NULL DEFAULT 0,
  "dag_snapshot" TEXT NOT NULL,
  "status" INTEGER NOT NULL DEFAULT 0,
  "exec_mode" TEXT NOT NULL DEFAULT 'llm',
  "operator_id" INTEGER DEFAULT NULL,
  "started_at" TEXT NOT NULL DEFAULT (datetime('now', 'localtime')),
  "finished_at" TEXT DEFAULT NULL,
  CONSTRAINT "uq_wf_run_no" UNIQUE ("run_no"),
  CONSTRAINT "fk_wf_run_wf" FOREIGN KEY ("workflow_id") REFERENCES "agent_workflow" ("workflow_id") ON DELETE RESTRICT,
  CONSTRAINT "fk_wf_run_op" FOREIGN KEY ("operator_id") REFERENCES "sys_user" ("user_id") ON DELETE SET NULL
);

-- [M6 智能预警与风险识别] 风险预警处置事件表 (risk_alert_event)
CREATE TABLE "risk_alert_event" (
  "event_id" INTEGER PRIMARY KEY AUTOINCREMENT,
  "alert_id" INTEGER NOT NULL,
  "action" TEXT NOT NULL,
  "actor_id" INTEGER DEFAULT NULL,
  "from_status" INTEGER DEFAULT NULL,
  "to_status" INTEGER DEFAULT NULL,
  "note" TEXT,
  "created_at" TEXT NOT NULL DEFAULT (datetime('now', 'localtime')),
  CONSTRAINT "fk_alert_event_alert" FOREIGN KEY ("alert_id") REFERENCES "risk_alert" ("alert_id") ON DELETE CASCADE,
  CONSTRAINT "fk_alert_event_actor" FOREIGN KEY ("actor_id") REFERENCES "sys_user" ("user_id") ON DELETE SET NULL
);

-- [M8 行业对标与同业分析] 监管披露完整性核查表 (peer_disclosure_check)
CREATE TABLE "peer_disclosure_check" (
  "check_id" INTEGER PRIMARY KEY AUTOINCREMENT,
  "company_id" INTEGER NOT NULL,
  "period" TEXT NOT NULL,
  "item_code" TEXT NOT NULL,
  "item_name" TEXT NOT NULL,
  "is_available" INTEGER NOT NULL DEFAULT 1,
  "gap_level" TEXT NOT NULL DEFAULT 'none',
  "evidence" TEXT,
  "rule_version" TEXT NOT NULL DEFAULT 'D-01-V1.0',
  "checked_at" TEXT NOT NULL DEFAULT (datetime('now', 'localtime')),
  CONSTRAINT "fk_disc_check_company" FOREIGN KEY ("company_id") REFERENCES "fin_company" ("company_id") ON DELETE CASCADE
);

-- =============================================================================
-- V2.0 标准元数据初始化（财务报表事实数据由公开财报采集同步脚本写入）
-- =============================================================================
INSERT INTO "org_department" ("dept_id", "dept_code", "dept_name", "parent_id", "manager_id", "level", "status", "is_deleted", "created_at", "updated_at") VALUES (1, 'DEPT-HQ', '投研与财务分析中心', NULL, NULL, 1, 1, 0, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO "org_department" ("dept_id", "dept_code", "dept_name", "parent_id", "manager_id", "level", "status", "is_deleted", "created_at", "updated_at") VALUES (2, 'DEPT-FIN', '财务研究部', 1, NULL, 2, 1, 0, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO "org_department" ("dept_id", "dept_code", "dept_name", "parent_id", "manager_id", "level", "status", "is_deleted", "created_at", "updated_at") VALUES (3, 'DEPT-IR', '资本市场与披露研究部', 1, NULL, 2, 1, 0, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO "org_department" ("dept_id", "dept_code", "dept_name", "parent_id", "manager_id", "level", "status", "is_deleted", "created_at", "updated_at") VALUES (4, 'DEPT-AUD', '合规与审计稽核部', 1, NULL, 2, 1, 0, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO "org_department" ("dept_id", "dept_code", "dept_name", "parent_id", "manager_id", "level", "status", "is_deleted", "created_at", "updated_at") VALUES (5, 'DEPT-IT', '数据工程与平台运维部', 1, NULL, 2, 1, 0, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO "sys_role" ("role_id", "role_code", "role_name", "description", "permissions", "status", "created_at", "updated_at") VALUES (1, 'analyst', '财务分析师', '负责多上市公司报表同步解析、指标对比、风险排查、AI问答与分析报告起草', '{"overview":true,"comparison":true,"statement":true,"indicator":true,"qa":true,"report_draft":true,"review":false,"admin":false}', 1, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO "sys_role" ("role_id", "role_code", "role_name", "description", "permissions", "status", "created_at", "updated_at") VALUES (2, 'cfo', '财务总监(CFO)', '审阅多公司经营总览大盘、配置风险预警阈值、审批发布分析报告与对标样本', '{"overview":true,"comparison":true,"statement":true,"indicator":true,"risk":true,"cockpit":true,"review":true,"admin":false}', 1, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO "sys_role" ("role_id", "role_code", "role_name", "description", "permissions", "status", "created_at", "updated_at") VALUES (3, 'ir', '董事会秘书/IR', '开展多上市公司同业对标、估值分析、公开披露核查与对外口径材料编制', '{"overview":true,"comparison":true,"peer":true,"ir_report":true,"disclosure":true,"review":false,"admin":false}', 1, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO "sys_role" ("role_id", "role_code", "role_name", "description", "permissions", "status", "created_at", "updated_at") VALUES (4, 'auditor', '内部审计人员', '核验公开财报采集质量、原始归档血缘、操作审计日志与智能体调用回放（只读）', '{"overview":true,"etl_trace":true,"audit_log":true,"quality":true,"export_evidence":true,"admin":false}', 1, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO "sys_role" ("role_id", "role_code", "role_name", "description", "permissions", "status", "created_at", "updated_at") VALUES (5, 'admin', '系统管理员', '管理用户角色、多公司档案与授权范围、公开数据源、AI智能体与系统基础配置', '{"all":true,"admin":true}', 1, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO "sys_user" ("user_id", "username", "real_name", "email", "password_hash", "salt", "role_id", "role_code", "dept_id", "job_title", "status", "fail_count", "locked_until", "last_login_at", "token_version", "is_deleted", "created_at", "updated_at") VALUES (1, 'analyst01', '林敏', 'analyst01@fin-overview.local', '$2b$10$gyioa.Bn34Cp.T0XWel.Ue9bdHdfKXHSoqRSCb/ZL/eRYApE/RQFi', 'bcrypt', 1, 'analyst', 2, '高级财务分析师', 1, 0, NULL, '2026-12-09 09:00:00', 1, 0, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO "sys_user" ("user_id", "username", "real_name", "email", "password_hash", "salt", "role_id", "role_code", "dept_id", "job_title", "status", "fail_count", "locked_until", "last_login_at", "token_version", "is_deleted", "created_at", "updated_at") VALUES (2, 'cfo01', '陈志远', 'cfo01@fin-overview.local', '$2b$10$gyioa.Bn34Cp.T0XWel.Ue9bdHdfKXHSoqRSCb/ZL/eRYApE/RQFi', 'bcrypt', 2, 'cfo', 2, '财务总监', 1, 0, NULL, '2026-12-09 09:00:00', 1, 0, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO "sys_user" ("user_id", "username", "real_name", "email", "password_hash", "salt", "role_id", "role_code", "dept_id", "job_title", "status", "fail_count", "locked_until", "last_login_at", "token_version", "is_deleted", "created_at", "updated_at") VALUES (3, 'ir01', '周明轩', 'ir01@fin-overview.local', '$2b$10$gyioa.Bn34Cp.T0XWel.Ue9bdHdfKXHSoqRSCb/ZL/eRYApE/RQFi', 'bcrypt', 3, 'ir', 3, '董事会秘书/IR负责人', 1, 0, NULL, '2026-12-09 09:00:00', 1, 0, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO "sys_user" ("user_id", "username", "real_name", "email", "password_hash", "salt", "role_id", "role_code", "dept_id", "job_title", "status", "fail_count", "locked_until", "last_login_at", "token_version", "is_deleted", "created_at", "updated_at") VALUES (4, 'audit01', '赵清扬', 'audit01@fin-overview.local', '$2b$10$gyioa.Bn34Cp.T0XWel.Ue9bdHdfKXHSoqRSCb/ZL/eRYApE/RQFi', 'bcrypt', 4, 'auditor', 4, '内部审计师', 1, 0, NULL, '2026-12-09 09:00:00', 1, 0, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO "sys_user" ("user_id", "username", "real_name", "email", "password_hash", "salt", "role_id", "role_code", "dept_id", "job_title", "status", "fail_count", "locked_until", "last_login_at", "token_version", "is_deleted", "created_at", "updated_at") VALUES (5, 'admin01', '王明', 'admin01@fin-overview.local', '$2b$10$gyioa.Bn34Cp.T0XWel.Ue9bdHdfKXHSoqRSCb/ZL/eRYApE/RQFi', 'bcrypt', 5, 'admin', 5, '系统管理员', 1, 0, NULL, '2026-12-09 09:00:00', 1, 0, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO "fin_company" ("company_id", "company_code", "company_name", "stock_code", "industry_code", "base_currency", "is_demo", "status", "exchange", "industry_name", "market_segment", "is_watchlist", "data_provider", "company_profile", "created_at", "updated_at") VALUES (1, 'CATL', '宁德时代新能源科技股份有限公司', '300750.SZ', 'POWER_EQUIP', 'CNY', 0, 1, 'SZ', '电力设备/动力电池', '创业板', 1, 'eastmoney', '全球领先的动力电池与储能电池系统研发制造企业，深交所创业板上市。', '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO "fin_company" ("company_id", "company_code", "company_name", "stock_code", "industry_code", "base_currency", "is_demo", "status", "exchange", "industry_name", "market_segment", "is_watchlist", "data_provider", "company_profile", "created_at", "updated_at") VALUES (2, 'BYD', '比亚迪股份有限公司', '002594.SZ', 'AUTOMOTIVE', 'CNY', 0, 1, 'SZ', '汽车/新能源整车', '深市主板', 1, 'eastmoney', '全球新能源汽车及动力电池、电子制造与轨道交通综合产业龙头，深市主板上市。', '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO "fin_company" ("company_id", "company_code", "company_name", "stock_code", "industry_code", "base_currency", "is_demo", "status", "exchange", "industry_name", "market_segment", "is_watchlist", "data_provider", "company_profile", "created_at", "updated_at") VALUES (3, 'MOUTAI', '贵州茅台酒股份有限公司', '600519.SH', 'FOOD_BEV', 'CNY', 0, 1, 'SH', '食品饮料/白酒', '沪市主板', 1, 'eastmoney', '中国高端酱香型白酒龙头企业，具备高毛利与强劲经营性现金流特征，沪市主板上市。', '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO "fin_company" ("company_id", "company_code", "company_name", "stock_code", "industry_code", "base_currency", "is_demo", "status", "exchange", "industry_name", "market_segment", "is_watchlist", "data_provider", "company_profile", "created_at", "updated_at") VALUES (4, 'MIDEA', '美的集团股份有限公司', '000333.SZ', 'HOME_APPL', 'CNY', 0, 1, 'SZ', '家用电器/智能制造', '深市主板', 1, 'eastmoney', '覆盖智能家居、新能源与工业技术、智能建筑科技、机器人与自动化的全球化科技集团。', '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO "fin_company" ("company_id", "company_code", "company_name", "stock_code", "industry_code", "base_currency", "is_demo", "status", "exchange", "industry_name", "market_segment", "is_watchlist", "data_provider", "company_profile", "created_at", "updated_at") VALUES (5, 'LONGI', '隆基绿能科技股份有限公司', '601012.SH', 'SOLAR_PV', 'CNY', 0, 1, 'SH', '光伏设备/新能源', '沪市主板', 1, 'eastmoney', '全球领先的太阳能单晶硅片、高效电池及光伏组件制造商，周期波动特征显著。', '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO "sys_user_scope" ("scope_id", "user_id", "company_id", "dept_id", "account_scope", "indicator_scope", "status", "created_at") VALUES (1, 1, 1, 2, '*', '*', 1, '2026-12-09 09:00:00');
INSERT INTO "sys_user_scope" ("scope_id", "user_id", "company_id", "dept_id", "account_scope", "indicator_scope", "status", "created_at") VALUES (2, 1, 2, 2, '*', '*', 1, '2026-12-09 09:00:00');
INSERT INTO "sys_user_scope" ("scope_id", "user_id", "company_id", "dept_id", "account_scope", "indicator_scope", "status", "created_at") VALUES (3, 1, 3, 2, '*', '*', 1, '2026-12-09 09:00:00');
INSERT INTO "sys_user_scope" ("scope_id", "user_id", "company_id", "dept_id", "account_scope", "indicator_scope", "status", "created_at") VALUES (4, 1, 4, 2, '*', '*', 1, '2026-12-09 09:00:00');
INSERT INTO "sys_user_scope" ("scope_id", "user_id", "company_id", "dept_id", "account_scope", "indicator_scope", "status", "created_at") VALUES (5, 1, 5, 2, '*', '*', 1, '2026-12-09 09:00:00');
INSERT INTO "sys_user_scope" ("scope_id", "user_id", "company_id", "dept_id", "account_scope", "indicator_scope", "status", "created_at") VALUES (6, 2, 1, 2, '*', '*', 1, '2026-12-09 09:00:00');
INSERT INTO "sys_user_scope" ("scope_id", "user_id", "company_id", "dept_id", "account_scope", "indicator_scope", "status", "created_at") VALUES (7, 2, 2, 2, '*', '*', 1, '2026-12-09 09:00:00');
INSERT INTO "sys_user_scope" ("scope_id", "user_id", "company_id", "dept_id", "account_scope", "indicator_scope", "status", "created_at") VALUES (8, 2, 3, 2, '*', '*', 1, '2026-12-09 09:00:00');
INSERT INTO "sys_user_scope" ("scope_id", "user_id", "company_id", "dept_id", "account_scope", "indicator_scope", "status", "created_at") VALUES (9, 2, 4, 2, '*', '*', 1, '2026-12-09 09:00:00');
INSERT INTO "sys_user_scope" ("scope_id", "user_id", "company_id", "dept_id", "account_scope", "indicator_scope", "status", "created_at") VALUES (10, 2, 5, 2, '*', '*', 1, '2026-12-09 09:00:00');
INSERT INTO "sys_user_scope" ("scope_id", "user_id", "company_id", "dept_id", "account_scope", "indicator_scope", "status", "created_at") VALUES (11, 3, 1, 3, 'EXTERNAL', 'EXTERNAL', 1, '2026-12-09 09:00:00');
INSERT INTO "sys_user_scope" ("scope_id", "user_id", "company_id", "dept_id", "account_scope", "indicator_scope", "status", "created_at") VALUES (12, 3, 2, 3, 'EXTERNAL', 'EXTERNAL', 1, '2026-12-09 09:00:00');
INSERT INTO "sys_user_scope" ("scope_id", "user_id", "company_id", "dept_id", "account_scope", "indicator_scope", "status", "created_at") VALUES (13, 3, 3, 3, 'EXTERNAL', 'EXTERNAL', 1, '2026-12-09 09:00:00');
INSERT INTO "sys_user_scope" ("scope_id", "user_id", "company_id", "dept_id", "account_scope", "indicator_scope", "status", "created_at") VALUES (14, 3, 4, 3, 'EXTERNAL', 'EXTERNAL', 1, '2026-12-09 09:00:00');
INSERT INTO "sys_user_scope" ("scope_id", "user_id", "company_id", "dept_id", "account_scope", "indicator_scope", "status", "created_at") VALUES (15, 3, 5, 3, 'EXTERNAL', 'EXTERNAL', 1, '2026-12-09 09:00:00');
INSERT INTO "sys_user_scope" ("scope_id", "user_id", "company_id", "dept_id", "account_scope", "indicator_scope", "status", "created_at") VALUES (16, 4, 1, 4, '*', '*', 1, '2026-12-09 09:00:00');
INSERT INTO "sys_user_scope" ("scope_id", "user_id", "company_id", "dept_id", "account_scope", "indicator_scope", "status", "created_at") VALUES (17, 4, 2, 4, '*', '*', 1, '2026-12-09 09:00:00');
INSERT INTO "sys_user_scope" ("scope_id", "user_id", "company_id", "dept_id", "account_scope", "indicator_scope", "status", "created_at") VALUES (18, 4, 3, 4, '*', '*', 1, '2026-12-09 09:00:00');
INSERT INTO "sys_user_scope" ("scope_id", "user_id", "company_id", "dept_id", "account_scope", "indicator_scope", "status", "created_at") VALUES (19, 4, 4, 4, '*', '*', 1, '2026-12-09 09:00:00');
INSERT INTO "sys_user_scope" ("scope_id", "user_id", "company_id", "dept_id", "account_scope", "indicator_scope", "status", "created_at") VALUES (20, 4, 5, 4, '*', '*', 1, '2026-12-09 09:00:00');
INSERT INTO "sys_user_scope" ("scope_id", "user_id", "company_id", "dept_id", "account_scope", "indicator_scope", "status", "created_at") VALUES (21, 5, 1, 5, '*', '*', 1, '2026-12-09 09:00:00');
INSERT INTO "sys_user_scope" ("scope_id", "user_id", "company_id", "dept_id", "account_scope", "indicator_scope", "status", "created_at") VALUES (22, 5, 2, 5, '*', '*', 1, '2026-12-09 09:00:00');
INSERT INTO "sys_user_scope" ("scope_id", "user_id", "company_id", "dept_id", "account_scope", "indicator_scope", "status", "created_at") VALUES (23, 5, 3, 5, '*', '*', 1, '2026-12-09 09:00:00');
INSERT INTO "sys_user_scope" ("scope_id", "user_id", "company_id", "dept_id", "account_scope", "indicator_scope", "status", "created_at") VALUES (24, 5, 4, 5, '*', '*', 1, '2026-12-09 09:00:00');
INSERT INTO "sys_user_scope" ("scope_id", "user_id", "company_id", "dept_id", "account_scope", "indicator_scope", "status", "created_at") VALUES (25, 5, 5, 5, '*', '*', 1, '2026-12-09 09:00:00');
INSERT INTO "data_source" ("source_id", "source_code", "source_name", "source_type", "company_id", "conn_config", "extract_freq", "retry_times", "retry_interval_sec", "field_map", "clean_strategy", "status", "last_sync_at", "quality_score", "operator_id", "is_deleted", "created_at", "updated_at") VALUES (1, 'DS-EM-CATL', '宁德时代-东方财富F10公开财报源', 'public_api', 1, '{"provider":"eastmoney","secucode":"300750.SZ","endpoint":"https://datacenter.eastmoney.com/securities/api/data/v1/get","standard":"CAS"}', '0 6 * * 1', 3, 60, '{"REPORT_DATE":"report_date","TOTAL_ASSETS":"ASSET_TOTAL","TOTAL_OPERATE_INCOME":"REV"}', 'standard', 1, NULL, 100.0, 5, 0, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO "data_source" ("source_id", "source_code", "source_name", "source_type", "company_id", "conn_config", "extract_freq", "retry_times", "retry_interval_sec", "field_map", "clean_strategy", "status", "last_sync_at", "quality_score", "operator_id", "is_deleted", "created_at", "updated_at") VALUES (2, 'DS-EM-BYD', '比亚迪-东方财富F10公开财报源', 'public_api', 2, '{"provider":"eastmoney","secucode":"002594.SZ","endpoint":"https://datacenter.eastmoney.com/securities/api/data/v1/get","standard":"CAS"}', '0 6 * * 1', 3, 60, '{"REPORT_DATE":"report_date","TOTAL_ASSETS":"ASSET_TOTAL","TOTAL_OPERATE_INCOME":"REV"}', 'standard', 1, NULL, 100.0, 5, 0, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO "data_source" ("source_id", "source_code", "source_name", "source_type", "company_id", "conn_config", "extract_freq", "retry_times", "retry_interval_sec", "field_map", "clean_strategy", "status", "last_sync_at", "quality_score", "operator_id", "is_deleted", "created_at", "updated_at") VALUES (3, 'DS-EM-MOUTAI', '贵州茅台-东方财富F10公开财报源', 'public_api', 3, '{"provider":"eastmoney","secucode":"600519.SH","endpoint":"https://datacenter.eastmoney.com/securities/api/data/v1/get","standard":"CAS"}', '0 6 * * 1', 3, 60, '{"REPORT_DATE":"report_date","TOTAL_ASSETS":"ASSET_TOTAL","TOTAL_OPERATE_INCOME":"REV"}', 'standard', 1, NULL, 100.0, 5, 0, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO "data_source" ("source_id", "source_code", "source_name", "source_type", "company_id", "conn_config", "extract_freq", "retry_times", "retry_interval_sec", "field_map", "clean_strategy", "status", "last_sync_at", "quality_score", "operator_id", "is_deleted", "created_at", "updated_at") VALUES (4, 'DS-EM-MIDEA', '美的集团-东方财富F10公开财报源', 'public_api', 4, '{"provider":"eastmoney","secucode":"000333.SZ","endpoint":"https://datacenter.eastmoney.com/securities/api/data/v1/get","standard":"CAS"}', '0 6 * * 1', 3, 60, '{"REPORT_DATE":"report_date","TOTAL_ASSETS":"ASSET_TOTAL","TOTAL_OPERATE_INCOME":"REV"}', 'standard', 1, NULL, 100.0, 5, 0, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO "data_source" ("source_id", "source_code", "source_name", "source_type", "company_id", "conn_config", "extract_freq", "retry_times", "retry_interval_sec", "field_map", "clean_strategy", "status", "last_sync_at", "quality_score", "operator_id", "is_deleted", "created_at", "updated_at") VALUES (5, 'DS-EM-LONGI', '隆基绿能-东方财富F10公开财报源', 'public_api', 5, '{"provider":"eastmoney","secucode":"601012.SH","endpoint":"https://datacenter.eastmoney.com/securities/api/data/v1/get","standard":"CAS"}', '0 6 * * 1', 3, 60, '{"REPORT_DATE":"report_date","TOTAL_ASSETS":"ASSET_TOTAL","TOTAL_OPERATE_INCOME":"REV"}', 'standard', 1, NULL, 100.0, 5, 0, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO "data_source" ("source_id", "source_code", "source_name", "source_type", "company_id", "conn_config", "extract_freq", "retry_times", "retry_interval_sec", "field_map", "clean_strategy", "status", "last_sync_at", "quality_score", "operator_id", "is_deleted", "created_at", "updated_at") VALUES (6, 'DS-FILE-PUBLIC', '上市公司公开财报文件上传源(CSV/XLSX/PDF)', 'file', 1, '{"storage":"local_public_archive","allowed_ext":[".csv",".xlsx",".pdf"]}', '', 1, 30, '{"sheet":"auto","mode":"cas_standard"}', 'strict', 1, NULL, 100.0, 1, 0, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO "sys_data_permission" ("perm_id", "role_code", "company_id", "source_id", "dept_id", "field_name", "mask_rule", "access_scope", "status", "updated_by", "created_at", "updated_at") VALUES (1, 'analyst', 1, 1, 2, 'api_token', 'full_mask', 'read', 1, 5, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO "sys_data_permission" ("perm_id", "role_code", "company_id", "source_id", "dept_id", "field_name", "mask_rule", "access_scope", "status", "updated_by", "created_at", "updated_at") VALUES (2, 'ir', 1, NULL, 3, 'internal_note', 'full_mask', 'read', 1, 5, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO "sys_data_permission" ("perm_id", "role_code", "company_id", "source_id", "dept_id", "field_name", "mask_rule", "access_scope", "status", "updated_by", "created_at", "updated_at") VALUES (3, 'auditor', 1, NULL, 4, 'api_token', 'keep_last4', 'export', 1, 5, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO "sys_data_permission" ("perm_id", "role_code", "company_id", "source_id", "dept_id", "field_name", "mask_rule", "access_scope", "status", "updated_by", "created_at", "updated_at") VALUES (4, 'cfo', 1, NULL, NULL, 'api_token', 'keep_last4', 'export', 1, 5, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO "ai_llm_config" ("llm_id", "provider_code", "provider_name", "model_name", "api_endpoint", "api_key_enc", "is_primary", "fallback_llm_id", "timeout_ms", "connectivity_status", "status", "operator_id", "created_at", "updated_at") VALUES (3, 'rule_engine', '本地财务规则引擎(离线降级)', 'fin-rule-v1', 'local://rule-engine', '', 0, NULL, 2000, 1, 1, 5, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO "ai_llm_config" ("llm_id", "provider_code", "provider_name", "model_name", "api_endpoint", "api_key_enc", "is_primary", "fallback_llm_id", "timeout_ms", "connectivity_status", "status", "operator_id", "created_at", "updated_at") VALUES (2, 'qwen', '通义千问备用大模型(演示占位)', 'qwen-max-demo', 'https://demo.example/llm/qwen', 'ENC(demo-key-backup)', 0, 3, 30000, 1, 1, 5, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO "ai_llm_config" ("llm_id", "provider_code", "provider_name", "model_name", "api_endpoint", "api_key_enc", "is_primary", "fallback_llm_id", "timeout_ms", "connectivity_status", "status", "operator_id", "created_at", "updated_at") VALUES (1, 'openai', '主用大语言模型(演示占位)', 'gpt-4o-demo', 'https://demo.example/llm/primary', 'ENC(demo-key-primary)', 1, 2, 30000, 1, 1, 5, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO "ai_knowledge_base" ("kb_id", "kb_code", "kb_name", "doc_title", "doc_file_name", "doc_content", "top_k", "index_status", "version", "indexed_at", "operator_id", "is_deleted", "created_at", "updated_at") VALUES (1, 'KB-CAS-01', '中国企业会计准则与多公司对标规范库', '上市公司三大合并报表勾稽与比率口径(CAS)', 'cas_standards_v2.md', '合并资产总计=负债合计+所有者权益合计；多上市公司对比须统一采用同类型法定报告期（FY年报或Q3三季报）及万元/亿元统一量纲；经营现金流净额与净利润比值（净现比）持续低于0.8需提示盈利质量关注。', 5, 1, 'V2.0', '2026-12-09 09:00:00', 5, 0, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO "ai_knowledge_base" ("kb_id", "kb_code", "kb_name", "doc_title", "doc_file_name", "doc_content", "top_k", "index_status", "version", "indexed_at", "operator_id", "is_deleted", "created_at", "updated_at") VALUES (2, 'KB-IR-02', '上市公司信息披露与合规解读指引', '公开财报分析与免责规范', 'ir_disclosure_v2.md', '所有财务数据均须标注公开披露报告期、准则（CAS）及出处链接；AI辅助解读与横向对比结论仅作财务分析参考，不构成任何证券投资建议。', 5, 1, 'V2.0', '2026-12-09 09:00:00', 5, 0, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO "ai_agent" ("agent_id", "agent_code", "agent_name", "agent_type", "llm_id", "model_provider", "model_name", "tools", "prompt_tpl", "prompt_version", "kb_id", "status", "timeout_ms", "operator_id", "is_deleted", "created_at", "updated_at") VALUES (1, 'AGT-PARSE-01', '财报采集解析智能体', 'parse', 1, 'openai', 'gpt-4o-mini', '["sync_public_report","parse_excel","parse_pdf","map_account","reconcile_check"]', '对接公开披露三大合并报表与上传文件，严格按CAS标准映射科目并校验恒等勾稽，禁止篡改原始公开披露金额。', 'V2.0', 1, 1, 60000, 5, 0, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO "ai_agent" ("agent_id", "agent_code", "agent_name", "agent_type", "llm_id", "model_provider", "model_name", "tools", "prompt_tpl", "prompt_version", "kb_id", "status", "timeout_ms", "operator_id", "is_deleted", "created_at", "updated_at") VALUES (2, 'AGT-CALC-01', '指标计算与对比智能体', 'calc', 1, 'openai', 'gpt-4o-mini', '["calc_indicator","compare_period","compare_companies"]', '依据多上市公司生效版本法定报告期报表计算偿债、盈利、营运、现金流与成长指标，并支持跨公司横向排序与同口径同比计算。', 'V2.0', 1, 1, 60000, 5, 0, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO "ai_agent" ("agent_id", "agent_code", "agent_name", "agent_type", "llm_id", "model_provider", "model_name", "tools", "prompt_tpl", "prompt_version", "kb_id", "status", "timeout_ms", "operator_id", "is_deleted", "created_at", "updated_at") VALUES (3, 'AGT-RISK-01', '多公司风险识别智能体', 'risk', 1, 'openai', 'gpt-4o-mini', '["eval_alert_rules","score_risk","scan_watchlist"]', '扫描自选池多上市公司异常财务指标与现金流/杠杆风险，输出可追溯成因归因，仅做风险提示不作法律或投资定性。', 'V2.0', 1, 1, 60000, 5, 0, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO "ai_agent" ("agent_id", "agent_code", "agent_name", "agent_type", "llm_id", "model_provider", "model_name", "tools", "prompt_tpl", "prompt_version", "kb_id", "status", "timeout_ms", "operator_id", "is_deleted", "created_at", "updated_at") VALUES (4, 'AGT-REPORT-01', '多公司研报生成智能体', 'report', 2, 'qwen', 'qwen-plus', '["load_template","render_single_report","render_multi_report","attach_citations"]', '基于单公司或多公司对比模板与生效公开数据生成分析报告草稿，所有数字与结论必须附公开报表期间与出处引用。', 'V2.0', 2, 1, 90000, 5, 0, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO "ai_agent" ("agent_id", "agent_code", "agent_name", "agent_type", "llm_id", "model_provider", "model_name", "tools", "prompt_tpl", "prompt_version", "kb_id", "status", "timeout_ms", "operator_id", "is_deleted", "created_at", "updated_at") VALUES (5, 'AGT-QA-01', '多公司财务问答智能体', 'qa', 1, 'openai', 'gpt-4o-mini', '["controlled_query","compare_companies","rag_search","cite_trace"]', '面向单公司深挖与多公司横向对比的自然语言问答，仅基于授权公开报表与生效指标回答并附溯源引用，严禁输出投资建议。', 'V2.0', 1, 1, 60000, 5, 0, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO "agent_workflow" ("workflow_id", "workflow_code", "workflow_name", "trigger_mode", "dag_nodes", "dag_edges", "is_acyclic_verified", "revision", "status", "operator_id", "created_at", "updated_at") VALUES (1, 'WF-PUBLIC-CLOSE', '多上市公司公开财报同步与分析闭环', 'on_statement_active', '[{"id":"n1","name":"公开财报解析","agent_id":1},{"id":"n2","name":"三表勾稽校验","agent_id":1},{"id":"n3","name":"指标与同比计算","agent_id":2},{"id":"n4","name":"多公司风险扫描","agent_id":3},{"id":"n5","name":"研报初稿生成","agent_id":4}]', '[["n1","n2"],["n2","n3"],["n3","n4"],["n4","n5"]]', 1, 1, 1, 5, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO "fin_account" ("account_id", "account_code", "account_name", "std_code", "category", "direction", "is_leaf", "parent_code", "status", "created_at", "updated_at") VALUES (1, '1001', '货币资金', 'CASH', '资产', 1, 1, '10', 1, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO "fin_account" ("account_id", "account_code", "account_name", "std_code", "category", "direction", "is_leaf", "parent_code", "status", "created_at", "updated_at") VALUES (2, '1122', '应收账款', 'AR', '资产', 1, 1, '11', 1, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO "fin_account" ("account_id", "account_code", "account_name", "std_code", "category", "direction", "is_leaf", "parent_code", "status", "created_at", "updated_at") VALUES (3, '1405', '存货', 'INV', '资产', 1, 1, '14', 1, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO "fin_account" ("account_id", "account_code", "account_name", "std_code", "category", "direction", "is_leaf", "parent_code", "status", "created_at", "updated_at") VALUES (4, '1499', '其他流动资产', 'OTHER_CA', '资产', 1, 1, '14', 1, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO "fin_account" ("account_id", "account_code", "account_name", "std_code", "category", "direction", "is_leaf", "parent_code", "status", "created_at", "updated_at") VALUES (5, '1500', '流动资产合计', 'CA_TOTAL', '资产', 1, 0, '1', 1, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO "fin_account" ("account_id", "account_code", "account_name", "std_code", "category", "direction", "is_leaf", "parent_code", "status", "created_at", "updated_at") VALUES (6, '1601', '固定资产', 'FA', '资产', 1, 1, '16', 1, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO "fin_account" ("account_id", "account_code", "account_name", "std_code", "category", "direction", "is_leaf", "parent_code", "status", "created_at", "updated_at") VALUES (7, '1701', '无形资产', 'INTANGIBLE', '资产', 1, 1, '17', 1, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO "fin_account" ("account_id", "account_code", "account_name", "std_code", "category", "direction", "is_leaf", "parent_code", "status", "created_at", "updated_at") VALUES (8, '1999', '资产总计', 'ASSET_TOTAL', '资产', 1, 0, '', 1, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO "fin_account" ("account_id", "account_code", "account_name", "std_code", "category", "direction", "is_leaf", "parent_code", "status", "created_at", "updated_at") VALUES (9, '2202', '应付账款', 'AP', '负债', 2, 1, '22', 1, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO "fin_account" ("account_id", "account_code", "account_name", "std_code", "category", "direction", "is_leaf", "parent_code", "status", "created_at", "updated_at") VALUES (10, '2001', '短期借款', 'ST_DEBT', '负债', 2, 1, '20', 1, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO "fin_account" ("account_id", "account_code", "account_name", "std_code", "category", "direction", "is_leaf", "parent_code", "status", "created_at", "updated_at") VALUES (11, '2500', '流动负债合计', 'CL_TOTAL', '负债', 2, 0, '2', 1, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO "fin_account" ("account_id", "account_code", "account_name", "std_code", "category", "direction", "is_leaf", "parent_code", "status", "created_at", "updated_at") VALUES (12, '2501', '长期借款', 'LT_DEBT', '负债', 2, 1, '25', 1, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO "fin_account" ("account_id", "account_code", "account_name", "std_code", "category", "direction", "is_leaf", "parent_code", "status", "created_at", "updated_at") VALUES (13, '2999', '负债合计', 'LIAB_TOTAL', '负债', 2, 0, '', 1, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO "fin_account" ("account_id", "account_code", "account_name", "std_code", "category", "direction", "is_leaf", "parent_code", "status", "created_at", "updated_at") VALUES (14, '4001', '实收资本(股本)', 'CAPITAL', '权益', 2, 1, '40', 1, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO "fin_account" ("account_id", "account_code", "account_name", "std_code", "category", "direction", "is_leaf", "parent_code", "status", "created_at", "updated_at") VALUES (15, '4101', '盈余公积', 'SURPLUS', '权益', 2, 1, '41', 1, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO "fin_account" ("account_id", "account_code", "account_name", "std_code", "category", "direction", "is_leaf", "parent_code", "status", "created_at", "updated_at") VALUES (16, '4104', '未分配利润', 'RETAINED', '权益', 2, 1, '41', 1, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO "fin_account" ("account_id", "account_code", "account_name", "std_code", "category", "direction", "is_leaf", "parent_code", "status", "created_at", "updated_at") VALUES (17, '4999', '所有者权益合计', 'EQUITY_TOTAL', '权益', 2, 0, '', 1, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO "fin_account" ("account_id", "account_code", "account_name", "std_code", "category", "direction", "is_leaf", "parent_code", "status", "created_at", "updated_at") VALUES (18, '6001', '营业收入', 'REV', '损益', 2, 1, '60', 1, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO "fin_account" ("account_id", "account_code", "account_name", "std_code", "category", "direction", "is_leaf", "parent_code", "status", "created_at", "updated_at") VALUES (19, '6401', '营业成本', 'COGS', '损益', 1, 1, '64', 1, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO "fin_account" ("account_id", "account_code", "account_name", "std_code", "category", "direction", "is_leaf", "parent_code", "status", "created_at", "updated_at") VALUES (20, '6600', '期间费用', 'OPEX', '损益', 1, 1, '66', 1, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO "fin_account" ("account_id", "account_code", "account_name", "std_code", "category", "direction", "is_leaf", "parent_code", "status", "created_at", "updated_at") VALUES (21, '6603', '利息支出', 'INTEREST_EXP', '损益', 1, 1, '66', 1, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO "fin_account" ("account_id", "account_code", "account_name", "std_code", "category", "direction", "is_leaf", "parent_code", "status", "created_at", "updated_at") VALUES (22, '6801', '所得税费用', 'TAX_EXP', '损益', 1, 1, '68', 1, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO "fin_account" ("account_id", "account_code", "account_name", "std_code", "category", "direction", "is_leaf", "parent_code", "status", "created_at", "updated_at") VALUES (23, '6999', '净利润', 'NET_PROFIT', '损益', 2, 0, '', 1, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO "fin_account" ("account_id", "account_code", "account_name", "std_code", "category", "direction", "is_leaf", "parent_code", "status", "created_at", "updated_at") VALUES (24, '7001', '经营活动现金流量净额', 'OCF', '现金流', 1, 1, '70', 1, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO "fin_account" ("account_id", "account_code", "account_name", "std_code", "category", "direction", "is_leaf", "parent_code", "status", "created_at", "updated_at") VALUES (25, '7002', '资本性支出', 'CAPEX', '现金流', 1, 1, '70', 1, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO "fin_account" ("account_id", "account_code", "account_name", "std_code", "category", "direction", "is_leaf", "parent_code", "status", "created_at", "updated_at") VALUES (26, '7003', '筹资活动现金流量净额', 'FCF_FIN', '现金流', 1, 1, '70', 1, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO "fin_account" ("account_id", "account_code", "account_name", "std_code", "category", "direction", "is_leaf", "parent_code", "status", "created_at", "updated_at") VALUES (27, '1899', '非流动资产合计', 'NCA_TOTAL', '资产', 1, 0, '1', 1, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO "fin_account" ("account_id", "account_code", "account_name", "std_code", "category", "direction", "is_leaf", "parent_code", "status", "created_at", "updated_at") VALUES (28, '2899', '非流动负债合计', 'NCL_TOTAL', '负债', 2, 0, '2', 1, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO "fin_account" ("account_id", "account_code", "account_name", "std_code", "category", "direction", "is_leaf", "parent_code", "status", "created_at", "updated_at") VALUES (29, '4900', '归属于母公司所有者权益合计', 'PARENT_EQUITY', '权益', 2, 0, '4', 1, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO "fin_account" ("account_id", "account_code", "account_name", "std_code", "category", "direction", "is_leaf", "parent_code", "status", "created_at", "updated_at") VALUES (30, '2205', '合同负债', 'CONTRACT_LIAB', '负债', 2, 1, '22', 1, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO "fin_account" ("account_id", "account_code", "account_name", "std_code", "category", "direction", "is_leaf", "parent_code", "status", "created_at", "updated_at") VALUES (31, '6604', '研发费用', 'RND_EXP', '损益', 1, 1, '66', 1, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO "fin_account" ("account_id", "account_code", "account_name", "std_code", "category", "direction", "is_leaf", "parent_code", "status", "created_at", "updated_at") VALUES (32, '6601', '销售费用', 'SELL_EXP', '损益', 1, 1, '66', 1, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO "fin_account" ("account_id", "account_code", "account_name", "std_code", "category", "direction", "is_leaf", "parent_code", "status", "created_at", "updated_at") VALUES (33, '6602', '管理费用', 'ADMIN_EXP', '损益', 1, 1, '66', 1, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO "fin_account" ("account_id", "account_code", "account_name", "std_code", "category", "direction", "is_leaf", "parent_code", "status", "created_at", "updated_at") VALUES (34, '6605', '财务费用', 'FIN_EXP', '损益', 1, 1, '66', 1, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO "fin_account" ("account_id", "account_code", "account_name", "std_code", "category", "direction", "is_leaf", "parent_code", "status", "created_at", "updated_at") VALUES (35, '6900', '营业利润', 'OPER_PROFIT', '损益', 2, 0, '6', 1, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO "fin_account" ("account_id", "account_code", "account_name", "std_code", "category", "direction", "is_leaf", "parent_code", "status", "created_at", "updated_at") VALUES (36, '6950', '利润总额', 'TOTAL_PROFIT', '损益', 2, 0, '6', 1, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO "fin_account" ("account_id", "account_code", "account_name", "std_code", "category", "direction", "is_leaf", "parent_code", "status", "created_at", "updated_at") VALUES (37, '6998', '归属于母公司所有者的净利润', 'PARENT_NET_PROFIT', '损益', 2, 0, '6', 1, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO "fin_account" ("account_id", "account_code", "account_name", "std_code", "category", "direction", "is_leaf", "parent_code", "status", "created_at", "updated_at") VALUES (38, '7004', '投资活动现金流量净额', 'ICF', '现金流', 1, 1, '70', 1, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO "fin_stmt_template" ("template_id", "template_code", "template_name", "stmt_type", "version", "structure_config", "status", "created_by", "created_at", "updated_at") VALUES (1, 'TPL-CAS-V2', '上市公司CAS合并三大报表标准模板 V2.0', 0, 'V2.0', '{"standard":"CAS","unit":"万元","statements":[1,2,3]}', 1, 5, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO "fin_stmt_template" ("template_id", "template_code", "template_name", "stmt_type", "version", "structure_config", "status", "created_by", "created_at", "updated_at") VALUES (2, 'TPL-UPLOAD-V2', '公开财报文件导入通用模板 V2.0', 0, 'V2.0', '{"standard":"CAS","unit":"万元","allow_csv_xlsx_pdf":true}', 1, 5, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO "fin_account_mapping" ("mapping_id", "template_id", "source_account_name", "std_account_id", "std_code", "map_status", "created_at", "updated_at") VALUES (1, 1, '货币资金', 1, 'CASH', 1, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO "fin_account_mapping" ("mapping_id", "template_id", "source_account_name", "std_account_id", "std_code", "map_status", "created_at", "updated_at") VALUES (2, 1, '应收账款', 2, 'AR', 1, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO "fin_account_mapping" ("mapping_id", "template_id", "source_account_name", "std_account_id", "std_code", "map_status", "created_at", "updated_at") VALUES (3, 1, '存货', 3, 'INV', 1, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO "fin_account_mapping" ("mapping_id", "template_id", "source_account_name", "std_account_id", "std_code", "map_status", "created_at", "updated_at") VALUES (4, 1, '流动资产合计', 5, 'CA_TOTAL', 1, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO "fin_account_mapping" ("mapping_id", "template_id", "source_account_name", "std_account_id", "std_code", "map_status", "created_at", "updated_at") VALUES (5, 1, '非流动资产合计', 27, 'NCA_TOTAL', 1, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO "fin_account_mapping" ("mapping_id", "template_id", "source_account_name", "std_account_id", "std_code", "map_status", "created_at", "updated_at") VALUES (6, 1, '资产总计', 8, 'ASSET_TOTAL', 1, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO "fin_account_mapping" ("mapping_id", "template_id", "source_account_name", "std_account_id", "std_code", "map_status", "created_at", "updated_at") VALUES (7, 1, '流动负债合计', 11, 'CL_TOTAL', 1, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO "fin_account_mapping" ("mapping_id", "template_id", "source_account_name", "std_account_id", "std_code", "map_status", "created_at", "updated_at") VALUES (8, 1, '非流动负债合计', 28, 'NCL_TOTAL', 1, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO "fin_account_mapping" ("mapping_id", "template_id", "source_account_name", "std_account_id", "std_code", "map_status", "created_at", "updated_at") VALUES (9, 1, '负债合计', 13, 'LIAB_TOTAL', 1, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO "fin_account_mapping" ("mapping_id", "template_id", "source_account_name", "std_account_id", "std_code", "map_status", "created_at", "updated_at") VALUES (10, 1, '合同负债', 30, 'CONTRACT_LIAB', 1, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO "fin_account_mapping" ("mapping_id", "template_id", "source_account_name", "std_account_id", "std_code", "map_status", "created_at", "updated_at") VALUES (11, 1, '归属于母公司所有者权益合计', 29, 'PARENT_EQUITY', 1, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO "fin_account_mapping" ("mapping_id", "template_id", "source_account_name", "std_account_id", "std_code", "map_status", "created_at", "updated_at") VALUES (12, 1, '所有者权益合计', 17, 'EQUITY_TOTAL', 1, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO "fin_account_mapping" ("mapping_id", "template_id", "source_account_name", "std_account_id", "std_code", "map_status", "created_at", "updated_at") VALUES (13, 1, '营业收入', 18, 'REV', 1, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO "fin_account_mapping" ("mapping_id", "template_id", "source_account_name", "std_account_id", "std_code", "map_status", "created_at", "updated_at") VALUES (14, 1, '营业成本', 19, 'COGS', 1, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO "fin_account_mapping" ("mapping_id", "template_id", "source_account_name", "std_account_id", "std_code", "map_status", "created_at", "updated_at") VALUES (15, 1, '销售费用', 32, 'SELL_EXP', 1, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO "fin_account_mapping" ("mapping_id", "template_id", "source_account_name", "std_account_id", "std_code", "map_status", "created_at", "updated_at") VALUES (16, 1, '管理费用', 33, 'ADMIN_EXP', 1, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO "fin_account_mapping" ("mapping_id", "template_id", "source_account_name", "std_account_id", "std_code", "map_status", "created_at", "updated_at") VALUES (17, 1, '研发费用', 31, 'RND_EXP', 1, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO "fin_account_mapping" ("mapping_id", "template_id", "source_account_name", "std_account_id", "std_code", "map_status", "created_at", "updated_at") VALUES (18, 1, '财务费用', 34, 'FIN_EXP', 1, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO "fin_account_mapping" ("mapping_id", "template_id", "source_account_name", "std_account_id", "std_code", "map_status", "created_at", "updated_at") VALUES (19, 1, '营业利润', 35, 'OPER_PROFIT', 1, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO "fin_account_mapping" ("mapping_id", "template_id", "source_account_name", "std_account_id", "std_code", "map_status", "created_at", "updated_at") VALUES (20, 1, '利润总额', 36, 'TOTAL_PROFIT', 1, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO "fin_account_mapping" ("mapping_id", "template_id", "source_account_name", "std_account_id", "std_code", "map_status", "created_at", "updated_at") VALUES (21, 1, '净利润', 23, 'NET_PROFIT', 1, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO "fin_account_mapping" ("mapping_id", "template_id", "source_account_name", "std_account_id", "std_code", "map_status", "created_at", "updated_at") VALUES (22, 1, '归属于母公司所有者的净利润', 37, 'PARENT_NET_PROFIT', 1, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO "fin_account_mapping" ("mapping_id", "template_id", "source_account_name", "std_account_id", "std_code", "map_status", "created_at", "updated_at") VALUES (23, 1, '经营活动产生的现金流量净额', 24, 'OCF', 1, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO "fin_account_mapping" ("mapping_id", "template_id", "source_account_name", "std_account_id", "std_code", "map_status", "created_at", "updated_at") VALUES (24, 1, '投资活动产生的现金流量净额', 38, 'ICF', 1, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO "fin_account_mapping" ("mapping_id", "template_id", "source_account_name", "std_account_id", "std_code", "map_status", "created_at", "updated_at") VALUES (25, 1, '筹资活动产生的现金流量净额', 26, 'FCF_FIN', 1, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO "fin_indicator_def" ("ind_def_id", "ind_code", "ind_name", "ind_category", "formula_expr", "formula_desc", "ref_accounts", "unit", "is_external_visible", "status", "operator_id", "created_at", "updated_at") VALUES (1, 'CURRENT_RATIO', '流动比率', 'solvency', 'CA_TOTAL / CL_TOTAL', '流动资产合计 / 流动负债合计', '["CA_TOTAL","CL_TOTAL"]', '倍', 1, 1, 1, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO "fin_indicator_def" ("ind_def_id", "ind_code", "ind_name", "ind_category", "formula_expr", "formula_desc", "ref_accounts", "unit", "is_external_visible", "status", "operator_id", "created_at", "updated_at") VALUES (2, 'QUICK_RATIO', '速动比率', 'solvency', '(CA_TOTAL - INV) / CL_TOTAL', '(流动资产合计 - 存货) / 流动负债合计', '["CA_TOTAL","INV","CL_TOTAL"]', '倍', 1, 1, 1, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO "fin_indicator_def" ("ind_def_id", "ind_code", "ind_name", "ind_category", "formula_expr", "formula_desc", "ref_accounts", "unit", "is_external_visible", "status", "operator_id", "created_at", "updated_at") VALUES (3, 'DEBT_ASSET_RATIO', '资产负债率', 'solvency', 'LIAB_TOTAL / ASSET_TOTAL * 100', '负债合计 / 资产总计 × 100%', '["LIAB_TOTAL","ASSET_TOTAL"]', '%', 1, 1, 1, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO "fin_indicator_def" ("ind_def_id", "ind_code", "ind_name", "ind_category", "formula_expr", "formula_desc", "ref_accounts", "unit", "is_external_visible", "status", "operator_id", "created_at", "updated_at") VALUES (4, 'INTEREST_COVERAGE', '利息保障倍数', 'solvency', 'EBIT / INTEREST_EXP', '息税前利润 / 利息支出', '["NET_PROFIT","TAX_EXP","INTEREST_EXP"]', '倍', 1, 1, 1, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO "fin_indicator_def" ("ind_def_id", "ind_code", "ind_name", "ind_category", "formula_expr", "formula_desc", "ref_accounts", "unit", "is_external_visible", "status", "operator_id", "created_at", "updated_at") VALUES (5, 'GROSS_MARGIN', '毛利率', 'profitability', '(REV - COGS) / REV * 100', '(营业收入 - 营业成本) / 营业收入 × 100%', '["REV","COGS"]', '%', 1, 1, 1, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO "fin_indicator_def" ("ind_def_id", "ind_code", "ind_name", "ind_category", "formula_expr", "formula_desc", "ref_accounts", "unit", "is_external_visible", "status", "operator_id", "created_at", "updated_at") VALUES (6, 'NET_MARGIN', '净利率', 'profitability', 'NET_PROFIT / REV * 100', '净利润 / 营业收入 × 100%', '["NET_PROFIT","REV"]', '%', 1, 1, 1, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO "fin_indicator_def" ("ind_def_id", "ind_code", "ind_name", "ind_category", "formula_expr", "formula_desc", "ref_accounts", "unit", "is_external_visible", "status", "operator_id", "created_at", "updated_at") VALUES (7, 'ROE', '净资产收益率', 'profitability', 'PARENT_NET_PROFIT / PARENT_EQUITY * 100', '归母净利润 / 归母所有者权益 × 100%', '["PARENT_NET_PROFIT","PARENT_EQUITY"]', '%', 1, 1, 1, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO "fin_indicator_def" ("ind_def_id", "ind_code", "ind_name", "ind_category", "formula_expr", "formula_desc", "ref_accounts", "unit", "is_external_visible", "status", "operator_id", "created_at", "updated_at") VALUES (8, 'AR_TURNOVER', '应收账款周转率', 'operation', 'REV / AVG(AR)', '营业收入 / 期初期末平均应收账款', '["REV","AR"]', '次', 1, 1, 1, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO "fin_indicator_def" ("ind_def_id", "ind_code", "ind_name", "ind_category", "formula_expr", "formula_desc", "ref_accounts", "unit", "is_external_visible", "status", "operator_id", "created_at", "updated_at") VALUES (9, 'REV_GROWTH', '营收同比增长率', 'growth', '(REV - PREV_REV) / PREV_REV * 100', '(本期营业收入 - 去年同期营业收入) / 去年同期营业收入 × 100%', '["REV"]', '%', 1, 1, 1, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO "fin_indicator_def" ("ind_def_id", "ind_code", "ind_name", "ind_category", "formula_expr", "formula_desc", "ref_accounts", "unit", "is_external_visible", "status", "operator_id", "created_at", "updated_at") VALUES (10, 'OCF_RATIO', '经营现金流比率', 'cashflow', 'OCF / CL_TOTAL * 100', '经营活动现金流量净额 / 流动负债合计 × 100%', '["OCF","CL_TOTAL"]', '%', 1, 1, 1, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO "fin_indicator_def" ("ind_def_id", "ind_code", "ind_name", "ind_category", "formula_expr", "formula_desc", "ref_accounts", "unit", "is_external_visible", "status", "operator_id", "created_at", "updated_at") VALUES (11, 'FREE_CASH_FLOW', '自由现金流', 'cashflow', 'OCF - CAPEX', '经营活动现金流量净额 - 资本性支出', '["OCF","CAPEX"]', '万元', 1, 1, 1, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO "fin_indicator_def" ("ind_def_id", "ind_code", "ind_name", "ind_category", "formula_expr", "formula_desc", "ref_accounts", "unit", "is_external_visible", "status", "operator_id", "created_at", "updated_at") VALUES (12, 'RND_RATIO', '研发费用率', 'growth', 'RND_EXP / REV * 100', '研发费用 / 营业收入 × 100%', '["RND_EXP","REV"]', '%', 1, 1, 1, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO "fin_indicator_def" ("ind_def_id", "ind_code", "ind_name", "ind_category", "formula_expr", "formula_desc", "ref_accounts", "unit", "is_external_visible", "status", "operator_id", "created_at", "updated_at") VALUES (13, 'OCF_TO_PROFIT', '净现比', 'cashflow', 'OCF / NET_PROFIT', '经营活动现金流量净额 / 净利润', '["OCF","NET_PROFIT"]', '倍', 1, 1, 1, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO "fin_indicator_def" ("ind_def_id", "ind_code", "ind_name", "ind_category", "formula_expr", "formula_desc", "ref_accounts", "unit", "is_external_visible", "status", "operator_id", "created_at", "updated_at") VALUES (14, 'ASSET_TURNOVER', '总资产周转率', 'operation', 'REV / ASSET_TOTAL', '营业收入 / 资产总计', '["REV","ASSET_TOTAL"]', '次', 1, 1, 1, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO "risk_alert_rule" ("rule_id", "rule_code", "rule_name", "rule_category", "ind_code", "condition_expr", "alert_level", "owner_id", "rule_source", "is_active", "created_by", "created_at", "updated_at") VALUES (1, 'RULE-CF-01', '经营现金流净额为负或净现比偏低', 'indicator', 'OCF_TO_PROFIT', 'OCF_TO_PROFIT < 0.8', 3, 1, '上市公司财务质量监测规则R-01', 1, 2, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO "risk_alert_rule" ("rule_id", "rule_code", "rule_name", "rule_category", "ind_code", "condition_expr", "alert_level", "owner_id", "rule_source", "is_active", "created_by", "created_at", "updated_at") VALUES (2, 'RULE-LEV-01', '资产负债率偏高预警', 'indicator', 'DEBT_ASSET_RATIO', 'DEBT_ASSET_RATIO >= 70.0', 2, 1, '资本结构稳健性阈值R-02', 1, 2, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO "risk_alert_rule" ("rule_id", "rule_code", "rule_name", "rule_category", "ind_code", "condition_expr", "alert_level", "owner_id", "rule_source", "is_active", "created_by", "created_at", "updated_at") VALUES (3, 'RULE-GM-01', '盈利能力下滑关注', 'indicator', 'NET_MARGIN', 'NET_MARGIN < 0', 3, 1, '盈利异常监测规则R-03', 1, 2, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO "risk_alert_rule" ("rule_id", "rule_code", "rule_name", "rule_category", "ind_code", "condition_expr", "alert_level", "owner_id", "rule_source", "is_active", "created_by", "created_at", "updated_at") VALUES (4, 'RULE-LIQ-01', '短期偿债流动比率偏低', 'indicator', 'CURRENT_RATIO', 'CURRENT_RATIO < 1.0', 2, 1, '短期流动性风控规则R-04', 1, 2, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO "risk_alert_rule" ("rule_id", "rule_code", "rule_name", "rule_category", "ind_code", "condition_expr", "alert_level", "owner_id", "rule_source", "is_active", "created_by", "created_at", "updated_at") VALUES (5, 'RULE-DISC-01', '公开披露指标完整性核查', 'compliance', 'ROE', '披露关键指标缺失项 > 0', 1, 3, '监管信息披露规范D-01', 1, 2, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO "peer_company" ("peer_id", "company_code", "company_name", "industry_code", "audit_status", "fin_summary", "valuation_pe", "valuation_pb", "valuation_date", "source", "is_active", "operator_id", "auditor_id", "created_at", "updated_at") VALUES (1, '300014.SZ', '惠州亿纬锂能股份有限公司', 'POWER_EQUIP', 1, NULL, NULL, NULL, NULL, '东方财富证券F10公开披露', 1, 3, 2, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO "peer_company" ("peer_id", "company_code", "company_name", "industry_code", "audit_status", "fin_summary", "valuation_pe", "valuation_pb", "valuation_date", "source", "is_active", "operator_id", "auditor_id", "created_at", "updated_at") VALUES (2, '000858.SZ', '宜宾五粮液股份有限公司', 'FOOD_BEV', 1, NULL, NULL, NULL, NULL, '东方财富证券F10公开披露', 1, 3, 2, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO "peer_company" ("peer_id", "company_code", "company_name", "industry_code", "audit_status", "fin_summary", "valuation_pe", "valuation_pb", "valuation_date", "source", "is_active", "operator_id", "auditor_id", "created_at", "updated_at") VALUES (3, '000651.SZ', '珠海格力电器股份有限公司', 'HOME_APPL', 1, NULL, NULL, NULL, NULL, '东方财富证券F10公开披露', 1, 3, 2, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO "peer_company" ("peer_id", "company_code", "company_name", "industry_code", "audit_status", "fin_summary", "valuation_pe", "valuation_pb", "valuation_date", "source", "is_active", "operator_id", "auditor_id", "created_at", "updated_at") VALUES (4, '600438.SH', '通威股份有限公司', 'SOLAR_PV', 1, NULL, NULL, NULL, NULL, '东方财富证券F10公开披露', 1, 3, 2, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO "report_template" ("template_id", "template_code", "template_name", "template_type", "sections_config", "is_external_caliber", "status", "operator_id", "created_at", "updated_at") VALUES (1, 'RTPL-SINGLE-01', '单公司法定报告期深度分析模板', 'monthly', '[{"sec":"公司概况与公开披露溯源","on":true},{"sec":"三大报表结构解析","on":true},{"sec":"五维财务指标分析","on":true},{"sec":"风险信号与数据引用","on":true}]', 0, 1, 5, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO "report_template" ("template_id", "template_code", "template_name", "template_type", "sections_config", "is_external_caliber", "status", "operator_id", "created_at", "updated_at") VALUES (2, 'RTPL-IR-01', 'IR对外披露与合规解读模板', 'ir', '[{"sec":"对外核心财务表现","on":true},{"sec":"同业对标摘要","on":true},{"sec":"披露完整性与免责声明","on":true}]', 1, 1, 3, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO "report_template" ("template_id", "template_code", "template_name", "template_type", "sections_config", "is_external_caliber", "status", "operator_id", "created_at", "updated_at") VALUES (3, 'RTPL-BENCH-01', '标准同业对比模板', 'benchmark', '[{"sec":"行业定位","on":true},{"sec":"关键比率对比","on":true},{"sec":"披露缺口核查","on":true}]', 1, 1, 3, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO "report_template" ("template_id", "template_code", "template_name", "template_type", "sections_config", "is_external_caliber", "status", "operator_id", "created_at", "updated_at") VALUES (4, 'RTPL-MULTI-01', '多公司财务总览对比模板', 'benchmark', '[{"sec":"多公司核心财务总览","on":true},{"sec":"盈利与成长能力横向对比","on":true},{"sec":"偿债结构与现金流质量评估","on":true},{"sec":"风险预警与合规提示","on":true}]', 1, 1, 5, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO "report_template" ("template_id", "template_code", "template_name", "template_type", "sections_config", "is_external_caliber", "status", "operator_id", "created_at", "updated_at") VALUES (5, 'RTPL-SPECIAL-01', '专项财务分析模板', 'special', '[{"sec":"专项分析概况","on":true},{"sec":"核心财务指标诊断","on":true},{"sec":"风险预警与异常排查","on":true},{"sec":"改进建议与合规提示","on":true}]', 0, 1, 5, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO "report_template" ("template_id", "template_code", "template_name", "template_type", "sections_config", "is_external_caliber", "status", "operator_id", "created_at", "updated_at") VALUES (6, 'RTPL-OVERVIEW-01', '多公司财务总览报告模板', 'overview', '[{"sec":"多公司核心财务总览","on":true},{"sec":"盈利与成长能力横向对比","on":true},{"sec":"偿债结构与现金流质量评估","on":true},{"sec":"风险预警与合规提示","on":true}]', 1, 1, 5, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO "sys_announcement" ("notice_id", "notice_type", "title", "content", "target_scope", "target_dept_id", "target_user_id", "valid_from", "valid_to", "status", "is_read", "publisher_id", "published_at", "created_at") VALUES (1, 'system', '系统升级至 V2.0：多真实上市公司财报总览分析', '系统已切换至 V2.0 基准，接入宁德时代、比亚迪、贵州茅台、美的集团、隆基绿能 5 家 A 股真实上市公司 2022-2026 年法定公开财报（东方财富F10/CAS合并口径），全面支持多公司大盘总览、横向对比与多公司 AI 问答。', 'all', NULL, NULL, '2026-12-09', '2027-12-31', 1, 0, 5, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO "sys_announcement" ("notice_id", "notice_type", "title", "content", "target_scope", "target_dept_id", "target_user_id", "valid_from", "valid_to", "status", "is_read", "publisher_id", "published_at", "created_at") VALUES (2, 'business', '公开财报数据同步与勾稽规范提示', '通过公开财报同步接口采集数据后，系统自动记录报告期类型（FY/Q3）、披露日期与出处URL，并执行三表勾稽与14项核心财务指标计算。', 'all', NULL, NULL, '2026-12-09', '2027-12-31', 1, 0, 5, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO "sys_param" ("param_id", "param_code", "param_name", "param_value", "value_range", "unit", "description", "updated_by", "created_at", "updated_at") VALUES (1, 'etl.extract_cron', '默认公开财报同步调度频率', '0 6 * * 1', '合法5段Cron表达式', 'cron', '每周一早6点检查并同步自选池上市公司公开披露财报', 5, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO "sys_param" ("param_id", "param_code", "param_name", "param_value", "value_range", "unit", "description", "updated_by", "created_at", "updated_at") VALUES (2, 'quality.missing_threshold', '关键科目缺失率阻断阈值', '1.0', '0.0~10.0', '%', '超过该阈值阻断后续指标自动重算并提示人工复核', 5, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO "sys_param" ("param_id", "param_code", "param_name", "param_value", "value_range", "unit", "description", "updated_by", "created_at", "updated_at") VALUES (3, 'risk.score_weights', '财务风险评分权重', '{"solvency":20,"profitability":25,"operation":15,"growth":15,"cashflow":25}', '各项权重之和=100%', '%', '偿债20%、盈利25%、营运15%、成长15%、现金流25%', 2, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO "sys_param" ("param_id", "param_code", "param_name", "param_value", "value_range", "unit", "description", "updated_by", "created_at", "updated_at") VALUES (4, 'archive.retain_days', '原始归档与审计日志保留周期', '365', '30~3650', '天', '归档公开财报与操作日志在线保留天数', 5, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO "sys_dict_item" ("dict_id", "dict_type", "item_code", "item_name", "sort_order", "status", "remark", "created_at", "updated_at") VALUES (1, 'industry', 'POWER_EQUIP', '电力设备/动力电池', 10, 1, '宁德时代等动力与储能电池企业', '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO "sys_dict_item" ("dict_id", "dict_type", "item_code", "item_name", "sort_order", "status", "remark", "created_at", "updated_at") VALUES (2, 'industry', 'AUTOMOTIVE', '汽车/新能源整车', 20, 1, '比亚迪等新能源整车企业', '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO "sys_dict_item" ("dict_id", "dict_type", "item_code", "item_name", "sort_order", "status", "remark", "created_at", "updated_at") VALUES (3, 'industry', 'FOOD_BEV', '食品饮料/白酒', 30, 1, '贵州茅台等高端消费白酒企业', '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO "sys_dict_item" ("dict_id", "dict_type", "item_code", "item_name", "sort_order", "status", "remark", "created_at", "updated_at") VALUES (4, 'industry', 'HOME_APPL', '家用电器/智能制造', 40, 1, '美的集团等白电与智能制造企业', '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO "sys_dict_item" ("dict_id", "dict_type", "item_code", "item_name", "sort_order", "status", "remark", "created_at", "updated_at") VALUES (5, 'industry', 'SOLAR_PV', '光伏设备/新能源', 50, 1, '隆基绿能等光伏制造企业', '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO "sys_dict_item" ("dict_id", "dict_type", "item_code", "item_name", "sort_order", "status", "remark", "created_at", "updated_at") VALUES (6, 'account_cat', 'ASSET', '资产', 10, 1, '资产负债表资产类科目', '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO "sys_dict_item" ("dict_id", "dict_type", "item_code", "item_name", "sort_order", "status", "remark", "created_at", "updated_at") VALUES (7, 'account_cat', 'LIABILITY', '负债', 20, 1, '资产负债表负债类科目', '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO "sys_dict_item" ("dict_id", "dict_type", "item_code", "item_name", "sort_order", "status", "remark", "created_at", "updated_at") VALUES (8, 'account_cat', 'EQUITY', '权益', 30, 1, '所有者权益类科目', '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO "sys_dict_item" ("dict_id", "dict_type", "item_code", "item_name", "sort_order", "status", "remark", "created_at", "updated_at") VALUES (9, 'account_cat', 'PROFIT', '损益', 40, 1, '利润表损益类科目', '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO "sys_dict_item" ("dict_id", "dict_type", "item_code", "item_name", "sort_order", "status", "remark", "created_at", "updated_at") VALUES (10, 'account_cat', 'CASHFLOW', '现金流', 50, 1, '现金流量表科目', '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO "sys_dict_item" ("dict_id", "dict_type", "item_code", "item_name", "sort_order", "status", "remark", "created_at", "updated_at") VALUES (11, 'ind_type', 'solvency', '偿债能力', 10, 1, '', '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO "sys_dict_item" ("dict_id", "dict_type", "item_code", "item_name", "sort_order", "status", "remark", "created_at", "updated_at") VALUES (12, 'ind_type', 'profitability', '盈利能力', 20, 1, '', '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO "sys_dict_item" ("dict_id", "dict_type", "item_code", "item_name", "sort_order", "status", "remark", "created_at", "updated_at") VALUES (13, 'ind_type', 'operation', '营运能力', 30, 1, '', '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO "sys_dict_item" ("dict_id", "dict_type", "item_code", "item_name", "sort_order", "status", "remark", "created_at", "updated_at") VALUES (14, 'ind_type', 'cashflow', '现金流', 40, 1, '', '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO "sys_dict_item" ("dict_id", "dict_type", "item_code", "item_name", "sort_order", "status", "remark", "created_at", "updated_at") VALUES (15, 'ind_type', 'growth', '成长能力', 50, 1, '', '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO "sys_dict_item" ("dict_id", "dict_type", "item_code", "item_name", "sort_order", "status", "remark", "created_at", "updated_at") VALUES (16, 'report_type', 'FY', '年度报告', 10, 1, '12-31 年报口径', '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO "sys_dict_item" ("dict_id", "dict_type", "item_code", "item_name", "sort_order", "status", "remark", "created_at", "updated_at") VALUES (17, 'report_type', 'Q3', '第三季度报告', 20, 1, '09-30 三季报口径', '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO "sys_dict_item" ("dict_id", "dict_type", "item_code", "item_name", "sort_order", "status", "remark", "created_at", "updated_at") VALUES (18, 'report_type', 'H1', '半年度报告', 30, 1, '06-30 中报口径', '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO "sys_dict_item" ("dict_id", "dict_type", "item_code", "item_name", "sort_order", "status", "remark", "created_at", "updated_at") VALUES (19, 'report_type', 'Q1', '第一季度报告', 40, 1, '03-31 一季报口径', '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO "sys_audit_log" ("log_id", "operator_id", "operator_name", "module_code", "action_type", "target_type", "target_id", "target_name", "prompt_summary", "output_summary", "before_val", "after_val", "change_reason", "source_ip", "result_status", "error_msg", "created_at") VALUES (1, 5, 'admin01', 'system', 'init', 'schema', 'V2.0', '多上市公司财务报表总览与分析系统V2.0初始化', NULL, '初始化40张业务表、5家A股真实上市公司档案、25条多公司授权范围、38个标准科目与14项核心财务指标定义', NULL, 'V2.0', '按CR-02完成V2.0基础元数据初始化', '127.0.0.1', 1, '', '2026-12-09 09:00:00');

UPDATE "org_department" SET "manager_id" = 2 WHERE "dept_id" = 2;
UPDATE "org_department" SET "manager_id" = 3 WHERE "dept_id" = 3;
UPDATE "org_department" SET "manager_id" = 4 WHERE "dept_id" = 4;
UPDATE "org_department" SET "manager_id" = 5 WHERE "dept_id" = 5;

COMMIT;
PRAGMA foreign_keys = ON;
