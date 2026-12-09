export const ROLE_LABELS: Record<string, string> = {
  analyst: '财务分析师',
  cfo: '财务总监 (CFO)',
  ir: '董秘 / IR',
  auditor: '内部审计',
  admin: '系统管理员',
};

export const STMT_TYPE_LABELS: Record<number, string> = {
  1: '资产负债表',
  2: '利润表',
  3: '现金流量表',
};

export const EXCHANGE_LABELS: Record<string, string> = {
  SSE: '上交所',
  SZSE: '深交所',
  BSE: '北交所',
  HKEX: '港交所',
  SH: '上交所',
  SZ: '深交所',
  BJ: '北交所',
};

export const COMPANY_COLORS = [
  '#14325C',
  '#2563EB',
  '#0F766E',
  '#D97706',
  '#7C3AED',
  '#DC2626',
  '#0891B2',
  '#4F46E5',
];

export const IND_CATEGORY_LABELS: Record<string, string> = {
  solvency: '偿债能力',
  profitability: '盈利能力',
  operation: '营运能力',
  cashflow: '现金流能力',
  growth: '成长能力',
};

export const SOURCE_TYPE_LABELS: Record<string, string> = {
  public_api: '公开财报接口',
  exchange: '交易所公告源',
  cninfo: '巨潮资讯',
  eastmoney: '东方财富财报',
  file: '财报文件上传',
  erp: '财务总账系统',
  bank: '资金流水',
  tax: '税务申报',
};

export const CLEAN_STRATEGY_LABELS: Record<string, string> = {
  standard: '标准清洗与单位统一',
  isolate_missing: '缺失行自动隔离',
  strict: '严格校验阻断',
};

export const AGENT_TYPE_LABELS: Record<string, string> = {
  parse: '报表解析',
  calc: '指标计算',
  risk: '风险识别',
  report: '报告生成',
  qa: '财务问答',
};

export const REPORT_TYPE_LABELS: Record<string, string> = {
  overview: '多公司总览对比报告',
  annual: '年度财报分析报告',
  quarterly: '季报跟踪报告',
  monthly: '经营分析报告',
  special: '专项分析报告',
  ir: 'IR 对外材料',
  benchmark: '多公司对标报告',
};

export const REPORT_STATUS_META: Record<
  number,
  { label: string; type: 'info' | 'warning' | 'primary' | 'success' | 'danger' }
> = {
  0: { label: '草稿', type: 'info' },
  1: { label: '待审核', type: 'warning' },
  2: { label: '已审核', type: 'primary' },
  3: { label: '已发布（只读）', type: 'success' },
  4: { label: '退回修改', type: 'danger' },
};

export const ALERT_LEVEL_META: Record<number, { label: string; type: 'info' | 'warning' | 'danger' }> = {
  1: { label: '提示', type: 'info' },
  2: { label: '重要', type: 'warning' },
  3: { label: '严重', type: 'danger' },
};

export const ALERT_STATUS_META: Record<number, { label: string; type: 'warning' | 'primary' | 'success' }> = {
  0: { label: '待处理', type: 'warning' },
  1: { label: '处理中', type: 'primary' },
  2: { label: '已闭环', type: 'success' },
};

export const NOTICE_TYPE_LABELS: Record<string, string> = {
  business: '业务公告',
  system: '系统公告',
  risk: '风险预警',
  task: '待办提醒',
};

export const MASK_RULE_LABELS: Record<string, string> = {
  keep_last4: '保留末4位',
  full_mask: '完全掩码',
  plain: '明文可见',
};

export const ACCESS_SCOPE_LABELS: Record<string, string> = {
  read: '仅查看',
  export: '仅导出',
  all: '查看并导出',
  '*': '全部范围',
  deny: '禁止访问',
};

export const MODULE_LABELS: Record<string, string> = {
  login: '登录认证',
  auth: '权限鉴权',
  ingest: '数据采集',
  agent: 'AI 智能体',
  statement: '财务报表',
  report: '分析报告',
  param: '系统参数',
  risk: '风险预警',
  peer: '多公司对标',
  notice: '公告通知',
};

export const PERMISSION_LABELS: Record<string, string> = {
  all: '系统全权限',
  admin: '后台管理',
  statement: '报表解析与口径',
  indicator: '指标分析',
  qa: '智能问答',
  report_draft: '报告草稿编写',
  risk: '风险预警管理',
  cockpit: '全局驾驶舱',
  review: '报告审批发布',
  peer: '多公司对标',
  ir_report: 'IR 对外材料',
  disclosure: '披露缺口核查',
  etl_trace: '数据血缘溯源',
  audit_log: '审计日志查看',
  quality: '数据质量核查',
  export_evidence: '导出审计证据',
};

export const GAP_LEVEL_META: Record<string, { label: string; type: 'success' | 'warning' | 'danger' }> = {
  none: { label: '无缺口', type: 'success' },
  warning: { label: '一般缺口', type: 'warning' },
  major: { label: '重大缺口', type: 'danger' },
};

export const DICT_TYPE_LABELS: Record<string, string> = {
  industry: '行业分类',
  account_cat: '科目大类',
  ind_type: '指标维度',
  source_type: '数据源类型',
  agent_type: '智能体类型',
  notice_type: '公告类型',
  report_type: '报告类型',
};

export function inferReportType(period?: string | null): 'FY' | 'Q3' {
  if (!period) return 'FY';
  if (period.endsWith('-09')) return 'Q3';
  return 'FY';
}

export function formatPeriodLabel(period?: string | null, reportType?: string | null): string {
  if (!period) return '—';
  const m = String(period).match(/^(\d{4})-(\d{2})$/);
  if (!m) return String(period);
  const year = m[1];
  const month = m[2];
  const rt = (reportType || '').toUpperCase();
  if (rt === 'FY' || month === '12') return `${year}年报`;
  if (rt === 'Q3' || month === '09') return `${year}三季报`;
  if (rt === 'H1' || month === '06') return `${year}中报`;
  if (rt === 'Q1' || month === '03') return `${year}一季报`;
  return period;
}

export function formatExchange(exchange?: string | null, stockCode?: string | null): string {
  if (exchange && EXCHANGE_LABELS[exchange.toUpperCase()]) {
    return EXCHANGE_LABELS[exchange.toUpperCase()];
  }
  if (exchange) return exchange;
  if (stockCode?.endsWith('.SH')) return '上交所';
  if (stockCode?.endsWith('.SZ')) return '深交所';
  if (stockCode?.endsWith('.BJ')) return '北交所';
  return 'A股';
}

/**
 * 将后端返回的「万元」数值友好格式化为「亿元」或「万元」；
 * 严格遵循 null / undefined / '' / NaN 显示「—」，绝不用 0 替代。
 */
export function formatWanToYi(
  val: unknown,
  options: { digits?: number; showUnit?: boolean; forceYi?: boolean } = {}
): string {
  if (val === null || val === undefined || val === '') return '—';
  const n = Number(val);
  if (Number.isNaN(n)) return '—';
  const digits = options.digits ?? 2;
  const showUnit = options.showUnit ?? true;
  if (options.forceYi || Math.abs(n) >= 10000) {
    const yi = n / 10000;
    const text = yi.toLocaleString('zh-CN', {
      minimumFractionDigits: digits,
      maximumFractionDigits: digits,
    });
    return showUnit ? `${text} 亿元` : text;
  }
  const text = n.toLocaleString('zh-CN', {
    minimumFractionDigits: digits,
    maximumFractionDigits: digits,
  });
  return showUnit ? `${text} 万元` : text;
}

export function formatWanToYiParts(val: unknown, digits = 2): { value: string; unit: string } {
  if (val === null || val === undefined || val === '') return { value: '—', unit: '' };
  const n = Number(val);
  if (Number.isNaN(n)) return { value: '—', unit: '' };
  if (Math.abs(n) >= 10000) {
    return {
      value: (n / 10000).toLocaleString('zh-CN', {
        minimumFractionDigits: digits,
        maximumFractionDigits: digits,
      }),
      unit: '亿元',
    };
  }
  return {
    value: n.toLocaleString('zh-CN', {
      minimumFractionDigits: digits,
      maximumFractionDigits: digits,
    }),
    unit: '万元',
  };
}

export function wanToYiNumber(val: unknown, digits = 2): number | null {
  if (val === null || val === undefined || val === '') return null;
  const n = Number(val);
  if (Number.isNaN(n)) return null;
  return Number((n / 10000).toFixed(digits));
}

export function fmtPct(val: unknown, digits = 2): string {
  if (val === null || val === undefined || val === '') return '—';
  const n = Number(val);
  if (Number.isNaN(n)) return '—';
  return `${n.toFixed(digits)}%`;
}

export function formatAttribution(val: unknown): string {
  if (val === null || val === undefined || val === '') return '—';
  if (typeof val === 'string') return val;
  if (typeof val === 'object') {
    const obj = val as Record<string, unknown>;
    const rule = obj.rule ? `命中规则 ${obj.rule}` : '';
    const inputs =
      obj.inputs && typeof obj.inputs === 'object'
        ? Object.entries(obj.inputs as Record<string, unknown>)
            .map(([k, v]) => `${k}=${v ?? '—'}`)
            .join('，')
        : '';
    const merged = [rule, inputs ? `依据：${inputs}` : ''].filter(Boolean).join(' · ');
    return merged || JSON.stringify(val);
  }
  return String(val);
}

export function toSafeNumber(val: unknown): number | null {
  if (val === null || val === undefined || val === '' || typeof val === 'object') return null;
  const n = Number(val);
  return Number.isFinite(n) ? n : null;
}

export function getMatrixVal(row: Record<string, any> | null | undefined, cid: number): number | null {
  if (!row || typeof row !== 'object') return null;
  const key = String(cid);
  const byComp = row.by_company?.[key] ?? row.by_company?.[cid];
  if (byComp !== undefined && byComp !== null) {
    const raw = typeof byComp === 'object' ? byComp.value : byComp;
    return toSafeNumber(raw);
  }
  if (Array.isArray(row.values)) {
    const hit = row.values.find((x: any) => x && Number(x.company_id) === Number(cid));
    return hit ? toSafeNumber(hit.value) : null;
  }
  if (row.values && typeof row.values === 'object') {
    const raw = row.values[cid] ?? row.values[key];
    return toSafeNumber(typeof raw === 'object' && raw !== null ? raw.value : raw);
  }
  if (row.company_values && typeof row.company_values === 'object') {
    const raw = row.company_values[cid] ?? row.company_values[key];
    return toSafeNumber(typeof raw === 'object' && raw !== null ? raw.value : raw);
  }
  return null;
}

export function getRiskScore(row: Record<string, any> | null | undefined): number | null {
  if (!row || typeof row !== 'object') return null;
  const raw =
    typeof row.risk_score === 'object' && row.risk_score !== null
      ? row.risk_score.total_score
      : row.risk_score;
  return toSafeNumber(raw);
}

export function getRiskLevel(row: Record<string, any> | null | undefined): string {
  if (!row || typeof row !== 'object') return '';
  if (typeof row.risk_level === 'string' && row.risk_level) return row.risk_level;
  if (
    row.risk_score &&
    typeof row.risk_score === 'object' &&
    typeof row.risk_score.risk_level === 'string'
  ) {
    return row.risk_score.risk_level;
  }
  return '';
}

export function extractCompanyIds(item: Record<string, any> | null | undefined): number[] {
  if (!item || typeof item !== 'object') return [];
  const raw = item.company_ids ?? item.company_ids_json;
  if (Array.isArray(raw)) {
    return raw.map((x) => Number(x)).filter((n) => Number.isFinite(n));
  }
  if (typeof raw === 'string' && raw.trim()) {
    try {
      const parsed = JSON.parse(raw);
      if (Array.isArray(parsed)) {
        return parsed.map((x) => Number(x)).filter((n) => Number.isFinite(n));
      }
    } catch {
      return raw
        .split(',')
        .map((s) => Number(s.trim()))
        .filter((n) => Number.isFinite(n));
    }
  }
  return [];
}

export function formatCalcProcess(val: unknown): string {
  if (val === null || val === undefined || val === '') return '';
  if (typeof val === 'string') return val;
  if (typeof val === 'object') {
    const obj = val as Record<string, any>;
    const parts: string[] = [];
    if (Array.isArray(obj.periods) && obj.periods.length) {
      parts.push(`报告期：${obj.periods.map((p: string) => formatPeriodLabel(p)).join(' / ')}`);
    } else if (typeof obj.period === 'string' && obj.period) {
      parts.push(`报告期：${formatPeriodLabel(obj.period)}`);
    }
    if (Array.isArray(obj.companies) && obj.companies.length) {
      parts.push(`公司：${obj.companies.join(' / ')}`);
    } else if (obj.companies && typeof obj.companies === 'object' && !Array.isArray(obj.companies)) {
      const compLines: string[] = [];
      for (const [code, info] of Object.entries(obj.companies as Record<string, any>)) {
        if (!info || typeof info !== 'object') {
          compLines.push(`${code}=${info ?? '—'}`);
          continue;
        }
        const label =
          info.short_name ||
          info.company_name ||
          (info.stock_code ? `${code}(${info.stock_code})` : code);
        const segs: string[] = [];
        if (info.amounts && typeof info.amounts === 'object') {
          for (const [k, v] of Object.entries(info.amounts as Record<string, unknown>)) {
            segs.push(`${k}=${formatWanToYi(v)}`);
          }
        }
        if (info.indicators && typeof info.indicators === 'object') {
          for (const [k, v] of Object.entries(info.indicators as Record<string, unknown>)) {
            const num = toSafeNumber(v);
            segs.push(`${k}=${num === null ? '—' : num.toFixed(2)}`);
          }
        }
        compLines.push(segs.length ? `${label}（${segs.join('，')}）` : label);
      }
      if (compLines.length) {
        parts.push(`多公司取数：${compLines.join('；')}`);
      }
    }
    if (obj.indicators && typeof obj.indicators === 'object') {
      for (const [p, list] of Object.entries(obj.indicators as Record<string, Array<Record<string, any>>>)) {
        if (!Array.isArray(list) || !list.length) continue;
        const desc = list
          .map((item) => {
            const res = item.result === null || item.result === undefined ? '—' : item.result;
            return `${item.ind_code}(${item.formula})=${res}`;
          })
          .join('；');
        parts.push(`${p} 指标：[${desc}]`);
      }
    }
    if (obj.amounts && typeof obj.amounts === 'object') {
      for (const [p, map] of Object.entries(obj.amounts as Record<string, Record<string, unknown>>)) {
        if (!map || typeof map !== 'object') continue;
        const entries = Object.entries(map);
        if (!entries.length) continue;
        parts.push(`${p} 科目：${entries.map(([k, v]) => `${k}=${v ?? '—'}`).join('，')}`);
      }
    }
    if (obj.blocked_reasons && typeof obj.blocked_reasons === 'object') {
      const reasons = Object.entries(obj.blocked_reasons as Record<string, string>);
      if (reasons.length) {
        parts.push(`阻断：${reasons.map(([p, r]) => `${p}(${r})`).join('；')}`);
      }
    }
    return parts.join(' ｜ ') || JSON.stringify(val);
  }
  return String(val);
}

export function formatStepLine(step: unknown, index = 0): string {
  if (typeof step === 'string') return step;
  if (step && typeof step === 'object') {
    const s = step as Record<string, unknown>;
    const modeMap: Record<string, string> = { llm: '主模型', backup: '备用模型', rule_engine: '本地规则引擎' };
    const modeLabel = modeMap[String(s.mode || '')] || String(s.mode || '模型');
    const statusLabel = s.status === 'success' ? '成功' : '失败';
    const reason = s.reason ? `（${s.reason}）` : '';
    return `${index + 1}. [${modeLabel}] ${s.model || '—'}：${statusLabel}${reason}`;
  }
  return String(step);
}

export function fmtVal(val: unknown, unit = '', digits = 2): string {
  if (val === null || val === undefined || val === '') return '—';
  const n = Number(val);
  if (Number.isNaN(n)) return String(val);
  if (unit === '万元' && Math.abs(n) >= 10000) {
    return formatWanToYi(n, { digits, showUnit: true });
  }
  const formatted =
    Number.isInteger(n) && Math.abs(n) >= 1000
      ? n.toLocaleString('zh-CN')
      : n.toFixed(digits).replace(/\.00$/, '');
  return unit ? `${formatted} ${unit}` : formatted;
}

export function fmtMoneyWan(val: unknown): string {
  if (val === null || val === undefined || val === '') return '—';
  const n = Number(val);
  if (Number.isNaN(n)) return '—';
  return n.toLocaleString('zh-CN', { minimumFractionDigits: 2, maximumFractionDigits: 2 });
}

export function fmtSigned(val: unknown, suffix = ''): string {
  if (val === null || val === undefined || val === '') return '—';
  const n = Number(val);
  if (Number.isNaN(n)) return '—';
  const sign = n > 0 ? '+' : '';
  return `${sign}${n.toFixed(2).replace(/\.00$/, '')}${suffix}`;
}

export function formatPermissionTags(perms: Record<string, boolean> | null | undefined): string[] {
  if (!perms || typeof perms !== 'object') return [];
  return Object.entries(perms)
    .filter(([, enabled]) => Boolean(enabled))
    .map(([key]) => PERMISSION_LABELS[key] || key);
}
