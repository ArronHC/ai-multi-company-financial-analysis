import re
import time

from app.core.security import read_token
from app.models.database import Repository
from support import API, PERIOD, ROLES, SPEC

V2_ROUTES = {
    ("GET", "/api/v1/companies"),
    ("POST", "/api/v1/companies"),
    ("PUT", "/api/v1/companies/{company_id}"),
    ("GET", "/api/v1/overview"),
    ("GET", "/api/v1/comparisons"),
    ("POST", "/api/v1/data-sources/sync-public"),
}


class Administration(API):
    def test_contract_routes_health_and_validation(self):
        spec = set(re.findall(r"`(GET|POST|PUT) (/api/v1/[^ `]+)`", SPEC.read_text(encoding="utf-8")))
        actual = {(method.upper(), path) for path, ops in self.app.openapi()["paths"].items()
                  if path.startswith("/api/v1/") for method in ops}
        self.assertGreater(len(spec), 90)
        self.assertTrue(spec <= actual, f"Missing V1.1 routes: {spec - actual}")
        self.assertTrue(V2_ROUTES <= actual, f"Missing V2.0 routes: {V2_ROUTES - actual}")
        self.assertEqual(self.get("/health"), {"status": "healthy"})
        self.get("/bad-path", expected=404)
        self.login("admin")
        self.get("/users", "admin", expected=422, page_size=101)
        if self.db_path:
            with self.app.state.db.engine.connect() as connection:
                self.assertEqual(connection.exec_driver_sql("PRAGMA foreign_keys").scalar(), 1)

    def test_lockout_captcha_replay_and_logout(self):
        cap = self.get("/auth/captcha")
        body = {"username": "analyst01", "password": "Demo2026", "captcha_id": cap["captcha_id"]}
        self.post("/auth/login", expected=400, captcha_code="1111", **body)
        self.post("/auth/login", expected=400, captcha_code="1024", **body)
        for count in range(1, 6):
            self.login("analyst", password="wrong-password", expected=429 if count == 5 else 401)
        self.login("analyst", expected=429)
        failures, unlock = self.db_sql("SELECT fail_count, locked_until FROM sys_user WHERE user_id=1")[0]
        self.assertEqual(failures, 5)
        self.assertIsNotNone(unlock)
        self.db_sql("UPDATE sys_user SET locked_until='2026-10-01 00:00:00' WHERE user_id=1")
        self.login("analyst")
        self.post("/auth/logout", "analyst")
        self.get("/auth/me", "analyst", expected=401)

    def test_role_scope_and_audit(self):
        for role in ROLES:
            self.assertEqual(self.login(role)["company_ids"], [1, 2, 3, 4, 5])
        self.post("/reports/1/publish", "admin", 403, revision=1)
        self.get("/statement-versions", "analyst", 403, company_id=999)
        self.post("/data-sources/1/extract", "auditor", 403)
        self.get("/audit-logs", "analyst", 403)
        self.put("/users/1/role", "admin", role_code="ir", company_ids=[1])
        self.get("/auth/me", "analyst", 401)
        self.assertEqual(self.login("analyst")["role_code"], "ir")
        self.get("/statement-versions", "analyst", 403, company_id=2)
        data = self.get("/audit-logs", "auditor", page_size=100)
        self.assertGreaterEqual(sum(not row["result_status"] for row in data["items"]), 4)
        self.assertIn("publish", self.get("/audit-logs/export", "auditor")["content"])

    def test_server_side_idle_expiration(self):
        self.login("analyst")
        settings = self.app.state.settings
        claims = read_token(settings, self.tokens["analyst"])
        db = self.app.state.db
        with db.session() as session:
            repo = Repository(db, session)
            repo.save_state("token", claims["jti"], {"last_seen": int(time.time()) - settings.idle_seconds,
                                                     "expires": claims["exp"]})
            session.commit()
        self.get("/auth/me", "analyst", 401)

    def test_user_department_roles_and_mask_policy(self):
        self.login("admin", "cfo")
        cap = self.get("/auth/captcha")
        registered = self.post("/auth/register", username="fresh", password="FreshPass123",
                               confirm_password="FreshPass123", email="fresh@example.test",
                               captcha_id=cap["captcha_id"], captcha_code="1024")
        self.assertEqual(registered["role_code"], "analyst")
        self.assertEqual(self.login("fresh", username="fresh", password="FreshPass123")["company_ids"], [])
        self.post("/auth/reset-password", email="fresh@example.test")
        self.get("/departments", "fresh")
        department = self.post("/departments", "admin", dept_code="DEPT-TEST", dept_name="测试")
        user = self.post("/users", "admin", username="staff", real_name="测试人员", role_code="analyst",
                         dept_id=department["dept_id"], password="StaffPass123")
        self.assertNotIn("password_hash", user)
        seed = {"real_name": "测试", "dept_code": "DEPT-TEST", "role_code": "auditor"}
        imported = self.post("/users/import", "admin", rows=[seed | {"username": name} for name in ("staff", "other_staff")])
        self.assertEqual((imported["created_count"], len(imported["skipped"])), (1, 1))
        self.assertEqual(self.get("/users", "admin", keyword="staff")["total"], 2)
        self.put(f"/departments/{department['dept_id']}/status", "admin", 400, status=0)
        self.put(f"/users/{user['user_id']}/status", "admin", status=0)
        self.assertIsInstance(self.get("/roles", "cfo")[0]["permissions"], dict)
        self.put("/roles/cfo", "admin", permissions={"GET /api/v1/alerts": False})
        self.get("/auth/me", "cfo", 401)
        self.login("cfo")
        self.get("/alerts", "cfo", 403)
        policy = self.post("/data-permissions", "admin", role_code="analyst", company_id=1,
                         field_name="bank_account", mask_rule="keep_last4", access_scope="read")
        self.assertEqual(policy["preview_masked"], "***1234")
        self.assertTrue(self.get("/data-permissions", "admin"))

    def test_dashboard_notice_parameters_and_dictionary(self):
        self.login("analyst", "cfo", "admin")
        basic = self.get("/dashboard", **PERIOD)
        self.assertTrue(basic["has_data"])
        self.assertEqual(basic["active_alerts"], [])
        self.assertEqual(len(basic["companies"]), 5)
        self.assertIn("2025-12", basic["available_periods"])
        self.assertIn("2026-09", basic["available_periods"])
        # Public access to another real company (Moutai = 3)
        moutai_dash = self.get("/dashboard", company_id=3, period="2025-12")
        self.assertTrue(moutai_dash["has_data"])
        self.assertEqual(moutai_dash["company"]["stock_code"], "600519.SH")
        empty = self.get("/dashboard", "cfo", company_id=1, period="2099-12")
        self.assertEqual((empty["has_data"], empty["metrics"]), (False, []))
        notice = self.post("/announcements", "admin", notice_type="task", title="仅本人",
                           content="个人任务", target_scope="user", target_user_id=1)
        public = self.get("/announcements")
        analyst = self.get("/announcements", "analyst")
        cfo = self.get("/announcements", "cfo")
        self.assertNotIn(notice["notice_id"], {row["notice_id"] for row in public + cfo})
        self.assertTrue(any(row["notice_id"] == notice["notice_id"] and not row["is_read"] for row in analyst))
        self.assertGreater(self.post("/notifications/read-all", "analyst")["marked_count"], 0)
        self.assertEqual(self.post("/notifications/read-all", "analyst")["marked_count"], 0)
        self.assertEqual(self.get("/dashboard", "analyst", **PERIOD)["unread_count"], 0)
        self.get("/parameters", "cfo")
        self.put("/parameters/quality.missing_threshold", "cfo", 400, param_value="55", change_reason="测试")
        self.put("/parameters/quality.missing_threshold", "cfo", param_value=2, change_reason="测试")
        logs = self.get("/audit-logs", "cfo", module_code="M10")
        self.assertTrue(any(row["action_type"] == "parameter_change" and row["before_val"]["param_value"] == "1.0"
                            for row in logs["items"]))
        dictionary = self.get("/dictionaries", "analyst", dict_type="industry", only_active=True)
        power_equip = next(row for row in dictionary if row["item_code"] == "POWER_EQUIP")
        self.put(f"/dictionaries/{power_equip['dict_id']}/status", "admin", 400, status=0)
        new = {"dict_type": "industry", "item_code": "TEST_IND", "item_name": "新测试行业", "status": 1}
        item = self.post("/dictionaries", "admin", **new)
        self.post("/dictionaries", "admin", 409, **(new | {"item_code": "DUPLICATE"}))
        self.assertEqual(self.put(f"/dictionaries/{item['dict_id']}/status", "admin", status=0)["status"], 0)
