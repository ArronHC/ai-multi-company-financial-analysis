import hashlib
import os
import shutil
import sqlite3
import tempfile
import unittest
from pathlib import Path
from uuid import uuid4

from fastapi.testclient import TestClient
from sqlalchemy import URL
from sqlalchemy.engine import make_url

from app.core.config import Settings
from app.main import create_app

ROOT = Path(__file__).resolve().parents[2]
BASELINE = ROOT / "data/ai_fas_real.db"
SPEC = ROOT / "docs/hld/接口契约_API_Contract.md"
PG_BASELINE = ROOT / "docs/db_design/sql/ai_fas_pg14.sql"
PERIOD = {"company_id": 1, "period": "2025-12"}
ROLES = dict(analyst="analyst01", cfo="cfo01", ir="ir01", auditor="audit01", admin="admin01")


def temporary_database(test):
    admin_url = os.getenv("FAS_TEST_PG_ADMIN_URL")
    if not admin_url:
        tmp = tempfile.TemporaryDirectory()
        test.addCleanup(tmp.cleanup)
        test.db_path = Path(tmp.name) / "test.sqlite"
        shutil.copyfile(BASELINE, test.db_path)
        return URL.create("sqlite", database=str(test.db_path))

    import psycopg
    from psycopg import sql

    url = make_url(admin_url).set(drivername="postgresql")
    server = url.render_as_string(hide_password=False)
    name = "fas_test_" + uuid4().hex[:16]
    with psycopg.connect(server, autocommit=True) as connection:
        connection.execute(sql.SQL("CREATE DATABASE {}").format(sql.Identifier(name)))

    def cleanup():
        with psycopg.connect(server, autocommit=True) as connection:
            connection.execute(sql.SQL("DROP DATABASE {} WITH (FORCE)").format(sql.Identifier(name)))

    test.addCleanup(cleanup)
    target = url.set(database=name)
    with psycopg.connect(target.render_as_string(hide_password=False), autocommit=True) as connection:
        connection.execute(PG_BASELINE.read_text(encoding="utf-8-sig"))
    return target


class API(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.digest = hashlib.sha256(BASELINE.read_bytes()).digest()

    @classmethod
    def tearDownClass(cls):
        assert hashlib.sha256(BASELINE.read_bytes()).digest() == cls.digest

    def setUp(self):
        self.db_path = None
        self.app = create_app(Settings(database_url=temporary_database(self), jwt_secret="tests-only-signing",
                                       credential_secret="tests-only-vault", demo_captcha=True, scheduler_seconds=0,
                                       allowed_hosts=frozenset({"127.0.0.1"})))
        self.client = TestClient(self.app)
        self.client.__enter__()
        self.addCleanup(self.client.__exit__, None, None, None)
        self.tokens = {}

    def request(self, method, path, role=None, expected=200, **kwargs):
        headers = kwargs.pop("headers", {})
        if role is not None:
            headers["Authorization"] = "Bearer " + self.tokens[role]
        url = path if path == "/health" else "/api/v1" + path
        response = self.client.request(method, url, headers=headers, **kwargs)
        self.assertEqual(response.status_code, expected, f"{method} {path} {response.text[:700]}")
        self.assertTrue(response.headers.get("X-Request-Id"))
        envelope = response.json()
        self.assertEqual(set(envelope), {"code", "message", "data"})
        self.assertEqual(envelope["code"], expected)
        if expected != 200:
            self.assertIsNone(envelope["data"])
            self.assertNotIn("Traceback", response.text)
            return envelope["message"]
        return envelope["data"]

    def get(self, path, role=None, expected=200, **params):
        return self.request("GET", path, role, expected, params=params)

    def post(self, path, role=None, expected=200, **body):
        return self.request("POST", path, role, expected, json=body or None)

    def put(self, path, role, expected=200, **body):
        return self.request("PUT", path, role, expected, json=body)

    def login(self, *roles, username=None, password="Demo2026", expected=200):
        for role in roles:
            challenge = self.get("/auth/captcha")
            result = self.post("/auth/login", expected=expected, username=username or ROLES[role],
                               password=password, captcha_id=challenge["captcha_id"], captcha_code=challenge["code_preview"])
            if expected == 200:
                self.tokens[role] = result["access_token"]
        return result["user"] if expected == 200 else result

    def db_sql(self, query, values=()):
        if self.db_path is not None:
            connection = sqlite3.connect(self.db_path)
            try:
                connection.execute("PRAGMA foreign_keys = ON")
                rows = connection.execute(query, values).fetchall()
                connection.commit()
                return rows
            finally:
                connection.close()
        with self.app.state.db.engine.begin() as connection:
            result = connection.exec_driver_sql(query.replace("?", "%s"), values)
            return result.fetchall() if result.returns_rows else []
