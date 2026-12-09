# 上市公司财务分析与总览系统后端（V2.0）

Python 3.12、FastAPI、SQLAlchemy 2.0、Pydantic 2。业务入口统一使用 `/api/v1`，接口文档位于 `/docs`，健康检查位于 `/health`。

## 数据基线（V2.0 真实公开财报）

系统默认加载 `../data/ai_fas_real.db`（启动时自动复制到 `.runtime/ai_fas.local.db`），收录 5 家沪深真实上市公司 2022–2025 年报及 2025/2026 三季报共 90 份法定合并报表（数据源：东方财富 F10 沪深公开财报接口，单位：万元，全部通过会计勾稽校验）：

| `company_id` | 编码 | 公司名称 | 股票代码 | 行业 | 板块 |
| --- | --- | --- | --- | --- | --- |
| 1 | `CATL` | 宁德时代新能源科技股份有限公司 | `300750.SZ` | 电力设备/动力电池 | 创业板 |
| 2 | `BYD` | 比亚迪股份有限公司 | `002594.SZ` | 汽车/新能源整车 | 深市主板 |
| 3 | `MOUTAI` | 贵州茅台酒股份有限公司 | `600519.SH` | 食品饮料/白酒 | 沪市主板 |
| 4 | `MIDEA` | 美的集团股份有限公司 | `000333.SZ` | 家用电器/智能制造 | 深市主板 |
| 5 | `LONGI` | 隆基绿能科技股份有限公司 | `601012.SH` | 光伏设备/新能源 | 沪市主板 |

## Windows 本地启动

```powershell
Set-Location backend
python -m pip install -r requirements.txt
python -m uvicorn app.main:app --host 127.0.0.1 --port 8000
```

默认内置 5 个角色账号（密码均为 `Demo2026`，全部已授权 5 家真实上市公司）：

| 角色 | 账号 | 邮箱 |
| --- | --- | --- |
| 财务分析师 | `analyst01` | `analyst01@fin-overview.local` |
| 财务总监(CFO) | `cfo01` | `cfo01@fin-overview.local` |
| 董秘／IR | `ir01` | `ir01@fin-overview.local` |
| 审计员 | `audit01` | `audit01@fin-overview.local` |
| 系统管理员 | `admin01` | `admin01@fin-overview.local` |

## 核心 V2.0 新增/升级接口

- `GET /api/v1/companies`、`POST /api/v1/companies`、`PUT /api/v1/companies/{company_id}`：多公司池管理与关键指标摘要
- `GET /api/v1/overview`：多公司总览大盘（汇总 KPI、榜单排名、多年趋势、真实风险预警）
- `GET /api/v1/comparisons`：跨公司多期横向对比矩阵、指标趋势与三大报表同科目对比
- `POST /api/v1/data-sources/sync-public`：东方财富公开财报同步、CAS 勾稽校验与指标重算
- `GET /api/v1/dashboard`：单公司财务驾驶舱（支持多公司切换与报告期列表）
- `GET /api/v1/alerts`、`POST /api/v1/alerts/evaluate`：支持全池或单公司风险预警查询与批量扫描
- `POST /api/v1/qa-sessions`、`POST /api/v1/reports/generate`：支持 `scope_type="multi"` 多公司跨主体智能问答与综合对比报告生成

## 自动化测试

在 `backend/` 目录执行（每例隔离 SQLite 临时副本并校验 `data/ai_fas_real.db` SHA-256）：

```powershell
$env:PYTHONPATH="."
python -m unittest discover -s tests -v
```
