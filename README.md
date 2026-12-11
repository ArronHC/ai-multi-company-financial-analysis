# 智析 · 基于 AI 智能体的多上市公司财务报表总览与分析系统（V2.0）

<p align="center">
  <strong>面向多家真实 A 股上市公司公开披露财务报表的总览对比、三大报表勾稽解析、风险预警与 AI 智能体分析工作台</strong>
</p>

<p align="center">
  <img src="https://img.shields.io/badge/Vue-3.5%20%2B%20TypeScript-42b883?logo=vue.js" alt="Vue 3 + TypeScript" />
  <img src="https://img.shields.io/badge/FastAPI-Python%203.12-009688?logo=fastapi" alt="FastAPI + Python 3.12" />
  <img src="https://img.shields.io/badge/Database-SQLite%20%2F%20PostgreSQL%2014-336791?logo=postgresql" alt="Database" />
  <img src="https://img.shields.io/badge/Charts-ECharts%205-aa344d" alt="ECharts 5" />
  <img src="https://img.shields.io/badge/Data-5%20Real%20A--Share%20Companies%20%C3%97%2090%20Statements-1d4ed8" alt="Real Public Financials" />
</p>

---

## 一、项目简介

本系统聚焦**多家真实上市公司公开财务报表的总览与横向对比分析**，打破传统单一公司静态报表看板的局限，打通 **「公开财报实时同步 → 三大合并报表解析与 CR-01 版本勾稽 → 多公司横向指标与历年趋势对比 → 跨公司风险预警扫描 → 多公司 AI 智能财务问答 → 合规分析报告生成」** 全链路闭环。

所有财务数据均直接采集自**沪深交易所公开披露合并财务报表**（东方财富证券 F10 公开财报接口，遵循中国企业会计准则 CAS），在 `data/raw/` 保留原始披露快照，入库前强制执行资产负债恒等式与利润/现金流勾稽核验，**零虚构公司、零模拟编造数据**。

---

## 二、内置真实上市公司与公开财报基准

当前默认纳管 **5 家跨行业 A 股代表性龙头上市公司**，覆盖 **6 个真实法定报告期**（`2022`、`2023`、`2024`、`2025` 年报 + `2025`、`2026` 三季报）的完整**资产负债表、利润表、现金流量表**，合计 **90 份已复核、已勾稽生效合并报表**：

| 公司 | 股票代码 | 板块 / 行业 | 2025 年报营业收入 | 2025 年报归母净利润 | 2025 年报经营现金流 | 毛利率 | ROE | 资产负债率 |
|---|---|---|---:|---:|---:|---:|---:|---:|
| **宁德时代** | `300750.SZ` | 创业板 · 电力设备/动力电池 | 4,237.02 亿元 | 722.01 亿元 | 1,332.20 亿元 | 26.27% | 21.42% | 61.94% |
| **比亚迪** | `002594.SZ` | 深市主板 · 汽车/新能源整车 | 8,039.65 亿元 | 326.19 亿元 | 591.36 亿元 | 17.74% | 13.24% | 70.74% |
| **贵州茅台** | `600519.SH` | 沪市主板 · 食品饮料/白酒 | 1,688.38 亿元 | 823.20 亿元 | 615.22 亿元 | 91.18% | 33.65% | 16.42% |
| **美的集团** | `000333.SZ` | 深市主板 · 家用电器/智能制造 | 4,564.52 亿元 | 439.45 亿元 | 533.46 亿元 | 26.39% | 19.69% | 61.16% |
| **隆基绿能** | `601012.SH` | 沪市主板 · 光伏设备/新能源 | 703.47 亿元 | -64.20 亿元 | 43.59 亿元 | 0.81% | -11.83% | 64.43% |

> 数据核验明细与抽样比对见 [`data/validation_report.md`](data/validation_report.md)，支持在系统「公开数据源与归档」中继续新增任意 A 股真实上市公司并一键同步公开财报。

---

## 三、系统界面预览

### 1. P-01 多公司真实财报总览门户
同屏汇总纳管公司总营收、归母净利润、总资产、经营现金流、平均毛利率/ROE/资产负债率及跨公司风险预警，支持卡片矩阵与排行明细切换及一键下钻。

![多公司真实财报总览门户](docs/screenshots/p01_portal_overview.png)

### 2. P-14 多公司财务总览驾驶舱
支持「多公司总览模式」与「单公司聚焦模式」一键切换，内置多公司 2022–2025 历年核心指标趋势叠加、盈利质量 vs 财务杠杆气泡分布、多维排行榜与跨公司实时预警。

![多公司财务总览驾驶舱](docs/screenshots/p14_dashboard.png)

### 3. P-09 多公司指标横向对比与指标库
自由勾选多家上市公司与多个报告期，生成偿债/盈利/营运/成长/现金流全维度对比矩阵、分组柱状图与多期趋势折线图。

![多公司指标横向对比](docs/screenshots/p09_indicator_comparison.png)

### 4. P-11 多公司 AI 智能财务问答
支持「多公司总览对比（Multi）」与「单公司深度问答（Single）」双模式，受控检索真实财报数据并附带计算轨迹、对比图表与每份报表引用溯源，支持大模型不可用时自动降级本地规则引擎。

![多公司智能财务问答](docs/screenshots/p11_multi_company_qa.png)

---

## 四、核心功能与架构设计

### 核心能力（覆盖 M1 ~ M10 十大模块、P-01 ~ P-18 页面、103 个 `/api/v1` 接口）
- **多公司总览与单公司下钻（P-01 / P-14）**：全局侧边栏与顶部提供「全部公司总览 / 单公司聚焦」与「年报 / 三季报」报告期切换器。
- **公开财报采集与质量血缘（P-04 / P-05）**：内置东方财富 F10 公开财报采集器（`POST /api/v1/data-sources/sync-public`）与手工真实财报上传源，完整记录批次血缘与缺失率阻断规则。
- **真实三大报表解析与 CR-01 版本口径（P-08）**：展示交易所公开披露日期、会计准则与原始来源链接；遵循 CR-01 多版本口径状态机（重复上传生成候选版本，人工复核 + 三大报表勾稽通过后方可切换为唯一生效版本，历史生效只读留痕）。
- **多公司指标对比与深度对标（P-09 / P-12）**：基于统一 38 项标准会计科目与 14 项财务指标公式引擎（含 ROE、毛利率、研发费用率、净现比等），提供多公司矩阵对比、雷达图与三大报表科目横向对标。
- **跨公司风险预警与评分（P-10）**：全池批量扫描真实财务风险（如资产负债率超警戒线、净利润转亏、毛利率/营收同比大幅下滑），支持指派、处置闭环与五维风险评分拆解。
- **多公司 AI 问答、工作流编排与智能报告（P-06 / P-07 / P-11 / P-13）**：支持多智能体 DAG 编排、主备模型切换与规则引擎降级、跨公司自然语言问答、以及「多公司财务总览对比报告」生成/审批/发布/导出。
- **五角色 RBAC 权限与审计合规（P-02 / P-03 / P-15 ~ P-18）**：内置 `analyst` / `cfo` / `ir` / `auditor` / `admin` 五类角色隔离、字段脱敏策略与全链路操作审计日志。

### 系统技术架构

```mermaid
flowchart LR
    U["浏览器 (Vue 3 + TS + Element Plus + ECharts 5)"] -->|"/api/v1 (Vite Proxy)"| API["FastAPI REST API (103 Endpoints)"]
    API --> AUTH["RBAC 五角色鉴权 + 审计 + 脱敏"]
    API --> SVC["多公司总览 / 对比 / CR-01 解析 / 指标引擎 / 预警 / 报告"]
    API --> AI["AI 智能体编排 + 多公司问答 (LLM 主备 / 规则引擎降级)"]
    SVC --> DB[("SQLite 3 / PostgreSQL 14\n(40 张业务表)")]
    AI --> DB
    PUB["东方财富 F10 公开财报源\n(沪深交易所法定披露)"] -->|"fetch_real_financials.py\n& sync-public"| SVC
```

---

## 五、快速启动

### 方式一：Windows 一键启动（推荐）
直接双击项目根目录的 **[`一键启动系统.bat`](一键启动系统.bat)**（或右键使用 PowerShell 运行 [`start_system.ps1`](start_system.ps1)）：
- 自动探测 Python 3.12 环境与前端依赖，自动检查并启动后端（`8000`）与前端（`5173`）；
- 待前后端健康检查通过后自动打开浏览器访问 `http://127.0.0.1:5173`；
- 停止全部服务：双击 **[`一键停止系统.bat`](一键停止系统.bat)** 或运行 `.\start_system.ps1 -Stop`。

### 方式二：手动分别启动

#### 1. 启动后端（Python 3.12+）
```bash
cd backend
pip install -r requirements.txt
python -m uvicorn app.main:app --host 127.0.0.1 --port 8000
```
- 后端地址：`http://127.0.0.1:8000`
- 在线接口文档（Swagger UI）：`http://127.0.0.1:8000/docs`
- 默认自动复制 `data/ai_fas_real.db` 到 `backend/.runtime/ai_fas.local.db` 运行；也可通过环境变量 `DATABASE_URL` 切换至 PostgreSQL 14。

#### 2. 启动前端（Node.js 18+）
```bash
cd frontend
npm install
npm run dev
```
- 前端地址：`http://127.0.0.1:5173`

### 3. 内置角色账号（统一密码：`Demo2026`，登录页支持一键填入，验证码默认 `1024`）

| 角色 | 账号 | 邮箱 | 核心权限范围 |
|---|---|---|---|
| 财务分析师 | `analyst01` | `analyst01@fin-overview.local` | 公开财报同步、报表解析勾稽、指标计算、风险跟进、多公司问答与报告草稿 |
| 财务总监 (CFO) | `cfo01` | `cfo01@fin-overview.local` | 总览驾驶舱、风险规则配置与指派、报告审核与正式发布、公司池管理 |
| 董秘 / IR | `ir01` | `ir01@fin-overview.local` | 多公司横向对标、披露完整性核查、对外脱敏口径材料生成 |
| 内部审计员 | `audit01` | `audit01@fin-overview.local` | 数据血缘与质量核查、操作审计日志与证据导出、智能体调用回放（只读） |
| 系统管理员 | `admin01` | `admin01@fin-overview.local` | 用户与角色权限、数据脱敏策略、公开数据源、模型与智能体配置、字典参数 |

---

## 六、目录结构

```text
.
├── README.md                          # 项目说明文档
├── 一键启动系统.bat / 一键停止系统.bat   # Windows 双击一键启停入口
├── start_system.ps1                   # 跨版本 PowerShell 自动检测与健康启动脚本
├── backend/                           # Python 3.12 + FastAPI + SQLAlchemy 2.0 后端工程
│   ├── app/                           # api / core / models / schemas / services / adapters
│   ├── tests/                         # 29 项全量自动化单元测试（零种子污染）
│   └── requirements.txt
├── frontend/                          # Vue 3 + TypeScript + Element Plus + ECharts 5 前端工程
│   ├── src/
│   │   ├── stores/                    # auth.ts / company.ts（全局多公司状态库）
│   │   ├── layouts/AppShell.vue       # 多公司全局切换壳层
│   │   ├── views/                     # P01 ~ P18 全部 18 个业务视图
│   │   └── utils/format.ts            # 亿元/万元换算、报告期格式化与安全解包工具
│   └── package.json
├── data/                              # 真实公开财报采集、校验与入库工具链
│   ├── fetch_real_financials.py       # 东方财富 F10 公开财报实时采集与勾稽脚本
│   ├── build_real_db.py               # V2.0 40表同构建库脚本（直读 ai_fas_sqlite.sql）
│   ├── export_mysql_full.py           # V2.0 全量业务数据 MySQL 导出脚本
│   ├── raw/                           # 5 家公司 × 4 类接口共 20 份公开原始 JSON 快照
│   ├── verified_financials.json       # 标准化并通过勾稽核验的 90 份真实财报数据
│   ├── validation_report.md           # 会计恒等式与公开指标一致性核验报告
│   └── ai_fas_real.db                 # 开箱即用的 V2.0 真实多公司 SQLite 种子库
├── scripts/
│   └── build_submission_package.ps1   # 按交付规范一键组装并审计提交压缩包
└── docs/                              # 完整 V2.0 软件工程交付文档
    ├── srs/                           # 需求定义书 V2.0（.md + .docx）与交互原型导览
    ├── hld/                           # 概要设计说明书 V2.0（.md + .docx，内嵌23张配图含diagrams/22张与概念ER）与接口契约
    ├── db_design/                     # 40 表三引擎 DDL（含 ai_fas_mysql_full.sql）、ER 图、41 页字典与实库
    ├── rtm/                           # CR-02 变更说明与 RTM V2.0 需求跟踪矩阵
    ├── testing/                       # V2.0 集成测试成绩书（含 18 页UI与运行实测截图）
    ├── release/                       # 开发配置手册、答辩 PPT、视频分镜脚本与分工评价表
    ├── pm/                            # 三次不同日期评审会议记录
    ├── tech_survey/                   # 技术调查与开发心得（加分项）
    ├── screenshots/                   # 系统 18 页真实运行界面截图
    └── 项目进度与交付清单整理.md
```

---

## 七、数据重建与自动化测试

```bash
# 重新拉取东方财富最新公开财报并核验（需联网）
python data/fetch_real_financials.py

# 重新构建 V2.0 真实数据库并校验完整性/外键零异常
python data/build_real_db.py

# 运行后端全量自动化测试（29/29 通过）
cd backend
python -m unittest discover -s tests -v

# 运行前端 TypeScript 类型检查与生产构建
cd frontend
npm run build
```

---

## 八、免责声明

本系统所展示的上市公司财务数据均来源于公开披露的法定年度报告与季度报告，供财务分析教学、软件工程实训与技术演示使用；所有 AI 智能体分析结论与风险提示仅作辅助解读，**不构成任何证券投资建议**。
