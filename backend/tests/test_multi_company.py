from support import API


class MultiCompanyV2(API):
    def test_companies_list_create_update_and_public_access(self):
        # Unauthenticated public access to all 5 real watchlist companies
        public = self.get("/companies")
        self.assertEqual(public["total"], 5)
        items = public["items"]
        self.assertEqual(
            [(c["company_id"], c["company_code"], c["stock_code"], c["is_demo"], c["is_watchlist"]) for c in items],
            [
                (1, "CATL", "300750.SZ", 0, 1),
                (2, "BYD", "002594.SZ", 0, 1),
                (3, "MOUTAI", "600519.SH", 0, 1),
                (4, "MIDEA", "000333.SZ", 0, 1),
                (5, "LONGI", "601012.SH", 0, 1),
            ],
        )
        moutai = next(c for c in items if c["company_code"] == "MOUTAI")
        self.assertEqual(moutai["short_name"], "贵州茅台")
        self.assertEqual(moutai["latest_period"], "2026-09")
        self.assertEqual(moutai["latest_report_type"], "Q3")
        self.assertAlmostEqual(moutai["summary_metrics"]["GROSS_MARGIN"], 91.18, places=1)

        # Industry filter
        food = self.get("/companies", industry_code="FOOD_BEV")
        self.assertEqual([c["company_code"] for c in food["items"]], ["MOUTAI"])

        # Add & update a new real company
        self.login("admin", "analyst")
        created = self.post(
            "/companies", "admin",
            company_code="WULIANGYE",
            company_name="宜宾五粮液股份有限公司",
            stock_code="000858.SZ",
            industry_code="FOOD_BEV",
            market_segment="深市主板",
            company_profile="中国浓香型白酒龙头企业",
        )
        self.assertEqual(created["exchange"], "SZ")
        self.assertEqual(created["short_name"], "宜宾五粮液")
        updated = self.put(f"/companies/{created['company_id']}", "analyst", is_watchlist=0)
        self.assertEqual(updated["is_watchlist"], 0)
        # Watchlist-only filter excludes it
        wl = self.get("/companies", "analyst", watchlist_only=True)
        self.assertNotIn("WULIANGYE", {c["company_code"] for c in wl["items"]})

    def test_overview_fy_and_q3_rankings_and_trends(self):
        # Unauthenticated FY overview defaults to 2025-12
        fy = self.get("/overview", report_type="FY")
        self.assertEqual(fy["period"], "2025-12")
        self.assertEqual(fy["report_type"], "FY")
        self.assertEqual(fy["kpi_summary"]["company_count"], 5)
        self.assertEqual(fy["rankings"]["by_rev"][0]["company_code"], "BYD")
        self.assertEqual(fy["rankings"]["by_profit"][0]["company_code"], "MOUTAI")
        self.assertEqual(fy["rankings"]["by_gross_margin"][0]["company_code"], "MOUTAI")
        self.assertEqual(fy["rankings"]["by_ocf"][0]["company_code"], "CATL")
        self.assertEqual(fy["active_alerts"], [])
        self.assertEqual(fy["trends"]["periods"], ["2022-12", "2023-12", "2024-12", "2025-12"])
        self.assertEqual(len(fy["trends"]["series"]), 5)

        # Authenticated Q3 overview returns 2026-09 with real active alerts
        self.login("analyst")
        q3 = self.get("/overview", "analyst", report_type="Q3")
        self.assertEqual(q3["period"], "2026-09")
        self.assertEqual(q3["report_type"], "Q3")
        self.assertGreater(len(q3["active_alerts"]), 0)
        self.assertTrue(all(a.get("short_name") and a.get("stock_code") for a in q3["active_alerts"]))

    def test_comparisons_matrix_trends_and_statement_comparison(self):
        comp = self.get(
            "/comparisons",
            company_ids="1,2,3,4,5",
            periods="2023-12,2024-12,2025-12",
            ind_codes="GROSS_MARGIN,NET_MARGIN,ROE,DEBT_ASSET_RATIO,RND_RATIO",
            stmt_type="2",
        )
        self.assertEqual(len(comp["companies"]), 5)
        self.assertEqual(comp["periods"], ["2023-12", "2024-12", "2025-12"])
        self.assertEqual(comp["latest_period"], "2025-12")
        self.assertEqual(len(comp["indicator_matrix"]), 5)
        gm_row = next(r for r in comp["indicator_matrix"] if r["ind_code"] == "GROSS_MARGIN")
        self.assertEqual(gm_row["by_company"]["3"]["rank"], 1)  # Moutai #1 gross margin
        self.assertIsNotNone(gm_row["pool_avg"])
        self.assertIn("ROE", comp["trend_series"])
        self.assertEqual(comp["statement_comparison"]["stmt_name"], "利润表")
        rev_row = next(r for r in comp["statement_comparison"]["rows"] if r["std_code"] == "REV")
        self.assertAlmostEqual(rev_row["values"]["1"], 42370183.40, places=1)
        self.assertAlmostEqual(rev_row["values"]["2"], 80396495.80, places=1)

    def test_real_database_90_statements_and_reconciliation(self):
        # Verify 90 active statements, zero fictional records, and strict balance sheet reconciliation
        cnt = self.db_sql("SELECT COUNT(*) FROM fin_statement_header WHERE is_active=1")[0][0]
        self.assertEqual(cnt, 90)
        diffs = self.db_sql(
            "SELECT company_id, period, diff_value, check_status FROM fin_reconciliation WHERE rule_code='RC-BS-BALANCE'"
        )
        self.assertEqual(len(diffs), 30)
        self.assertTrue(all(status == 1 and abs(diff) <= 0.15 for _, _, diff, status in diffs))
        fictional = self.db_sql(
            "SELECT COUNT(*) FROM fin_company WHERE company_name LIKE '%华辰%' OR stock_code LIKE '%DEMO%'"
        )[0][0]
        self.assertEqual(fictional, 0)

    def test_alerts_multi_company_and_evaluate_all(self):
        self.login("analyst", "cfo")
        all_alerts = self.get("/alerts", "analyst", page_size=50)
        self.assertGreaterEqual(all_alerts["total"], 5)
        company_ids_seen = {a["company_id"] for a in all_alerts["items"]}
        self.assertTrue({2, 5} <= company_ids_seen)
        self.assertTrue(all(a["short_name"] and a["stock_code"] for a in all_alerts["items"]))

        longi_alerts = self.get("/alerts", "analyst", company_id=5)
        self.assertGreater(longi_alerts["total"], 0)
        self.assertTrue(all(a["company_id"] == 5 for a in longi_alerts["items"]))

        # Evaluate across all watchlist companies without specifying company_id
        ev = self.post("/alerts/evaluate", "analyst", period="2025-12")
        self.assertEqual(sorted(ev["evaluated_companies"]), [1, 2, 3, 4, 5])

    def test_multi_company_qa_and_report_generation(self):
        self.login("analyst", "cfo")
        # Multi-company QA session
        session = self.post(
            "/qa-sessions", "analyst",
            period="2025-12",
            scope_type="multi",
            company_ids=[1, 2, 3, 4, 5],
            title="五家公司2025年报横向对比",
        )
        self.assertEqual(session["scope_type"], "multi")
        self.assertEqual(session["company_ids_json"], [1, 2, 3, 4, 5])
        reply = self.post(
            f"/qa-sessions/{session['session_id']}/messages", "analyst",
            question_text="对比五家公司的毛利率和净资产收益率",
            simulate_offline=True,
        )
        for name in ("宁德时代", "比亚迪", "贵州茅台", "美的集团", "隆基绿能"):
            self.assertIn(name, reply["answer_text"])
        self.assertEqual(len(reply["chart_data"]["labels"]), 5)
        self.assertGreaterEqual(len(reply["citations"]), 15)

        # Multi-company report generation
        report = self.post(
            "/reports/generate", "analyst",
            period="2025-12",
            report_type="benchmark",
            template_id=4,
            scope_type="multi",
            company_ids=[1, 2, 3, 4, 5],
            title="2025年报五家真实上市公司综合对比报告",
        )
        self.assertEqual(report["scope_type"], "multi")
        self.assertEqual(report["company_ids_json"], [1, 2, 3, 4, 5])
        for code in ("300750.SZ", "002594.SZ", "600519.SH", "000333.SZ", "601012.SH"):
            self.assertIn(code, report["content"])
        exported = self.get(f"/reports/{report['report_id']}/export", "analyst")
        self.assertIn("贵州茅台", exported["content"])

    def test_sync_public_financials_endpoint(self):
        self.login("admin", "analyst")
        res = self.post(
            "/data-sources/sync-public", "admin",
            company_id=1,
            periods=["2025-12"],
            use_local_snapshot=True,
        )
        self.assertEqual(res["synced_statements"], 3)
        self.assertEqual(res["error_statements"], 0)
        self.assertEqual(res["companies"][0]["company_code"], "CATL")
        # Verify new active version V1.1 and audit log
        versions = self.get("/statement-versions", "analyst", company_id=1, period="2025-12", stmt_type="1")
        self.assertEqual(versions[0]["version"], "V1.1")
        self.assertEqual(versions[0]["is_active"], 1)
        logs = self.get("/audit-logs", "admin", module_code="M2")
        self.assertTrue(any(row["action_type"] == "sync_public" for row in logs["items"]))

    def test_m01_overview_fields_and_m02_dashboard_period_totals(self):
        self.login("analyst")
        fy = self.get("/overview", "analyst", report_type="FY")
        kpi = fy["kpi_summary"]
        self.assertEqual(kpi["avg_debt_ratio"], kpi["avg_debt_asset_ratio"])
        self.assertEqual(kpi["reconciled_statement_count"], 90)
        for comp in fy["companies"]:
            self.assertEqual(comp["period"], "2025-12")
            self.assertEqual(comp["report_type"], "FY")
            self.assertTrue(comp["report_date"])
            self.assertTrue(comp["disclosure_date"])
            self.assertTrue(comp["source_name"])
            self.assertTrue(comp["source_url"])
            self.assertEqual(
                set(comp["statement_totals"].keys()),
                {"REV", "NET_PROFIT", "PARENT_NET_PROFIT", "ASSET_TOTAL", "LIAB_TOTAL", "EQUITY_TOTAL", "OCF"},
            )
            self.assertIsNotNone(comp["statement_totals"]["REV"])
            self.assertEqual(comp["active_alert_count"], comp["alert_count"])
            self.assertIsNotNone(comp["risk_score"])
            self.assertEqual(comp["risk_level"], comp["risk_score"]["risk_level"])
            self.assertEqual(comp["risk_score_value"], comp["risk_score"]["total_score"])
        for rank_key in ("by_rev", "by_profit", "by_roe", "by_gross_margin", "by_ocf"):
            self.assertTrue(fy["rankings"][rank_key])
            self.assertTrue(all(item.get("industry_name") for item in fy["rankings"][rank_key]))

        # M-02: dashboard returns exact period statement_totals & source metadata without cross-period bleed
        d_fy = self.get("/dashboard", "analyst", company_id=1, period="2025-12")
        d_q3 = self.get("/dashboard", "analyst", company_id=1, period="2026-09")
        self.assertEqual(d_fy["report_type"], "FY")
        self.assertEqual(d_q3["report_type"], "Q3")
        self.assertTrue(d_fy["report_date"] and d_fy["disclosure_date"] and d_fy["source_name"] and d_fy["source_url"])
        self.assertTrue(d_q3["report_date"] and d_q3["disclosure_date"] and d_q3["source_name"] and d_q3["source_url"])
        self.assertNotEqual(d_fy["statement_totals"]["REV"], d_q3["statement_totals"]["REV"])
        self.assertEqual(
            set(d_fy["statement_totals"].keys()),
            {"REV", "PARENT_NET_PROFIT", "NET_PROFIT", "ASSET_TOTAL", "LIAB_TOTAL", "EQUITY_TOTAL", "OCF"},
        )

    def test_b05_sync_public_company_ids_filter(self):
        self.login("admin")
        res = self.post(
            "/data-sources/sync-public", "admin",
            company_ids=[1, 3],
            periods=["2025-12"],
            use_local_snapshot=True,
        )
        self.assertEqual(res["synced_statements"], 6)
        self.assertEqual(res["error_statements"], 0)
        self.assertEqual([c["company_id"] for c in res["companies"]], [1, 3])

    def test_b06_exchange_normalization_and_cfo_company_permissions(self):
        self.login("cfo", "analyst")
        created = self.post(
            "/companies", "cfo",
            company_code="PINGAN",
            company_name="中国平安保险（集团）股份有限公司",
            stock_code="601318.SH",
            exchange="sse",
            industry_code="TECH",
        )
        self.assertEqual(created["exchange"], "SH")
        updated = self.put(
            f"/companies/{created['company_id']}", "cfo",
            exchange="SZSE",
            is_watchlist=0,
        )
        self.assertEqual(updated["exchange"], "SZ")
        self.assertEqual(updated["is_watchlist"], 0)
        bse = self.post(
            "/companies", "analyst",
            company_code="BSECO",
            company_name="北交所示例股份有限公司",
            stock_code="830001.BJ",
            exchange="BSE",
            industry_code="TECH",
        )
        self.assertEqual(bse["exchange"], "BJ")

    def test_b07_report_types_and_m04_company_ids_alias(self):
        self.login("analyst", "ir")
        tpls = self.get("/report-templates", "analyst")
        tpl_by_code = {t["template_code"]: t for t in tpls}
        self.assertIn("RTPL-SPECIAL-01", tpl_by_code)
        self.assertIn("RTPL-OVERVIEW-01", tpl_by_code)

        # overview with overview template
        ov_rep = self.post(
            "/reports/generate", "analyst",
            period="2025-12",
            report_type="overview",
            template_id=tpl_by_code["RTPL-OVERVIEW-01"]["template_id"],
            scope_type="multi",
            company_ids=[1, 2, 3],
        )
        self.assertEqual(ov_rep["report_type"], "overview")
        self.assertEqual(ov_rep["company_ids"], [1, 2, 3])
        self.assertEqual(ov_rep["company_ids_json"], [1, 2, 3])

        # overview compatible with benchmark template + IR allowed
        ir_ov = self.post(
            "/reports/generate", "ir",
            period="2025-12",
            report_type="overview",
            template_id=tpl_by_code["RTPL-MULTI-01"]["template_id"],
            scope_type="multi",
            company_ids=[1, 3],
        )
        self.assertEqual(ir_ov["report_type"], "overview")
        self.assertEqual(ir_ov["company_ids"], [1, 3])
        self.assertEqual(ir_ov["labels"], ["非最终稿", "非实时", "已脱敏"])

        # special with dedicated special template and compatible monthly template
        sp_rep = self.post(
            "/reports/generate", "analyst",
            company_id=1,
            period="2025-12",
            report_type="special",
            template_id=tpl_by_code["RTPL-SPECIAL-01"]["template_id"],
        )
        self.assertEqual(sp_rep["report_type"], "special")
        self.assertEqual(sp_rep["company_ids"], [1])

        sp_compat = self.post(
            "/reports/generate", "analyst",
            company_id=1,
            period="2025-12",
            report_type="special",
            template_id=1,
        )
        self.assertEqual(sp_compat["report_type"], "special")

        # M-04: list endpoints also expose parsed company_ids alongside company_ids_json
        reports_list = self.get("/reports", "analyst")
        self.assertTrue(all(isinstance(r.get("company_ids"), list) and len(r["company_ids"]) >= 1 for r in reports_list))

        qa_sess = self.post(
            "/qa-sessions", "analyst",
            period="2025-12",
            scope_type="multi",
            company_ids=[1, 4],
        )
        self.assertEqual(qa_sess["company_ids"], [1, 4])
        self.assertEqual(qa_sess["company_ids_json"], [1, 4])
        qa_list = self.get("/qa-sessions", "analyst")
        found = next(s for s in qa_list if s["session_id"] == qa_sess["session_id"])
        self.assertEqual(found["company_ids"], [1, 4])

    def test_m06_etl_batches_company_filter_and_metadata(self):
        self.login("admin", "analyst")
        all_batches = self.get("/etl-batches", "analyst")
        self.assertGreaterEqual(all_batches["total"], 1)
        for row in all_batches["items"]:
            self.assertIsNotNone(row["company_id"])
            self.assertTrue(row["source_name"])

        c1_batches = self.get("/etl-batches", "analyst", company_id=1)
        self.assertGreaterEqual(c1_batches["total"], 1)
        self.assertTrue(all(row["company_id"] == 1 and row["source_name"] for row in c1_batches["items"]))

        # Company 2 has no dedicated data_source yet -> empty result, then add one and extract
        c2_empty = self.get("/etl-batches", "analyst", company_id=2)
        self.assertEqual(c2_empty["total"], 0)
        src2 = self.post(
            "/data-sources", "admin",
            source_code="DS-BYD-TEST",
            source_name="比亚迪测试源",
            source_type="file",
            company_id=2,
            endpoint="local://demo.example/2025-12",
        )
        self.post(f"/data-sources/{src2['source_id']}/extract", "analyst", idempotency_key="byd-batch-1")
        c2_batches = self.get("/etl-batches", "analyst", company_id=2)
        self.assertEqual(c2_batches["total"], 1)
        self.assertEqual(c2_batches["items"][0]["company_id"], 2)
        self.assertEqual(c2_batches["items"][0]["source_name"], "比亚迪测试源")
