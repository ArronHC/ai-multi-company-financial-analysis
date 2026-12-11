import { defineStore } from 'pinia';
import http, { unwrap } from '@/api/http';
import { formatPeriodLabel as formatPeriodLabelUtil, inferReportType } from '@/utils/format';

export interface CompanySummaryMetrics {
  REV?: number | null;
  PARENT_NET_PROFIT?: number | null;
  NET_PROFIT?: number | null;
  ASSET_TOTAL?: number | null;
  LIAB_TOTAL?: number | null;
  EQUITY_TOTAL?: number | null;
  OCF?: number | null;
  GROSS_MARGIN?: number | null;
  NET_MARGIN?: number | null;
  ROE?: number | null;
  DEBT_ASSET_RATIO?: number | null;
  CURRENT_RATIO?: number | null;
  RND_RATIO?: number | null;
  REV_GROWTH?: number | null;
  [key: string]: number | null | undefined;
}

export interface CompanySummary {
  company_id: number;
  company_code: string;
  company_name: string;
  short_name: string;
  stock_code: string;
  exchange?: string;
  industry_code?: string;
  industry_name?: string;
  market_segment?: string;
  is_watchlist?: number | boolean;
  data_provider?: string;
  company_profile?: string;
  latest_period?: string;
  latest_report_type?: string;
  latest_report_date?: string;
  available_periods?: string[];
  source_name?: string;
  summary_metrics?: CompanySummaryMetrics;
}

export interface PeriodOption {
  period: string;
  report_type: string;
  label: string;
}

const DEFAULT_PERIODS: PeriodOption[] = [
  { period: '2025-12', report_type: 'FY', label: '2025年报' },
  { period: '2024-12', report_type: 'FY', label: '2024年报' },
  { period: '2023-12', report_type: 'FY', label: '2023年报' },
  { period: '2022-12', report_type: 'FY', label: '2022年报' },
  { period: '2026-09', report_type: 'Q3', label: '2026三季报' },
  { period: '2025-09', report_type: 'Q3', label: '2025三季报' },
];

interface CompanyState {
  companies: CompanySummary[];
  selectedCompanyId: number | null;
  selectedPeriod: string;
  reportType: 'FY' | 'Q3';
  availablePeriods: PeriodOption[];
  loaded: boolean;
  loading: boolean;
  overviewCache: Record<string, { ts: number; data: Record<string, any> }>;
}

let companiesPromise: Promise<CompanySummary[]> | null = null;
const overviewInFlight = new Map<string, Promise<Record<string, any>>>();

export const useCompanyStore = defineStore('company', {
  state: (): CompanyState => ({
    companies: [],
    selectedCompanyId: null,
    selectedPeriod: '2025-12',
    reportType: 'FY',
    availablePeriods: [...DEFAULT_PERIODS],
    loaded: false,
    loading: false,
    overviewCache: {},
  }),
  getters: {
    currentCompany: (state): CompanySummary | null => {
      if (state.selectedCompanyId === null) return null;
      return state.companies.find((c) => c.company_id === state.selectedCompanyId) || null;
    },
    effectiveCompanyId: (state): number => {
      if (state.selectedCompanyId !== null) return state.selectedCompanyId;
      return state.companies[0]?.company_id ?? 1;
    },
    effectiveCompany(): CompanySummary | null {
      if (this.selectedCompanyId !== null) {
        return this.companies.find((c) => c.company_id === this.selectedCompanyId) || this.companies[0] || null;
      }
      return this.companies[0] || null;
    },
    allCompanyIds: (state): number[] => state.companies.map((c) => c.company_id),
    currentPeriodLabel: (state): string => {
      const hit = state.availablePeriods.find((p) => p.period === state.selectedPeriod);
      return hit?.label || formatPeriodLabelUtil(state.selectedPeriod, state.reportType);
    },
    fyPeriods: (state): PeriodOption[] =>
      state.availablePeriods.filter((p) => p.report_type === 'FY' || p.period.endsWith('-12')),
  },
  actions: {
    formatPeriodLabel(period?: string | null, reportType?: string | null): string {
      return formatPeriodLabelUtil(period, reportType);
    },
    setCompany(id: number | null) {
      this.selectedCompanyId = id === null || id === undefined ? null : Number(id);
    },
    setPeriod(period: string, reportType?: 'FY' | 'Q3') {
      if (!period) return;
      this.selectedPeriod = period;
      const hit = this.availablePeriods.find((p) => p.period === period);
      const inferred = reportType || (hit?.report_type === 'Q3' ? 'Q3' : inferReportType(period));
      this.reportType = inferred === 'Q3' ? 'Q3' : 'FY';
    },
    syncPeriodsFromApi(periods?: Array<{ period: string; report_type?: string; label?: string } | string>) {
      if (!Array.isArray(periods) || periods.length === 0) return;
      const map = new Map<string, PeriodOption>();
      // Preserve existing periods (e.g. FY + Q3 such as 2026-09 / 2025-09) so partial API lists never wipe them
      for (const existing of this.availablePeriods) {
        if (existing?.period) {
          map.set(existing.period, { ...existing });
        }
      }
      for (const item of periods) {
        if (typeof item === 'string') {
          const rt = inferReportType(item);
          const prev = map.get(item);
          map.set(item, {
            period: item,
            report_type: prev?.report_type || rt,
            label: prev?.label || formatPeriodLabelUtil(item, rt),
          });
        } else if (item && item.period) {
          const rt = item.report_type || inferReportType(item.period);
          map.set(item.period, {
            period: item.period,
            report_type: rt,
            label: item.label || formatPeriodLabelUtil(item.period, rt),
          });
        }
      }
      const list = Array.from(map.values()).sort((a, b) => b.period.localeCompare(a.period));
      if (list.length > 0) {
        this.availablePeriods = list;
        if (!list.some((p) => p.period === this.selectedPeriod)) {
          const preferred = list.find((p) => p.report_type === 'FY' || p.period.endsWith('-12')) || list[0];
          this.setPeriod(preferred.period, preferred.report_type === 'Q3' ? 'Q3' : 'FY');
        }
      }
    },
    async loadCompanies(force = false) {
      if (this.loaded && !force && this.companies.length > 0) return this.companies;
      if (companiesPromise) return companiesPromise;
      this.loading = true;
      companiesPromise = (async () => {
        try {
          const res = await unwrap<{ items?: CompanySummary[] } | CompanySummary[]>(
            http.get('/companies', { params: { watchlist_only: 1 } })
          );
          const items = Array.isArray(res) ? res : Array.isArray(res?.items) ? res.items : [];
          this.companies = items;
          this.loaded = true;

          // Collect all periods across companies
          const periodSet = new Set<string>();
          for (const c of items) {
            if (c.latest_period) periodSet.add(c.latest_period);
            if (Array.isArray(c.available_periods)) {
              c.available_periods.forEach((p) => periodSet.add(p));
            }
          }
          if (periodSet.size > 0) {
            this.syncPeriodsFromApi(Array.from(periodSet));
          }
          // Reset selectedCompanyId if no longer in pool
          if (this.selectedCompanyId !== null && !items.some((c) => c.company_id === this.selectedCompanyId)) {
            this.selectedCompanyId = null;
          }
          return items;
        } catch {
          return this.companies;
        } finally {
          this.loading = false;
          companiesPromise = null;
        }
      })();
      return companiesPromise;
    },
    async ensureLoaded() {
      if (!this.loaded || this.companies.length === 0) {
        await this.loadCompanies();
      }
    },
    async fetchOverview(period?: string, reportType?: 'FY' | 'Q3', force = false): Promise<Record<string, any>> {
      const targetPeriod = period || this.selectedPeriod;
      const targetType = reportType || this.reportType;
      const key = `${targetPeriod}::${targetType}`;
      const cached = this.overviewCache[key];
      if (!force && cached && Date.now() - cached.ts < 2000) {
        return cached.data;
      }
      const existing = overviewInFlight.get(key);
      if (existing) return existing;
      const req = unwrap<Record<string, any>>(
        http.get('/overview', { params: { period: targetPeriod, report_type: targetType } })
      )
        .then((data) => {
          this.overviewCache[key] = { ts: Date.now(), data };
          const periodsToSync =
            Array.isArray(data.all_available_periods) && data.all_available_periods.length > 0
              ? data.all_available_periods
              : data.available_periods;
          if (Array.isArray(periodsToSync) && periodsToSync.length > 0) {
            this.syncPeriodsFromApi(periodsToSync);
          }
          return data;
        })
        .finally(() => {
          overviewInFlight.delete(key);
        });
      overviewInFlight.set(key, req);
      return req;
    },
    getCompanyLabel(companyId?: number | null): string {
      if (!companyId) return '全部上市公司';
      const c = this.companies.find((x) => x.company_id === companyId);
      return c ? `${c.short_name || c.company_name} (${c.stock_code})` : `公司 #${companyId}`;
    },
    getCompanyShortName(companyId?: number | null): string {
      if (!companyId) return '全部公司';
      const c = this.companies.find((x) => x.company_id === companyId);
      return c ? c.short_name || c.company_name : `公司 #${companyId}`;
    },
  },
});
