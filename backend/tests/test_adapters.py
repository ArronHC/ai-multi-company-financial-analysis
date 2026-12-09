import json
import threading
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

from support import API, PERIOD


class Upstream(BaseHTTPRequestHandler):
    def log_message(self, _format, *_args):
        pass

    def send_json(self, status, document):
        payload = json.dumps(document).encode()
        self.send_response(status)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(payload)))
        self.end_headers()
        self.wfile.write(payload)

    def do_GET(self):
        if self.path == "/data" and self.headers.get("Authorization") == "Bearer etl-test-key":
            self.send_json(200, {"rows": [{"subject": "6001", "total": 75, "period": "2025-12"}]})
        else:
            self.send_json(401, {"error": "unauthorized"})

    def do_POST(self):
        payload = json.loads(self.rfile.read(int(self.headers["Content-Length"])))
        if self.path == "/primary":
            self.send_json(503, {"error": "unavailable"})
        elif self.path == "/backup" and self.headers.get("Authorization") == "Bearer backup-test-key":
            if "毛利率" in payload["messages"][-1]["content"]:
                self.send_json(200, {"choices": [{"message": {"content": "来自 HTTP 备用模型的验证答复"}}],
                                     "usage": {"total_tokens": 25}})
            else:
                self.send_json(422, {"error": "missing evidence"})
        else:
            self.send_json(401, {"error": "unauthorized"})


class Adapters(API):
    def test_real_http_etl_and_model_backup_with_loopback_fixture(self):
        server = ThreadingHTTPServer(("127.0.0.1", 0), Upstream)
        self.addCleanup(server.server_close)
        thread = threading.Thread(target=server.serve_forever, daemon=True)
        thread.start()
        self.addCleanup(thread.join, 2)
        self.addCleanup(server.shutdown)
        endpoint = f"http://127.0.0.1:{server.server_port}"
        self.login("admin", "analyst")
        source = self.post("/data-sources", "admin", source_code="HTTP-TEST", source_name="HTTP采集",
                           source_type="public_api", company_id=1, endpoint=endpoint + "/data", token="etl-test-key",
                           field_map={"subject": "account_code", "total": "amount"})
        sid = source["source_id"]
        self.assertTrue(self.post(f"/data-sources/{sid}/test", "admin")["connected"])
        result = self.post(f"/data-sources/{sid}/extract", "analyst")
        self.assertEqual((result["success_rows"], result["quality_score"]), (1, 100))

        backup = self.post("/llm-configs", "admin", provider_code="qwen", provider_name="备用测试",
                           model_name="http-backup", api_endpoint=endpoint + "/backup", api_key="backup-test-key",
                           is_primary=0, fallback_llm_id=3, timeout_ms=2000)
        primary = self.post("/llm-configs", "admin", provider_code="openai", provider_name="主模型测试",
                            model_name="http-primary", api_endpoint=endpoint + "/primary", api_key="primary-test-key",
                            is_primary=1, fallback_llm_id=backup["llm_id"], timeout_ms=2000)
        self.assertEqual(primary["api_key_masked"], "***")
        session = self.post("/qa-sessions", "analyst", **PERIOD)
        answer = self.post(f"/qa-sessions/{session['session_id']}/messages", "analyst", question_text="本期毛利率是多少？")
        self.assertEqual((answer["exec_mode"], answer["actual_model"]), ("backup", "http-backup"))
        self.assertIn("来自 HTTP 备用模型", answer["answer_text"])
        self.assertNotIn("backup-test-key", str(answer))
