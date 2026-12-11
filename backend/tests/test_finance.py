from concurrent.futures import ThreadPoolExecutor

from support import API, PERIOD

STATEMENT = """科目编码,金额
ASSET_TOTAL,250000
LIAB_TOTAL,150000
EQUITY_TOTAL,100000
CA_TOTAL,54000
CL_TOTAL,30000
INV,9000
AR,21290.32
CASH,14709.68
OTHER_CA,9000
RETAINED,18000
CAPITAL,60000
SURPLUS,22000
其他测试科目,22
"""


class Finance(API):
    def test_etl_idempotency_quality_and_archival(self):
        self.login("admin", "analyst")
        secret = "does-not-belong-in-any-response"
        source = self.post("/data-sources", "admin", source_code="TEST-BAD", source_name="缺失测试",
                           source_type="file", company_id=1, endpoint="local://bad-quality/2025-12", token=secret)
        sid = source["source_id"]
        self.assertEqual(source["conn_config"]["token_enc"], "***")
        self.assertNotIn(secret, str(source))
        self.assertNotIn(secret, str(self.db_sql("SELECT conn_config FROM data_source WHERE source_id=?", (sid,))))
        self.assertTrue(self.post(f"/data-sources/{sid}/test", "admin")["connected"])
        self.assertTrue(self.put(f"/data-sources/{sid}/schedule", "admin",
                         extract_freq="0 2 * * *", retry_times=2, retry_interval_sec=30)["next_run_at"])
        self.assertTrue(any(row["source_id"] == sid for row in self.get("/data-sources", "analyst")))
        path = f"/data-sources/{sid}/extract"
        batch = self.post(path, "analyst", idempotency_key="test-run")
        self.assertEqual(batch["batch_id"], self.post(path, "analyst", idempotency_key="test-run")["batch_id"])
        self.assertEqual((batch["missing_rate"], batch["quality_score"], batch["is_blocked"]), (50, 50, 1))
        self.post("/indicator-runs", "analyst", 400, **PERIOD)
        self.assertEqual(self.get("/etl-batches", "analyst", source_id=sid)["total"], 1)
        validated = self.post(f"/etl-batches/{batch['batch_id']}/validate", "analyst")
        issues = self.get("/quality-issues", "analyst", batch_id=batch["batch_id"])
        self.assertEqual(issues, validated["issues"])
        result = self.post(f"/quality-issues/{issues[0]['issue_id']}/resolve", "analyst",
                           handle_status=2, note="已人工核对")
        self.assertEqual(result["is_blocked"], 0)
        archive = self.get("/archives", "analyst", batch_no=batch["batch_no"])[0]
        self.assertEqual(len(archive["file_hash"]), 64)
        self.assertEqual(archive["batch"]["batch_id"], batch["batch_id"])
        self.post("/indicator-runs", "analyst", **PERIOD)

    def test_source_field_alias_obeys_bank_mask_policy(self):
        self.login("admin", "analyst")
        source = self.post("/data-sources", "admin", source_code="MASK-TEST", source_name="脱敏测试",
                           source_type="bank", company_id=1, endpoint="local://bank/2026-11",
                           field_map={"acct_no": "bank_account"})
        sid = source["source_id"]
        self.post("/data-permissions", "admin", role_code="analyst", company_id=1, source_id=sid,
                  field_name="bank_account", mask_rule="full_mask", access_scope="read")
        batch = self.post(f"/data-sources/{sid}/extract", "analyst")
        issues = self.get("/quality-issues", "analyst", batch_id=batch["batch_id"])
        self.assertTrue(issues)
        self.assertTrue(all(row["raw_payload"]["acct_no"] == "***" for row in issues))

    def upload(self, *, confirmed=True, payload=STATEMENT, expected=200, period="2025-12", kind="1"):
        return self.request("POST", "/statement-versions/upload", "analyst", expected,
            data={"company_id": "1", "stmt_type": kind, "period": period, "template_id": "1",
                  "confirm_new_version": str(confirmed).lower()},
            files={"file": ("statement.csv", payload.encode(), "text/csv")})

    def review(self, header):
        return self.post(f"/statement-versions/{header['header_id']}/reviews", "analyst",
                         revision=header["revision"], approved=True, review_note="人工核对")

    def reconcile(self, header):
        return self.post(f"/statement-versions/{header['header_id']}/reconcile", "analyst", revision=header["revision"])

    def test_cr01_candidate_correction_reconcile_and_activation(self):
        self.login("analyst", "ir")
        self.get("/statement-templates", "analyst")
        self.get("/account-mappings", "analyst", template_id=1)
        self.post("/account-mappings", "analyst", 409, template_id=1, source_account_name="销售收入", std_code="REV")
        self.post("/account-mappings", "analyst", template_id=2, source_account_name="销售收入", std_code="REV")
        pre = self.post("/statement-versions/precheck", "analyst", stmt_type=1, **PERIOD)
        self.assertTrue(pre["exists"])
        orig_header_id = pre["existing_versions"][0]["header_id"]
        self.upload(confirmed=False, expected=409)
        self.assertEqual(len(self.get("/statement-versions", "analyst", stmt_type=1, **PERIOD)), 1)
        uploaded = self.upload(payload=STATEMENT.replace("250000", "250100", 1))
        header = uploaded["header"]
        identity = header["header_id"]
        self.assertEqual((header["version"], header["is_active"], uploaded["low_confidence_count"]), ("V1.1", 0, 1))
        base = f"/statement-versions/{identity}"
        self.post(base + "/activate", "analyst", 400, revision=header["revision"])
        recon = self.reconcile(self.review(header))
        self.assertFalse(recon["passed"])
        self.assertTrue(any(abs(row["diff_value"] or 0) == 100 for row in recon["items"]))
        asset = next(row for row in uploaded["lines"] if row["account_code"] == "1999")
        path = base + f"/lines/{asset['stmt_id']}"
        self.put(path, "analyst", 409, amount=250000, revision=1)
        correction = self.put(path, "analyst", amount=250000, revision=recon["revision"])
        self.assertEqual((correction["is_reviewed"], correction["is_reconciled"]), (0, 0))
        reviewed = self.review({"header_id": identity, "revision": correction["revision"]})
        recon = self.reconcile(reviewed)
        self.assertTrue(recon["passed"])
        self.post(base + "/activate", "analyst", 409, revision=1)
        active = self.post(base + "/activate", "analyst", revision=recon["revision"], adjust_reason="复核后生效")
        self.assertEqual(active["previous_active_version"], "V1.0")
        self.assertEqual(self.db_sql("SELECT COUNT(*) FROM fin_statement_header WHERE company_id=1 AND stmt_type=1 "
                                     "AND period='2025-12' AND is_active=1"), [(1,)])
        self.put(path, "analyst", 400, amount=1, revision=recon["revision"] + 1)
        old = self.get(f"/statement-versions/{orig_header_id}", "analyst")
        self.put(f"/statement-versions/{orig_header_id}/lines/{old['lines'][0]['stmt_id']}", "analyst",
                 400, amount=1, revision=old["header"]["revision"])
        diffs = self.get("/statement-versions/diff", "analyst", left_header_id=orig_header_id, right_header_id=identity)
        self.assertTrue(any(row["account_code"] == "1999" for row in diffs["diffs"]))
        compare = self.get("/statement-versions/multi-period", "ir", company_id=1, stmt_type=1, periods="2024-12,2025-12")
        self.assertEqual(len(compare["periods"]), 2)
        self.assertNotIn("1122", {row["account_code"] for row in compare["rows"]})

    def test_concurrent_upload_version_uniqueness(self):
        self.login("analyst")
        with ThreadPoolExecutor(max_workers=2) as pool:
            futures = [pool.submit(self.upload) for _ in range(2)]
            versions = {future.result()["header"]["version"] for future in futures}
        self.assertEqual(versions, {"V1.1", "V1.2"})

    def test_new_period_requires_three_reports_and_checks_cross_period_cash(self):
        self.login("analyst")
        # Upload and activate 2026-07 first, then verify 2026-08 cross-period cash check
        for p in ("2026-07", "2026-08"):
            balance = self.review(self.upload(confirmed=False, period=p)["header"])
            if p == "2026-08":
                precheck = self.reconcile(balance)
                self.assertFalse(precheck["passed"])
                self.assertIn("RC-COMPLETE", {item["rule_code"] for item in precheck["items"]})
                balance = precheck["header"]
            profit = self.review(self.upload(confirmed=False, period=p, kind="2", payload=(
                "科目编码,金额\nREV,450\nCOGS,100\nOPEX,50\nINTEREST_EXP,10\nTAX_EXP,20\nNET_PROFIT,270\n"))["header"])
            cash = self.review(self.upload(confirmed=False, period=p, kind="3", payload=(
                "科目编码,金额\nOCF,100\nCAPEX,400\nFCF_FIN,300\n"))["header"])
            if p == "2026-08":
                self.post("/indicator-runs", "analyst", 400, company_id=1, period=p)
            for header in (balance, profit, cash):
                result = self.reconcile(header)
                self.assertTrue(result["passed"])
                if p == "2026-08":
                    self.assertTrue(any(row["rule_code"] == "RC-CASH-CHANGE" and row["diff_value"] == 0
                                        for row in result["items"]))
                self.post(f"/statement-versions/{header['header_id']}/activate", "analyst", revision=result["revision"])
        self.assertGreater(self.post("/indicator-runs", "analyst", company_id=1, period="2026-08")["count"], 0)

    def test_indicators_and_risk_lifecycle(self):
        self.login("cfo", "analyst", "ir")
        self.get("/indicator-definitions", "analyst", category="profitability")
        definition = {"ind_code": "DIV_ZERO", "ind_name": "测试零分母", "ind_category": "operation",
                      "formula_expr": "REV / 0", "formula_desc": "", "unit": "倍", "is_external_visible": 0}
        self.post("/indicator-definitions", "analyst", 400, **(definition | {"formula_expr": "UNKNOWN / REV"}))
        self.post("/indicator-definitions", "analyst", **definition)
        calculations = self.get("/indicators", "analyst", **PERIOD)
        items = {row["ind_code"]: row for row in calculations["items"]}
        self.assertEqual(set(row["ind_category"] for row in items.values()),
                         {"solvency", "profitability", "operation", "growth", "cashflow"})
        # CATL 2025-12 real gross margin is 26.27%
        self.assertAlmostEqual(items["GROSS_MARGIN"]["value"], 26.27, places=1)
        self.assertIsNotNone(items["RND_RATIO"]["value"])
        self.assertIsNotNone(items["OCF_TO_PROFIT"]["value"])
        self.assertIsNotNone(items["ASSET_TURNOVER"]["value"])
        self.assertIsNone(items["DIV_ZERO"]["value"])
        self.assertNotIn("DIV_ZERO", {row["ind_code"] for row in self.get("/indicators", "ir", **PERIOD)["items"]})
        self.assertEqual(self.post("/indicator-runs", "analyst", **PERIOD)["count"], len(items))
        self.get("/alert-rules", "cfo")
        rule = self.post("/alert-rules", "cfo", rule_code="TEST-FIN", rule_name="测试毛利率", rule_category="indicator",
                         ind_code="GROSS_MARGIN", condition_expr="value < 30", alert_level=2, owner_id=1)
        raised = self.post("/alerts/evaluate", "analyst", **PERIOD)
        alert = next(row for row in raised["alerts"] if row["rule_id"] == rule["rule_id"])
        self.assertEqual(alert["short_name"], "宁德时代")
        self.assertEqual(self.post("/alerts/evaluate", "analyst", **PERIOD)["triggered_count"], 0)
        path = f"/alerts/{alert['alert_id']}"
        self.post(path + "/assign", "cfo", owner_id=1, note="跟进")
        self.assertTrue(any(alert["alert_no"] in row["content"] for row in self.get("/announcements", "analyst")))
        self.db_sql("UPDATE risk_alert SET due_at='2026-10-01 00:00:00' WHERE alert_id=?", (alert["alert_id"],))
        self.post("/alerts/evaluate", "analyst", **PERIOD)
        self.post(path + "/close", "analyst", 400, handle_note="")
        closed = self.post(path + "/close", "analyst", handle_note="已复核")
        self.assertEqual([row["action"] for row in closed["timeline"]], ["trigger", "assign", "escalate", "close"])
        self.assertGreater(self.get("/alerts", "cfo", status=2)["total"], 0)
        score = self.get("/risk-scores", "cfo", **PERIOD)
        self.assertIsNotNone(score["total_score"])
        self.assertEqual(set(score["dimension_detail"]), {"solvency", "profitability", "operation", "growth", "cashflow"})

    def test_legacy_three_dim_risk_weights_migration_and_custom_preservation(self):
        import json
        from fastapi.testclient import TestClient
        from sqlalchemy import URL
        from app.core.config import Settings
        from app.main import create_app

        # 1) Legacy 30/30/40 default + 93.96 record + extra business data (untouched migration state) -> migrates once to 5-dim 87.63
        self.db_sql("DELETE FROM fas_runtime_state WHERE kind='migration' AND key='risk_weights_v2'")
        self.db_sql(
            "UPDATE sys_param SET param_value=? WHERE param_code='risk.score_weights'",
            ('{"solvency":30,"profitability":30,"cashflow":40}',),
        )
        old_detail = json.dumps({
            "solvency": {"weight": 0.3, "score": 79.88, "contribution": 23.96},
            "profitability": {"weight": 0.3, "score": 100.0, "contribution": 30.0},
            "cashflow": {"weight": 0.4, "score": 100.0, "contribution": 40.0},
        })
        self.db_sql(
            "UPDATE risk_score_record SET total_score=93.96, dimension_detail=? WHERE company_id=1 AND period='2025-12'",
            (old_detail,),
        )
        self.db_sql(
            "INSERT INTO sys_announcement (notice_type, title, content, target_scope, status, publisher_id, published_at, created_at) "
            "VALUES ('business', 'KEEP-BIZ-ROW', 'keep me', 'all', 1, 5, '2026-12-10 09:00:00', '2026-12-10 09:00:00')"
        )

        migrated_app = create_app(Settings(
            database_url=URL.create("sqlite", database=str(self.db_path)),
            jwt_secret="tests-only-signing", credential_secret="tests-only-vault",
            demo_captcha=True, scheduler_seconds=0,
        ))
        with TestClient(migrated_app) as client:
            tok = self.client  # reuse login helper via direct token on new app
            cap = client.get("/api/v1/auth/captcha").json()["data"]
            login_res = client.post("/api/v1/auth/login", json={
                "username": "cfo01", "password": "Demo2026",
                "captcha_id": cap["captcha_id"], "captcha_code": "1024",
            }).json()["data"]["access_token"]
            hdr = {"Authorization": f"Bearer {login_res}"}
            score = client.get("/api/v1/risk-scores", params=PERIOD, headers=hdr).json()["data"]
            self.assertAlmostEqual(score["total_score"], 87.63, places=2)
            self.assertEqual(set(score["dimension_detail"]), {"solvency", "profitability", "operation", "growth", "cashflow"})
            ov = client.get("/api/v1/overview", params={"period": "2025-12", "report_type": "FY"}).json()["data"]
            catl = next(c for c in ov["companies"] if c["company_id"] == 1)
            self.assertAlmostEqual(catl["risk_score"]["total_score"], 87.63, places=2)
            # Business rows preserved
            kept = self.db_sql("SELECT title FROM sys_announcement WHERE title='KEEP-BIZ-ROW'")
            self.assertEqual(len(kept), 1)

            # 2) User explicitly sets valid 30/30/40 via parameter API -> 93.96 and must survive restart
            adm_cap = client.get("/api/v1/auth/captcha").json()["data"]
            adm_tok = client.post("/api/v1/auth/login", json={
                "username": "admin01", "password": "Demo2026",
                "captcha_id": adm_cap["captcha_id"], "captcha_code": "1024",
            }).json()["data"]["access_token"]
            explicit_30_30_40 = '{"solvency":30,"profitability":30,"cashflow":40}'
            put_res = client.put("/api/v1/parameters/risk.score_weights",
                                 json={"param_value": explicit_30_30_40, "change_reason": "人工切回三维口径"},
                                 headers={"Authorization": f"Bearer {adm_tok}"})
            self.assertEqual(put_res.status_code, 200)
            self.assertEqual(put_res.json()["data"]["updated_by"], 5)
            score_mid = client.get("/api/v1/risk-scores", params=PERIOD, headers=hdr).json()["data"]
            self.assertAlmostEqual(score_mid["total_score"], 93.96, places=2)

        # Restart again and verify explicit 30/30/40 user config is NOT overwritten back to 5-dim
        custom_app = create_app(Settings(
            database_url=URL.create("sqlite", database=str(self.db_path)),
            jwt_secret="tests-only-signing", credential_secret="tests-only-vault",
            demo_captcha=True, scheduler_seconds=0,
        ))
        with TestClient(custom_app) as client2:
            cap2 = client2.get("/api/v1/auth/captcha").json()["data"]
            cfo_tok2 = client2.post("/api/v1/auth/login", json={
                "username": "cfo01", "password": "Demo2026",
                "captcha_id": cap2["captcha_id"], "captcha_code": "1024",
            }).json()["data"]["access_token"]
            score2 = client2.get("/api/v1/risk-scores", params=PERIOD, headers={"Authorization": f"Bearer {cfo_tok2}"}).json()["data"]
            self.assertEqual(set(score2["dimension_detail"]), {"solvency", "profitability", "cashflow"})
            self.assertAlmostEqual(score2["total_score"], 93.96, places=2)
