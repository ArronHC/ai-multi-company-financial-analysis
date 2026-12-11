# 《基于AI智能体的多上市公司财务报表总览与分析系统》前后端统一接口契约（V2.0）

> **版本基线**：V2.0（2026-12-09，对应需求变更 **CR-02**：全面面向多家真实 A 股上市公司公开披露财务报表，聚焦多公司总览大盘、跨公司横向对比、单公司深度下钻与多公司 AI 智能体分析）。  
> **技术基线**：后端 `backend/`（Python 3.12 + FastAPI + SQLAlchemy 2.0）与前端 `frontend/`（Vue 3 + TypeScript + Element Plus + ECharts 5）的**唯一接口基准**。  
> **数据库基线**：`docs/db_design/db/ai_fas.db` 与 `data/ai_fas_real.db`（SQLite 3，40 张业务表 + 1 张运行时表 `fas_runtime_state`；支持通过 `DATABASE_URL` 切换至 PostgreSQL 14）。  
> **预置真实上市公司（方案 A，全部 `is_demo=0`, `is_watchlist=1`）**：宁德时代（`300750.SZ`）、比亚迪（`002594.SZ`）、贵州茅台（`600519.SH`）、美的集团（`000333.SZ`）、隆基绿能（`601012.SH`）；6 个法定报告期：`2022-12`、`2023-12`、`2024-12`、`2025-12`（`FY`）+ `2025-09`、`2026-09`（`Q3`）。

---

## 一、全局约定

1. **基础路径与跨域**：
   - API 统一前缀：`/api/v1`；健康检查：`GET /health`（无前缀）。
   - 开发环境前端 `http://127.0.0.1:5173` 通过 Vite `/api` 代理或 CORS 访问后端 `http://127.0.0.1:8000`。
2. **统一响应结构**：
   ```json
   {
     "code": 200,
     "message": "ok",
     "data": {}
   }
   ```
   - 成功时 `code = 200`；失败时返回对应 HTTP 状态码（`400/401/403/404/409/422/429/500`），响应体为 `{"code": <状态码或业务码>, "message": "<中文可读错误原因>", "data": null}`，响应头包含 `X-Request-Id`。
   - **禁止向前端泄露堆栈跟踪或 SQL 原始错误**。
3. **统一分页结构**（所有列表查询通用参数 `page=1, page_size=20`，上限 `100`）：
   ```json
   {
     "items": [],
     "total": 42,
     "page": 1,
     "page_size": 20
   }
   ```
4. **数值、法定报告期与溯源约定**：
   - 数据库财务金额统一基准单位为 `万元`（前端总览大盘与跨公司对比可切换展示为 `亿元` 并明示换算口径）；缺失指标值返回 `null`（前端渲染为 `—`，**禁止以 0 替代**）。
   - 法定报告期格式为 `YYYY-MM`，其中 `-12` 对应 `report_type='FY'`（年报），`-09` 对应 `report_type='Q3'`（三季报），`-06` 对应 `H1`，`-03` 对应 `Q1`。同比/上期计算严格匹配**同口径法定报告期**（如 `2026-09` 对比 `2025-09`，`2025-12` 对比 `2024-12`）。
   - 所有涉及公开财报的接口应携带溯源元数据（`accounting_standard`、`disclosure_date`、`source_name`、`source_url`）；AI 问答与报告须附带固定声明 `"AI辅助解读，不构成投资建议"`。
5. **认证与 RBAC 角色矩阵**：
   - 请求头携带 `Authorization: Bearer <access_token>`；令牌载荷包含 `{sub, user_id, username, role_code, token_version, iat, exp}`；支持空闲 30 分钟超时及主动注销（递增 `sys_user.token_version`）。
   - 五类固定角色与预置账号（邮箱统一为 `*@fin-overview.local`，演示密码 `Demo2026`，全部 5 个角色在 `sys_user_scope` 中授权覆盖全部 5 家真实上市公司）：
     - `analyst01`（`analyst` 财务分析师）：多公司公开财报同步/上传解析/复核/勾稽/版本切换、14 项指标计算与横向对比、风险排查、单/多公司 AI 问答、分析报告草稿提交。
     - `cfo01`（`cfo` 财务总监）：多公司总览大盘与单公司驾驶舱、全公司风险预警规则配置与指派/关闭、报告审核通过/退回/发布、同业对标样本审核。
     - `ir01`（`ir` 董秘/IR）：同业对标、估值与披露缺口核查、对外口径多公司/IR 材料生成与导出（自动脱敏，`account_scope='EXTERNAL', indicator_scope='EXTERNAL'`）。
     - `audit01`（`auditor` 内部审计）：只读审计视角——公开财报采集质量与归档血缘、操作审计日志查询与证据导出、智能体调用回放。
     - `admin01`（`admin` 系统管理员）：用户/组织/角色/上市公司档案/脱敏策略/数据源/智能体/系统参数/字典/公告发布（不越权替代 CFO 审批正式分析报告）。
   - 越权请求统一返回 **HTTP 403** 并写入 `sys_audit_log`（`result_status=0`）。

---

## 二、V2.0 新增与重点升级端点总览（共 103 个端点）

| 类别 | 方法与路径 | 说明 |
|---|---|---|
| **V2.0 新增** | `GET /api/v1/companies` | 查询多上市公司档案池（支持 `industry_code`、`watchlist_only` 与 `period` 筛选） |
| **V2.0 新增** | `POST /api/v1/companies` | 新增真实上市公司档案（校验编码唯一性，交易所支持 `SH/SZ/BJ/HK/US` 并自动归一化 `SSE/SZSE/BSE`，自动补齐授权范围） |
| **V2.0 新增** | `PUT /api/v1/companies/{company_id}` | 更新上市公司档案、自选监控池状态（`is_watchlist`）与简介 |
| **V2.0 新增** | `GET /api/v1/overview` | 多上市公司财务报表总览大盘（`kpi_summary`、多公司核心财务总额与指标、榜单排名 `rankings`、趋势序列、活跃预警与公告） |
| **V2.0 新增** | `GET /api/v1/comparisons` | 跨公司横向对比矩阵（多 `company_ids` × 多法定报告期 × 多指标 `ind_codes` 横向排名、趋势序列与单表科目对比） |
| **V2.0 新增** | `POST /api/v1/data-sources/sync-public` | 一键同步东方财富证券 F10 公开财报（支持 `company_ids`/`company_id`/`stock_code` 精确过滤，CAS 三表勾稽 + 指标重算 + 归档留痕） |
| **V2.0 升级** | `GET /api/v1/dashboard` | 移除 `is_demo=1` 限制，支持任意授权真实上市公司多公司切换（`?company_id=&period=`），返回当期 `statement_totals` 与公开溯源元数据 |
| **V2.0 升级** | `GET /api/v1/statement-versions` / `/{header_id}` | 返回公开披露溯源字段：`report_type`, `report_date`, `disclosure_date`, `accounting_standard`, `source_name`, `source_url` |
| **V2.0 升级** | `GET /api/v1/indicators` / `POST /api/v1/indicator-runs` | 适配法定报告期同比/同口径上期，完整支持 14 项标准指标（含 `RND_RATIO`, `OCF_TO_PROFIT`, `ASSET_TURNOVER`） |
| **V2.0 升级** | `GET /api/v1/alerts` / `evaluate` | `company_id` 可选，不传时返回全授权池多公司风险预警总览与全池预警扫描；`GET /api/v1/risk-scores` 按 `company_id` + `period` 返回单公司综合评分 |
| **V2.0 升级** | `POST /api/v1/qa-sessions` / `messages` | 新增 `scope_type: 'single' \| 'multi'` 与 `company_ids: number[]`，支持跨公司对比 AI 问答与分主体溯源 |
| **V2.0 升级** | `POST /api/v1/reports/generate` | 新增 `scope_type: 'single' \| 'multi'`、`company_ids: number[]` 与 `report_type="overview"`，支持 5 类报告开箱即用 |

---

## 三、分模块全量接口清单（M1 ~ M10，共 103 个端点）

### M1 认证、用户、组织、上市公司档案与审计（P-02, P-03, P-17）

| 方法与路径 | 说明 | 权限 | 请求体 / 查询参数 | 响应 `data` 关键字段 |
|---|---|---|---|---|
| `GET /api/v1/auth/captcha` | 获取验证码 | 公开 | 无 | `{captcha_id, code_preview, expires_in}`（演示环境支持 `1024`） |
| `POST /api/v1/auth/login` | 账号登录 | 公开 | `{username, password, captcha_id, captcha_code}` | `{access_token, token_type, expires_in, user: {user_id, username, real_name, role_code, role_name, dept_id, dept_name, permissions, company_ids}}`（连续5次失败锁定15分钟返回429） |
| `POST /api/v1/auth/register` | 新用户注册 | 公开 | `{username, email?, real_name?, password, confirm_password, captcha_id, captcha_code}` | `{user_id, username, role_code: "analyst"}` |
| `POST /api/v1/auth/logout` | 主动注销 | 已登录 | 无 | `null`（递增 `token_version` 并写审计） |
| `POST /api/v1/auth/reset-password` | 演示找回密码 | 公开 | `{email}` | `{sent: true, note}` |
| `GET /api/v1/auth/me` | 当前用户信息 | 已登录 | 无 | 同 `login.user`（含授权的 5 家真实上市公司 `company_ids`） |
| `GET /api/v1/companies` | **[V2.0新增]** 上市公司池查询 | 公开（自选池基础档案）/ 登录后按授权 | `?industry_code=&watchlist_only=false&period=` | `{items: [{company_id, company_code, short_name, company_name, stock_code, exchange, industry_code, industry_name, market_segment, base_currency, is_demo, is_watchlist, data_provider, company_profile, status, latest_period, latest_report_type, latest_report_date, latest_fy_period, available_periods, source_name, summary_metrics}], total}` |
| `POST /api/v1/companies` | **[V2.0新增]** 新增上市公司档案 | admin/cfo/analyst | `{company_code, company_name, stock_code?, exchange? ("SH"\|"SZ"\|"BJ"\|"HK"\|"US"，自动归一化 "SSE"→"SH"、"SZSE"→"SZ"、"BSE"→"BJ"), industry_code, industry_name?, market_segment?, base_currency?, is_watchlist?, data_provider?, company_profile?}` | 新建上市公司对象（含 `short_name`，`company_code` 冲突返回 409） |
| `PUT /api/v1/companies/{company_id}` | **[V2.0新增]** 更新上市公司档案与自选状态 | admin/cfo/analyst | `{company_name?, stock_code?, exchange?, industry_code?, industry_name?, market_segment?, is_watchlist?, company_profile?, status?}` | 更新后上市公司对象（含 `short_name`，不存在返回 404） |
| `GET /api/v1/users` | 用户列表 | admin/cfo/auditor | `?dept_id=&keyword=&page=&page_size=` | 分页 `{user_id, username, real_name, email, role_code, role_name, dept_id, dept_name, job_title, status, last_login_at}` |
| `POST /api/v1/users` | 新增用户 | admin | `{username, real_name, email?, role_code, dept_id, job_title?, password?}` | 新建用户对象 |
| `POST /api/v1/users/import` | 批量导入用户 | admin | `{rows: [{username, real_name, dept_code, role_code, job_title}]}` | `{created_count, skipped: [{username, reason}]}` |
| `PUT /api/v1/users/{id}/status` | 启用/停用用户 | admin | `{status: 1 \| 0}` | `{user_id, status}` |
| `PUT /api/v1/users/{id}/role` | 修改角色与授权公司范围 | admin | `{role_code, company_ids?: number[]}` | `{user_id, role_code, company_ids}` |
| `GET /api/v1/departments` | 部门树/列表 | 已登录 | 无 | `[{dept_id, dept_code, dept_name, parent_id, level, status}]` |
| `POST /api/v1/departments` | 新增部门 | admin | `{dept_code, dept_name, parent_id?, level?}` | 部门对象 |
| `PUT /api/v1/departments/{id}/status` | 停用部门（有在职用户拦截400） | admin | `{status}` | 部门对象 |
| `GET /api/v1/roles` | 角色与权限矩阵 | admin/cfo/auditor | 无 | `[{role_id, role_code, role_name, description, permissions}]` |
| `PUT /api/v1/roles/{role_code}` | 更新角色权限矩阵 | admin | `{permissions: object}` | 角色对象（记录前后值审计） |
| `GET /api/v1/data-permissions` | 脱敏与数据源权限 | admin/auditor | `?role_code=` | `[{perm_id, role_code, company_id, source_id, dept_id, field_name, mask_rule, access_scope, status}]` |
| `POST /api/v1/data-permissions` | 新增/更新脱敏策略 | admin | `{role_code, company_id, source_id?, dept_id?, field_name, mask_rule, access_scope}` | 策略对象 + `{preview_raw, preview_masked}` |
| `GET /api/v1/audit-logs` | 查询操作审计日志 | auditor/admin/cfo | `?operator=&module_code=&start_at=&end_at=&page=&page_size=` | 分页审计日志 |
| `GET /api/v1/audit-logs/export` | 导出审计证据(CSV/TXT) | auditor/admin | 同上筛选参数 | 文件流或 `{filename, content}` |

### M2 公开财报数据采集、同步与质量（P-04, P-05）

| 方法与路径 | 说明 | 权限 | 请求/查询 | 响应 `data` |
|---|---|---|---|---|
| `GET /api/v1/data-sources` | 数据源列表 | admin/analyst/auditor | `?company_id=&source_type=` | 列表（`source_type` 为 `public_api`/`file`，敏感密钥脱敏为 `***`） |
| `POST /api/v1/data-sources` | 新增/保存数据源 | admin | `{source_code, source_name, source_type, company_id, endpoint, token?, extract_freq?, retry_times?, retry_interval_sec?, field_map?, clean_strategy?}` | 数据源对象 |
| `POST /api/v1/data-sources/{id}/test` | 测试连接 | admin | 无 | `{connected: bool, latency_ms, message}` |
| `POST /api/v1/data-sources/{id}/extract` | 立即抽取（幂等批次） | admin/analyst | `{idempotency_key?}` | `{batch_id, batch_no, total_rows, success_rows, error_rows, missing_rate, quality_score, is_blocked}` |
| `POST /api/v1/data-sources/sync-public` | **[V2.0新增]** 一键同步公开财报（东方财富F10） | admin/analyst | `{company_id?: int, company_ids?: number[], stock_code?: str, periods?: string[], use_local_snapshot?: bool}`（传入非空 `company_ids` 时仅鉴权并同步指定公司；均未传时同步全部授权自选公司） | `{batch_id, batch_no, total_statements, synced_statements, error_statements, quality_score, companies: [{company_id, company_code, short_name, stock_code, periods_synced}]}` |
| `PUT /api/v1/data-sources/{id}/schedule` | 保存调度计划 | admin | `{extract_freq, retry_times, retry_interval_sec}` | 数据源对象 + `{next_run_at}` |
| `GET /api/v1/etl-batches` | 批次与质量列表 | analyst/admin/auditor/cfo | `?source_id=&company_id=&page=&page_size=` | 分页批次列表 `{items: [{batch_id, batch_no, source_id, company_id, source_name, trigger_type, total_rows, success_rows, error_rows, missing_rate, quality_score, is_blocked, status, started_at, finished_at, ...}], total, page, page_size}` |
| `POST /api/v1/etl-batches/{id}/validate` | 重新校验批次质量 | analyst/admin | 无 | `{batch_id, quality_score, missing_rate, is_blocked, issues}` |
| `GET /api/v1/quality-issues` | 质量问题明细 | analyst/admin/auditor | `?batch_id=&handle_status=` | 问题列表（含 `raw_payload`） |
| `POST /api/v1/quality-issues/{id}/resolve` | 修正/忽略问题 | analyst/admin | `{handle_status, note?}` | 更新后的问题 + 自动重算批次评分 |
| `GET /api/v1/archives` | 原始归档清单与血缘 | auditor/admin/analyst | `?batch_no=` | 归档文件 + 批次上下游血缘（只读） |

### M3 AI 智能体管理与编排（P-06, P-07）

| 方法与路径 | 说明 | 权限 | 请求/查询 | 响应 `data` |
|---|---|---|---|---|
| `GET /api/v1/agents` | 智能体目录 | admin/analyst/cfo/auditor | `?agent_type=` | 智能体列表 |
| `POST /api/v1/agents` | 注册/保存智能体 | admin | `{agent_code, agent_name, agent_type, llm_id, tools, prompt_tpl, kb_id?, timeout_ms?}` | 智能体对象 |
| `PUT /api/v1/agents/{id}/status` | 启用/停用（同类型至少保留1个启用） | admin | `{status}` | 智能体对象 |
| `PUT /api/v1/agents/{id}/prompt` | 更新提示词（留痕前后版本） | admin | `{prompt_tpl, prompt_version}` | 智能体对象 |
| `GET /api/v1/knowledge-bases` | 知识库列表 | admin/analyst | 无 | 知识库列表 |
| `POST /api/v1/knowledge-bases` | 新增/上传知识文档 | admin | `{kb_code, kb_name, doc_title, doc_file_name?, doc_content, top_k}` | 知识库对象 |
| `POST /api/v1/knowledge-bases/{id}/reindex` | 重建索引并生效 | admin | 无 | `{kb_id, index_status: 1, indexed_at}` |
| `GET /api/v1/llm-configs` | 模型配置列表（密钥脱敏） | admin/analyst | 无 | 模型配置列表（`api_key_masked`） |
| `POST /api/v1/llm-configs` | 新增/更新模型配置 | admin | `{provider_code, provider_name, model_name, api_endpoint?, api_key?, is_primary, fallback_llm_id?, timeout_ms}` | 模型配置（禁止自引用/环路） |
| `POST /api/v1/llm-configs/test-fallback` | 测试主备切换与降级 | admin/analyst | `{simulate_primary_fail?: bool, simulate_all_fail?: bool}` | `{steps: [...], final_mode: "backup"\|"rule_engine", alert_text}` |
| `GET /api/v1/workflows` | 工作流列表 | analyst/admin/cfo | 无 | 工作流列表 |
| `POST /api/v1/workflows` | 校验无环并保存工作流 | analyst/admin | `{workflow_code, workflow_name, trigger_mode, dag_nodes, dag_edges, revision?}` | 工作流对象（存在环路/缺失依赖返回400） |
| `POST /api/v1/workflows/{id}/runs` | 试运行/执行工作流（支持单/多公司） | analyst/admin | `{is_dry_run: bool, company_id?: int, company_ids?: number[], period?: str}` | `{run_id, run_no, status, exec_mode, tasks: [...]}` |
| `GET /api/v1/agent-tasks` | 任务执行日志与回放 | analyst/admin/auditor | `?status=&workflow_id=&page=&page_size=` | 分页任务明细（含 `trace_log`、`actual_model`、`exec_mode`） |

### M4 财务报表智能解析、公开溯源与 CR-01 版本口径（P-08）

| 方法与路径 | 说明 | 权限 | 请求/查询 | 响应 `data` |
|---|---|---|---|---|
| `GET /api/v1/statement-templates` | 报表模板列表 | analyst/admin/cfo | 无 | 模板列表（含 `TPL-CAS-V2`） |
| `GET /api/v1/account-mappings` | 科目映射表 | analyst/admin | `?template_id=` | 映射列表（覆盖 38 个公开标准科目） |
| `POST /api/v1/account-mappings` | 新增科目映射（防冲突） | analyst/admin | `{template_id, source_account_name, std_code}` | 映射对象（标准科目冲突返回409） |
| `GET /api/v1/statement-versions` | **[V2.0升级]** 报表版本列表 | analyst/cfo/auditor/ir | `?company_id=&period=&stmt_type=&report_type=` | 版本头列表（含 `version, is_active, is_reviewed, is_reconciled, revision` 及 V2.0 溯源字段：`report_type, report_date, disclosure_date, accounting_standard, source_name, source_url`） |
| `GET /api/v1/statement-versions/{header_id}` | **[V2.0升级]** 查看版本明细行与溯源 | 同上 | 无 | `{header: {..., report_type, report_date, disclosure_date, accounting_standard, source_name, source_url}, lines: [...]}` |
| `POST /api/v1/statement-versions/precheck` | 上传重复预检查 | analyst | `{company_id, stmt_type, period}` | `{exists: bool, existing_versions: [...]}` |
| `POST /api/v1/statement-versions/upload` | 上传并结构化解析（CR-01） | analyst | `multipart/form-data`: `file`, `company_id`, `stmt_type`, `period`, `report_type?`, `template_id`, `confirm_new_version` | `{header, lines, low_confidence_count}`（若已存在且 `confirm_new_version=false` 返回409） |
| `PUT /api/v1/statement-versions/{header_id}/lines/{stmt_id}` | 人工修正明细（历史生效只读拒绝） | analyst | `{amount, revision}` | 更新后行 + 重置 `is_reviewed=0, is_reconciled=0`（历史/生效不可改返回400） |
| `POST /api/v1/statement-versions/{header_id}/reviews` | 人工复核说明 | analyst/cfo | `{review_note, approved: bool, revision}` | 更新后版本头 |
| `POST /api/v1/statement-versions/{header_id}/reconcile` | 执行三大报表勾稽校验 | analyst | `{revision}` | `{recon_run_id, passed: bool, items: [...]}` |
| `POST /api/v1/statement-versions/{header_id}/activate` | 切换为唯一生效版本 | analyst/cfo | `{revision, adjust_reason?}` | `{activated_header, previous_active_version}`（未复核/未勾稽返回400，revision冲突返回409） |
| `GET /api/v1/statement-versions/diff` | 同期间两版本差异对比 | analyst/cfo/auditor | `?left_header_id=&right_header_id=` | `{left, right, diffs: [{account_code, account_name, left_amount, right_amount, diff}]}` |
| `GET /api/v1/statement-versions/multi-period` | 多法定报告期报表对比（含波动提示） | analyst/cfo/ir | `?company_id=&stmt_type=&periods=2022-12,2023-12,2024-12,2025-12` | `{periods, rows: [{account_code, account_name, values, yoy_pct, mom_pct, alert_flag}]}` |

### M5 财务指标库与法定报告期分析（P-09）

| 方法与路径 | 说明 | 权限 | 请求/查询 | 响应 `data` |
|---|---|---|---|---|
| `GET /api/v1/indicator-definitions` | 指标库列表（14 项标准指标） | 已登录 | `?category=` | 指标定义列表（含 `ROE`, `NET_MARGIN`, `GROSS_MARGIN`, `DEBT_ASSET_RATIO`, `CURRENT_RATIO`, `QUICK_RATIO`, `REV_GROWTH`, `RND_RATIO`, `OCF_TO_PROFIT`, `ASSET_TURNOVER` 等） |
| `POST /api/v1/indicator-definitions` | 新增/更新公式（AST 白名单校验） | analyst/admin | `{ind_code, ind_name, ind_category, formula_expr, formula_desc, unit, is_external_visible}` | 指标定义（非法公式返回400） |
| `GET /api/v1/indicators` | **[V2.0升级]** 指标计算结果与法定报告期同比 | 已登录（IR 仅对外可见） | `?company_id=&period=&category=` | `{period, blocked_reason?, items: [{ind_code, ind_name, ind_category, value, unit, formula, calc_detail, compare_yoy, compare_mom, benchmark, ind_def_id, source_snapshot}]}` |
| `POST /api/v1/indicator-runs` | **[V2.0升级]** 触发基于生效法定报告期重算 | analyst/cfo | `{company_id, period}` | `{calc_run_id, count, items}`（若数据质量阻断或报表未生效/未勾稽返回400） |

### M6 多公司风险预警与评分（P-10）

| 方法与路径 | 说明 | 权限 | 请求/查询 | 响应 `data` |
|---|---|---|---|---|
| `GET /api/v1/alert-rules` | 预警规则列表 | cfo/analyst/auditor/admin | 无 | 规则列表 |
| `POST /api/v1/alert-rules` | 新增规则（校验冲突） | cfo/admin | `{rule_code, rule_name, rule_category, ind_code, condition_expr, alert_level, owner_id, rule_source}` | 规则对象 |
| `POST /api/v1/alerts/evaluate` | **[V2.0升级]** 运行单公司或全公司预警检测 | cfo/analyst | `{company_id?: int, period}`（不传 `company_id` 时扫描全部授权自选公司） | 单公司返回 `{triggered_count, alerts}`；全池扫描返回 `{triggered_count, alerts, evaluated_companies}`（同规则+公司+期间去重） |
| `GET /api/v1/alerts` | **[V2.0升级]** 单公司/全公司预警列表与处置时间线 | cfo/analyst/auditor | `?company_id=&status=&alert_level=&period=&page=&page_size=` | 分页 `{items: [{..., company_code, company_name, short_name, stock_code, timeline}], total, page, page_size}`（不传 `company_id` 返回全部授权公司预警总览） |
| `POST /api/v1/alerts/{id}/assign` | 指派责任人 | cfo | `{owner_id, note?}` | 更新后预警 + 时间线事件 |
| `POST /api/v1/alerts/{id}/close` | 关闭预警（原因必填） | cfo/analyst | `{handle_note}` | 更新后预警（`handle_note` 为空返回400） |
| `GET /api/v1/risk-scores` | **[V2.0升级]** 单公司风险综合评分 | cfo/analyst/auditor | `?company_id=&period=`（均为必填） | `{total_score, risk_level, dimension_detail, formula_trace}` |

### M7 单/多公司智能财务问答（P-11, P-07）

| 方法与路径 | 说明 | 权限 | 请求/查询 | 响应 `data` |
|---|---|---|---|---|
| `GET /api/v1/qa-sessions` | 我的历史会话列表 | analyst/cfo/ir/admin/auditor | 无 | 会话列表（含 `scope_type`, `company_ids_json`, `company_ids`） |
| `POST /api/v1/qa-sessions` | **[V2.0升级]** 新建单/多公司问答会话 | 同上 | `{company_id?, scope_type?: "single"\|"multi", company_ids?: number[], period, title?}` | 会话对象（含 `scope_type`, `company_ids_json`, `company_ids`；`scope_type='multi'` 时逐一校验 `company_ids` 均在用户授权范围内，越权返回 403） |
| `GET /api/v1/qa-sessions/{id}/messages` | 会话消息列表 | 会话本人/auditor | 无 | 消息列表（含 `citations`, `chart_data`, `calc_process`） |
| `POST /api/v1/qa-sessions/{id}/messages` | **[V2.0升级]** 发送单/多公司财务提问/追问 | 会话本人 | `{question_text, idempotency_key?, simulate_offline?: bool}` | `{msg_id, answer_text, chart_data, citations, calc_process, exec_mode, actual_model, disclaimer: "AI辅助解读，不构成投资建议"}`（多公司会话自动返回横向对比图数据与逐公司财报溯源引用；检测越权SQL/写操作返回403） |
| `POST /api/v1/qa-messages/{msg_id}/feedback` | 提交问答反馈 | 会话本人 | `{feedback_score, feedback_note?}` | 更新后消息（含关联 `agent_version`） |

### M8 跨公司横向对比、同业对标与披露检查（P-12）

| 方法与路径 | 说明 | 权限 | 请求/查询 | 响应 `data` |
|---|---|---|---|---|
| `GET /api/v1/comparisons` | **[V2.0新增]** 跨公司横向对比矩阵 | 公开（自选池）/ 已登录按授权 | `?company_ids=1,2,3,4,5&periods=2023-12,2024-12,2025-12&ind_codes=GROSS_MARGIN,NET_MARGIN,ROE,DEBT_ASSET_RATIO,RND_RATIO&stmt_type=2` | `{companies: [{company_id, company_code, short_name, company_name, stock_code, industry_code, industry_name}], periods, latest_period, indicator_defs, indicator_matrix: [{ind_code, ind_name, ind_category, unit, pool_avg, values, by_company}], trend_series, statement_comparison: {stmt_type, stmt_name, period, unit, rows}}` |
| `GET /api/v1/peers` | 对标企业库 | ir/cfo/analyst/auditor | `?industry_code=&audit_status=` | 对标企业列表（真实同业上市公司样本） |
| `POST /api/v1/peers` | 新增对标企业（默认待审核） | ir/analyst | `{company_code, company_name, industry_code, fin_summary?, valuation_pe?, valuation_pb?, source}` | 企业对象（`audit_status=0`） |
| `POST /api/v1/peers/{id}/approve` | 审核对标企业 | cfo | `{approved: bool}` | 更新后企业（仅 `audit_status=1` 参与对标） |
| `GET /api/v1/benchmarks` | 同业指标对标与估值摘要 | ir/cfo/analyst | `?company_id=&period=&industry_code=` | `{company_metrics, peer_avg, peers_used, valuation_summary, valuation_timeliness}` |
| `GET /api/v1/disclosure-checks` | 监管披露完整性检查 | ir/cfo/auditor | `?company_id=&period=` | `{items: [...], gap_count}` |
| `POST /api/v1/disclosure-checks/run` | 触发重新核查披露缺口 | ir/cfo | `{company_id, period}` | 更新后检查清单 |

### M9 单/多公司智能报告生成与审核流（P-13）

| 方法与路径 | 说明 | 权限 | 请求/查询 | 响应 `data` |
|---|---|---|---|---|
| `GET /api/v1/report-templates` | 报告模板列表 | 已登录 | 无 | 模板列表（预置 6 套：`RTPL-MONTH-01`/`RTPL-IR-01`/`RTPL-BENCH-01`/`RTPL-MULTI-01`/`RTPL-SPECIAL-01`/`RTPL-OVERVIEW-01`；IR 仅返回对外或 `ir`/`benchmark`/`overview` 模板） |
| `POST /api/v1/report-templates` | 新增模板（重名拒绝409） | admin/cfo/ir | `{template_code, template_name, template_type ("monthly"\|"special"\|"ir"\|"benchmark"\|"overview"), sections_config, is_external_caliber}` | 模板对象（IR 仅可维护 `ir`/`benchmark`/`overview` 模板） |
| `GET /api/v1/reports` | 报告列表 | analyst/cfo/ir/auditor/admin | `?report_type=&status=` | 报告列表（含 `scope_type`, `company_ids_json`, `company_ids` 与 `review_chain` 审核链记录） |
| `POST /api/v1/reports/generate` | **[V2.0升级]** 生成单/多公司分析报告草稿 | analyst/ir/cfo | `{company_id?, scope_type?: "single"\|"multi", company_ids?: number[], report_type ("monthly"\|"special"\|"ir"\|"benchmark"\|"overview"), period, template_id, title?, scope_desc?}` | 新报告草稿（含 `scope_type`, `company_ids_json`, `company_ids`, `citations`, `review_chain`；`overview` 兼容 `overview`/`benchmark` 模板，`special` 兼容 `special`/`monthly`/`benchmark` 模板；IR 允许 `ir`/`benchmark`/`overview` 并自动脱敏且标注 `labels: ["非最终稿", "非实时", "已脱敏"]`） |
| `POST /api/v1/reports/{id}/submit` | 提交审核（草稿/退回 -> 待审核） | analyst/ir | `{revision}` | 更新后报告 |
| `POST /api/v1/reports/{id}/approve` | 审核通过（待审核 -> 已审核） | cfo | `{review_note?, revision}` | 更新后报告 |
| `POST /api/v1/reports/{id}/reject` | 退回修改（意见必填） | cfo | `{review_note, revision}` | 更新后报告 |
| `POST /api/v1/reports/{id}/publish` | 正式发布（已审核 -> 已发布只读） | cfo | `{revision}` | 更新后报告 + 写审计日志 |
| `GET /api/v1/reports/{id}/export` | 导出报告文本/Markdown | 已登录（有范围权限） | 无 | `{filename, content}` |

### M10 多公司总览大盘、驾驶舱、公告、参数与字典（P-01, P-14, P-15, P-16, P-18）

| 方法与路径 | 说明 | 权限 | 请求/查询 | 响应 `data` |
|---|---|---|---|---|
| `GET /api/v1/overview` | **[V2.0新增]** 多上市公司财务总览大盘 | 公开（自选池）/ 已登录按授权 | `?period=&report_type=FY&company_ids=` | `{period, report_type, available_periods, all_available_periods, kpi_summary: {company_count, reconciled_statement_count, total_rev, total_net_profit, total_parent_net_profit, total_ocf, total_assets, avg_gross_margin, avg_net_margin, avg_roe, avg_debt_asset_ratio, avg_debt_ratio, avg_rev_growth, active_alert_count, high_risk_alert_count, rev_leader, profit_leader, roe_leader, gm_leader, ocf_leader}, companies: [{company_id, company_code, short_name, company_name, stock_code, exchange, industry_code, industry_name, market_segment, is_watchlist, data_provider, period, report_type, report_date, disclosure_date, source_name, source_url, statement_totals: {REV, NET_PROFIT, PARENT_NET_PROFIT, ASSET_TOTAL, LIAB_TOTAL, EQUITY_TOTAL, OCF}, metrics, yoy, risk_score: {total_score, risk_level} \| null, risk_level, risk_score_value, alert_count, active_alert_count}], rankings: {by_rev, by_profit, by_roe, by_gross_margin, by_ocf} (含 industry_name), trends: {report_type, periods, series}, active_alerts, announcements, unread_count}` |
| `GET /api/v1/dashboard` | **[V2.0升级]** 单公司财务驾驶舱与快捷切换 | 公开（自选真实公司）/ 登录后按授权 | `?company_id=&period=` | `{has_data, company, period, available_periods, companies, report_type, report_date, disclosure_date, source_name, source_url, statement_totals: {REV, PARENT_NET_PROFIT, NET_PROFIT, ASSET_TOTAL, LIAB_TOTAL, EQUITY_TOTAL, OCF}, metrics, trends, unread_count, announcements, active_alerts}`（已移除 V1.0 `is_demo=1` 限制） |
| `GET /api/v1/announcements` | 公告与用户消息列表 | 公开有效公告 / 登录后含个人消息 | 无 | 列表（含当前用户的 `is_read` 状态） |
| `POST /api/v1/announcements` | 发布公告 | admin/cfo | `{notice_type, title, content, target_scope, valid_from?, valid_to?}` | 公告对象 |
| `POST /api/v1/notifications/read-all` | 全部标记为已读 | 已登录 | 无 | `{marked_count}` |
| `GET /api/v1/parameters` | 系统参数列表 | admin/cfo/auditor | 无 | 参数列表 |
| `PUT /api/v1/parameters/{param_code}` | 修改参数（带区间校验与原因留痕） | admin/cfo | `{param_value, change_reason}` | 更新后参数（写 `sys_audit_log` 前后值） |
| `GET /api/v1/dictionaries` | 数据字典列表 | 已登录 | `?dict_type=&only_active=` | 字典项列表（含 5 行业与法定报告期类型） |
| `POST /api/v1/dictionaries` | 新增/编辑字典项 | admin | `{dict_type, item_code, item_name, sort_order, status, remark?}` | 字典项（同类型编码/名称冲突返回409） |
| `PUT /api/v1/dictionaries/{id}/status` | 启用/停用字典项 | admin | `{status}` | 更新后字典项（被引用停用返回400） |
