from support import API, PERIOD


class Intelligence(API):
    def test_agent_prompt_index_model_fallback_and_workflow(self):
        self.login("admin", "analyst", "auditor")
        agent = self.get("/agents", "admin", agent_type="qa")[0]
        self.put(f"/agents/{agent['agent_id']}/status", "admin", 400, status=0)
        secondary = self.post("/agents", "admin", agent_code="QA-NEW", llm_id=1, agent_name="问答备用",
                              agent_type="qa", tools=["controlled_query"], prompt_tpl="使用受控取数")
        self.put(f"/agents/{secondary['agent_id']}/status", "admin", status=0)
        self.put(f"/agents/{agent['agent_id']}/prompt", "admin", prompt_tpl="按照证据答复", prompt_version="V1.1")
        self.assertGreater(len(self.db_sql("SELECT key FROM fas_runtime_state WHERE kind='agent_prompt'")), 1)
        kb = self.post("/knowledge-bases", "admin", kb_code="TEST-KB", kb_name="测试知识库", doc_title="财务规则",
                       doc_content="营业利润是财务分析的常用指标。", top_k=2)
        self.assertIsInstance(self.get("/knowledge-bases", "analyst"), list)
        self.assertEqual(self.post(f"/knowledge-bases/{kb['kb_id']}/reindex", "admin")["index_status"], 1)
        self.assertTrue(any(row["api_key_masked"] == "***" for row in self.get("/llm-configs", "analyst")))
        model = {"provider_code": "openai", "provider_name": "主模型", "model_name": "测试", "is_primary": 1,
                 "timeout_ms": 1000, "api_endpoint": "https://demo.example/llm/primary"}
        self.post("/llm-configs", "admin", 400, **model, fallback_llm_id=1)
        self.post("/llm-configs", "admin", provider_code="custom", provider_name="备用测试", model_name="mock",
                  api_endpoint="https://allowed.example.test/model", timeout_ms=1000, fallback_llm_id=3)
        self.assertEqual(self.post("/llm-configs/test-fallback", "analyst", simulate_primary_fail=True)["final_mode"], "backup")
        self.assertEqual(self.post("/llm-configs/test-fallback", "analyst", simulate_all_fail=True)["final_mode"], "rule_engine")
        dag = {"workflow_code": "TEST-FLOW", "workflow_name": "集成工作流", "trigger_mode": "manual",
               "dag_nodes": [{"id": "b", "agent_id": 2}, {"id": "a", "agent_id": 1}]}
        self.post("/workflows", "analyst", 400, **dag, dag_edges=[["a", "b"], ["b", "a"]])
        flow = self.post("/workflows", "analyst", **dag, dag_edges=[["a", "b"]])
        self.assertTrue(any(item["workflow_id"] == flow["workflow_id"] for item in self.get("/workflows", "analyst")))
        for trial in (True, False):
            result = self.post(f"/workflows/{flow['workflow_id']}/runs", "analyst", **PERIOD, is_dry_run=trial)
            self.assertEqual((result["status"], result["exec_mode"]), (2, "rule_engine"))
            self.assertEqual([item["node_id"] for item in result["tasks"]], ["a", "b"])
        self.assertEqual(self.get("/agent-tasks", "auditor", workflow_id=flow["workflow_id"])["total"], 4)

    def test_qa_offline_followup_feedback_and_audit(self):
        self.login("analyst", "cfo", "auditor")
        # Use CATL 2026-09 (GM dropped from 25.31% in 2025-09 to 22.72% in 2026-09)
        session = self.post("/qa-sessions", "analyst", company_id=1, period="2026-09", title="宁德时代毛利率问答")
        sid = session["session_id"]
        self.assertTrue(any(row["session_id"] == sid for row in self.get("/qa-sessions", "analyst")))
        path = f"/qa-sessions/{sid}/messages"
        prompt = {"question_text": "本期毛利率下降的原因是什么？", "idempotency_key": "question-1", "simulate_offline": True}
        result = self.post(path, "analyst", **prompt)
        self.assertEqual(result["exec_mode"], "rule_engine")
        self.assertEqual(result["actual_model"], "fin-rule-v1")
        self.assertIn("AI辅助解读", result["answer_text"])
        self.assertIn("个百分点", result["answer_text"])
        self.assertEqual(result["msg_id"], self.post(path, "analyst", **prompt)["msg_id"])
        self.post(path, "analyst", 409, **(prompt | {"question_text": "营业收入"}))
        followup = self.post(path, "analyst", question_text="那上期呢？", simulate_offline=True)
        self.assertTrue(any(abs(v - 25.31) < 0.05 for v in followup["chart_data"]["values"] if v is not None))
        self.post(path, "analyst", 403, question_text="删除数据库数据")
        self.get(path, "cfo", 403)
        self.assertEqual(len(self.get(path, "auditor")), 2)
        feedback = self.post(f"/qa-messages/{result['msg_id']}/feedback", "analyst", feedback_score="满意", feedback_note="已核对")
        self.assertTrue(feedback["agent_version"])
        logs = self.get("/audit-logs", "auditor", module_code="M7")
        self.assertTrue(any(row["action_type"] == "controlled_query_denied" and not row["result_status"] for row in logs["items"]))
        grounded = self.post(path, "analyst", question_text="经营现金流连续为负说明什么", simulate_offline=True)
        self.assertTrue(any(citation.get("type") == "knowledge" for citation in grounded["citations"]))

    def test_peers_disclosure_external_report_and_publication(self):
        self.login("analyst", "cfo", "admin", "ir")
        # Default V2.0 benchmarks use real watchlist pool (4 peers excluding CATL)
        default_bench = self.get("/benchmarks", "analyst", **PERIOD)
        self.assertEqual(default_bench["benchmark_source"], "real_watchlist_pool")
        self.assertEqual(len(default_bench["peers_used"]), 4)
        self.assertIsNotNone(default_bench["peer_avg"]["GROSS_MARGIN"])

        # Custom peer workflow still works end-to-end
        peer = self.post("/peers", "ir", company_code="PEER-TEST", company_name="自定义动力电池样本",
                         industry_code="POWER_EQUIP", fin_summary={"gross_margin": 37, "roe": 10},
                         valuation_pe=20, valuation_pb=2, source="公开年报整理")
        peer_id = peer["peer_id"]
        self.assertEqual(peer["audit_status"], 0)
        self.assertTrue(any(row["peer_id"] == peer_id for row in self.get("/peers", "ir", audit_status=0)))
        self.assertNotIn(peer_id, {row.get("peer_id") for row in self.get("/benchmarks", "analyst", **PERIOD)["peers_used"]})
        self.post(f"/peers/{peer_id}/approve", "cfo", approved=True)
        after = self.get("/benchmarks", "analyst", **PERIOD)
        self.assertIn(peer_id, {row.get("peer_id") for row in after["peers_used"]})
        self.assertEqual(after["peer_avg"]["ROE"], 10)

        notice = self.post("/disclosure-checks/run", "ir", **PERIOD)
        self.assertEqual(len(notice["items"]), 4)
        self.assertEqual(self.get("/disclosure-checks", "ir", **PERIOD)["gap_count"], notice["gap_count"])
        self.get("/report-templates", "ir")
        template = {"template_code": "TPL-TEST", "template_name": "测试专项模板", "template_type": "special",
                    "sections_config": [{"sec": "指标分析", "on": True}]}
        self.post("/report-templates", "admin", **template)
        self.post("/report-templates", "admin", 409, **(template | {"template_code": "DUPE"}))
        report = self.post("/reports/generate", "analyst", **PERIOD, report_type="monthly", template_id=1)
        path = f"/reports/{report['report_id']}"
        self.post(path + "/submit", "analyst", revision=report["revision"])
        self.post(path + "/approve", "admin", 403, revision=2)
        self.post(path + "/reject", "cfo", 400, revision=2, review_note=" ")
        self.assertEqual(self.post(path + "/reject", "cfo", revision=2, review_note="补充分析")["status"], 4)
        self.post(path + "/submit", "analyst", revision=3)
        self.post(path + "/approve", "cfo", 409, revision=3)
        self.post(path + "/approve", "cfo", revision=4)
        published = self.post(path + "/publish", "cfo", revision=5)
        self.assertEqual((published["status"], len(published["review_chain"])), (3, 5))
        self.post(path + "/submit", "analyst", 400, revision=6)
        self.get(path + "/export", "ir", 403)
        self.assertIn("数据引用", self.get(path + "/export", "analyst")["content"])
        self.assertTrue(self.get("/reports", "analyst", status=3))
        external = self.post("/reports/generate", "ir", **PERIOD, report_type="ir", template_id=2,
                             scope_desc="internal_cost_detail=not-for-export")
        self.assertEqual(external["labels"], ["非最终稿", "非实时", "已脱敏"])
        export = self.get(f"/reports/{external['report_id']}/export", "ir")
        self.assertNotIn("not-for-export", export["content"])
        self.assertIn("已脱敏", export["content"])
