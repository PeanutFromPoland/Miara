import os
import time
import unittest
import uuid
from datetime import timedelta
from threading import Event
from unittest.mock import patch

from fastapi.testclient import TestClient
from sqlalchemy import create_engine
from sqlalchemy.orm import sessionmaker
from sqlalchemy.schema import CreateSchema, DropSchema

from app import main
from app.db import Base, engine, get_db
from app.models import Account, RecipeSource, RecipeVersion, SearchRequest, now_utc


@unittest.skipUnless(os.environ.get("MIARA_RUN_QUEUE_INTEGRATION") == "1", "requires disposable PostgreSQL")
class SearchQueueTests(unittest.TestCase):
    def setUp(self):
        namespace = f"miara_queue_{uuid.uuid4().hex}"
        with engine.begin() as connection:
            connection.execute(CreateSchema(namespace))
        self.addCleanup(self.drop_namespace, namespace)
        isolated = create_engine(engine.url, connect_args={"options": f"-csearch_path={namespace}"})
        self.addCleanup(isolated.dispose)
        Base.metadata.create_all(isolated)
        sessions = sessionmaker(bind=isolated)

        def db_override():
            with sessions() as db:
                yield db

        worker_db = patch.object(main, "SessionLocal", sessions)
        worker_db.start()
        self.addCleanup(worker_db.stop)
        main.app.dependency_overrides[get_db] = db_override
        self.addCleanup(main.app.dependency_overrides.pop, get_db)

    def drop_namespace(self, namespace):
        with engine.begin() as connection:
            connection.execute(DropSchema(namespace, cascade=True))

    def test_bounded_fifo_queue_cancellation_expiry_and_retry(self):
        first_running = Event()
        release_first = Event()
        calls = []

        def discover(criteria, timeout):
            label = criteria["dish_name"]
            calls.append(label)
            if label == "first":
                first_running.set()
                if not release_first.wait(timeout=8):
                    raise RuntimeError("Timed out waiting for the fixture")
            return {"results": [], "warnings": []}

        with (
            patch.object(main.settings, "recipe_source_terms_confirmed", True),
            patch.object(main, "discover_metadata", side_effect=discover),
            TestClient(main.app) as api,
        ):
            registered = api.post("/v1/auth/register", json={
                "email": f"queue-{uuid.uuid4().hex}@example.org",
                "password": "Local-Queue-Test-Password!",
            })
            self.assertEqual(201, registered.status_code, registered.text)
            authorization = {"Authorization": f"Bearer {registered.json()['access_token']}"}

            def submit(label, operation=None):
                return api.post("/v1/recipe-searches", json={"dish_name": label}, headers={
                    **authorization, "Idempotency-Key": operation or str(uuid.uuid4()),
                })

            def status(search_id):
                result = api.get(f"/v1/recipe-searches/{search_id}", headers=authorization)
                self.assertEqual(200, result.status_code, result.text)
                return result.json()

            first_operation = str(uuid.uuid4())
            try:
                first = submit("first", first_operation)
                self.assertEqual(202, first.status_code, first.text)
                self.assertTrue(first_running.wait(timeout=5))
                self.assertEqual("running", status(first.json()["search_id"])["status"])
                queued = [submit(label) for label in ("second", "third", "expired")]
                for result in queued:
                    self.assertEqual(202, result.status_code, result.text)
                    self.assertEqual("pending", status(result.json()["search_id"])["status"])

                self.assertEqual(first.json(), submit("first", first_operation).json())
                waiting_operation = str(uuid.uuid4())
                rejected = submit("last", waiting_operation)
                self.assertEqual(429, rejected.status_code, rejected.text)
                self.assertEqual("SEARCH_QUEUE_FULL", rejected.json()["code"])
                self.assertEqual("3", rejected.headers["Retry-After"])

                second, third, expired = [result.json()["search_id"] for result in queued]
                cancelled = api.post(f"/v1/recipe-searches/{third}/cancel", headers={
                    **authorization, "Idempotency-Key": str(uuid.uuid4()),
                })
                self.assertEqual((200, "cancelled"), (cancelled.status_code, cancelled.json()["status"]))
                latest = submit("last", waiting_operation)
                self.assertEqual(202, latest.status_code, latest.text)
                with main.SessionLocal.begin() as db:
                    db.get(SearchRequest, expired).deadline_at = now_utc() - timedelta(seconds=1)
                result = status(expired)
                self.assertEqual(("failed", "SEARCH_TIMEOUT"), (result["status"], result["error"]["code"]))
                self.assertEqual(["first"], calls)
            finally:
                release_first.set()

            last = latest.json()["search_id"]
            deadline = time.monotonic() + 5
            while time.monotonic() < deadline and status(last)["status"] == "pending":
                time.sleep(0.05)
            while time.monotonic() < deadline and status(last)["status"] == "running":
                time.sleep(0.05)
            self.assertEqual("completed", status(last)["status"])
            self.assertEqual("completed", status(second)["status"])
            self.assertEqual(["first", "second", "last"], calls)

    def test_resumes_saved_search_without_reprocessing_saved_candidate(self):
        now = now_utc()
        url = "https://aniagotuje.pl/przepis/synthetic-restart"
        with main.SessionLocal.begin() as db:
            account = Account(email="restart@example.org")
            source = RecipeSource(canonical_url=url, title="Fixture", source_domain="aniagotuje.pl",
                                  retrieved_at=now, usage_status="licensed")
            db.add_all((account, source))
            db.flush()
            recipe = RecipeVersion(source_id=source.id, data={"title": "Fixture"}, visibility="shared", kind="source")
            db.add(recipe)
            db.flush()
            job = SearchRequest(account_id=account.id, criteria={"dish_name": "restart"}, status="running",
                                result_ids=[recipe.id], created_at=now, deadline_at=now + timedelta(minutes=5))
            db.add(job)
            db.flush()
            job_id, recipe_id = job.id, recipe.id

        candidate = {"title": "Fixture", "source": {"url": url},
                     "usage_status": "licensed", "extraction_input": "Synthetic recipe."}
        with (
            patch.object(main.settings, "recipe_source_terms_confirmed", True),
            patch.object(main.settings, "source_content_processing_allowed", True),
            patch.object(main, "discover_metadata", return_value={"results": [candidate], "warnings": []}) as discovery,
            patch.object(main, "extract_recipe") as extractor,
        ):
            self.assertTrue(main.process_next_search())
            self.assertFalse(main.process_next_search())
        discovery.assert_called_once()
        extractor.assert_not_called()
        with main.SessionLocal() as db:
            job = db.get(SearchRequest, job_id)
            self.assertEqual("completed", job.status)
            self.assertEqual([recipe_id], job.result_ids)
