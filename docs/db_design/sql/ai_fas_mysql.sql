-- =============================================================================
-- 《基于AI智能体的多上市公司财务报表总览与分析系统》MySQL 8.0/5.7 建表与初始化脚本 (V2.0)
-- 基准依据：SRS V2.0 + CR-01 + CR-02 + ticketServer.sql（InnoDB / utf8mb4 / 完整中文COMMENT）
-- 表数量：40 张 | 预置 5 家 A 股真实上市公司元数据与 38 个标准科目、14 项指标定义
-- =============================================================================

SET NAMES utf8mb4;
SET FOREIGN_KEY_CHECKS = 0;

DROP TABLE IF EXISTS `peer_disclosure_check`;
DROP TABLE IF EXISTS `risk_alert_event`;
DROP TABLE IF EXISTS `agent_workflow_run`;
DROP TABLE IF EXISTS `etl_archive_file`;
DROP TABLE IF EXISTS `sys_announcement_read`;
DROP TABLE IF EXISTS `sys_user_scope`;
DROP TABLE IF EXISTS `sys_dict_item`;
DROP TABLE IF EXISTS `sys_param`;
DROP TABLE IF EXISTS `sys_announcement`;
DROP TABLE IF EXISTS `report_review_log`;
DROP TABLE IF EXISTS `report_doc`;
DROP TABLE IF EXISTS `report_template`;
DROP TABLE IF EXISTS `peer_company`;
DROP TABLE IF EXISTS `qa_message`;
DROP TABLE IF EXISTS `qa_session`;
DROP TABLE IF EXISTS `risk_score_record`;
DROP TABLE IF EXISTS `risk_alert`;
DROP TABLE IF EXISTS `risk_alert_rule`;
DROP TABLE IF EXISTS `fin_indicator`;
DROP TABLE IF EXISTS `fin_indicator_def`;
DROP TABLE IF EXISTS `fin_reconciliation`;
DROP TABLE IF EXISTS `fin_statement`;
DROP TABLE IF EXISTS `fin_statement_header`;
DROP TABLE IF EXISTS `fin_account_mapping`;
DROP TABLE IF EXISTS `fin_stmt_template`;
DROP TABLE IF EXISTS `fin_account`;
DROP TABLE IF EXISTS `agent_task`;
DROP TABLE IF EXISTS `agent_workflow`;
DROP TABLE IF EXISTS `ai_agent`;
DROP TABLE IF EXISTS `ai_knowledge_base`;
DROP TABLE IF EXISTS `ai_llm_config`;
DROP TABLE IF EXISTS `etl_quality_issue`;
DROP TABLE IF EXISTS `etl_batch`;
DROP TABLE IF EXISTS `sys_data_permission`;
DROP TABLE IF EXISTS `data_source`;
DROP TABLE IF EXISTS `sys_audit_log`;
DROP TABLE IF EXISTS `fin_company`;
DROP TABLE IF EXISTS `sys_user`;
DROP TABLE IF EXISTS `sys_role`;
DROP TABLE IF EXISTS `org_department`;

-- ----------------------------
-- Table structure for org_department (组织架构表)
-- ----------------------------
CREATE TABLE `org_department` (
  `dept_id` BIGINT AUTO_INCREMENT NOT NULL COMMENT '部门主键',
  `dept_code` VARCHAR(32) NOT NULL COMMENT '部门编码 [全局唯一]',
  `dept_name` VARCHAR(64) NOT NULL COMMENT '部门名称',
  `parent_id` BIGINT DEFAULT NULL COMMENT '上级部门ID [自关联 org_department]',
  `manager_id` BIGINT DEFAULT NULL COMMENT '部门负责人ID [关联 sys_user.user_id]',
  `level` SMALLINT NOT NULL DEFAULT 1 COMMENT '组织层级 [1 总部，2 一级部门，3 二级部门]',
  `status` TINYINT NOT NULL DEFAULT 1 COMMENT '部门状态 [1 启用，0 停用（停用须先迁移下属用户）]',
  `is_deleted` TINYINT NOT NULL DEFAULT 0 COMMENT '软删除标识 [0 正常，1 已删除]',
  `created_at` DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT '创建时间',
  `updated_at` DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT '更新时间',
  PRIMARY KEY (`dept_id`),
  UNIQUE KEY `uq_org_dept_code` (`dept_code`),
  CONSTRAINT `fk_org_department_parent_id` FOREIGN KEY (`parent_id`) REFERENCES `org_department` (`dept_id`) ON DELETE SET NULL,
  KEY `idx_org_dept_parent` (`parent_id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci COMMENT='组织架构表（FR-M1-03）：维护部门层级、编码与负责人归属，支撑组织数据隔离（SRS 4.2.2）';

-- ----------------------------
-- Table structure for sys_role (角色权限表)
-- ----------------------------
CREATE TABLE `sys_role` (
  `role_id` BIGINT AUTO_INCREMENT NOT NULL COMMENT '角色主键',
  `role_code` VARCHAR(16) NOT NULL COMMENT '角色编码 [analyst/cfo/ir/auditor/admin]',
  `role_name` VARCHAR(32) NOT NULL COMMENT '角色名称 [财务分析师/CFO/董秘IR/内审/管理员]',
  `description` VARCHAR(255) COMMENT '角色职责描述',
  `permissions` JSON DEFAULT NULL COMMENT '功能权限矩阵JSON [模块与操作白名单]',
  `status` TINYINT NOT NULL DEFAULT 1 COMMENT '启用状态 [1 启用，0 停用]',
  `created_at` DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT '创建时间',
  `updated_at` DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT '更新时间',
  PRIMARY KEY (`role_id`),
  UNIQUE KEY `uq_sys_role_code` (`role_code`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci COMMENT='角色权限表（FR-M1-02）：RBAC五类角色定义与功能权限矩阵（P-03）';

-- ----------------------------
-- Table structure for sys_user (用户表)
-- ----------------------------
CREATE TABLE `sys_user` (
  `user_id` BIGINT AUTO_INCREMENT NOT NULL COMMENT '用户主键',
  `username` VARCHAR(64) NOT NULL COMMENT '登录名/工号 [全局唯一]',
  `real_name` VARCHAR(64) NOT NULL COMMENT '真实姓名',
  `email` VARCHAR(128) DEFAULT NULL COMMENT '邮箱 [可用于登录与找回密码]',
  `password_hash` VARCHAR(128) NOT NULL COMMENT '加盐哈希密码 [BCrypt/SHA-256加盐密文]',
  `salt` VARCHAR(32) NOT NULL COMMENT '密码盐值',
  `role_id` BIGINT NOT NULL COMMENT '角色ID [关联 sys_role]',
  `role_code` VARCHAR(16) NOT NULL COMMENT '角色编码冗余 [analyst/cfo/ir/auditor/admin]',
  `dept_id` BIGINT DEFAULT NULL COMMENT '所属部门ID [关联 org_department]',
  `job_title` VARCHAR(64) COMMENT '岗位名称',
  `status` TINYINT NOT NULL DEFAULT 1 COMMENT '账号状态 [1 正常，0 停用，2 冻结]',
  `fail_count` SMALLINT NOT NULL DEFAULT 0 COMMENT '连续登录失败次数 [达5次锁定15分钟]',
  `locked_until` DATETIME DEFAULT NULL COMMENT '锁定截止时间',
  `last_login_at` DATETIME DEFAULT NULL COMMENT '最近登录时间',
  `token_version` INTEGER NOT NULL DEFAULT 1 COMMENT '令牌版本号 [注销/改密/改角色递增使旧JWT失效]',
  `is_deleted` TINYINT NOT NULL DEFAULT 0 COMMENT '软删除标识 [0 正常，1 已删除]',
  `created_at` DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT '创建时间',
  `updated_at` DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT '更新时间',
  PRIMARY KEY (`user_id`),
  UNIQUE KEY `uq_sys_user_username` (`username`),
  UNIQUE KEY `uq_sys_user_email` (`email`),
  CONSTRAINT `fk_sys_user_role_id` FOREIGN KEY (`role_id`) REFERENCES `sys_role` (`role_id`) ON DELETE RESTRICT,
  CONSTRAINT `fk_sys_user_dept_id` FOREIGN KEY (`dept_id`) REFERENCES `org_department` (`dept_id`) ON DELETE SET NULL,
  KEY `idx_sys_user_dept` (`dept_id`),
  KEY `idx_sys_user_role` (`role_code`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci COMMENT='用户表（FR-M1-01,FR-M1-03）：系统账号、加盐密码哈希、角色与登录锁定控制（SRS 4.2.1）';

-- ----------------------------
-- Table structure for fin_company (上市公司主体与档案表)
-- ----------------------------
CREATE TABLE `fin_company` (
  `company_id` BIGINT AUTO_INCREMENT NOT NULL COMMENT '上市公司主体主键',
  `company_code` VARCHAR(32) NOT NULL COMMENT '公司简称编码 [如 CATL / BYD / MOUTAI / MIDEA / LONGI]',
  `company_name` VARCHAR(128) NOT NULL COMMENT '上市公司全称 [如 宁德时代新能源科技股份有限公司]',
  `stock_code` VARCHAR(16) COMMENT '证券代码 [如 300750.SZ / 002594.SZ / 600519.SH]',
  `industry_code` VARCHAR(32) NOT NULL COMMENT '所属行业编码 [关联字典 industry，如 POWER_EQUIP]',
  `base_currency` VARCHAR(8) NOT NULL DEFAULT 'CNY' COMMENT '记账本位币 [默认 CNY]',
  `is_demo` TINYINT NOT NULL DEFAULT 0 COMMENT '兼容演示标识 [V2.0 真实上市公司固定为 0]',
  `status` TINYINT NOT NULL DEFAULT 1 COMMENT '启用状态 [1 启用，0 停用]',
  `exchange` VARCHAR(16) DEFAULT NULL COMMENT '证券交易所代码 [SH 上交所 / SZ 深交所 / BJ 北交所]',
  `industry_name` VARCHAR(64) DEFAULT NULL COMMENT '所属行业中文名称 [如 电力设备/动力电池]',
  `market_segment` VARCHAR(32) DEFAULT NULL COMMENT '上市板块 [沪市主板 / 深市主板 / 创业板 / 科创板]',
  `is_watchlist` TINYINT NOT NULL DEFAULT 1 COMMENT '是否纳入自选总览池 [1 纳入总览大盘，0 移出]',
  `data_provider` VARCHAR(32) NOT NULL DEFAULT 'eastmoney' COMMENT '主公开财报数据源 [默认 eastmoney 东方财富证券F10]',
  `company_profile` TEXT DEFAULT NULL COMMENT '上市公司主营业务与简介说明',
  `created_at` DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT '创建时间',
  `updated_at` DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT '更新时间',
  PRIMARY KEY (`company_id`),
  UNIQUE KEY `uq_fin_company_code` (`company_code`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci COMMENT='上市公司主体与档案表（FR-M1-02,FR-M4-02,CR-02）：维护多真实上市公司证券代码、交易所、板块、行业、自选状态与公开数据源，支撑多公司总览与数据范围授权隔离';

-- ----------------------------
-- Table structure for sys_audit_log (操作审计日志表)
-- ----------------------------
CREATE TABLE `sys_audit_log` (
  `log_id` BIGINT AUTO_INCREMENT NOT NULL COMMENT '审计日志主键',
  `operator_id` BIGINT DEFAULT NULL COMMENT '操作人ID [关联 sys_user]',
  `operator_name` VARCHAR(64) NOT NULL COMMENT '操作人账号/姓名',
  `module_code` VARCHAR(32) NOT NULL COMMENT '模块标识 [login/ingest/agent/statement/report/param/auth]',
  `action_type` VARCHAR(32) NOT NULL COMMENT '操作类型 [login/create/update/publish/invoke/export]',
  `target_type` VARCHAR(32) COMMENT '目标对象类型',
  `target_id` VARCHAR(64) COMMENT '目标对象ID',
  `target_name` VARCHAR(128) COMMENT '目标对象名称',
  `prompt_summary` TEXT DEFAULT NULL COMMENT '提示词摘要(智能体) [FR-M1-04强制留痕]',
  `output_summary` TEXT DEFAULT NULL COMMENT '输出摘要',
  `before_val` TEXT DEFAULT NULL COMMENT '变更前值',
  `after_val` TEXT DEFAULT NULL COMMENT '变更后值',
  `change_reason` VARCHAR(255) COMMENT '变更或操作原因',
  `source_ip` VARCHAR(64) COMMENT '来源IP地址',
  `result_status` TINYINT NOT NULL DEFAULT 1 COMMENT '执行结果 [1 成功，0 失败/拒绝]',
  `error_msg` VARCHAR(512) COMMENT '失败原因',
  `created_at` DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT '操作时间',
  PRIMARY KEY (`log_id`),
  CONSTRAINT `fk_sys_audit_log_operator_id` FOREIGN KEY (`operator_id`) REFERENCES `sys_user` (`user_id`) ON DELETE SET NULL,
  KEY `idx_audit_operator_time` (`operator_id`, `created_at`),
  KEY `idx_audit_module` (`module_code`, `created_at`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci COMMENT='操作审计日志表（FR-M1-04）：只增不改不删，记录登录、接入、智能体调用、参数变更与报告发布（P-17）';

-- ----------------------------
-- Table structure for data_source (数据源配置表)
-- ----------------------------
CREATE TABLE `data_source` (
  `source_id` BIGINT AUTO_INCREMENT NOT NULL COMMENT '数据源主键',
  `source_code` VARCHAR(32) NOT NULL COMMENT '数据源编码 [全局唯一，如 DS-EM-CATL / DS-FILE-PUBLIC]',
  `source_name` VARCHAR(64) NOT NULL COMMENT '数据源名称',
  `source_type` VARCHAR(32) NOT NULL COMMENT '数据源类型 [public_api 公开财报接口 / file 财报文件上传]',
  `company_id` BIGINT NOT NULL COMMENT '所属上市公司主体ID [关联 fin_company]',
  `conn_config` TEXT NOT NULL COMMENT '连接配置与凭证(加密) [含endpoint与加密token]',
  `extract_freq` VARCHAR(32) COMMENT '调度Cron表达式 [如 0 2 * * *]',
  `retry_times` SMALLINT NOT NULL DEFAULT 3 COMMENT '失败重试次数',
  `retry_interval_sec` INTEGER NOT NULL DEFAULT 60 COMMENT '重试间隔(秒)',
  `field_map` JSON DEFAULT NULL COMMENT '字段映射与清洗规则JSON',
  `clean_strategy` VARCHAR(64) DEFAULT 'standard' COMMENT '清洗策略 [standard/isolate_missing/strict]',
  `status` TINYINT NOT NULL DEFAULT 0 COMMENT '配置状态 [0 草稿，1 启用，2 停用]',
  `last_sync_at` DATETIME DEFAULT NULL COMMENT '最近同步时间',
  `quality_score` DECIMAL(5,2) DEFAULT NULL COMMENT '最近质量评分 [0~100]',
  `operator_id` BIGINT DEFAULT NULL COMMENT '维护操作人ID [关联 sys_user]',
  `is_deleted` TINYINT NOT NULL DEFAULT 0 COMMENT '软删除标识 [0 正常，1 已删除]',
  `created_at` DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT '创建时间',
  `updated_at` DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT '更新时间',
  PRIMARY KEY (`source_id`),
  UNIQUE KEY `uq_data_source_code` (`source_code`),
  CONSTRAINT `fk_data_source_company_id` FOREIGN KEY (`company_id`) REFERENCES `fin_company` (`company_id`) ON DELETE RESTRICT,
  CONSTRAINT `fk_data_source_operator_id` FOREIGN KEY (`operator_id`) REFERENCES `sys_user` (`user_id`) ON DELETE SET NULL,
  KEY `idx_data_source_company` (`company_id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci COMMENT='公开财报与文件数据源配置表（FR-M2-01,FR-M2-02,FR-M2-04,CR-02）：维护东方财富F10公开财报接口及公开财报文件上传源的连接、字段映射与调度计划';

-- ----------------------------
-- Table structure for sys_data_permission (数据源权限与脱敏策略表)
-- ----------------------------
CREATE TABLE `sys_data_permission` (
  `perm_id` BIGINT AUTO_INCREMENT NOT NULL COMMENT '策略主键',
  `role_code` VARCHAR(16) NOT NULL COMMENT '授权角色编码 [analyst/cfo/ir/auditor/admin]',
  `company_id` BIGINT NOT NULL COMMENT '授权上市公司主体ID [关联 fin_company]',
  `source_id` BIGINT DEFAULT NULL COMMENT '数据源ID(空表示全源) [关联 data_source]',
  `dept_id` BIGINT DEFAULT NULL COMMENT '数据隔离部门ID [关联 org_department]',
  `field_name` VARCHAR(64) NOT NULL COMMENT '受控字段名 [如 api_token / internal_note / valuation_note]',
  `mask_rule` VARCHAR(64) NOT NULL COMMENT '脱敏规则 [如 keep_last4 / full_mask / plain]',
  `access_scope` VARCHAR(32) NOT NULL DEFAULT 'read' COMMENT '访问范围 [read 只读 / export 可导出 / deny 拒绝]',
  `status` TINYINT NOT NULL DEFAULT 1 COMMENT '生效状态 [1 启用，0 停用]',
  `updated_by` BIGINT DEFAULT NULL COMMENT '修改人ID [关联 sys_user]',
  `created_at` DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT '创建时间',
  `updated_at` DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT '更新时间',
  PRIMARY KEY (`perm_id`),
  CONSTRAINT `fk_sys_data_permission_company_id` FOREIGN KEY (`company_id`) REFERENCES `fin_company` (`company_id`) ON DELETE RESTRICT,
  CONSTRAINT `fk_sys_data_permission_source_id` FOREIGN KEY (`source_id`) REFERENCES `data_source` (`source_id`) ON DELETE SET NULL,
  CONSTRAINT `fk_sys_data_permission_dept_id` FOREIGN KEY (`dept_id`) REFERENCES `org_department` (`dept_id`) ON DELETE SET NULL,
  CONSTRAINT `fk_sys_data_permission_updated_by` FOREIGN KEY (`updated_by`) REFERENCES `sys_user` (`user_id`) ON DELETE SET NULL,
  KEY `idx_perm_role_company` (`role_code`, `company_id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci COMMENT='数据源权限与脱敏策略表（FR-M1-05）：配置不同角色对上市公司主体/数据源的访问范围及敏感字段脱敏规则（P-15）';

-- ----------------------------
-- Table structure for etl_batch (数据抽取与归档批次表)
-- ----------------------------
CREATE TABLE `etl_batch` (
  `batch_id` BIGINT AUTO_INCREMENT NOT NULL COMMENT '批次主键',
  `batch_no` VARCHAR(32) NOT NULL COMMENT '批次号 [如 B20261103-001]',
  `source_id` BIGINT NOT NULL COMMENT '关联数据源ID [关联 data_source]',
  `trigger_type` VARCHAR(16) NOT NULL DEFAULT 'manual' COMMENT '触发方式 [schedule/manual/retry]',
  `trigger_user_id` BIGINT DEFAULT NULL COMMENT '触发人ID [关联 sys_user]',
  `upstream_batch_id` BIGINT DEFAULT NULL COMMENT '上游依赖批次ID [自关联 etl_batch]',
  `total_rows` INTEGER NOT NULL DEFAULT 0 COMMENT '抽取总行数',
  `success_rows` INTEGER NOT NULL DEFAULT 0 COMMENT '清洗成功行数',
  `error_rows` INTEGER NOT NULL DEFAULT 0 COMMENT '异常隔离行数',
  `missing_rate` DECIMAL(5,2) NOT NULL DEFAULT 0.00 COMMENT '关键科目缺失率(%) [超阈值阻断后续分析]',
  `quality_score` DECIMAL(5,2) DEFAULT NULL COMMENT '批次质量评分',
  `is_blocked` TINYINT NOT NULL DEFAULT 0 COMMENT '是否质量阻断 [0 放行，1 阻断]',
  `archive_status` TINYINT NOT NULL DEFAULT 1 COMMENT '归档状态 [1 只读归档，0 未归档]',
  `retain_until` DATE DEFAULT NULL COMMENT '保留到期日 [按参数 archive.retain_days]',
  `status` TINYINT NOT NULL DEFAULT 0 COMMENT '执行状态 [0 排队/等待上游，1 运行中，2 成功，3 失败]',
  `started_at` DATETIME DEFAULT NULL COMMENT '开始时间',
  `finished_at` DATETIME DEFAULT NULL COMMENT '结束时间',
  `next_run_at` DATETIME DEFAULT NULL COMMENT '下次调度时间',
  `error_msg` VARCHAR(512) COMMENT '失败原因',
  `created_at` DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT '创建时间',
  PRIMARY KEY (`batch_id`),
  UNIQUE KEY `uq_etl_batch_no` (`batch_no`),
  CONSTRAINT `fk_etl_batch_source_id` FOREIGN KEY (`source_id`) REFERENCES `data_source` (`source_id`) ON DELETE RESTRICT,
  CONSTRAINT `fk_etl_batch_trigger_user_id` FOREIGN KEY (`trigger_user_id`) REFERENCES `sys_user` (`user_id`) ON DELETE SET NULL,
  CONSTRAINT `fk_etl_batch_upstream_batch_id` FOREIGN KEY (`upstream_batch_id`) REFERENCES `etl_batch` (`batch_id`) ON DELETE SET NULL,
  KEY `idx_etl_batch_source` (`source_id`, `created_at`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci COMMENT='数据抽取与归档批次表（FR-M2-02,FR-M2-04,FR-M2-05）：按批次记录抽取清洗、上游依赖、质量评分、阻断状态与只读归档血缘（P-04/P-05）';

-- ----------------------------
-- Table structure for etl_quality_issue (数据质量问题明细表)
-- ----------------------------
CREATE TABLE `etl_quality_issue` (
  `issue_id` BIGINT AUTO_INCREMENT NOT NULL COMMENT '问题主键',
  `batch_id` BIGINT NOT NULL COMMENT '所属批次ID [关联 etl_batch]',
  `row_no` INTEGER NOT NULL COMMENT '原始行号',
  `account_name` VARCHAR(128) COMMENT '涉及科目',
  `raw_payload` JSON DEFAULT NULL COMMENT '原始行数据快照(血缘) [只读原始记录]',
  `issue_type` VARCHAR(32) NOT NULL COMMENT '问题类型 [期初值缺失/金额类型错误/空值/勾稽异常]',
  `issue_desc` VARCHAR(255) NOT NULL COMMENT '问题描述',
  `severity` TINYINT NOT NULL DEFAULT 1 COMMENT '严重级别 [1 提示，2 阻断]',
  `handle_status` TINYINT NOT NULL DEFAULT 0 COMMENT '处理状态 [0 待修正，1 已修正，2 已忽略]',
  `handler_id` BIGINT DEFAULT NULL COMMENT '处理人ID [关联 sys_user]',
  `created_at` DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT '检出时间',
  `updated_at` DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT '更新时间',
  PRIMARY KEY (`issue_id`),
  CONSTRAINT `fk_etl_quality_issue_batch_id` FOREIGN KEY (`batch_id`) REFERENCES `etl_batch` (`batch_id`) ON DELETE CASCADE,
  CONSTRAINT `fk_etl_quality_issue_handler_id` FOREIGN KEY (`handler_id`) REFERENCES `sys_user` (`user_id`) ON DELETE SET NULL,
  KEY `idx_quality_batch` (`batch_id`, `handle_status`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci COMMENT='数据质量问题明细表（FR-M2-03,FR-M2-05）：记录质量校验异常行、原始报文血缘与修正处理状态（P-05）';

-- ----------------------------
-- Table structure for ai_llm_config (大模型服务配置表)
-- ----------------------------
CREATE TABLE `ai_llm_config` (
  `llm_id` BIGINT AUTO_INCREMENT NOT NULL COMMENT '模型配置主键',
  `provider_code` VARCHAR(32) NOT NULL COMMENT '服务商编码 [openai/qwen/ernie/rule_engine]',
  `provider_name` VARCHAR(64) NOT NULL COMMENT '服务商显示名',
  `model_name` VARCHAR(64) NOT NULL COMMENT '模型名称',
  `api_endpoint` VARCHAR(255) COMMENT 'API端点地址',
  `api_key_enc` VARCHAR(512) COMMENT '加密API密钥 [不以明文展示]',
  `is_primary` TINYINT NOT NULL DEFAULT 0 COMMENT '是否主用模型 [1 主用，0 备用/降级]',
  `fallback_llm_id` BIGINT DEFAULT NULL COMMENT '降级备用模型ID [自关联 ai_llm_config]',
  `timeout_ms` INTEGER NOT NULL DEFAULT 30000 COMMENT '调用超时(毫秒)',
  `connectivity_status` TINYINT NOT NULL DEFAULT 1 COMMENT '连通性状态 [1 连通，0 异常离线]',
  `status` TINYINT NOT NULL DEFAULT 1 COMMENT '启用状态 [1 启用，0 停用]',
  `operator_id` BIGINT DEFAULT NULL COMMENT '配置人ID [关联 sys_user]',
  `created_at` DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT '创建时间',
  `updated_at` DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT '更新时间',
  PRIMARY KEY (`llm_id`),
  UNIQUE KEY `uq_llm_provider_model` (`provider_code`, `model_name`),
  CONSTRAINT `fk_ai_llm_config_fallback_llm_id` FOREIGN KEY (`fallback_llm_id`) REFERENCES `ai_llm_config` (`llm_id`) ON DELETE SET NULL,
  CONSTRAINT `fk_ai_llm_config_operator_id` FOREIGN KEY (`operator_id`) REFERENCES `sys_user` (`user_id`) ON DELETE SET NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci COMMENT='大模型服务配置表（FR-M3-05）：管理大模型服务商、加密API密钥、主备切换与规则引擎降级策略（P-06）';

-- ----------------------------
-- Table structure for ai_knowledge_base (领域知识库与文档表)
-- ----------------------------
CREATE TABLE `ai_knowledge_base` (
  `kb_id` BIGINT AUTO_INCREMENT NOT NULL COMMENT '知识库主键',
  `kb_code` VARCHAR(32) NOT NULL COMMENT '知识库编码',
  `kb_name` VARCHAR(64) NOT NULL COMMENT '知识库名称',
  `doc_title` VARCHAR(128) NOT NULL COMMENT '知识文档标题',
  `doc_file_name` VARCHAR(255) COMMENT '上传文件名',
  `doc_content` TEXT DEFAULT NULL COMMENT '文档正文内容',
  `top_k` SMALLINT NOT NULL DEFAULT 5 COMMENT 'RAG检索Top-K [默认5]',
  `index_status` TINYINT NOT NULL DEFAULT 0 COMMENT '向量索引状态 [0 待建索引，1 已生效]',
  `version` VARCHAR(16) NOT NULL DEFAULT 'V1.0' COMMENT '知识库版本',
  `indexed_at` DATETIME DEFAULT NULL COMMENT '最近索引时间',
  `operator_id` BIGINT DEFAULT NULL COMMENT '维护人ID [关联 sys_user]',
  `is_deleted` TINYINT NOT NULL DEFAULT 0 COMMENT '软删除标识 [0 正常，1 已删除]',
  `created_at` DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT '创建时间',
  `updated_at` DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT '更新时间',
  PRIMARY KEY (`kb_id`),
  UNIQUE KEY `uq_kb_code` (`kb_code`),
  CONSTRAINT `fk_ai_knowledge_base_operator_id` FOREIGN KEY (`operator_id`) REFERENCES `sys_user` (`user_id`) ON DELETE SET NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci COMMENT='领域知识库与文档表（FR-M3-03）：维护RAG领域知识文档、检索Top-K参数与向量索引生效状态（P-06）';

-- ----------------------------
-- Table structure for ai_agent (AI智能体表)
-- ----------------------------
CREATE TABLE `ai_agent` (
  `agent_id` BIGINT AUTO_INCREMENT NOT NULL COMMENT '智能体主键',
  `agent_code` VARCHAR(32) NOT NULL COMMENT '智能体编码',
  `agent_name` VARCHAR(64) NOT NULL COMMENT '智能体名称',
  `agent_type` VARCHAR(32) NOT NULL COMMENT '智能体类型 [parse/calc/risk/report/qa（同类型至少启用一个）]',
  `llm_id` BIGINT DEFAULT NULL COMMENT '绑定大模型ID [关联 ai_llm_config]',
  `model_provider` VARCHAR(32) COMMENT '模型服务商',
  `model_name` VARCHAR(64) COMMENT '模型名称',
  `tools` JSON DEFAULT NULL COMMENT '白名单工具集JSON [仅允许白名单工具]',
  `prompt_tpl` TEXT DEFAULT NULL COMMENT '系统提示词模板',
  `prompt_version` VARCHAR(16) NOT NULL DEFAULT 'V1.0' COMMENT '提示词/智能体版本 [供负反馈追溯]',
  `kb_id` BIGINT DEFAULT NULL COMMENT '关联知识库ID [关联 ai_knowledge_base]',
  `status` TINYINT NOT NULL DEFAULT 0 COMMENT '状态 [0 草稿，1 启用，2 停用]',
  `timeout_ms` INTEGER NOT NULL DEFAULT 60000 COMMENT '超时时间(毫秒)',
  `operator_id` BIGINT DEFAULT NULL COMMENT '操作人ID [关联 sys_user]',
  `is_deleted` TINYINT NOT NULL DEFAULT 0 COMMENT '软删除标识 [0 正常，1 已删除]',
  `created_at` DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT '创建时间',
  `updated_at` DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT '更新时间',
  PRIMARY KEY (`agent_id`),
  UNIQUE KEY `uq_ai_agent_code` (`agent_code`),
  CONSTRAINT `fk_ai_agent_llm_id` FOREIGN KEY (`llm_id`) REFERENCES `ai_llm_config` (`llm_id`) ON DELETE SET NULL,
  CONSTRAINT `fk_ai_agent_kb_id` FOREIGN KEY (`kb_id`) REFERENCES `ai_knowledge_base` (`kb_id`) ON DELETE SET NULL,
  CONSTRAINT `fk_ai_agent_operator_id` FOREIGN KEY (`operator_id`) REFERENCES `sys_user` (`user_id`) ON DELETE SET NULL,
  KEY `idx_ai_agent_type` (`agent_type`, `status`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci COMMENT='AI智能体表（FR-M3-01,FR-M3-03）：注册报表解析、指标计算、风险识别、报告生成与问答智能体（SRS 4.2.7）';

-- ----------------------------
-- Table structure for agent_workflow (智能体编排工作流表)
-- ----------------------------
CREATE TABLE `agent_workflow` (
  `workflow_id` BIGINT AUTO_INCREMENT NOT NULL COMMENT '工作流主键',
  `workflow_code` VARCHAR(32) NOT NULL COMMENT '工作流编码',
  `workflow_name` VARCHAR(64) NOT NULL COMMENT '工作流名称',
  `trigger_mode` VARCHAR(32) NOT NULL DEFAULT 'manual' COMMENT '触发条件 [manual/on_statement_active/cron]',
  `dag_nodes` JSON NOT NULL COMMENT '编排节点列表JSON [绑定各阶段 agent_id]',
  `dag_edges` JSON NOT NULL COMMENT '有向依赖边JSON [须通过无环校验]',
  `is_acyclic_verified` TINYINT NOT NULL DEFAULT 0 COMMENT '无环校验标识 [1 已校验无环，0 未通过]',
  `revision` INTEGER NOT NULL DEFAULT 1 COMMENT '乐观锁版本号 [防并发覆盖]',
  `status` TINYINT NOT NULL DEFAULT 1 COMMENT '状态 [0 草稿，1 启用，2 停用]',
  `operator_id` BIGINT DEFAULT NULL COMMENT '创建/维护人ID [关联 sys_user]',
  `created_at` DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT '创建时间',
  `updated_at` DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT '更新时间',
  PRIMARY KEY (`workflow_id`),
  UNIQUE KEY `uq_workflow_code` (`workflow_code`),
  CONSTRAINT `fk_agent_workflow_operator_id` FOREIGN KEY (`operator_id`) REFERENCES `sys_user` (`user_id`) ON DELETE SET NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci COMMENT='智能体编排工作流表（FR-M3-02）：定义多智能体有向无环图（DAG）节点依赖与触发条件（P-07）';

-- ----------------------------
-- Table structure for agent_task (智能体任务执行日志表)
-- ----------------------------
CREATE TABLE `agent_task` (
  `task_id` BIGINT AUTO_INCREMENT NOT NULL COMMENT '任务主键',
  `task_no` VARCHAR(32) NOT NULL COMMENT '任务流水号 [如 TASK-20261209-001]',
  `agent_id` BIGINT NOT NULL COMMENT '关联智能体ID [关联 ai_agent]',
  `workflow_id` BIGINT DEFAULT NULL COMMENT '关联工作流ID [关联 agent_workflow]',
  `run_id` BIGINT DEFAULT NULL COMMENT '关联工作流运行实例ID [关联 agent_workflow_run]',
  `node_id` VARCHAR(64) DEFAULT NULL COMMENT 'DAG节点标识',
  `attempt_no` SMALLINT NOT NULL DEFAULT 1 COMMENT '重试序号 [默认1]',
  `parent_task_id` BIGINT DEFAULT NULL COMMENT '父任务ID [自关联 agent_task]',
  `agent_version` VARCHAR(16) DEFAULT 'V1.0' COMMENT '执行时智能体版本',
  `input_summary` TEXT DEFAULT NULL COMMENT '输入摘要(脱敏)',
  `output_summary` TEXT DEFAULT NULL COMMENT '输出摘要',
  `status` TINYINT NOT NULL DEFAULT 0 COMMENT '执行状态 [0 排队，1 运行，2 成功，3 失败]',
  `cost_tokens` INTEGER NOT NULL DEFAULT 0 COMMENT '消耗令牌数',
  `elapsed_ms` INTEGER NOT NULL DEFAULT 0 COMMENT '执行耗时(毫秒)',
  `actual_model` VARCHAR(64) DEFAULT NULL COMMENT '实际执行模型名 [含降级后模型]',
  `exec_mode` VARCHAR(16) NOT NULL DEFAULT 'llm' COMMENT '执行模式 [llm/backup/rule_engine]',
  `fallback_reason` VARCHAR(255) DEFAULT NULL COMMENT '降级原因说明',
  `error_msg` VARCHAR(512) COMMENT '错误堆栈摘要',
  `trace_log` TEXT DEFAULT NULL COMMENT '节点执行轨迹JSON/文本 [供执行回放]',
  `operator_id` BIGINT DEFAULT NULL COMMENT '触发人ID [关联 sys_user]',
  `created_at` DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT '创建时间',
  `finished_at` DATETIME DEFAULT NULL COMMENT '完成时间',
  PRIMARY KEY (`task_id`),
  UNIQUE KEY `uq_agent_task_no` (`task_no`),
  CONSTRAINT `fk_agent_task_agent_id` FOREIGN KEY (`agent_id`) REFERENCES `ai_agent` (`agent_id`) ON DELETE RESTRICT,
  CONSTRAINT `fk_agent_task_workflow_id` FOREIGN KEY (`workflow_id`) REFERENCES `agent_workflow` (`workflow_id`) ON DELETE SET NULL,
  CONSTRAINT `fk_agent_task_parent_task_id` FOREIGN KEY (`parent_task_id`) REFERENCES `agent_task` (`task_id`) ON DELETE SET NULL,
  CONSTRAINT `fk_agent_task_operator_id` FOREIGN KEY (`operator_id`) REFERENCES `sys_user` (`user_id`) ON DELETE SET NULL,
  KEY `idx_agent_task_agent` (`agent_id`, `created_at`),
  KEY `idx_agent_task_wf` (`workflow_id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci COMMENT='智能体任务执行日志表（FR-M3-04）：记录智能体单步及工作流调用上下文、Token成本、耗时与可回放轨迹（SRS 4.2.8）';

-- ----------------------------
-- Table structure for fin_account (会计科目表)
-- ----------------------------
CREATE TABLE `fin_account` (
  `account_id` BIGINT AUTO_INCREMENT NOT NULL COMMENT '科目主键',
  `account_code` VARCHAR(32) NOT NULL COMMENT '科目编码 [如 6001 / 1122]',
  `account_name` VARCHAR(128) NOT NULL COMMENT '科目名称',
  `std_code` VARCHAR(32) COMMENT '标准科目编码 [如 REV/COGS/AR/INV/RETAINED]',
  `category` VARCHAR(32) COMMENT '科目大类 [资产/负债/权益/损益/现金流]',
  `direction` TINYINT NOT NULL DEFAULT 1 COMMENT '余额方向 [1 借，2 贷]',
  `is_leaf` TINYINT NOT NULL DEFAULT 1 COMMENT '是否末级科目 [1 末级，0 非末级]',
  `parent_code` VARCHAR(32) COMMENT '上级科目编码',
  `status` TINYINT NOT NULL DEFAULT 1 COMMENT '启用状态 [1 启用，0 停用]',
  `created_at` DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT '创建时间',
  `updated_at` DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT '更新时间',
  PRIMARY KEY (`account_id`),
  UNIQUE KEY `uq_fin_account_code` (`account_code`),
  KEY `idx_fin_account_std` (`std_code`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci COMMENT='会计科目表（FR-M4-01）：标准会计科目体系与借贷方向，指标取数与映射口径基础（SRS 4.2.5）';

-- ----------------------------
-- Table structure for fin_stmt_template (财务报表模板表)
-- ----------------------------
CREATE TABLE `fin_stmt_template` (
  `template_id` BIGINT AUTO_INCREMENT NOT NULL COMMENT '报表模板主键',
  `template_code` VARCHAR(32) NOT NULL COMMENT '模板编码',
  `template_name` VARCHAR(64) NOT NULL COMMENT '模板名称 [如 三大报表标准模板 V1.0]',
  `stmt_type` TINYINT NOT NULL DEFAULT 0 COMMENT '适用报表类型 [0 通用三大表，1 资产负债表，2 利润表，3 现金流量表]',
  `version` VARCHAR(16) NOT NULL DEFAULT 'V1.0' COMMENT '模板版本',
  `structure_config` JSON DEFAULT NULL COMMENT '',
  `status` TINYINT NOT NULL DEFAULT 1 COMMENT '启用状态 [1 启用，0 停用]',
  `created_by` BIGINT DEFAULT NULL COMMENT '创建人ID [关联 sys_user]',
  `created_at` DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT '创建时间',
  `updated_at` DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT '更新时间',
  PRIMARY KEY (`template_id`),
  UNIQUE KEY `uq_stmt_tpl_code` (`template_code`),
  CONSTRAINT `fk_fin_stmt_template_created_by` FOREIGN KEY (`created_by`) REFERENCES `sys_user` (`user_id`) ON DELETE SET NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci COMMENT='财务报表模板表（FR-M4-01）：维护三大报表标准模板与管理口径模板版本（P-08）';

-- ----------------------------
-- Table structure for fin_account_mapping (报表科目映射表)
-- ----------------------------
CREATE TABLE `fin_account_mapping` (
  `mapping_id` BIGINT AUTO_INCREMENT NOT NULL COMMENT '映射主键',
  `template_id` BIGINT NOT NULL COMMENT '所属模板ID [关联 fin_stmt_template]',
  `source_account_name` VARCHAR(128) NOT NULL COMMENT '源报表科目名 [如 营业收入]',
  `std_account_id` BIGINT NOT NULL COMMENT '标准科目ID [关联 fin_account]',
  `std_code` VARCHAR(32) NOT NULL COMMENT '标准科目编码 [如 REV，同模板唯一防冲突]',
  `map_status` TINYINT NOT NULL DEFAULT 1 COMMENT '映射状态 [1 一致，0 冲突待核]',
  `created_at` DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT '创建时间',
  `updated_at` DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT '更新时间',
  PRIMARY KEY (`mapping_id`),
  UNIQUE KEY `uq_tpl_std_code` (`template_id`, `std_code`),
  CONSTRAINT `fk_fin_account_mapping_template_id` FOREIGN KEY (`template_id`) REFERENCES `fin_stmt_template` (`template_id`) ON DELETE CASCADE,
  CONSTRAINT `fk_fin_account_mapping_std_account_id` FOREIGN KEY (`std_account_id`) REFERENCES `fin_account` (`account_id`) ON DELETE CASCADE,
  KEY `idx_map_account` (`std_account_id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci COMMENT='报表科目映射表（FR-M4-01）：维护模板内源科目到标准科目的映射关系，同一模板标准科目不冲突（P-08）';

-- ----------------------------
-- Table structure for fin_statement_header (财务报表版本头表)
-- ----------------------------
CREATE TABLE `fin_statement_header` (
  `header_id` BIGINT AUTO_INCREMENT NOT NULL COMMENT '报表版本主键',
  `company_id` BIGINT NOT NULL COMMENT '所属主体ID [关联 fin_company]',
  `stmt_type` TINYINT NOT NULL COMMENT '报表类型 [1 资产负债表，2 利润表，3 现金流量表]',
  `period` VARCHAR(8) NOT NULL COMMENT '法定报告期 [如 2022-12/2023-12/2024-12/2025-12/2025-09/2026-09]',
  `version` VARCHAR(16) NOT NULL DEFAULT 'V1.0' COMMENT '版本号文本 [如 V0.9 / V1.0 / V1.1]',
  `version_num` SMALLINT NOT NULL DEFAULT 1 COMMENT '版本序号',
  `template_id` BIGINT DEFAULT NULL COMMENT '使用模板ID [关联 fin_stmt_template]',
  `batch_id` BIGINT DEFAULT NULL COMMENT '来源抽取批次ID [关联 etl_batch]',
  `source_file_name` VARCHAR(255) COMMENT '上传原始文件名',
  `currency` VARCHAR(8) NOT NULL DEFAULT 'CNY' COMMENT '币种',
  `unit` VARCHAR(16) NOT NULL DEFAULT '万元' COMMENT '金额单位',
  `is_reviewed` TINYINT NOT NULL DEFAULT 0 COMMENT '人工复核状态 [0 待复核，1 已复核]',
  `review_note` VARCHAR(255) COMMENT '复核说明',
  `reviewer_id` BIGINT DEFAULT NULL COMMENT '复核人ID [关联 sys_user]',
  `reviewed_at` DATETIME DEFAULT NULL COMMENT '复核时间',
  `is_reconciled` TINYINT NOT NULL DEFAULT 0 COMMENT '勾稽校验状态 [0 未通过，1 已通过]',
  `parse_status` VARCHAR(16) NOT NULL DEFAULT 'parsed' COMMENT '解析状态 [parsed/reviewed/active/archived]',
  `is_active` TINYINT NOT NULL DEFAULT 0 COMMENT '是否当前生效版本 [1 当前生效(同期间类型唯一)，0 候选/历史只读]',
  `revision` INTEGER NOT NULL DEFAULT 1 COMMENT '乐观锁并发版本号 [防多端并发激活冲突]',
  `activated_by` BIGINT DEFAULT NULL COMMENT '激活生效操作人ID',
  `activated_at` DATETIME DEFAULT NULL COMMENT '激活生效时间',
  `adjust_reason` VARCHAR(255) COMMENT '版本/口径调整说明 [CR-01调整原因必填]',
  `created_by` BIGINT DEFAULT NULL COMMENT '上传/创建人ID [关联 sys_user]',
  `report_type` VARCHAR(16) NOT NULL DEFAULT 'FY' COMMENT '法定报告期类型 [FY 年报 / Q3 三季报 / H1 半年报 / Q1 一季报]',
  `report_date` VARCHAR(16) DEFAULT NULL COMMENT '报告期截止日期 [如 2025-12-31 / 2026-09-30]',
  `disclosure_date` VARCHAR(16) DEFAULT NULL COMMENT '交易所公告披露日期 [如 2026-03-15]',
  `accounting_standard` VARCHAR(32) NOT NULL DEFAULT 'CAS' COMMENT '会计准则 [默认 CAS 中国企业会计准则合并报表]',
  `source_name` VARCHAR(128) DEFAULT NULL COMMENT '公开数据源名称 [如 东方财富证券F10公开财报]',
  `source_url` VARCHAR(512) DEFAULT NULL COMMENT '公开披露/接口溯源URL',
  `created_at` DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT '创建时间',
  `updated_at` DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT '更新时间',
  CONSTRAINT `chk_stmt_active_gate` CHECK (`is_active` = 0 OR (`is_reviewed` = 1 AND `is_reconciled` = 1)),
  PRIMARY KEY (`header_id`),
  UNIQUE KEY `uq_stmt_header_ver` (`company_id`, `stmt_type`, `period`, `version`),
  CONSTRAINT `fk_fin_statement_header_company_id` FOREIGN KEY (`company_id`) REFERENCES `fin_company` (`company_id`) ON DELETE RESTRICT,
  CONSTRAINT `fk_fin_statement_header_template_id` FOREIGN KEY (`template_id`) REFERENCES `fin_stmt_template` (`template_id`) ON DELETE SET NULL,
  CONSTRAINT `fk_fin_statement_header_batch_id` FOREIGN KEY (`batch_id`) REFERENCES `etl_batch` (`batch_id`) ON DELETE SET NULL,
  CONSTRAINT `fk_fin_statement_header_reviewer_id` FOREIGN KEY (`reviewer_id`) REFERENCES `sys_user` (`user_id`) ON DELETE SET NULL,
  CONSTRAINT `fk_fin_statement_header_created_by` FOREIGN KEY (`created_by`) REFERENCES `sys_user` (`user_id`) ON DELETE SET NULL,
  KEY `idx_stmt_header_active` (`company_id`, `period`, `stmt_type`, `is_active`),
  KEY `uq_stmt_header_one_active` (`company_id`, `stmt_type`, `period`) COMMENT 'CR-01生效版本查询索引（应用层与事务锁保证唯一生效）'
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci COMMENT='财务报表版本头表（FR-M4-02,FR-M4-04,CR-01,CR-02）：按上市公司+法定报告期+报表类型管理多版本及公开披露溯源，复核勾稽后唯一生效';

-- ----------------------------
-- Table structure for fin_statement (财务报表明细表)
-- ----------------------------
CREATE TABLE `fin_statement` (
  `stmt_id` BIGINT AUTO_INCREMENT NOT NULL COMMENT '报表明细主键',
  `header_id` BIGINT NOT NULL COMMENT '所属报表版本ID [关联 fin_statement_header]',
  `company_id` BIGINT NOT NULL COMMENT '所属主体ID [关联 fin_company]',
  `stmt_type` TINYINT NOT NULL COMMENT '报表类型 [1 资产负债表，2 利润表，3 现金流量表]',
  `period` VARCHAR(8) NOT NULL COMMENT '法定报告期 [如 2025-12 / 2026-09]',
  `account_id` BIGINT DEFAULT NULL COMMENT '关联标准科目ID [关联 fin_account]',
  `account_code` VARCHAR(32) NOT NULL COMMENT '科目编码',
  `account_name` VARCHAR(128) NOT NULL COMMENT '科目名称',
  `amount` DECIMAL(18,2) NOT NULL DEFAULT 0.00 COMMENT '金额(万元)',
  `currency` VARCHAR(8) NOT NULL DEFAULT 'CNY' COMMENT '币种',
  `version` SMALLINT NOT NULL DEFAULT 1 COMMENT '版本序号',
  `is_active` TINYINT NOT NULL DEFAULT 0 COMMENT '是否生效口径 [1 生效，0 历史/候选]',
  `parse_confidence` DECIMAL(5,2) DEFAULT 100.00 COMMENT '解析置信度(%) [低于阈值转人工复核]',
  `review_status` TINYINT NOT NULL DEFAULT 1 COMMENT '行项目状态 [1 通过，0 待复核]',
  `line_no` INTEGER NOT NULL DEFAULT 0 COMMENT '报表行次',
  `created_at` DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT '创建时间',
  `updated_at` DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT '更新时间',
  PRIMARY KEY (`stmt_id`),
  UNIQUE KEY `uq_fin_stmt_line` (`header_id`, `account_code`),
  CONSTRAINT `fk_fin_statement_header_id` FOREIGN KEY (`header_id`) REFERENCES `fin_statement_header` (`header_id`) ON DELETE CASCADE,
  CONSTRAINT `fk_fin_statement_company_id` FOREIGN KEY (`company_id`) REFERENCES `fin_company` (`company_id`) ON DELETE CASCADE,
  CONSTRAINT `fk_fin_statement_account_id` FOREIGN KEY (`account_id`) REFERENCES `fin_account` (`account_id`) ON DELETE SET NULL,
  KEY `idx_fin_stmt_query` (`company_id`, `stmt_type`, `period`, `is_active`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci COMMENT='财务报表明细表（FR-M4-02,FR-M4-05）：存储解析后的三大报表结构化科目金额与置信度（SRS 4.2.4）';

-- ----------------------------
-- Table structure for fin_reconciliation (三大报表勾稽校验表)
-- ----------------------------
CREATE TABLE `fin_reconciliation` (
  `recon_id` BIGINT AUTO_INCREMENT NOT NULL COMMENT '勾稽校验主键',
  `company_id` BIGINT NOT NULL COMMENT '所属主体ID [关联 fin_company]',
  `period` VARCHAR(8) NOT NULL COMMENT '会计期间',
  `header_id` BIGINT NOT NULL COMMENT '关联报表版本ID [关联 fin_statement_header]',
  `recon_run_id` VARCHAR(64) DEFAULT NULL COMMENT '单次勾稽校验批次号',
  `related_headers` JSON DEFAULT NULL COMMENT '参与表间勾稽的关联报表头ID列表JSON',
  `rule_code` VARCHAR(32) NOT NULL COMMENT '勾稽规则编码',
  `rule_version` VARCHAR(16) NOT NULL DEFAULT 'V1.0' COMMENT '勾稽规则版本 [默认V1.0]',
  `rule_name` VARCHAR(128) NOT NULL COMMENT '校验项名称 [如 资产=负债+权益 / 未分配利润勾稽]',
  `left_value` DECIMAL(18,2) NOT NULL DEFAULT 0.00 COMMENT '左值(万元)',
  `right_value` DECIMAL(18,2) NOT NULL DEFAULT 0.00 COMMENT '右值(万元)',
  `diff_value` DECIMAL(18,2) NOT NULL DEFAULT 0.00 COMMENT '差异值(万元)',
  `threshold` DECIMAL(18,2) NOT NULL DEFAULT 0.01 COMMENT '允许误差阈值',
  `check_status` TINYINT NOT NULL DEFAULT 1 COMMENT '校验结果 [1 通过，0 存在差异]',
  `review_note` VARCHAR(255) COMMENT '差异复核说明',
  `reviewer_id` BIGINT DEFAULT NULL COMMENT '复核人ID [关联 sys_user]',
  `checked_at` DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT '校验时间',
  `created_at` DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT '创建时间',
  PRIMARY KEY (`recon_id`),
  CONSTRAINT `fk_fin_reconciliation_company_id` FOREIGN KEY (`company_id`) REFERENCES `fin_company` (`company_id`) ON DELETE CASCADE,
  CONSTRAINT `fk_fin_reconciliation_header_id` FOREIGN KEY (`header_id`) REFERENCES `fin_statement_header` (`header_id`) ON DELETE CASCADE,
  CONSTRAINT `fk_fin_reconciliation_reviewer_id` FOREIGN KEY (`reviewer_id`) REFERENCES `sys_user` (`user_id`) ON DELETE SET NULL,
  KEY `idx_recon_header` (`header_id`, `check_status`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci COMMENT='三大报表勾稽校验表（FR-M4-03）：记录表内与表间勾稽恒等校验结果、偏差金额与人工复核证据（P-08）';

-- ----------------------------
-- Table structure for fin_indicator_def (财务指标定义与公式库表)
-- ----------------------------
CREATE TABLE `fin_indicator_def` (
  `ind_def_id` BIGINT AUTO_INCREMENT NOT NULL COMMENT '指标定义主键',
  `ind_code` VARCHAR(32) NOT NULL COMMENT '指标编码 [如 GROSS_MARGIN / CURRENT_RATIO]',
  `ind_name` VARCHAR(64) NOT NULL COMMENT '指标名称',
  `ind_category` VARCHAR(32) NOT NULL COMMENT '指标类别 [solvency偿债/profitability盈利/operation营运/cashflow现金流/growth成长]',
  `formula_expr` VARCHAR(255) NOT NULL COMMENT '计算公式表达式 [引用标准科目编码]',
  `formula_desc` VARCHAR(255) COMMENT '口径说明',
  `ref_accounts` JSON DEFAULT NULL COMMENT '依赖标准科目编码列表JSON [保存前校验科目须存在于映射表]',
  `unit` VARCHAR(16) NOT NULL DEFAULT '%' COMMENT '计量单位 [%/倍/次/万元/亿元]',
  `is_external_visible` TINYINT NOT NULL DEFAULT 1 COMMENT '对外IR口径可见 [1 对外可见，0 仅内部]',
  `status` TINYINT NOT NULL DEFAULT 1 COMMENT '启用状态 [1 启用，0 停用]',
  `operator_id` BIGINT DEFAULT NULL COMMENT '维护人ID [关联 sys_user]',
  `created_at` DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT '创建时间',
  `updated_at` DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT '更新时间',
  PRIMARY KEY (`ind_def_id`),
  UNIQUE KEY `uq_ind_def_code` (`ind_code`),
  CONSTRAINT `fk_fin_indicator_def_operator_id` FOREIGN KEY (`operator_id`) REFERENCES `sys_user` (`user_id`) ON DELETE SET NULL,
  KEY `idx_ind_def_cat` (`ind_category`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci COMMENT='财务指标定义与公式库表（FR-M5-01,FR-M9-04）：集中维护五类财务能力指标编码、计算公式、引用科目与对外IR可见口径（P-09）';

-- ----------------------------
-- Table structure for fin_indicator (财务指标计算结果表)
-- ----------------------------
CREATE TABLE `fin_indicator` (
  `ind_id` BIGINT AUTO_INCREMENT NOT NULL COMMENT '指标结果主键',
  `company_id` BIGINT NOT NULL COMMENT '所属主体ID [关联 fin_company]',
  `ind_def_id` BIGINT NOT NULL COMMENT '指标定义ID [关联 fin_indicator_def]',
  `ind_code` VARCHAR(32) NOT NULL COMMENT '指标编码',
  `ind_name` VARCHAR(64) NOT NULL COMMENT '指标名称',
  `period` VARCHAR(8) NOT NULL COMMENT '法定报告期 [如 2025-12 / 2026-09]',
  `value` DECIMAL(18,4) DEFAULT NULL COMMENT '指标数值 [分母为0或缺失时为NULL前端显示''''—'''']',
  `unit` VARCHAR(16) COMMENT '单位 [%/倍/次/万元]',
  `formula` VARCHAR(255) COMMENT '计算口径/公式',
  `calc_detail` JSON DEFAULT NULL COMMENT '计算明细与取数科目溯源JSON',
  `compare_yoy` DECIMAL(10,4) DEFAULT NULL COMMENT '同比增长率/差值',
  `compare_mom` DECIMAL(10,4) DEFAULT NULL COMMENT '环比增长率/差值',
  `benchmark` DECIMAL(18,4) DEFAULT NULL COMMENT '同业对标均值',
  `calc_run_id` VARCHAR(64) DEFAULT NULL COMMENT '指标重算批次号',
  `source_snapshot` JSON DEFAULT NULL COMMENT '计算输入科目与版本快照JSON',
  `source_stmt_id` BIGINT DEFAULT NULL COMMENT '主来源报表明细ID [关联 fin_statement]',
  `header_id` BIGINT DEFAULT NULL COMMENT '来源报表生效版本ID [关联 fin_statement_header]',
  `created_at` DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT '计算时间',
  PRIMARY KEY (`ind_id`),
  UNIQUE KEY `uq_fin_ind_period` (`company_id`, `ind_code`, `period`),
  CONSTRAINT `fk_fin_indicator_company_id` FOREIGN KEY (`company_id`) REFERENCES `fin_company` (`company_id`) ON DELETE RESTRICT,
  CONSTRAINT `fk_fin_indicator_ind_def_id` FOREIGN KEY (`ind_def_id`) REFERENCES `fin_indicator_def` (`ind_def_id`) ON DELETE RESTRICT,
  CONSTRAINT `fk_fin_indicator_source_stmt_id` FOREIGN KEY (`source_stmt_id`) REFERENCES `fin_statement` (`stmt_id`) ON DELETE SET NULL,
  CONSTRAINT `fk_fin_indicator_header_id` FOREIGN KEY (`header_id`) REFERENCES `fin_statement_header` (`header_id`) ON DELETE SET NULL,
  KEY `idx_fin_ind_query` (`company_id`, `period`, `ind_code`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci COMMENT='财务指标计算结果表（FR-M5-02,FR-M5-03,FR-M5-04,FR-M5-05）：存储按生效报表计算的财务指标数值、同比环比、行业对标值与计算溯源（SRS 4.2.6）';

-- ----------------------------
-- Table structure for risk_alert_rule (预警规则配置表)
-- ----------------------------
CREATE TABLE `risk_alert_rule` (
  `rule_id` BIGINT AUTO_INCREMENT NOT NULL COMMENT '规则主键',
  `rule_code` VARCHAR(32) NOT NULL COMMENT '规则编码 [如 RULE-CF-01 / R-01]',
  `rule_name` VARCHAR(128) NOT NULL COMMENT '规则名称',
  `rule_category` VARCHAR(32) NOT NULL DEFAULT 'indicator' COMMENT '规则类别 [indicator指标异常 / compliance合规内控]',
  `ind_code` VARCHAR(32) COMMENT '关联指标编码 [关联 fin_indicator_def]',
  `condition_expr` VARCHAR(255) NOT NULL COMMENT '触发条件表达式 [支持与/或组合，如 经营现金流<0 AND 连续期数>=2]',
  `alert_level` TINYINT NOT NULL DEFAULT 2 COMMENT '默认预警级别 [1 提示，2 重要/中风险，3 严重/高风险]',
  `owner_id` BIGINT DEFAULT NULL COMMENT '默认处置责任人ID [关联 sys_user]',
  `rule_source` VARCHAR(64) COMMENT '规则依据来源 [如 教学内控规则R-01]',
  `is_active` TINYINT NOT NULL DEFAULT 1 COMMENT '是否启用 [1 启用，0 停用]',
  `created_by` BIGINT DEFAULT NULL COMMENT '创建人ID [关联 sys_user]',
  `created_at` DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT '创建时间',
  `updated_at` DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT '更新时间',
  PRIMARY KEY (`rule_id`),
  UNIQUE KEY `uq_alert_rule_code` (`rule_code`),
  CONSTRAINT `fk_risk_alert_rule_owner_id` FOREIGN KEY (`owner_id`) REFERENCES `sys_user` (`user_id`) ON DELETE SET NULL,
  CONSTRAINT `fk_risk_alert_rule_created_by` FOREIGN KEY (`created_by`) REFERENCES `sys_user` (`user_id`) ON DELETE SET NULL,
  KEY `idx_alert_rule_ind` (`ind_code`, `is_active`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci COMMENT='预警规则配置表（FR-M6-01,FR-M6-04）：配置指标阈值、与/或组合条件、内控规则来源及默认责任人（P-10）';

-- ----------------------------
-- Table structure for risk_alert (风险预警记录表)
-- ----------------------------
CREATE TABLE `risk_alert` (
  `alert_id` BIGINT AUTO_INCREMENT NOT NULL COMMENT '预警主键',
  `alert_no` VARCHAR(32) NOT NULL COMMENT '预警编号 [如 ALT-001]',
  `rule_id` BIGINT NOT NULL COMMENT '关联规则ID [关联 risk_alert_rule]',
  `company_id` BIGINT NOT NULL COMMENT '所属主体ID [关联 fin_company]',
  `period` VARCHAR(8) NOT NULL COMMENT '法定报告期 [如 2025-12 / 2026-09]',
  `ind_code` VARCHAR(32) COMMENT '关联指标编码',
  `alert_level` TINYINT NOT NULL DEFAULT 1 COMMENT '预警级别 [1 提示，2 重要/中风险，3 严重/高风险]',
  `deviation` DECIMAL(10,4) DEFAULT NULL COMMENT '偏离度',
  `content` VARCHAR(512) NOT NULL COMMENT '预警内容描述',
  `attribution` TEXT DEFAULT NULL COMMENT '成因归因与凭证溯源',
  `trigger_count` INTEGER NOT NULL DEFAULT 1 COMMENT '重复触发合并次数 [未闭环前不重复刷屏]',
  `owner_id` BIGINT DEFAULT NULL COMMENT '处置责任人ID [关联 sys_user]',
  `confirmer_id` BIGINT DEFAULT NULL COMMENT '确认指派人ID(CFO) [关联 sys_user]',
  `status` TINYINT NOT NULL DEFAULT 0 COMMENT '处置状态 [0 待处理，1 跟进中/处理中，2 已闭环]',
  `handle_note` VARCHAR(255) COMMENT '处置与闭环说明 [关闭预警前必填]',
  `due_at` DATETIME DEFAULT NULL COMMENT '处置截止时间 [超期触发升级提醒]',
  `escalated_at` DATETIME DEFAULT NULL COMMENT '超期升级时间',
  `closed_at` DATETIME DEFAULT NULL COMMENT '闭环时间',
  `created_at` DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT '生成时间',
  `updated_at` DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT '更新时间',
  PRIMARY KEY (`alert_id`),
  UNIQUE KEY `uq_risk_alert_no` (`alert_no`),
  CONSTRAINT `fk_risk_alert_rule_id` FOREIGN KEY (`rule_id`) REFERENCES `risk_alert_rule` (`rule_id`) ON DELETE RESTRICT,
  CONSTRAINT `fk_risk_alert_company_id` FOREIGN KEY (`company_id`) REFERENCES `fin_company` (`company_id`) ON DELETE RESTRICT,
  CONSTRAINT `fk_risk_alert_owner_id` FOREIGN KEY (`owner_id`) REFERENCES `sys_user` (`user_id`) ON DELETE SET NULL,
  CONSTRAINT `fk_risk_alert_confirmer_id` FOREIGN KEY (`confirmer_id`) REFERENCES `sys_user` (`user_id`) ON DELETE SET NULL,
  KEY `idx_risk_alert_status` (`status`, `alert_level`, `owner_id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci COMMENT='风险预警记录表（FR-M6-02,FR-M6-04,FR-M6-05）：存储预警触发结果、重复合并次数、归因溯源与指派闭环状态（SRS 4.2.9 + P-10）';

-- ----------------------------
-- Table structure for risk_score_record (财务风险综合评分记录表)
-- ----------------------------
CREATE TABLE `risk_score_record` (
  `score_id` BIGINT AUTO_INCREMENT NOT NULL COMMENT '评分主键',
  `company_id` BIGINT NOT NULL COMMENT '所属主体ID [关联 fin_company]',
  `period` VARCHAR(8) NOT NULL COMMENT '法定报告期 [如 2025-12 / 2026-09]',
  `total_score` DECIMAL(5,2) NOT NULL COMMENT '综合风险评分(0-100) [如 72.00]',
  `risk_level` VARCHAR(16) NOT NULL COMMENT '风险等级 [低风险/中风险/高风险]',
  `dimension_detail` JSON NOT NULL COMMENT '分维度权重与得分JSON [偿债30%/盈利30%/现金流40%]',
  `formula_trace` TEXT DEFAULT NULL COMMENT '归一化与加权公式明细',
  `created_at` DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT '评估时间',
  PRIMARY KEY (`score_id`),
  UNIQUE KEY `uq_risk_score_period` (`company_id`, `period`),
  CONSTRAINT `fk_risk_score_record_company_id` FOREIGN KEY (`company_id`) REFERENCES `fin_company` (`company_id`) ON DELETE RESTRICT
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci COMMENT='财务风险综合评分记录表（FR-M6-03）：基于多维财务指标按系统参数权重加权计算风险综合评分（P-10）';

-- ----------------------------
-- Table structure for qa_session (财务问答会话表)
-- ----------------------------
CREATE TABLE `qa_session` (
  `session_id` BIGINT AUTO_INCREMENT NOT NULL COMMENT '会话主键',
  `session_code` VARCHAR(32) NOT NULL COMMENT '会话编号',
  `user_id` BIGINT NOT NULL COMMENT '所属用户ID [按用户隔离，关联 sys_user]',
  `company_id` BIGINT NOT NULL COMMENT '授权上市公司主体ID [关联 fin_company]',
  `period` VARCHAR(8) COMMENT '默认分析期间',
  `title` VARCHAR(128) NOT NULL COMMENT '会话标题',
  `context_summary` TEXT DEFAULT NULL COMMENT '超长上下文自动摘要',
  `status` TINYINT NOT NULL DEFAULT 1 COMMENT '会话状态 [1 活跃，0 已归档]',
  `scope_type` VARCHAR(16) NOT NULL DEFAULT 'single' COMMENT '问答分析范围类型 [single 单公司深度分析 / multi 多公司横向对比]',
  `company_ids_json` JSON DEFAULT NULL COMMENT '多公司问答覆盖的上市公司ID列表JSON [如 [1,2,3,4,5]]',
  `created_at` DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT '创建时间',
  `updated_at` DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT '更新时间',
  PRIMARY KEY (`session_id`),
  UNIQUE KEY `uq_qa_session_code` (`session_code`),
  CONSTRAINT `fk_qa_session_user_id` FOREIGN KEY (`user_id`) REFERENCES `sys_user` (`user_id`) ON DELETE RESTRICT,
  CONSTRAINT `fk_qa_session_company_id` FOREIGN KEY (`company_id`) REFERENCES `fin_company` (`company_id`) ON DELETE RESTRICT,
  KEY `idx_qa_session_user` (`user_id`, `company_id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci COMMENT='财务问答会话表（FR-M7-01,FR-M7-04,CR-02）：支持单公司深度分析与多公司横向对比的多轮智能问答会话隔离';

-- ----------------------------
-- Table structure for qa_message (财务问答消息与溯源审计表)
-- ----------------------------
CREATE TABLE `qa_message` (
  `msg_id` BIGINT AUTO_INCREMENT NOT NULL COMMENT '消息主键',
  `msg_code` VARCHAR(32) NOT NULL COMMENT '问答记录编号 [如 QA-CATL-001]',
  `session_id` BIGINT NOT NULL COMMENT '所属会话ID [关联 qa_session]',
  `user_id` BIGINT NOT NULL COMMENT '提问用户ID [关联 sys_user]',
  `question_text` TEXT NOT NULL COMMENT '用户自然语言问题 [禁止原始SQL和写操作]',
  `intent_type` VARCHAR(32) COMMENT '识别意图类型 [indicator_query/attribution/compare]',
  `controlled_query_spec` JSON DEFAULT NULL COMMENT '受控查询结构化参数JSON [只读授权上市公司主体]',
  `answer_text` TEXT NOT NULL COMMENT '智能体解读回答 [须标注不构成投资建议]',
  `chart_data` JSON DEFAULT NULL COMMENT '附带图表数据JSON',
  `citations` JSON NOT NULL COMMENT '数据溯源引用树JSON [缺失引用视为无效结论]',
  `calc_process` TEXT DEFAULT NULL COMMENT '计算过程说明',
  `agent_id` BIGINT DEFAULT NULL COMMENT '执行智能体ID [关联 ai_agent]',
  `agent_version` VARCHAR(16) DEFAULT 'V1.0' COMMENT '执行智能体版本 [供问答审计与改进]',
  `task_id` BIGINT DEFAULT NULL COMMENT '关联任务日志ID [关联 agent_task]',
  `feedback_score` VARCHAR(16) COMMENT '用户反馈评分 [满意/一般/不满意]',
  `feedback_note` VARCHAR(255) COMMENT '纠错反馈说明',
  `feedback_at` DATETIME DEFAULT NULL COMMENT '反馈时间',
  `created_at` DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT '问答时间',
  PRIMARY KEY (`msg_id`),
  UNIQUE KEY `uq_qa_msg_code` (`msg_code`),
  CONSTRAINT `fk_qa_message_session_id` FOREIGN KEY (`session_id`) REFERENCES `qa_session` (`session_id`) ON DELETE CASCADE,
  CONSTRAINT `fk_qa_message_user_id` FOREIGN KEY (`user_id`) REFERENCES `sys_user` (`user_id`) ON DELETE CASCADE,
  CONSTRAINT `fk_qa_message_agent_id` FOREIGN KEY (`agent_id`) REFERENCES `ai_agent` (`agent_id`) ON DELETE SET NULL,
  CONSTRAINT `fk_qa_message_task_id` FOREIGN KEY (`task_id`) REFERENCES `agent_task` (`task_id`) ON DELETE SET NULL,
  KEY `idx_qa_msg_session` (`session_id`, `created_at`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci COMMENT='财务问答消息与溯源审计表（FR-M7-01,FR-M7-02,FR-M7-03,FR-M7-05）：问答记录只增不删，保存受控查询、计算引用溯源、智能体版本与负反馈（P-11）';

-- ----------------------------
-- Table structure for peer_company (对标企业库表)
-- ----------------------------
CREATE TABLE `peer_company` (
  `peer_id` BIGINT AUTO_INCREMENT NOT NULL COMMENT '对标企业主键',
  `company_code` VARCHAR(32) NOT NULL COMMENT '企业编码',
  `company_name` VARCHAR(128) NOT NULL COMMENT '企业名称 [教学虚构企业名]',
  `industry_code` VARCHAR(32) NOT NULL COMMENT '行业编码 [关联数据字典 industry]',
  `audit_status` TINYINT NOT NULL DEFAULT 0 COMMENT '审核状态 [0 待审核，1 已审核（未审核不参与对标）]',
  `fin_summary` JSON DEFAULT NULL COMMENT '关键财务指标摘要JSON [缺失项不补零]',
  `valuation_pe` DECIMAL(10,2) DEFAULT NULL COMMENT '市盈率PE(非实时)',
  `valuation_pb` DECIMAL(10,2) DEFAULT NULL COMMENT '市净率PB(非实时)',
  `valuation_date` DATE DEFAULT NULL COMMENT '估值数据时点 [标注非实时]',
  `source` VARCHAR(64) NOT NULL COMMENT '数据来源标注 [如 教学模拟数据]',
  `is_active` TINYINT NOT NULL DEFAULT 1 COMMENT '启用状态 [1 启用，0 停用]',
  `operator_id` BIGINT DEFAULT NULL COMMENT '录入维护人ID [关联 sys_user]',
  `auditor_id` BIGINT DEFAULT NULL COMMENT '审核人ID [关联 sys_user]',
  `created_at` DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT '创建时间',
  `updated_at` DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT '更新时间',
  PRIMARY KEY (`peer_id`),
  UNIQUE KEY `uq_peer_company_code` (`company_code`),
  CONSTRAINT `fk_peer_company_operator_id` FOREIGN KEY (`operator_id`) REFERENCES `sys_user` (`user_id`) ON DELETE SET NULL,
  CONSTRAINT `fk_peer_company_auditor_id` FOREIGN KEY (`auditor_id`) REFERENCES `sys_user` (`user_id`) ON DELETE SET NULL,
  KEY `idx_peer_industry_audit` (`industry_code`, `audit_status`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci COMMENT='同业对标企业库表（FR-M8-01..03,CR-02）：维护同行业真实上市公司对标样本、审核状态、公开财务摘要与估值信息';

-- ----------------------------
-- Table structure for report_template (报告模板表)
-- ----------------------------
CREATE TABLE `report_template` (
  `template_id` BIGINT AUTO_INCREMENT NOT NULL COMMENT '报告模板主键',
  `template_code` VARCHAR(32) NOT NULL COMMENT '模板编码',
  `template_name` VARCHAR(64) NOT NULL COMMENT '模板名称 [全系统唯一]',
  `template_type` VARCHAR(32) NOT NULL COMMENT '模板类型 [monthly/special/ir/benchmark]',
  `sections_config` JSON NOT NULL COMMENT '章节结构与数据绑定JSON [支持章节开关配置]',
  `is_external_caliber` TINYINT NOT NULL DEFAULT 0 COMMENT '是否对外脱敏口径 [1 对外IR口径，0 内部口径]',
  `status` TINYINT NOT NULL DEFAULT 1 COMMENT '启用状态 [1 启用，0 停用]',
  `operator_id` BIGINT DEFAULT NULL COMMENT '维护人ID [关联 sys_user]',
  `created_at` DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT '创建时间',
  `updated_at` DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT '更新时间',
  PRIMARY KEY (`template_id`),
  UNIQUE KEY `uq_report_tpl_code` (`template_code`),
  UNIQUE KEY `uq_report_tpl_name` (`template_name`),
  CONSTRAINT `fk_report_template_operator_id` FOREIGN KEY (`operator_id`) REFERENCES `sys_user` (`user_id`) ON DELETE SET NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci COMMENT='报告模板表（FR-M9-01,FR-M9-04）：维护法定报告期分析、专项分析、同业对标与IR披露模板及内外口径隔离标识（P-13）';

-- ----------------------------
-- Table structure for report_doc (分析报告表)
-- ----------------------------
CREATE TABLE `report_doc` (
  `report_id` BIGINT AUTO_INCREMENT NOT NULL COMMENT '报告主键',
  `company_id` BIGINT NOT NULL COMMENT '所属主体ID [关联 fin_company]',
  `report_type` VARCHAR(32) NOT NULL COMMENT '报告类型 [monthly/special/ir/benchmark]',
  `title` VARCHAR(128) NOT NULL COMMENT '报告标题',
  `period` VARCHAR(16) COMMENT '报告期间',
  `scope_desc` VARCHAR(255) COMMENT '专项分析范围 [FR-M9-03专项范围]',
  `template_id` BIGINT DEFAULT NULL COMMENT '关联模板ID [关联 report_template]',
  `content` TEXT DEFAULT NULL COMMENT '报告正文与图表引用',
  `citations` JSON DEFAULT NULL COMMENT '数据来源引用清单JSON',
  `is_external_caliber` TINYINT NOT NULL DEFAULT 0 COMMENT '是否对外脱敏口径 [1 对外材料(标注非最终稿/非实时/已脱敏)]',
  `series_id` VARCHAR(64) DEFAULT NULL COMMENT '报告系列标识 [串联多版本报告]',
  `parent_report_id` BIGINT DEFAULT NULL COMMENT '父版本报告ID',
  `version` SMALLINT NOT NULL DEFAULT 1 COMMENT '版本号',
  `revision` INTEGER NOT NULL DEFAULT 1 COMMENT '乐观锁并发版本号 [审核状态流转控制]',
  `snapshot_meta` JSON DEFAULT NULL COMMENT '报告生成时所引用报表与指标版本快照JSON',
  `status` TINYINT NOT NULL DEFAULT 0 COMMENT '报告状态 [0 草稿，1 审核中，2 已审核，3 已发布(只读)，4 退回]',
  `author_id` BIGINT DEFAULT NULL COMMENT '撰写/生成人ID [关联 sys_user]',
  `reviewer_id` BIGINT DEFAULT NULL COMMENT '审核人ID [关联 sys_user]',
  `review_note` VARCHAR(255) COMMENT '审核意见 [退回时必填]',
  `reviewed_at` DATETIME DEFAULT NULL COMMENT '审核时间',
  `published_at` DATETIME DEFAULT NULL COMMENT '发布时间',
  `is_deleted` TINYINT NOT NULL DEFAULT 0 COMMENT '软删除标识 [0 正常，1 已删除]',
  `scope_type` VARCHAR(16) NOT NULL DEFAULT 'single' COMMENT '报告分析范围类型 [single 单公司分析 / multi 多公司横向对比总览]',
  `company_ids_json` JSON DEFAULT NULL COMMENT '多公司报告覆盖的上市公司ID列表JSON [如 [1,2,3,4,5]]',
  `created_at` DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT '创建时间',
  `updated_at` DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT '更新时间',
  PRIMARY KEY (`report_id`),
  CONSTRAINT `fk_report_doc_company_id` FOREIGN KEY (`company_id`) REFERENCES `fin_company` (`company_id`) ON DELETE RESTRICT,
  CONSTRAINT `fk_report_doc_template_id` FOREIGN KEY (`template_id`) REFERENCES `report_template` (`template_id`) ON DELETE SET NULL,
  CONSTRAINT `fk_report_doc_author_id` FOREIGN KEY (`author_id`) REFERENCES `sys_user` (`user_id`) ON DELETE SET NULL,
  CONSTRAINT `fk_report_doc_reviewer_id` FOREIGN KEY (`reviewer_id`) REFERENCES `sys_user` (`user_id`) ON DELETE SET NULL,
  KEY `idx_report_doc_query` (`company_id`, `report_type`, `period`, `status`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci COMMENT='智能分析报告表（FR-M9-02..05,CR-02）：存储单公司及多公司横向对比分析报告草稿、审核流转状态与引用快照，发布后只读';

-- ----------------------------
-- Table structure for report_review_log (报告审核链留痕表)
-- ----------------------------
CREATE TABLE `report_review_log` (
  `review_id` BIGINT AUTO_INCREMENT NOT NULL COMMENT '审核记录主键',
  `report_id` BIGINT NOT NULL COMMENT '关联报告ID [关联 report_doc]',
  `action` VARCHAR(16) NOT NULL COMMENT '审核动作 [submit/approve/reject/publish]',
  `actor_id` BIGINT NOT NULL COMMENT '操作人ID [关联 sys_user]',
  `from_status` TINYINT NOT NULL COMMENT '原状态',
  `to_status` TINYINT NOT NULL COMMENT '新状态',
  `review_note` VARCHAR(255) COMMENT '审核意见/退回原因',
  `created_at` DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT '操作时间',
  PRIMARY KEY (`review_id`),
  CONSTRAINT `fk_report_review_log_report_id` FOREIGN KEY (`report_id`) REFERENCES `report_doc` (`report_id`) ON DELETE CASCADE,
  CONSTRAINT `fk_report_review_log_actor_id` FOREIGN KEY (`actor_id`) REFERENCES `sys_user` (`user_id`) ON DELETE CASCADE,
  KEY `idx_review_log_report` (`report_id`, `created_at`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci COMMENT='报告审核链留痕表（FR-M9-05）：记录报告提交、审核通过、退回修改与发布全链路状态流转（P-13）';

-- ----------------------------
-- Table structure for sys_announcement (公告与站内消息通知表)
-- ----------------------------
CREATE TABLE `sys_announcement` (
  `notice_id` BIGINT AUTO_INCREMENT NOT NULL COMMENT '公告消息主键',
  `notice_type` VARCHAR(32) NOT NULL COMMENT '消息类型 [system系统公告/business业务公告/risk风险消息/task任务消息]',
  `title` VARCHAR(128) NOT NULL COMMENT '标题',
  `content` TEXT NOT NULL COMMENT '正文内容',
  `target_scope` VARCHAR(16) NOT NULL DEFAULT 'all' COMMENT '接收范围 [all全体/dept部门/user指定用户]',
  `target_dept_id` BIGINT DEFAULT NULL COMMENT '接收部门ID [关联 org_department]',
  `target_user_id` BIGINT DEFAULT NULL COMMENT '接收人ID [关联 sys_user]',
  `valid_from` DATE DEFAULT NULL COMMENT '生效开始日期',
  `valid_to` DATE DEFAULT NULL COMMENT '失效日期(过期下线)',
  `status` TINYINT NOT NULL DEFAULT 1 COMMENT '发布状态 [0 草稿，1 已发布，2 已下线]',
  `is_read` TINYINT NOT NULL DEFAULT 0 COMMENT '已读状态 [0 未读，1 已读]',
  `publisher_id` BIGINT DEFAULT NULL COMMENT '发布人ID [关联 sys_user]',
  `published_at` DATETIME DEFAULT NULL COMMENT '发布时间',
  `created_at` DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT '创建时间',
  PRIMARY KEY (`notice_id`),
  CONSTRAINT `fk_sys_announcement_target_dept_id` FOREIGN KEY (`target_dept_id`) REFERENCES `org_department` (`dept_id`) ON DELETE SET NULL,
  CONSTRAINT `fk_sys_announcement_target_user_id` FOREIGN KEY (`target_user_id`) REFERENCES `sys_user` (`user_id`) ON DELETE SET NULL,
  CONSTRAINT `fk_sys_announcement_publisher_id` FOREIGN KEY (`publisher_id`) REFERENCES `sys_user` (`user_id`) ON DELETE SET NULL,
  KEY `idx_notice_scope` (`notice_type`, `status`, `target_user_id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci COMMENT='公告与站内消息通知表（FR-M10-02）：管理系统公告发布、过期下线与预警/任务站内消息已读状态（P-01/P-18）';

-- ----------------------------
-- Table structure for sys_param (系统运行参数配置表)
-- ----------------------------
CREATE TABLE `sys_param` (
  `param_id` BIGINT AUTO_INCREMENT NOT NULL COMMENT '参数主键',
  `param_code` VARCHAR(64) NOT NULL COMMENT '参数编码 [如 quality.missing_threshold]',
  `param_name` VARCHAR(64) NOT NULL COMMENT '参数名称',
  `param_value` VARCHAR(255) NOT NULL COMMENT '参数值',
  `value_range` VARCHAR(128) COMMENT '合法取值范围 [保存前校验范围]',
  `unit` VARCHAR(16) COMMENT '单位 [% / 天 / cron]',
  `description` VARCHAR(255) COMMENT '参数说明',
  `updated_by` BIGINT DEFAULT NULL COMMENT '最近修改人ID [变更记入 sys_audit_log]',
  `created_at` DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT '创建时间',
  `updated_at` DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT '更新时间',
  PRIMARY KEY (`param_id`),
  UNIQUE KEY `uq_sys_param_code` (`param_code`),
  CONSTRAINT `fk_sys_param_updated_by` FOREIGN KEY (`updated_by`) REFERENCES `sys_user` (`user_id`) ON DELETE SET NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci COMMENT='系统运行参数配置表（FR-M10-03）：外置抽取频率、缺失率阈值、风险评分权重与归档保留周期（P-15）';

-- ----------------------------
-- Table structure for sys_dict_item (统一数据字典表)
-- ----------------------------
CREATE TABLE `sys_dict_item` (
  `dict_id` BIGINT AUTO_INCREMENT NOT NULL COMMENT '字典主键',
  `dict_type` VARCHAR(32) NOT NULL COMMENT '字典类型 [account_cat/industry/ind_type/user_status]',
  `item_code` VARCHAR(32) NOT NULL COMMENT '字典项编码 [同类型唯一]',
  `item_name` VARCHAR(64) NOT NULL COMMENT '字典项名称',
  `sort_order` INTEGER NOT NULL DEFAULT 10 COMMENT '排序值',
  `status` TINYINT NOT NULL DEFAULT 1 COMMENT '状态 [1 启用，0 停用（停用项不出现在新表单）]',
  `remark` VARCHAR(255) COMMENT '备注说明',
  `created_at` DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT '创建时间',
  `updated_at` DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT '更新时间',
  PRIMARY KEY (`dict_id`),
  UNIQUE KEY `uq_dict_type_item` (`dict_type`, `item_code`),
  KEY `idx_dict_type_status` (`dict_type`, `status`, `sort_order`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci COMMENT='统一数据字典表（FR-M10-04）：维护科目分类、行业分类、指标类型与用户状态等枚举，被引用项仅停用不物理删除（P-16）';

-- ----------------------------
-- Table structure for sys_user_scope (用户数据范围授权表)
-- ----------------------------
CREATE TABLE `sys_user_scope` (
  `scope_id` BIGINT AUTO_INCREMENT NOT NULL COMMENT '授权范围主键',
  `user_id` BIGINT NOT NULL COMMENT '用户ID [关联 sys_user]',
  `company_id` BIGINT NOT NULL COMMENT '授权上市公司ID [关联 fin_company]',
  `dept_id` BIGINT DEFAULT NULL COMMENT '归属部门ID [关联 org_department]',
  `account_scope` VARCHAR(255) DEFAULT '*' COMMENT '科目可见范围 [* 全量 / EXTERNAL 仅对外披露]',
  `indicator_scope` VARCHAR(255) DEFAULT '*' COMMENT '指标可见范围 [* 全量 / EXTERNAL 仅对外可见]',
  `status` TINYINT NOT NULL DEFAULT 1 COMMENT '授权状态 [1 有效，0 停用]',
  `created_at` DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT '创建时间',
  PRIMARY KEY (`scope_id`),
  UNIQUE KEY `uq_user_company_scope` (`user_id`, `company_id`),
  CONSTRAINT `fk_user_scope_user` FOREIGN KEY (`user_id`) REFERENCES `sys_user` (`user_id`) ON DELETE CASCADE,
  CONSTRAINT `fk_user_scope_company` FOREIGN KEY (`company_id`) REFERENCES `fin_company` (`company_id`) ON DELETE CASCADE,
  CONSTRAINT `fk_user_scope_dept` FOREIGN KEY (`dept_id`) REFERENCES `org_department` (`dept_id`) ON DELETE SET NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci COMMENT='用户数据范围授权表（FR-M1-02,FR-M1-05）：维护用户对多上市公司主体、部门、科目及指标的数据访问范围';

-- ----------------------------
-- Table structure for sys_announcement_read (公告消息已读记录表)
-- ----------------------------
CREATE TABLE `sys_announcement_read` (
  `read_id` BIGINT AUTO_INCREMENT NOT NULL COMMENT '已读记录主键',
  `notice_id` BIGINT NOT NULL COMMENT '公告消息ID [关联 sys_announcement]',
  `user_id` BIGINT NOT NULL COMMENT '已读用户ID [关联 sys_user]',
  `read_at` DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT '已读时间',
  PRIMARY KEY (`read_id`),
  UNIQUE KEY `uq_notice_user_read` (`notice_id`, `user_id`),
  CONSTRAINT `fk_notice_read_notice` FOREIGN KEY (`notice_id`) REFERENCES `sys_announcement` (`notice_id`) ON DELETE CASCADE,
  CONSTRAINT `fk_notice_read_user` FOREIGN KEY (`user_id`) REFERENCES `sys_user` (`user_id`) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci COMMENT='公告消息已读记录表（FR-M10-02）：记录用户对系统公告与预警/任务站内消息的已读状态';

-- ----------------------------
-- Table structure for etl_archive_file (原始数据归档元数据表)
-- ----------------------------
CREATE TABLE `etl_archive_file` (
  `archive_id` BIGINT AUTO_INCREMENT NOT NULL COMMENT '归档文件主键',
  `batch_id` BIGINT NOT NULL COMMENT '所属抽取批次ID [关联 etl_batch]',
  `file_name` VARCHAR(255) NOT NULL COMMENT '归档文件名',
  `storage_key` VARCHAR(255) NOT NULL COMMENT '归档存储相对键',
  `file_hash` VARCHAR(128) NOT NULL COMMENT '内容摘要哈希(SHA-256)',
  `row_count` INTEGER NOT NULL DEFAULT 0 COMMENT '归档原始记录行数',
  `retain_until` DATE DEFAULT NULL COMMENT '只读保留截止日期',
  `created_at` DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT '归档创建时间',
  PRIMARY KEY (`archive_id`),
  CONSTRAINT `fk_archive_batch` FOREIGN KEY (`batch_id`) REFERENCES `etl_batch` (`batch_id`) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci COMMENT='原始数据归档元数据表（FR-M2-05）：记录公开财报采集与文件上传批次的原始归档文件摘要与保留期限';

-- ----------------------------
-- Table structure for agent_workflow_run (工作流运行实例表)
-- ----------------------------
CREATE TABLE `agent_workflow_run` (
  `run_id` BIGINT AUTO_INCREMENT NOT NULL COMMENT '工作流运行实例主键',
  `run_no` VARCHAR(64) NOT NULL COMMENT '运行实例流水号 [全局唯一]',
  `workflow_id` BIGINT NOT NULL COMMENT '工作流ID [关联 agent_workflow]',
  `is_dry_run` TINYINT NOT NULL DEFAULT 0 COMMENT '是否试运行 [1 试运行，0 正式执行]',
  `dag_snapshot` JSON NOT NULL COMMENT '运行期DAG拓扑快照JSON',
  `status` TINYINT NOT NULL DEFAULT 0 COMMENT '执行状态 [0 排队，1 运行，2 成功，3 失败]',
  `exec_mode` VARCHAR(16) NOT NULL DEFAULT 'llm' COMMENT '执行模式 [llm/backup/rule_engine]',
  `operator_id` BIGINT DEFAULT NULL COMMENT '触发人ID [关联 sys_user]',
  `started_at` DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT '开始时间',
  `finished_at` DATETIME DEFAULT NULL COMMENT '完成时间',
  PRIMARY KEY (`run_id`),
  UNIQUE KEY `uq_wf_run_no` (`run_no`),
  CONSTRAINT `fk_wf_run_wf` FOREIGN KEY (`workflow_id`) REFERENCES `agent_workflow` (`workflow_id`) ON DELETE RESTRICT,
  CONSTRAINT `fk_wf_run_op` FOREIGN KEY (`operator_id`) REFERENCES `sys_user` (`user_id`) ON DELETE SET NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci COMMENT='工作流运行实例表（FR-M3-02,FR-M3-04）：记录多智能体DAG每次试运行/正式执行的拓扑快照与执行模式';

-- ----------------------------
-- Table structure for risk_alert_event (风险预警处置事件表)
-- ----------------------------
CREATE TABLE `risk_alert_event` (
  `event_id` BIGINT AUTO_INCREMENT NOT NULL COMMENT '预警事件主键',
  `alert_id` BIGINT NOT NULL COMMENT '预警记录ID [关联 risk_alert]',
  `action` VARCHAR(32) NOT NULL COMMENT '事件动作 [trigger/assign/escalate/close]',
  `actor_id` BIGINT DEFAULT NULL COMMENT '操作人ID [关联 sys_user]',
  `from_status` TINYINT DEFAULT NULL COMMENT '变更前状态',
  `to_status` TINYINT DEFAULT NULL COMMENT '变更后状态',
  `note` VARCHAR(512) COMMENT '处置或升级说明',
  `created_at` DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT '事件时间',
  PRIMARY KEY (`event_id`),
  CONSTRAINT `fk_alert_event_alert` FOREIGN KEY (`alert_id`) REFERENCES `risk_alert` (`alert_id`) ON DELETE CASCADE,
  CONSTRAINT `fk_alert_event_actor` FOREIGN KEY (`actor_id`) REFERENCES `sys_user` (`user_id`) ON DELETE SET NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci COMMENT='风险预警处置事件表（FR-M6-05）：记录多上市公司风险预警触发、指派、升级与闭环处置的全链路时间线';

-- ----------------------------
-- Table structure for peer_disclosure_check (监管披露完整性核查表)
-- ----------------------------
CREATE TABLE `peer_disclosure_check` (
  `check_id` BIGINT AUTO_INCREMENT NOT NULL COMMENT '核查记录主键',
  `company_id` BIGINT NOT NULL COMMENT '上市公司ID [关联 fin_company]',
  `period` VARCHAR(16) NOT NULL COMMENT '法定报告期 [如 2025-12 / 2026-09]',
  `item_code` VARCHAR(32) NOT NULL COMMENT '披露核查项编码',
  `item_name` VARCHAR(128) NOT NULL COMMENT '披露核查项名称',
  `is_available` TINYINT NOT NULL DEFAULT 1 COMMENT '是否具备公开披露数据 [1 具备，0 缺失]',
  `gap_level` VARCHAR(16) NOT NULL DEFAULT 'none' COMMENT '缺口等级 [none/warning/major]',
  `evidence` VARCHAR(512) COMMENT '核查依据与公开报表溯源说明',
  `rule_version` VARCHAR(32) NOT NULL DEFAULT 'D-01-V1.0' COMMENT '核查规则版本 [默认 D-01-V2.0]',
  `checked_at` DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT '核查时间',
  PRIMARY KEY (`check_id`),
  CONSTRAINT `fk_disc_check_company` FOREIGN KEY (`company_id`) REFERENCES `fin_company` (`company_id`) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci COMMENT='监管披露完整性核查表（FR-M8-05）：记录上市公司法定报告期公开披露项完整性检查结果与缺口等级';

ALTER TABLE `org_department` ADD CONSTRAINT `fk_org_department_manager_id` FOREIGN KEY (`manager_id`) REFERENCES `sys_user` (`user_id`) ON DELETE SET NULL;

-- =============================================================================
-- V2.0 标准元数据初始化
-- =============================================================================
INSERT INTO `org_department` (`dept_id`, `dept_code`, `dept_name`, `parent_id`, `manager_id`, `level`, `status`, `is_deleted`, `created_at`, `updated_at`) VALUES (1, 'DEPT-HQ', '投研与财务分析中心', NULL, NULL, 1, 1, 0, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO `org_department` (`dept_id`, `dept_code`, `dept_name`, `parent_id`, `manager_id`, `level`, `status`, `is_deleted`, `created_at`, `updated_at`) VALUES (2, 'DEPT-FIN', '财务研究部', 1, NULL, 2, 1, 0, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO `org_department` (`dept_id`, `dept_code`, `dept_name`, `parent_id`, `manager_id`, `level`, `status`, `is_deleted`, `created_at`, `updated_at`) VALUES (3, 'DEPT-IR', '资本市场与披露研究部', 1, NULL, 2, 1, 0, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO `org_department` (`dept_id`, `dept_code`, `dept_name`, `parent_id`, `manager_id`, `level`, `status`, `is_deleted`, `created_at`, `updated_at`) VALUES (4, 'DEPT-AUD', '合规与审计稽核部', 1, NULL, 2, 1, 0, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO `org_department` (`dept_id`, `dept_code`, `dept_name`, `parent_id`, `manager_id`, `level`, `status`, `is_deleted`, `created_at`, `updated_at`) VALUES (5, 'DEPT-IT', '数据工程与平台运维部', 1, NULL, 2, 1, 0, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO `sys_role` (`role_id`, `role_code`, `role_name`, `description`, `permissions`, `status`, `created_at`, `updated_at`) VALUES (1, 'analyst', '财务分析师', '负责多上市公司报表同步解析、指标对比、风险排查、AI问答与分析报告起草', '{"overview":true,"comparison":true,"statement":true,"indicator":true,"qa":true,"report_draft":true,"review":false,"admin":false}', 1, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO `sys_role` (`role_id`, `role_code`, `role_name`, `description`, `permissions`, `status`, `created_at`, `updated_at`) VALUES (2, 'cfo', '财务总监(CFO)', '审阅多公司经营总览大盘、配置风险预警阈值、审批发布分析报告与对标样本', '{"overview":true,"comparison":true,"statement":true,"indicator":true,"risk":true,"cockpit":true,"review":true,"admin":false}', 1, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO `sys_role` (`role_id`, `role_code`, `role_name`, `description`, `permissions`, `status`, `created_at`, `updated_at`) VALUES (3, 'ir', '董事会秘书/IR', '开展多上市公司同业对标、估值分析、公开披露核查与对外口径材料编制', '{"overview":true,"comparison":true,"peer":true,"ir_report":true,"disclosure":true,"review":false,"admin":false}', 1, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO `sys_role` (`role_id`, `role_code`, `role_name`, `description`, `permissions`, `status`, `created_at`, `updated_at`) VALUES (4, 'auditor', '内部审计人员', '核验公开财报采集质量、原始归档血缘、操作审计日志与智能体调用回放（只读）', '{"overview":true,"etl_trace":true,"audit_log":true,"quality":true,"export_evidence":true,"admin":false}', 1, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO `sys_role` (`role_id`, `role_code`, `role_name`, `description`, `permissions`, `status`, `created_at`, `updated_at`) VALUES (5, 'admin', '系统管理员', '管理用户角色、多公司档案与授权范围、公开数据源、AI智能体与系统基础配置', '{"all":true,"admin":true}', 1, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO `sys_user` (`user_id`, `username`, `real_name`, `email`, `password_hash`, `salt`, `role_id`, `role_code`, `dept_id`, `job_title`, `status`, `fail_count`, `locked_until`, `last_login_at`, `token_version`, `is_deleted`, `created_at`, `updated_at`) VALUES (1, 'analyst01', '林敏', 'analyst01@fin-overview.local', '$2b$10$gyioa.Bn34Cp.T0XWel.Ue9bdHdfKXHSoqRSCb/ZL/eRYApE/RQFi', 'bcrypt', 1, 'analyst', 2, '高级财务分析师', 1, 0, NULL, '2026-12-09 09:00:00', 1, 0, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO `sys_user` (`user_id`, `username`, `real_name`, `email`, `password_hash`, `salt`, `role_id`, `role_code`, `dept_id`, `job_title`, `status`, `fail_count`, `locked_until`, `last_login_at`, `token_version`, `is_deleted`, `created_at`, `updated_at`) VALUES (2, 'cfo01', '陈志远', 'cfo01@fin-overview.local', '$2b$10$gyioa.Bn34Cp.T0XWel.Ue9bdHdfKXHSoqRSCb/ZL/eRYApE/RQFi', 'bcrypt', 2, 'cfo', 2, '财务总监', 1, 0, NULL, '2026-12-09 09:00:00', 1, 0, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO `sys_user` (`user_id`, `username`, `real_name`, `email`, `password_hash`, `salt`, `role_id`, `role_code`, `dept_id`, `job_title`, `status`, `fail_count`, `locked_until`, `last_login_at`, `token_version`, `is_deleted`, `created_at`, `updated_at`) VALUES (3, 'ir01', '周明轩', 'ir01@fin-overview.local', '$2b$10$gyioa.Bn34Cp.T0XWel.Ue9bdHdfKXHSoqRSCb/ZL/eRYApE/RQFi', 'bcrypt', 3, 'ir', 3, '董事会秘书/IR负责人', 1, 0, NULL, '2026-12-09 09:00:00', 1, 0, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO `sys_user` (`user_id`, `username`, `real_name`, `email`, `password_hash`, `salt`, `role_id`, `role_code`, `dept_id`, `job_title`, `status`, `fail_count`, `locked_until`, `last_login_at`, `token_version`, `is_deleted`, `created_at`, `updated_at`) VALUES (4, 'audit01', '赵清扬', 'audit01@fin-overview.local', '$2b$10$gyioa.Bn34Cp.T0XWel.Ue9bdHdfKXHSoqRSCb/ZL/eRYApE/RQFi', 'bcrypt', 4, 'auditor', 4, '内部审计师', 1, 0, NULL, '2026-12-09 09:00:00', 1, 0, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO `sys_user` (`user_id`, `username`, `real_name`, `email`, `password_hash`, `salt`, `role_id`, `role_code`, `dept_id`, `job_title`, `status`, `fail_count`, `locked_until`, `last_login_at`, `token_version`, `is_deleted`, `created_at`, `updated_at`) VALUES (5, 'admin01', '王明', 'admin01@fin-overview.local', '$2b$10$gyioa.Bn34Cp.T0XWel.Ue9bdHdfKXHSoqRSCb/ZL/eRYApE/RQFi', 'bcrypt', 5, 'admin', 5, '系统管理员', 1, 0, NULL, '2026-12-09 09:00:00', 1, 0, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO `fin_company` (`company_id`, `company_code`, `company_name`, `stock_code`, `industry_code`, `base_currency`, `is_demo`, `status`, `exchange`, `industry_name`, `market_segment`, `is_watchlist`, `data_provider`, `company_profile`, `created_at`, `updated_at`) VALUES (1, 'CATL', '宁德时代新能源科技股份有限公司', '300750.SZ', 'POWER_EQUIP', 'CNY', 0, 1, 'SZ', '电力设备/动力电池', '创业板', 1, 'eastmoney', '全球领先的动力电池与储能电池系统研发制造企业，深交所创业板上市。', '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO `fin_company` (`company_id`, `company_code`, `company_name`, `stock_code`, `industry_code`, `base_currency`, `is_demo`, `status`, `exchange`, `industry_name`, `market_segment`, `is_watchlist`, `data_provider`, `company_profile`, `created_at`, `updated_at`) VALUES (2, 'BYD', '比亚迪股份有限公司', '002594.SZ', 'AUTOMOTIVE', 'CNY', 0, 1, 'SZ', '汽车/新能源整车', '深市主板', 1, 'eastmoney', '全球新能源汽车及动力电池、电子制造与轨道交通综合产业龙头，深市主板上市。', '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO `fin_company` (`company_id`, `company_code`, `company_name`, `stock_code`, `industry_code`, `base_currency`, `is_demo`, `status`, `exchange`, `industry_name`, `market_segment`, `is_watchlist`, `data_provider`, `company_profile`, `created_at`, `updated_at`) VALUES (3, 'MOUTAI', '贵州茅台酒股份有限公司', '600519.SH', 'FOOD_BEV', 'CNY', 0, 1, 'SH', '食品饮料/白酒', '沪市主板', 1, 'eastmoney', '中国高端酱香型白酒龙头企业，具备高毛利与强劲经营性现金流特征，沪市主板上市。', '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO `fin_company` (`company_id`, `company_code`, `company_name`, `stock_code`, `industry_code`, `base_currency`, `is_demo`, `status`, `exchange`, `industry_name`, `market_segment`, `is_watchlist`, `data_provider`, `company_profile`, `created_at`, `updated_at`) VALUES (4, 'MIDEA', '美的集团股份有限公司', '000333.SZ', 'HOME_APPL', 'CNY', 0, 1, 'SZ', '家用电器/智能制造', '深市主板', 1, 'eastmoney', '覆盖智能家居、新能源与工业技术、智能建筑科技、机器人与自动化的全球化科技集团。', '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO `fin_company` (`company_id`, `company_code`, `company_name`, `stock_code`, `industry_code`, `base_currency`, `is_demo`, `status`, `exchange`, `industry_name`, `market_segment`, `is_watchlist`, `data_provider`, `company_profile`, `created_at`, `updated_at`) VALUES (5, 'LONGI', '隆基绿能科技股份有限公司', '601012.SH', 'SOLAR_PV', 'CNY', 0, 1, 'SH', '光伏设备/新能源', '沪市主板', 1, 'eastmoney', '全球领先的太阳能单晶硅片、高效电池及光伏组件制造商，周期波动特征显著。', '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO `sys_user_scope` (`scope_id`, `user_id`, `company_id`, `dept_id`, `account_scope`, `indicator_scope`, `status`, `created_at`) VALUES (1, 1, 1, 2, '*', '*', 1, '2026-12-09 09:00:00');
INSERT INTO `sys_user_scope` (`scope_id`, `user_id`, `company_id`, `dept_id`, `account_scope`, `indicator_scope`, `status`, `created_at`) VALUES (2, 1, 2, 2, '*', '*', 1, '2026-12-09 09:00:00');
INSERT INTO `sys_user_scope` (`scope_id`, `user_id`, `company_id`, `dept_id`, `account_scope`, `indicator_scope`, `status`, `created_at`) VALUES (3, 1, 3, 2, '*', '*', 1, '2026-12-09 09:00:00');
INSERT INTO `sys_user_scope` (`scope_id`, `user_id`, `company_id`, `dept_id`, `account_scope`, `indicator_scope`, `status`, `created_at`) VALUES (4, 1, 4, 2, '*', '*', 1, '2026-12-09 09:00:00');
INSERT INTO `sys_user_scope` (`scope_id`, `user_id`, `company_id`, `dept_id`, `account_scope`, `indicator_scope`, `status`, `created_at`) VALUES (5, 1, 5, 2, '*', '*', 1, '2026-12-09 09:00:00');
INSERT INTO `sys_user_scope` (`scope_id`, `user_id`, `company_id`, `dept_id`, `account_scope`, `indicator_scope`, `status`, `created_at`) VALUES (6, 2, 1, 2, '*', '*', 1, '2026-12-09 09:00:00');
INSERT INTO `sys_user_scope` (`scope_id`, `user_id`, `company_id`, `dept_id`, `account_scope`, `indicator_scope`, `status`, `created_at`) VALUES (7, 2, 2, 2, '*', '*', 1, '2026-12-09 09:00:00');
INSERT INTO `sys_user_scope` (`scope_id`, `user_id`, `company_id`, `dept_id`, `account_scope`, `indicator_scope`, `status`, `created_at`) VALUES (8, 2, 3, 2, '*', '*', 1, '2026-12-09 09:00:00');
INSERT INTO `sys_user_scope` (`scope_id`, `user_id`, `company_id`, `dept_id`, `account_scope`, `indicator_scope`, `status`, `created_at`) VALUES (9, 2, 4, 2, '*', '*', 1, '2026-12-09 09:00:00');
INSERT INTO `sys_user_scope` (`scope_id`, `user_id`, `company_id`, `dept_id`, `account_scope`, `indicator_scope`, `status`, `created_at`) VALUES (10, 2, 5, 2, '*', '*', 1, '2026-12-09 09:00:00');
INSERT INTO `sys_user_scope` (`scope_id`, `user_id`, `company_id`, `dept_id`, `account_scope`, `indicator_scope`, `status`, `created_at`) VALUES (11, 3, 1, 3, 'EXTERNAL', 'EXTERNAL', 1, '2026-12-09 09:00:00');
INSERT INTO `sys_user_scope` (`scope_id`, `user_id`, `company_id`, `dept_id`, `account_scope`, `indicator_scope`, `status`, `created_at`) VALUES (12, 3, 2, 3, 'EXTERNAL', 'EXTERNAL', 1, '2026-12-09 09:00:00');
INSERT INTO `sys_user_scope` (`scope_id`, `user_id`, `company_id`, `dept_id`, `account_scope`, `indicator_scope`, `status`, `created_at`) VALUES (13, 3, 3, 3, 'EXTERNAL', 'EXTERNAL', 1, '2026-12-09 09:00:00');
INSERT INTO `sys_user_scope` (`scope_id`, `user_id`, `company_id`, `dept_id`, `account_scope`, `indicator_scope`, `status`, `created_at`) VALUES (14, 3, 4, 3, 'EXTERNAL', 'EXTERNAL', 1, '2026-12-09 09:00:00');
INSERT INTO `sys_user_scope` (`scope_id`, `user_id`, `company_id`, `dept_id`, `account_scope`, `indicator_scope`, `status`, `created_at`) VALUES (15, 3, 5, 3, 'EXTERNAL', 'EXTERNAL', 1, '2026-12-09 09:00:00');
INSERT INTO `sys_user_scope` (`scope_id`, `user_id`, `company_id`, `dept_id`, `account_scope`, `indicator_scope`, `status`, `created_at`) VALUES (16, 4, 1, 4, '*', '*', 1, '2026-12-09 09:00:00');
INSERT INTO `sys_user_scope` (`scope_id`, `user_id`, `company_id`, `dept_id`, `account_scope`, `indicator_scope`, `status`, `created_at`) VALUES (17, 4, 2, 4, '*', '*', 1, '2026-12-09 09:00:00');
INSERT INTO `sys_user_scope` (`scope_id`, `user_id`, `company_id`, `dept_id`, `account_scope`, `indicator_scope`, `status`, `created_at`) VALUES (18, 4, 3, 4, '*', '*', 1, '2026-12-09 09:00:00');
INSERT INTO `sys_user_scope` (`scope_id`, `user_id`, `company_id`, `dept_id`, `account_scope`, `indicator_scope`, `status`, `created_at`) VALUES (19, 4, 4, 4, '*', '*', 1, '2026-12-09 09:00:00');
INSERT INTO `sys_user_scope` (`scope_id`, `user_id`, `company_id`, `dept_id`, `account_scope`, `indicator_scope`, `status`, `created_at`) VALUES (20, 4, 5, 4, '*', '*', 1, '2026-12-09 09:00:00');
INSERT INTO `sys_user_scope` (`scope_id`, `user_id`, `company_id`, `dept_id`, `account_scope`, `indicator_scope`, `status`, `created_at`) VALUES (21, 5, 1, 5, '*', '*', 1, '2026-12-09 09:00:00');
INSERT INTO `sys_user_scope` (`scope_id`, `user_id`, `company_id`, `dept_id`, `account_scope`, `indicator_scope`, `status`, `created_at`) VALUES (22, 5, 2, 5, '*', '*', 1, '2026-12-09 09:00:00');
INSERT INTO `sys_user_scope` (`scope_id`, `user_id`, `company_id`, `dept_id`, `account_scope`, `indicator_scope`, `status`, `created_at`) VALUES (23, 5, 3, 5, '*', '*', 1, '2026-12-09 09:00:00');
INSERT INTO `sys_user_scope` (`scope_id`, `user_id`, `company_id`, `dept_id`, `account_scope`, `indicator_scope`, `status`, `created_at`) VALUES (24, 5, 4, 5, '*', '*', 1, '2026-12-09 09:00:00');
INSERT INTO `sys_user_scope` (`scope_id`, `user_id`, `company_id`, `dept_id`, `account_scope`, `indicator_scope`, `status`, `created_at`) VALUES (25, 5, 5, 5, '*', '*', 1, '2026-12-09 09:00:00');
INSERT INTO `data_source` (`source_id`, `source_code`, `source_name`, `source_type`, `company_id`, `conn_config`, `extract_freq`, `retry_times`, `retry_interval_sec`, `field_map`, `clean_strategy`, `status`, `last_sync_at`, `quality_score`, `operator_id`, `is_deleted`, `created_at`, `updated_at`) VALUES (1, 'DS-EM-CATL', '宁德时代-东方财富F10公开财报源', 'public_api', 1, '{"provider":"eastmoney","secucode":"300750.SZ","endpoint":"https://datacenter.eastmoney.com/securities/api/data/v1/get","standard":"CAS"}', '0 6 * * 1', 3, 60, '{"REPORT_DATE":"report_date","TOTAL_ASSETS":"ASSET_TOTAL","TOTAL_OPERATE_INCOME":"REV"}', 'standard', 1, NULL, 100.0, 5, 0, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO `data_source` (`source_id`, `source_code`, `source_name`, `source_type`, `company_id`, `conn_config`, `extract_freq`, `retry_times`, `retry_interval_sec`, `field_map`, `clean_strategy`, `status`, `last_sync_at`, `quality_score`, `operator_id`, `is_deleted`, `created_at`, `updated_at`) VALUES (2, 'DS-EM-BYD', '比亚迪-东方财富F10公开财报源', 'public_api', 2, '{"provider":"eastmoney","secucode":"002594.SZ","endpoint":"https://datacenter.eastmoney.com/securities/api/data/v1/get","standard":"CAS"}', '0 6 * * 1', 3, 60, '{"REPORT_DATE":"report_date","TOTAL_ASSETS":"ASSET_TOTAL","TOTAL_OPERATE_INCOME":"REV"}', 'standard', 1, NULL, 100.0, 5, 0, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO `data_source` (`source_id`, `source_code`, `source_name`, `source_type`, `company_id`, `conn_config`, `extract_freq`, `retry_times`, `retry_interval_sec`, `field_map`, `clean_strategy`, `status`, `last_sync_at`, `quality_score`, `operator_id`, `is_deleted`, `created_at`, `updated_at`) VALUES (3, 'DS-EM-MOUTAI', '贵州茅台-东方财富F10公开财报源', 'public_api', 3, '{"provider":"eastmoney","secucode":"600519.SH","endpoint":"https://datacenter.eastmoney.com/securities/api/data/v1/get","standard":"CAS"}', '0 6 * * 1', 3, 60, '{"REPORT_DATE":"report_date","TOTAL_ASSETS":"ASSET_TOTAL","TOTAL_OPERATE_INCOME":"REV"}', 'standard', 1, NULL, 100.0, 5, 0, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO `data_source` (`source_id`, `source_code`, `source_name`, `source_type`, `company_id`, `conn_config`, `extract_freq`, `retry_times`, `retry_interval_sec`, `field_map`, `clean_strategy`, `status`, `last_sync_at`, `quality_score`, `operator_id`, `is_deleted`, `created_at`, `updated_at`) VALUES (4, 'DS-EM-MIDEA', '美的集团-东方财富F10公开财报源', 'public_api', 4, '{"provider":"eastmoney","secucode":"000333.SZ","endpoint":"https://datacenter.eastmoney.com/securities/api/data/v1/get","standard":"CAS"}', '0 6 * * 1', 3, 60, '{"REPORT_DATE":"report_date","TOTAL_ASSETS":"ASSET_TOTAL","TOTAL_OPERATE_INCOME":"REV"}', 'standard', 1, NULL, 100.0, 5, 0, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO `data_source` (`source_id`, `source_code`, `source_name`, `source_type`, `company_id`, `conn_config`, `extract_freq`, `retry_times`, `retry_interval_sec`, `field_map`, `clean_strategy`, `status`, `last_sync_at`, `quality_score`, `operator_id`, `is_deleted`, `created_at`, `updated_at`) VALUES (5, 'DS-EM-LONGI', '隆基绿能-东方财富F10公开财报源', 'public_api', 5, '{"provider":"eastmoney","secucode":"601012.SH","endpoint":"https://datacenter.eastmoney.com/securities/api/data/v1/get","standard":"CAS"}', '0 6 * * 1', 3, 60, '{"REPORT_DATE":"report_date","TOTAL_ASSETS":"ASSET_TOTAL","TOTAL_OPERATE_INCOME":"REV"}', 'standard', 1, NULL, 100.0, 5, 0, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO `data_source` (`source_id`, `source_code`, `source_name`, `source_type`, `company_id`, `conn_config`, `extract_freq`, `retry_times`, `retry_interval_sec`, `field_map`, `clean_strategy`, `status`, `last_sync_at`, `quality_score`, `operator_id`, `is_deleted`, `created_at`, `updated_at`) VALUES (6, 'DS-FILE-PUBLIC', '上市公司公开财报文件上传源(CSV/XLSX/PDF)', 'file', 1, '{"storage":"local_public_archive","allowed_ext":[".csv",".xlsx",".pdf"]}', '', 1, 30, '{"sheet":"auto","mode":"cas_standard"}', 'strict', 1, NULL, 100.0, 1, 0, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO `sys_data_permission` (`perm_id`, `role_code`, `company_id`, `source_id`, `dept_id`, `field_name`, `mask_rule`, `access_scope`, `status`, `updated_by`, `created_at`, `updated_at`) VALUES (1, 'analyst', 1, 1, 2, 'api_token', 'full_mask', 'read', 1, 5, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO `sys_data_permission` (`perm_id`, `role_code`, `company_id`, `source_id`, `dept_id`, `field_name`, `mask_rule`, `access_scope`, `status`, `updated_by`, `created_at`, `updated_at`) VALUES (2, 'ir', 1, NULL, 3, 'internal_note', 'full_mask', 'read', 1, 5, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO `sys_data_permission` (`perm_id`, `role_code`, `company_id`, `source_id`, `dept_id`, `field_name`, `mask_rule`, `access_scope`, `status`, `updated_by`, `created_at`, `updated_at`) VALUES (3, 'auditor', 1, NULL, 4, 'api_token', 'keep_last4', 'export', 1, 5, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO `sys_data_permission` (`perm_id`, `role_code`, `company_id`, `source_id`, `dept_id`, `field_name`, `mask_rule`, `access_scope`, `status`, `updated_by`, `created_at`, `updated_at`) VALUES (4, 'cfo', 1, NULL, NULL, 'api_token', 'keep_last4', 'export', 1, 5, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO `ai_llm_config` (`llm_id`, `provider_code`, `provider_name`, `model_name`, `api_endpoint`, `api_key_enc`, `is_primary`, `fallback_llm_id`, `timeout_ms`, `connectivity_status`, `status`, `operator_id`, `created_at`, `updated_at`) VALUES (3, 'rule_engine', '本地财务规则引擎(离线降级)', 'fin-rule-v1', 'local://rule-engine', '', 0, NULL, 2000, 1, 1, 5, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO `ai_llm_config` (`llm_id`, `provider_code`, `provider_name`, `model_name`, `api_endpoint`, `api_key_enc`, `is_primary`, `fallback_llm_id`, `timeout_ms`, `connectivity_status`, `status`, `operator_id`, `created_at`, `updated_at`) VALUES (2, 'qwen', '通义千问备用大模型(演示占位)', 'qwen-max-demo', 'https://demo.example/llm/qwen', 'ENC(demo-key-backup)', 0, 3, 30000, 1, 1, 5, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO `ai_llm_config` (`llm_id`, `provider_code`, `provider_name`, `model_name`, `api_endpoint`, `api_key_enc`, `is_primary`, `fallback_llm_id`, `timeout_ms`, `connectivity_status`, `status`, `operator_id`, `created_at`, `updated_at`) VALUES (1, 'openai', '主用大语言模型(演示占位)', 'gpt-4o-demo', 'https://demo.example/llm/primary', 'ENC(demo-key-primary)', 1, 2, 30000, 1, 1, 5, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO `ai_knowledge_base` (`kb_id`, `kb_code`, `kb_name`, `doc_title`, `doc_file_name`, `doc_content`, `top_k`, `index_status`, `version`, `indexed_at`, `operator_id`, `is_deleted`, `created_at`, `updated_at`) VALUES (1, 'KB-CAS-01', '中国企业会计准则与多公司对标规范库', '上市公司三大合并报表勾稽与比率口径(CAS)', 'cas_standards_v2.md', '合并资产总计=负债合计+所有者权益合计；多上市公司对比须统一采用同类型法定报告期（FY年报或Q3三季报）及万元/亿元统一量纲；经营现金流净额与净利润比值（净现比）持续低于0.8需提示盈利质量关注。', 5, 1, 'V2.0', '2026-12-09 09:00:00', 5, 0, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO `ai_knowledge_base` (`kb_id`, `kb_code`, `kb_name`, `doc_title`, `doc_file_name`, `doc_content`, `top_k`, `index_status`, `version`, `indexed_at`, `operator_id`, `is_deleted`, `created_at`, `updated_at`) VALUES (2, 'KB-IR-02', '上市公司信息披露与合规解读指引', '公开财报分析与免责规范', 'ir_disclosure_v2.md', '所有财务数据均须标注公开披露报告期、准则（CAS）及出处链接；AI辅助解读与横向对比结论仅作财务分析参考，不构成任何证券投资建议。', 5, 1, 'V2.0', '2026-12-09 09:00:00', 5, 0, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO `ai_agent` (`agent_id`, `agent_code`, `agent_name`, `agent_type`, `llm_id`, `model_provider`, `model_name`, `tools`, `prompt_tpl`, `prompt_version`, `kb_id`, `status`, `timeout_ms`, `operator_id`, `is_deleted`, `created_at`, `updated_at`) VALUES (1, 'AGT-PARSE-01', '财报采集解析智能体', 'parse', 1, 'openai', 'gpt-4o-mini', '["sync_public_report","parse_excel","parse_pdf","map_account","reconcile_check"]', '对接公开披露三大合并报表与上传文件，严格按CAS标准映射科目并校验恒等勾稽，禁止篡改原始公开披露金额。', 'V2.0', 1, 1, 60000, 5, 0, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO `ai_agent` (`agent_id`, `agent_code`, `agent_name`, `agent_type`, `llm_id`, `model_provider`, `model_name`, `tools`, `prompt_tpl`, `prompt_version`, `kb_id`, `status`, `timeout_ms`, `operator_id`, `is_deleted`, `created_at`, `updated_at`) VALUES (2, 'AGT-CALC-01', '指标计算与对比智能体', 'calc', 1, 'openai', 'gpt-4o-mini', '["calc_indicator","compare_period","compare_companies"]', '依据多上市公司生效版本法定报告期报表计算偿债、盈利、营运、现金流与成长指标，并支持跨公司横向排序与同口径同比计算。', 'V2.0', 1, 1, 60000, 5, 0, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO `ai_agent` (`agent_id`, `agent_code`, `agent_name`, `agent_type`, `llm_id`, `model_provider`, `model_name`, `tools`, `prompt_tpl`, `prompt_version`, `kb_id`, `status`, `timeout_ms`, `operator_id`, `is_deleted`, `created_at`, `updated_at`) VALUES (3, 'AGT-RISK-01', '多公司风险识别智能体', 'risk', 1, 'openai', 'gpt-4o-mini', '["eval_alert_rules","score_risk","scan_watchlist"]', '扫描自选池多上市公司异常财务指标与现金流/杠杆风险，输出可追溯成因归因，仅做风险提示不作法律或投资定性。', 'V2.0', 1, 1, 60000, 5, 0, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO `ai_agent` (`agent_id`, `agent_code`, `agent_name`, `agent_type`, `llm_id`, `model_provider`, `model_name`, `tools`, `prompt_tpl`, `prompt_version`, `kb_id`, `status`, `timeout_ms`, `operator_id`, `is_deleted`, `created_at`, `updated_at`) VALUES (4, 'AGT-REPORT-01', '多公司研报生成智能体', 'report', 2, 'qwen', 'qwen-plus', '["load_template","render_single_report","render_multi_report","attach_citations"]', '基于单公司或多公司对比模板与生效公开数据生成分析报告草稿，所有数字与结论必须附公开报表期间与出处引用。', 'V2.0', 2, 1, 90000, 5, 0, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO `ai_agent` (`agent_id`, `agent_code`, `agent_name`, `agent_type`, `llm_id`, `model_provider`, `model_name`, `tools`, `prompt_tpl`, `prompt_version`, `kb_id`, `status`, `timeout_ms`, `operator_id`, `is_deleted`, `created_at`, `updated_at`) VALUES (5, 'AGT-QA-01', '多公司财务问答智能体', 'qa', 1, 'openai', 'gpt-4o-mini', '["controlled_query","compare_companies","rag_search","cite_trace"]', '面向单公司深挖与多公司横向对比的自然语言问答，仅基于授权公开报表与生效指标回答并附溯源引用，严禁输出投资建议。', 'V2.0', 1, 1, 60000, 5, 0, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO `agent_workflow` (`workflow_id`, `workflow_code`, `workflow_name`, `trigger_mode`, `dag_nodes`, `dag_edges`, `is_acyclic_verified`, `revision`, `status`, `operator_id`, `created_at`, `updated_at`) VALUES (1, 'WF-PUBLIC-CLOSE', '多上市公司公开财报同步与分析闭环', 'on_statement_active', '[{"id":"n1","name":"公开财报解析","agent_id":1},{"id":"n2","name":"三表勾稽校验","agent_id":1},{"id":"n3","name":"指标与同比计算","agent_id":2},{"id":"n4","name":"多公司风险扫描","agent_id":3},{"id":"n5","name":"研报初稿生成","agent_id":4}]', '[["n1","n2"],["n2","n3"],["n3","n4"],["n4","n5"]]', 1, 1, 1, 5, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO `fin_account` (`account_id`, `account_code`, `account_name`, `std_code`, `category`, `direction`, `is_leaf`, `parent_code`, `status`, `created_at`, `updated_at`) VALUES (1, '1001', '货币资金', 'CASH', '资产', 1, 1, '10', 1, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO `fin_account` (`account_id`, `account_code`, `account_name`, `std_code`, `category`, `direction`, `is_leaf`, `parent_code`, `status`, `created_at`, `updated_at`) VALUES (2, '1122', '应收账款', 'AR', '资产', 1, 1, '11', 1, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO `fin_account` (`account_id`, `account_code`, `account_name`, `std_code`, `category`, `direction`, `is_leaf`, `parent_code`, `status`, `created_at`, `updated_at`) VALUES (3, '1405', '存货', 'INV', '资产', 1, 1, '14', 1, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO `fin_account` (`account_id`, `account_code`, `account_name`, `std_code`, `category`, `direction`, `is_leaf`, `parent_code`, `status`, `created_at`, `updated_at`) VALUES (4, '1499', '其他流动资产', 'OTHER_CA', '资产', 1, 1, '14', 1, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO `fin_account` (`account_id`, `account_code`, `account_name`, `std_code`, `category`, `direction`, `is_leaf`, `parent_code`, `status`, `created_at`, `updated_at`) VALUES (5, '1500', '流动资产合计', 'CA_TOTAL', '资产', 1, 0, '1', 1, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO `fin_account` (`account_id`, `account_code`, `account_name`, `std_code`, `category`, `direction`, `is_leaf`, `parent_code`, `status`, `created_at`, `updated_at`) VALUES (6, '1601', '固定资产', 'FA', '资产', 1, 1, '16', 1, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO `fin_account` (`account_id`, `account_code`, `account_name`, `std_code`, `category`, `direction`, `is_leaf`, `parent_code`, `status`, `created_at`, `updated_at`) VALUES (7, '1701', '无形资产', 'INTANGIBLE', '资产', 1, 1, '17', 1, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO `fin_account` (`account_id`, `account_code`, `account_name`, `std_code`, `category`, `direction`, `is_leaf`, `parent_code`, `status`, `created_at`, `updated_at`) VALUES (8, '1999', '资产总计', 'ASSET_TOTAL', '资产', 1, 0, '', 1, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO `fin_account` (`account_id`, `account_code`, `account_name`, `std_code`, `category`, `direction`, `is_leaf`, `parent_code`, `status`, `created_at`, `updated_at`) VALUES (9, '2202', '应付账款', 'AP', '负债', 2, 1, '22', 1, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO `fin_account` (`account_id`, `account_code`, `account_name`, `std_code`, `category`, `direction`, `is_leaf`, `parent_code`, `status`, `created_at`, `updated_at`) VALUES (10, '2001', '短期借款', 'ST_DEBT', '负债', 2, 1, '20', 1, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO `fin_account` (`account_id`, `account_code`, `account_name`, `std_code`, `category`, `direction`, `is_leaf`, `parent_code`, `status`, `created_at`, `updated_at`) VALUES (11, '2500', '流动负债合计', 'CL_TOTAL', '负债', 2, 0, '2', 1, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO `fin_account` (`account_id`, `account_code`, `account_name`, `std_code`, `category`, `direction`, `is_leaf`, `parent_code`, `status`, `created_at`, `updated_at`) VALUES (12, '2501', '长期借款', 'LT_DEBT', '负债', 2, 1, '25', 1, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO `fin_account` (`account_id`, `account_code`, `account_name`, `std_code`, `category`, `direction`, `is_leaf`, `parent_code`, `status`, `created_at`, `updated_at`) VALUES (13, '2999', '负债合计', 'LIAB_TOTAL', '负债', 2, 0, '', 1, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO `fin_account` (`account_id`, `account_code`, `account_name`, `std_code`, `category`, `direction`, `is_leaf`, `parent_code`, `status`, `created_at`, `updated_at`) VALUES (14, '4001', '实收资本(股本)', 'CAPITAL', '权益', 2, 1, '40', 1, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO `fin_account` (`account_id`, `account_code`, `account_name`, `std_code`, `category`, `direction`, `is_leaf`, `parent_code`, `status`, `created_at`, `updated_at`) VALUES (15, '4101', '盈余公积', 'SURPLUS', '权益', 2, 1, '41', 1, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO `fin_account` (`account_id`, `account_code`, `account_name`, `std_code`, `category`, `direction`, `is_leaf`, `parent_code`, `status`, `created_at`, `updated_at`) VALUES (16, '4104', '未分配利润', 'RETAINED', '权益', 2, 1, '41', 1, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO `fin_account` (`account_id`, `account_code`, `account_name`, `std_code`, `category`, `direction`, `is_leaf`, `parent_code`, `status`, `created_at`, `updated_at`) VALUES (17, '4999', '所有者权益合计', 'EQUITY_TOTAL', '权益', 2, 0, '', 1, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO `fin_account` (`account_id`, `account_code`, `account_name`, `std_code`, `category`, `direction`, `is_leaf`, `parent_code`, `status`, `created_at`, `updated_at`) VALUES (18, '6001', '营业收入', 'REV', '损益', 2, 1, '60', 1, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO `fin_account` (`account_id`, `account_code`, `account_name`, `std_code`, `category`, `direction`, `is_leaf`, `parent_code`, `status`, `created_at`, `updated_at`) VALUES (19, '6401', '营业成本', 'COGS', '损益', 1, 1, '64', 1, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO `fin_account` (`account_id`, `account_code`, `account_name`, `std_code`, `category`, `direction`, `is_leaf`, `parent_code`, `status`, `created_at`, `updated_at`) VALUES (20, '6600', '期间费用', 'OPEX', '损益', 1, 1, '66', 1, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO `fin_account` (`account_id`, `account_code`, `account_name`, `std_code`, `category`, `direction`, `is_leaf`, `parent_code`, `status`, `created_at`, `updated_at`) VALUES (21, '6603', '利息支出', 'INTEREST_EXP', '损益', 1, 1, '66', 1, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO `fin_account` (`account_id`, `account_code`, `account_name`, `std_code`, `category`, `direction`, `is_leaf`, `parent_code`, `status`, `created_at`, `updated_at`) VALUES (22, '6801', '所得税费用', 'TAX_EXP', '损益', 1, 1, '68', 1, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO `fin_account` (`account_id`, `account_code`, `account_name`, `std_code`, `category`, `direction`, `is_leaf`, `parent_code`, `status`, `created_at`, `updated_at`) VALUES (23, '6999', '净利润', 'NET_PROFIT', '损益', 2, 0, '', 1, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO `fin_account` (`account_id`, `account_code`, `account_name`, `std_code`, `category`, `direction`, `is_leaf`, `parent_code`, `status`, `created_at`, `updated_at`) VALUES (24, '7001', '经营活动现金流量净额', 'OCF', '现金流', 1, 1, '70', 1, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO `fin_account` (`account_id`, `account_code`, `account_name`, `std_code`, `category`, `direction`, `is_leaf`, `parent_code`, `status`, `created_at`, `updated_at`) VALUES (25, '7002', '资本性支出', 'CAPEX', '现金流', 1, 1, '70', 1, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO `fin_account` (`account_id`, `account_code`, `account_name`, `std_code`, `category`, `direction`, `is_leaf`, `parent_code`, `status`, `created_at`, `updated_at`) VALUES (26, '7003', '筹资活动现金流量净额', 'FCF_FIN', '现金流', 1, 1, '70', 1, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO `fin_account` (`account_id`, `account_code`, `account_name`, `std_code`, `category`, `direction`, `is_leaf`, `parent_code`, `status`, `created_at`, `updated_at`) VALUES (27, '1899', '非流动资产合计', 'NCA_TOTAL', '资产', 1, 0, '1', 1, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO `fin_account` (`account_id`, `account_code`, `account_name`, `std_code`, `category`, `direction`, `is_leaf`, `parent_code`, `status`, `created_at`, `updated_at`) VALUES (28, '2899', '非流动负债合计', 'NCL_TOTAL', '负债', 2, 0, '2', 1, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO `fin_account` (`account_id`, `account_code`, `account_name`, `std_code`, `category`, `direction`, `is_leaf`, `parent_code`, `status`, `created_at`, `updated_at`) VALUES (29, '4900', '归属于母公司所有者权益合计', 'PARENT_EQUITY', '权益', 2, 0, '4', 1, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO `fin_account` (`account_id`, `account_code`, `account_name`, `std_code`, `category`, `direction`, `is_leaf`, `parent_code`, `status`, `created_at`, `updated_at`) VALUES (30, '2205', '合同负债', 'CONTRACT_LIAB', '负债', 2, 1, '22', 1, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO `fin_account` (`account_id`, `account_code`, `account_name`, `std_code`, `category`, `direction`, `is_leaf`, `parent_code`, `status`, `created_at`, `updated_at`) VALUES (31, '6604', '研发费用', 'RND_EXP', '损益', 1, 1, '66', 1, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO `fin_account` (`account_id`, `account_code`, `account_name`, `std_code`, `category`, `direction`, `is_leaf`, `parent_code`, `status`, `created_at`, `updated_at`) VALUES (32, '6601', '销售费用', 'SELL_EXP', '损益', 1, 1, '66', 1, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO `fin_account` (`account_id`, `account_code`, `account_name`, `std_code`, `category`, `direction`, `is_leaf`, `parent_code`, `status`, `created_at`, `updated_at`) VALUES (33, '6602', '管理费用', 'ADMIN_EXP', '损益', 1, 1, '66', 1, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO `fin_account` (`account_id`, `account_code`, `account_name`, `std_code`, `category`, `direction`, `is_leaf`, `parent_code`, `status`, `created_at`, `updated_at`) VALUES (34, '6605', '财务费用', 'FIN_EXP', '损益', 1, 1, '66', 1, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO `fin_account` (`account_id`, `account_code`, `account_name`, `std_code`, `category`, `direction`, `is_leaf`, `parent_code`, `status`, `created_at`, `updated_at`) VALUES (35, '6900', '营业利润', 'OPER_PROFIT', '损益', 2, 0, '6', 1, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO `fin_account` (`account_id`, `account_code`, `account_name`, `std_code`, `category`, `direction`, `is_leaf`, `parent_code`, `status`, `created_at`, `updated_at`) VALUES (36, '6950', '利润总额', 'TOTAL_PROFIT', '损益', 2, 0, '6', 1, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO `fin_account` (`account_id`, `account_code`, `account_name`, `std_code`, `category`, `direction`, `is_leaf`, `parent_code`, `status`, `created_at`, `updated_at`) VALUES (37, '6998', '归属于母公司所有者的净利润', 'PARENT_NET_PROFIT', '损益', 2, 0, '6', 1, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO `fin_account` (`account_id`, `account_code`, `account_name`, `std_code`, `category`, `direction`, `is_leaf`, `parent_code`, `status`, `created_at`, `updated_at`) VALUES (38, '7004', '投资活动现金流量净额', 'ICF', '现金流', 1, 1, '70', 1, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO `fin_stmt_template` (`template_id`, `template_code`, `template_name`, `stmt_type`, `version`, `structure_config`, `status`, `created_by`, `created_at`, `updated_at`) VALUES (1, 'TPL-CAS-V2', '上市公司CAS合并三大报表标准模板 V2.0', 0, 'V2.0', '{"standard":"CAS","unit":"万元","statements":[1,2,3]}', 1, 5, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO `fin_stmt_template` (`template_id`, `template_code`, `template_name`, `stmt_type`, `version`, `structure_config`, `status`, `created_by`, `created_at`, `updated_at`) VALUES (2, 'TPL-UPLOAD-V2', '公开财报文件导入通用模板 V2.0', 0, 'V2.0', '{"standard":"CAS","unit":"万元","allow_csv_xlsx_pdf":true}', 1, 5, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO `fin_account_mapping` (`mapping_id`, `template_id`, `source_account_name`, `std_account_id`, `std_code`, `map_status`, `created_at`, `updated_at`) VALUES (1, 1, '货币资金', 1, 'CASH', 1, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO `fin_account_mapping` (`mapping_id`, `template_id`, `source_account_name`, `std_account_id`, `std_code`, `map_status`, `created_at`, `updated_at`) VALUES (2, 1, '应收账款', 2, 'AR', 1, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO `fin_account_mapping` (`mapping_id`, `template_id`, `source_account_name`, `std_account_id`, `std_code`, `map_status`, `created_at`, `updated_at`) VALUES (3, 1, '存货', 3, 'INV', 1, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO `fin_account_mapping` (`mapping_id`, `template_id`, `source_account_name`, `std_account_id`, `std_code`, `map_status`, `created_at`, `updated_at`) VALUES (4, 1, '流动资产合计', 5, 'CA_TOTAL', 1, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO `fin_account_mapping` (`mapping_id`, `template_id`, `source_account_name`, `std_account_id`, `std_code`, `map_status`, `created_at`, `updated_at`) VALUES (5, 1, '非流动资产合计', 27, 'NCA_TOTAL', 1, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO `fin_account_mapping` (`mapping_id`, `template_id`, `source_account_name`, `std_account_id`, `std_code`, `map_status`, `created_at`, `updated_at`) VALUES (6, 1, '资产总计', 8, 'ASSET_TOTAL', 1, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO `fin_account_mapping` (`mapping_id`, `template_id`, `source_account_name`, `std_account_id`, `std_code`, `map_status`, `created_at`, `updated_at`) VALUES (7, 1, '流动负债合计', 11, 'CL_TOTAL', 1, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO `fin_account_mapping` (`mapping_id`, `template_id`, `source_account_name`, `std_account_id`, `std_code`, `map_status`, `created_at`, `updated_at`) VALUES (8, 1, '非流动负债合计', 28, 'NCL_TOTAL', 1, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO `fin_account_mapping` (`mapping_id`, `template_id`, `source_account_name`, `std_account_id`, `std_code`, `map_status`, `created_at`, `updated_at`) VALUES (9, 1, '负债合计', 13, 'LIAB_TOTAL', 1, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO `fin_account_mapping` (`mapping_id`, `template_id`, `source_account_name`, `std_account_id`, `std_code`, `map_status`, `created_at`, `updated_at`) VALUES (10, 1, '合同负债', 30, 'CONTRACT_LIAB', 1, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO `fin_account_mapping` (`mapping_id`, `template_id`, `source_account_name`, `std_account_id`, `std_code`, `map_status`, `created_at`, `updated_at`) VALUES (11, 1, '归属于母公司所有者权益合计', 29, 'PARENT_EQUITY', 1, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO `fin_account_mapping` (`mapping_id`, `template_id`, `source_account_name`, `std_account_id`, `std_code`, `map_status`, `created_at`, `updated_at`) VALUES (12, 1, '所有者权益合计', 17, 'EQUITY_TOTAL', 1, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO `fin_account_mapping` (`mapping_id`, `template_id`, `source_account_name`, `std_account_id`, `std_code`, `map_status`, `created_at`, `updated_at`) VALUES (13, 1, '营业收入', 18, 'REV', 1, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO `fin_account_mapping` (`mapping_id`, `template_id`, `source_account_name`, `std_account_id`, `std_code`, `map_status`, `created_at`, `updated_at`) VALUES (14, 1, '营业成本', 19, 'COGS', 1, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO `fin_account_mapping` (`mapping_id`, `template_id`, `source_account_name`, `std_account_id`, `std_code`, `map_status`, `created_at`, `updated_at`) VALUES (15, 1, '销售费用', 32, 'SELL_EXP', 1, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO `fin_account_mapping` (`mapping_id`, `template_id`, `source_account_name`, `std_account_id`, `std_code`, `map_status`, `created_at`, `updated_at`) VALUES (16, 1, '管理费用', 33, 'ADMIN_EXP', 1, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO `fin_account_mapping` (`mapping_id`, `template_id`, `source_account_name`, `std_account_id`, `std_code`, `map_status`, `created_at`, `updated_at`) VALUES (17, 1, '研发费用', 31, 'RND_EXP', 1, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO `fin_account_mapping` (`mapping_id`, `template_id`, `source_account_name`, `std_account_id`, `std_code`, `map_status`, `created_at`, `updated_at`) VALUES (18, 1, '财务费用', 34, 'FIN_EXP', 1, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO `fin_account_mapping` (`mapping_id`, `template_id`, `source_account_name`, `std_account_id`, `std_code`, `map_status`, `created_at`, `updated_at`) VALUES (19, 1, '营业利润', 35, 'OPER_PROFIT', 1, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO `fin_account_mapping` (`mapping_id`, `template_id`, `source_account_name`, `std_account_id`, `std_code`, `map_status`, `created_at`, `updated_at`) VALUES (20, 1, '利润总额', 36, 'TOTAL_PROFIT', 1, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO `fin_account_mapping` (`mapping_id`, `template_id`, `source_account_name`, `std_account_id`, `std_code`, `map_status`, `created_at`, `updated_at`) VALUES (21, 1, '净利润', 23, 'NET_PROFIT', 1, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO `fin_account_mapping` (`mapping_id`, `template_id`, `source_account_name`, `std_account_id`, `std_code`, `map_status`, `created_at`, `updated_at`) VALUES (22, 1, '归属于母公司所有者的净利润', 37, 'PARENT_NET_PROFIT', 1, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO `fin_account_mapping` (`mapping_id`, `template_id`, `source_account_name`, `std_account_id`, `std_code`, `map_status`, `created_at`, `updated_at`) VALUES (23, 1, '经营活动产生的现金流量净额', 24, 'OCF', 1, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO `fin_account_mapping` (`mapping_id`, `template_id`, `source_account_name`, `std_account_id`, `std_code`, `map_status`, `created_at`, `updated_at`) VALUES (24, 1, '投资活动产生的现金流量净额', 38, 'ICF', 1, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO `fin_account_mapping` (`mapping_id`, `template_id`, `source_account_name`, `std_account_id`, `std_code`, `map_status`, `created_at`, `updated_at`) VALUES (25, 1, '筹资活动产生的现金流量净额', 26, 'FCF_FIN', 1, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO `fin_indicator_def` (`ind_def_id`, `ind_code`, `ind_name`, `ind_category`, `formula_expr`, `formula_desc`, `ref_accounts`, `unit`, `is_external_visible`, `status`, `operator_id`, `created_at`, `updated_at`) VALUES (1, 'CURRENT_RATIO', '流动比率', 'solvency', 'CA_TOTAL / CL_TOTAL', '流动资产合计 / 流动负债合计', '["CA_TOTAL","CL_TOTAL"]', '倍', 1, 1, 1, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO `fin_indicator_def` (`ind_def_id`, `ind_code`, `ind_name`, `ind_category`, `formula_expr`, `formula_desc`, `ref_accounts`, `unit`, `is_external_visible`, `status`, `operator_id`, `created_at`, `updated_at`) VALUES (2, 'QUICK_RATIO', '速动比率', 'solvency', '(CA_TOTAL - INV) / CL_TOTAL', '(流动资产合计 - 存货) / 流动负债合计', '["CA_TOTAL","INV","CL_TOTAL"]', '倍', 1, 1, 1, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO `fin_indicator_def` (`ind_def_id`, `ind_code`, `ind_name`, `ind_category`, `formula_expr`, `formula_desc`, `ref_accounts`, `unit`, `is_external_visible`, `status`, `operator_id`, `created_at`, `updated_at`) VALUES (3, 'DEBT_ASSET_RATIO', '资产负债率', 'solvency', 'LIAB_TOTAL / ASSET_TOTAL * 100', '负债合计 / 资产总计 × 100%', '["LIAB_TOTAL","ASSET_TOTAL"]', '%', 1, 1, 1, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO `fin_indicator_def` (`ind_def_id`, `ind_code`, `ind_name`, `ind_category`, `formula_expr`, `formula_desc`, `ref_accounts`, `unit`, `is_external_visible`, `status`, `operator_id`, `created_at`, `updated_at`) VALUES (4, 'INTEREST_COVERAGE', '利息保障倍数', 'solvency', 'EBIT / INTEREST_EXP', '息税前利润 / 利息支出', '["NET_PROFIT","TAX_EXP","INTEREST_EXP"]', '倍', 1, 1, 1, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO `fin_indicator_def` (`ind_def_id`, `ind_code`, `ind_name`, `ind_category`, `formula_expr`, `formula_desc`, `ref_accounts`, `unit`, `is_external_visible`, `status`, `operator_id`, `created_at`, `updated_at`) VALUES (5, 'GROSS_MARGIN', '毛利率', 'profitability', '(REV - COGS) / REV * 100', '(营业收入 - 营业成本) / 营业收入 × 100%', '["REV","COGS"]', '%', 1, 1, 1, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO `fin_indicator_def` (`ind_def_id`, `ind_code`, `ind_name`, `ind_category`, `formula_expr`, `formula_desc`, `ref_accounts`, `unit`, `is_external_visible`, `status`, `operator_id`, `created_at`, `updated_at`) VALUES (6, 'NET_MARGIN', '净利率', 'profitability', 'NET_PROFIT / REV * 100', '净利润 / 营业收入 × 100%', '["NET_PROFIT","REV"]', '%', 1, 1, 1, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO `fin_indicator_def` (`ind_def_id`, `ind_code`, `ind_name`, `ind_category`, `formula_expr`, `formula_desc`, `ref_accounts`, `unit`, `is_external_visible`, `status`, `operator_id`, `created_at`, `updated_at`) VALUES (7, 'ROE', '净资产收益率', 'profitability', 'PARENT_NET_PROFIT / PARENT_EQUITY * 100', '归母净利润 / 归母所有者权益 × 100%', '["PARENT_NET_PROFIT","PARENT_EQUITY"]', '%', 1, 1, 1, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO `fin_indicator_def` (`ind_def_id`, `ind_code`, `ind_name`, `ind_category`, `formula_expr`, `formula_desc`, `ref_accounts`, `unit`, `is_external_visible`, `status`, `operator_id`, `created_at`, `updated_at`) VALUES (8, 'AR_TURNOVER', '应收账款周转率', 'operation', 'REV / AVG(AR)', '营业收入 / 期初期末平均应收账款', '["REV","AR"]', '次', 1, 1, 1, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO `fin_indicator_def` (`ind_def_id`, `ind_code`, `ind_name`, `ind_category`, `formula_expr`, `formula_desc`, `ref_accounts`, `unit`, `is_external_visible`, `status`, `operator_id`, `created_at`, `updated_at`) VALUES (9, 'REV_GROWTH', '营收同比增长率', 'growth', '(REV - PREV_REV) / PREV_REV * 100', '(本期营业收入 - 去年同期营业收入) / 去年同期营业收入 × 100%', '["REV"]', '%', 1, 1, 1, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO `fin_indicator_def` (`ind_def_id`, `ind_code`, `ind_name`, `ind_category`, `formula_expr`, `formula_desc`, `ref_accounts`, `unit`, `is_external_visible`, `status`, `operator_id`, `created_at`, `updated_at`) VALUES (10, 'OCF_RATIO', '经营现金流比率', 'cashflow', 'OCF / CL_TOTAL * 100', '经营活动现金流量净额 / 流动负债合计 × 100%', '["OCF","CL_TOTAL"]', '%', 1, 1, 1, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO `fin_indicator_def` (`ind_def_id`, `ind_code`, `ind_name`, `ind_category`, `formula_expr`, `formula_desc`, `ref_accounts`, `unit`, `is_external_visible`, `status`, `operator_id`, `created_at`, `updated_at`) VALUES (11, 'FREE_CASH_FLOW', '自由现金流', 'cashflow', 'OCF - CAPEX', '经营活动现金流量净额 - 资本性支出', '["OCF","CAPEX"]', '万元', 1, 1, 1, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO `fin_indicator_def` (`ind_def_id`, `ind_code`, `ind_name`, `ind_category`, `formula_expr`, `formula_desc`, `ref_accounts`, `unit`, `is_external_visible`, `status`, `operator_id`, `created_at`, `updated_at`) VALUES (12, 'RND_RATIO', '研发费用率', 'growth', 'RND_EXP / REV * 100', '研发费用 / 营业收入 × 100%', '["RND_EXP","REV"]', '%', 1, 1, 1, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO `fin_indicator_def` (`ind_def_id`, `ind_code`, `ind_name`, `ind_category`, `formula_expr`, `formula_desc`, `ref_accounts`, `unit`, `is_external_visible`, `status`, `operator_id`, `created_at`, `updated_at`) VALUES (13, 'OCF_TO_PROFIT', '净现比', 'cashflow', 'OCF / NET_PROFIT', '经营活动现金流量净额 / 净利润', '["OCF","NET_PROFIT"]', '倍', 1, 1, 1, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO `fin_indicator_def` (`ind_def_id`, `ind_code`, `ind_name`, `ind_category`, `formula_expr`, `formula_desc`, `ref_accounts`, `unit`, `is_external_visible`, `status`, `operator_id`, `created_at`, `updated_at`) VALUES (14, 'ASSET_TURNOVER', '总资产周转率', 'operation', 'REV / ASSET_TOTAL', '营业收入 / 资产总计', '["REV","ASSET_TOTAL"]', '次', 1, 1, 1, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO `risk_alert_rule` (`rule_id`, `rule_code`, `rule_name`, `rule_category`, `ind_code`, `condition_expr`, `alert_level`, `owner_id`, `rule_source`, `is_active`, `created_by`, `created_at`, `updated_at`) VALUES (1, 'RULE-CF-01', '经营现金流净额为负或净现比偏低', 'indicator', 'OCF_TO_PROFIT', 'OCF_TO_PROFIT < 0.8', 3, 1, '上市公司财务质量监测规则R-01', 1, 2, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO `risk_alert_rule` (`rule_id`, `rule_code`, `rule_name`, `rule_category`, `ind_code`, `condition_expr`, `alert_level`, `owner_id`, `rule_source`, `is_active`, `created_by`, `created_at`, `updated_at`) VALUES (2, 'RULE-LEV-01', '资产负债率偏高预警', 'indicator', 'DEBT_ASSET_RATIO', 'DEBT_ASSET_RATIO >= 70.0', 2, 1, '资本结构稳健性阈值R-02', 1, 2, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO `risk_alert_rule` (`rule_id`, `rule_code`, `rule_name`, `rule_category`, `ind_code`, `condition_expr`, `alert_level`, `owner_id`, `rule_source`, `is_active`, `created_by`, `created_at`, `updated_at`) VALUES (3, 'RULE-GM-01', '盈利能力下滑关注', 'indicator', 'NET_MARGIN', 'NET_MARGIN < 0', 3, 1, '盈利异常监测规则R-03', 1, 2, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO `risk_alert_rule` (`rule_id`, `rule_code`, `rule_name`, `rule_category`, `ind_code`, `condition_expr`, `alert_level`, `owner_id`, `rule_source`, `is_active`, `created_by`, `created_at`, `updated_at`) VALUES (4, 'RULE-LIQ-01', '短期偿债流动比率偏低', 'indicator', 'CURRENT_RATIO', 'CURRENT_RATIO < 1.0', 2, 1, '短期流动性风控规则R-04', 1, 2, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO `risk_alert_rule` (`rule_id`, `rule_code`, `rule_name`, `rule_category`, `ind_code`, `condition_expr`, `alert_level`, `owner_id`, `rule_source`, `is_active`, `created_by`, `created_at`, `updated_at`) VALUES (5, 'RULE-DISC-01', '公开披露指标完整性核查', 'compliance', 'ROE', '披露关键指标缺失项 > 0', 1, 3, '监管信息披露规范D-01', 1, 2, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO `peer_company` (`peer_id`, `company_code`, `company_name`, `industry_code`, `audit_status`, `fin_summary`, `valuation_pe`, `valuation_pb`, `valuation_date`, `source`, `is_active`, `operator_id`, `auditor_id`, `created_at`, `updated_at`) VALUES (1, '300014.SZ', '惠州亿纬锂能股份有限公司', 'POWER_EQUIP', 1, NULL, NULL, NULL, NULL, '东方财富证券F10公开披露', 1, 3, 2, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO `peer_company` (`peer_id`, `company_code`, `company_name`, `industry_code`, `audit_status`, `fin_summary`, `valuation_pe`, `valuation_pb`, `valuation_date`, `source`, `is_active`, `operator_id`, `auditor_id`, `created_at`, `updated_at`) VALUES (2, '000858.SZ', '宜宾五粮液股份有限公司', 'FOOD_BEV', 1, NULL, NULL, NULL, NULL, '东方财富证券F10公开披露', 1, 3, 2, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO `peer_company` (`peer_id`, `company_code`, `company_name`, `industry_code`, `audit_status`, `fin_summary`, `valuation_pe`, `valuation_pb`, `valuation_date`, `source`, `is_active`, `operator_id`, `auditor_id`, `created_at`, `updated_at`) VALUES (3, '000651.SZ', '珠海格力电器股份有限公司', 'HOME_APPL', 1, NULL, NULL, NULL, NULL, '东方财富证券F10公开披露', 1, 3, 2, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO `peer_company` (`peer_id`, `company_code`, `company_name`, `industry_code`, `audit_status`, `fin_summary`, `valuation_pe`, `valuation_pb`, `valuation_date`, `source`, `is_active`, `operator_id`, `auditor_id`, `created_at`, `updated_at`) VALUES (4, '600438.SH', '通威股份有限公司', 'SOLAR_PV', 1, NULL, NULL, NULL, NULL, '东方财富证券F10公开披露', 1, 3, 2, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO `report_template` (`template_id`, `template_code`, `template_name`, `template_type`, `sections_config`, `is_external_caliber`, `status`, `operator_id`, `created_at`, `updated_at`) VALUES (1, 'RTPL-SINGLE-01', '单公司法定报告期深度分析模板', 'monthly', '[{"sec":"公司概况与公开披露溯源","on":true},{"sec":"三大报表结构解析","on":true},{"sec":"五维财务指标分析","on":true},{"sec":"风险信号与数据引用","on":true}]', 0, 1, 5, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO `report_template` (`template_id`, `template_code`, `template_name`, `template_type`, `sections_config`, `is_external_caliber`, `status`, `operator_id`, `created_at`, `updated_at`) VALUES (2, 'RTPL-IR-01', 'IR对外披露与合规解读模板', 'ir', '[{"sec":"对外核心财务表现","on":true},{"sec":"同业对标摘要","on":true},{"sec":"披露完整性与免责声明","on":true}]', 1, 1, 3, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO `report_template` (`template_id`, `template_code`, `template_name`, `template_type`, `sections_config`, `is_external_caliber`, `status`, `operator_id`, `created_at`, `updated_at`) VALUES (3, 'RTPL-BENCH-01', '标准同业对比模板', 'benchmark', '[{"sec":"行业定位","on":true},{"sec":"关键比率对比","on":true},{"sec":"披露缺口核查","on":true}]', 1, 1, 3, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO `report_template` (`template_id`, `template_code`, `template_name`, `template_type`, `sections_config`, `is_external_caliber`, `status`, `operator_id`, `created_at`, `updated_at`) VALUES (4, 'RTPL-MULTI-01', '多公司财务总览对比模板', 'benchmark', '[{"sec":"多公司核心财务总览","on":true},{"sec":"盈利与成长能力横向对比","on":true},{"sec":"偿债结构与现金流质量评估","on":true},{"sec":"风险预警与合规提示","on":true}]', 1, 1, 5, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO `report_template` (`template_id`, `template_code`, `template_name`, `template_type`, `sections_config`, `is_external_caliber`, `status`, `operator_id`, `created_at`, `updated_at`) VALUES (5, 'RTPL-SPECIAL-01', '专项财务分析模板', 'special', '[{"sec":"专项分析概况","on":true},{"sec":"核心财务指标诊断","on":true},{"sec":"风险预警与异常排查","on":true},{"sec":"改进建议与合规提示","on":true}]', 0, 1, 5, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO `report_template` (`template_id`, `template_code`, `template_name`, `template_type`, `sections_config`, `is_external_caliber`, `status`, `operator_id`, `created_at`, `updated_at`) VALUES (6, 'RTPL-OVERVIEW-01', '多公司财务总览报告模板', 'overview', '[{"sec":"多公司核心财务总览","on":true},{"sec":"盈利与成长能力横向对比","on":true},{"sec":"偿债结构与现金流质量评估","on":true},{"sec":"风险预警与合规提示","on":true}]', 1, 1, 5, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO `sys_announcement` (`notice_id`, `notice_type`, `title`, `content`, `target_scope`, `target_dept_id`, `target_user_id`, `valid_from`, `valid_to`, `status`, `is_read`, `publisher_id`, `published_at`, `created_at`) VALUES (1, 'system', '系统升级至 V2.0：多真实上市公司财报总览分析', '系统已切换至 V2.0 基准，接入宁德时代、比亚迪、贵州茅台、美的集团、隆基绿能 5 家 A 股真实上市公司 2022-2026 年法定公开财报（东方财富F10/CAS合并口径），全面支持多公司大盘总览、横向对比与多公司 AI 问答。', 'all', NULL, NULL, '2026-12-09', '2027-12-31', 1, 0, 5, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO `sys_announcement` (`notice_id`, `notice_type`, `title`, `content`, `target_scope`, `target_dept_id`, `target_user_id`, `valid_from`, `valid_to`, `status`, `is_read`, `publisher_id`, `published_at`, `created_at`) VALUES (2, 'business', '公开财报数据同步与勾稽规范提示', '通过公开财报同步接口采集数据后，系统自动记录报告期类型（FY/Q3）、披露日期与出处URL，并执行三表勾稽与14项核心财务指标计算。', 'all', NULL, NULL, '2026-12-09', '2027-12-31', 1, 0, 5, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO `sys_param` (`param_id`, `param_code`, `param_name`, `param_value`, `value_range`, `unit`, `description`, `updated_by`, `created_at`, `updated_at`) VALUES (1, 'etl.extract_cron', '默认公开财报同步调度频率', '0 6 * * 1', '合法5段Cron表达式', 'cron', '每周一早6点检查并同步自选池上市公司公开披露财报', 5, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO `sys_param` (`param_id`, `param_code`, `param_name`, `param_value`, `value_range`, `unit`, `description`, `updated_by`, `created_at`, `updated_at`) VALUES (2, 'quality.missing_threshold', '关键科目缺失率阻断阈值', '1.0', '0.0~10.0', '%', '超过该阈值阻断后续指标自动重算并提示人工复核', 5, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO `sys_param` (`param_id`, `param_code`, `param_name`, `param_value`, `value_range`, `unit`, `description`, `updated_by`, `created_at`, `updated_at`) VALUES (3, 'risk.score_weights', '财务风险评分权重', '{"solvency":20,"profitability":25,"operation":15,"growth":15,"cashflow":25}', '各项权重之和=100%', '%', '偿债20%、盈利25%、营运15%、成长15%、现金流25%', 2, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO `sys_param` (`param_id`, `param_code`, `param_name`, `param_value`, `value_range`, `unit`, `description`, `updated_by`, `created_at`, `updated_at`) VALUES (4, 'archive.retain_days', '原始归档与审计日志保留周期', '365', '30~3650', '天', '归档公开财报与操作日志在线保留天数', 5, '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO `sys_dict_item` (`dict_id`, `dict_type`, `item_code`, `item_name`, `sort_order`, `status`, `remark`, `created_at`, `updated_at`) VALUES (1, 'industry', 'POWER_EQUIP', '电力设备/动力电池', 10, 1, '宁德时代等动力与储能电池企业', '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO `sys_dict_item` (`dict_id`, `dict_type`, `item_code`, `item_name`, `sort_order`, `status`, `remark`, `created_at`, `updated_at`) VALUES (2, 'industry', 'AUTOMOTIVE', '汽车/新能源整车', 20, 1, '比亚迪等新能源整车企业', '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO `sys_dict_item` (`dict_id`, `dict_type`, `item_code`, `item_name`, `sort_order`, `status`, `remark`, `created_at`, `updated_at`) VALUES (3, 'industry', 'FOOD_BEV', '食品饮料/白酒', 30, 1, '贵州茅台等高端消费白酒企业', '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO `sys_dict_item` (`dict_id`, `dict_type`, `item_code`, `item_name`, `sort_order`, `status`, `remark`, `created_at`, `updated_at`) VALUES (4, 'industry', 'HOME_APPL', '家用电器/智能制造', 40, 1, '美的集团等白电与智能制造企业', '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO `sys_dict_item` (`dict_id`, `dict_type`, `item_code`, `item_name`, `sort_order`, `status`, `remark`, `created_at`, `updated_at`) VALUES (5, 'industry', 'SOLAR_PV', '光伏设备/新能源', 50, 1, '隆基绿能等光伏制造企业', '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO `sys_dict_item` (`dict_id`, `dict_type`, `item_code`, `item_name`, `sort_order`, `status`, `remark`, `created_at`, `updated_at`) VALUES (6, 'account_cat', 'ASSET', '资产', 10, 1, '资产负债表资产类科目', '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO `sys_dict_item` (`dict_id`, `dict_type`, `item_code`, `item_name`, `sort_order`, `status`, `remark`, `created_at`, `updated_at`) VALUES (7, 'account_cat', 'LIABILITY', '负债', 20, 1, '资产负债表负债类科目', '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO `sys_dict_item` (`dict_id`, `dict_type`, `item_code`, `item_name`, `sort_order`, `status`, `remark`, `created_at`, `updated_at`) VALUES (8, 'account_cat', 'EQUITY', '权益', 30, 1, '所有者权益类科目', '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO `sys_dict_item` (`dict_id`, `dict_type`, `item_code`, `item_name`, `sort_order`, `status`, `remark`, `created_at`, `updated_at`) VALUES (9, 'account_cat', 'PROFIT', '损益', 40, 1, '利润表损益类科目', '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO `sys_dict_item` (`dict_id`, `dict_type`, `item_code`, `item_name`, `sort_order`, `status`, `remark`, `created_at`, `updated_at`) VALUES (10, 'account_cat', 'CASHFLOW', '现金流', 50, 1, '现金流量表科目', '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO `sys_dict_item` (`dict_id`, `dict_type`, `item_code`, `item_name`, `sort_order`, `status`, `remark`, `created_at`, `updated_at`) VALUES (11, 'ind_type', 'solvency', '偿债能力', 10, 1, '', '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO `sys_dict_item` (`dict_id`, `dict_type`, `item_code`, `item_name`, `sort_order`, `status`, `remark`, `created_at`, `updated_at`) VALUES (12, 'ind_type', 'profitability', '盈利能力', 20, 1, '', '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO `sys_dict_item` (`dict_id`, `dict_type`, `item_code`, `item_name`, `sort_order`, `status`, `remark`, `created_at`, `updated_at`) VALUES (13, 'ind_type', 'operation', '营运能力', 30, 1, '', '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO `sys_dict_item` (`dict_id`, `dict_type`, `item_code`, `item_name`, `sort_order`, `status`, `remark`, `created_at`, `updated_at`) VALUES (14, 'ind_type', 'cashflow', '现金流', 40, 1, '', '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO `sys_dict_item` (`dict_id`, `dict_type`, `item_code`, `item_name`, `sort_order`, `status`, `remark`, `created_at`, `updated_at`) VALUES (15, 'ind_type', 'growth', '成长能力', 50, 1, '', '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO `sys_dict_item` (`dict_id`, `dict_type`, `item_code`, `item_name`, `sort_order`, `status`, `remark`, `created_at`, `updated_at`) VALUES (16, 'report_type', 'FY', '年度报告', 10, 1, '12-31 年报口径', '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO `sys_dict_item` (`dict_id`, `dict_type`, `item_code`, `item_name`, `sort_order`, `status`, `remark`, `created_at`, `updated_at`) VALUES (17, 'report_type', 'Q3', '第三季度报告', 20, 1, '09-30 三季报口径', '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO `sys_dict_item` (`dict_id`, `dict_type`, `item_code`, `item_name`, `sort_order`, `status`, `remark`, `created_at`, `updated_at`) VALUES (18, 'report_type', 'H1', '半年度报告', 30, 1, '06-30 中报口径', '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO `sys_dict_item` (`dict_id`, `dict_type`, `item_code`, `item_name`, `sort_order`, `status`, `remark`, `created_at`, `updated_at`) VALUES (19, 'report_type', 'Q1', '第一季度报告', 40, 1, '03-31 一季报口径', '2026-12-09 09:00:00', '2026-12-09 09:00:00');
INSERT INTO `sys_audit_log` (`log_id`, `operator_id`, `operator_name`, `module_code`, `action_type`, `target_type`, `target_id`, `target_name`, `prompt_summary`, `output_summary`, `before_val`, `after_val`, `change_reason`, `source_ip`, `result_status`, `error_msg`, `created_at`) VALUES (1, 5, 'admin01', 'system', 'init', 'schema', 'V2.0', '多上市公司财务报表总览与分析系统V2.0初始化', NULL, '初始化40张业务表、5家A股真实上市公司档案、25条多公司授权范围、38个标准科目与14项核心财务指标定义', NULL, 'V2.0', '按CR-02完成V2.0基础元数据初始化', '127.0.0.1', 1, '', '2026-12-09 09:00:00');

UPDATE `org_department` SET `manager_id` = 2 WHERE `dept_id` = 2;
UPDATE `org_department` SET `manager_id` = 3 WHERE `dept_id` = 3;
UPDATE `org_department` SET `manager_id` = 4 WHERE `dept_id` = 4;
UPDATE `org_department` SET `manager_id` = 5 WHERE `dept_id` = 5;

SET FOREIGN_KEY_CHECKS = 1;
