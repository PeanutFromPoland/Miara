"""HTTP integration tests against a migrated, disposable PostgreSQL stack.

Run from the repository root with MIARA_TEST_URL set explicitly. These tests
create accounts and data; never point them at a production instance.
"""

import json
import os
import unittest
import uuid
from concurrent.futures import ThreadPoolExecutor
from datetime import date
from urllib.error import HTTPError
from urllib.parse import urlencode
from urllib.request import Request, urlopen


class APIIntegrationTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.base_url = os.environ["MIARA_TEST_URL"].rstrip("/")

    def request(self, method, path, body=None, token=None, operation=None):
        headers = {"Content-Type": "application/json"}
        if token:
            headers["Authorization"] = f"Bearer {token}"
        if operation:
            headers["Idempotency-Key"] = operation
        request = Request(
            self.base_url + path,
            data=json.dumps(body).encode() if body is not None else None,
            headers=headers,
            method=method,
        )
        try:
            response = urlopen(request, timeout=15)
        except HTTPError as error:
            response = error
        with response:
            payload = response.read()
            return response.status, json.loads(payload) if payload else None

    def register(self):
        email = f"ci-{uuid.uuid4().hex}@example.org"
        password = "Disposable-CI-password-123!"
        status, session = self.request(
            "POST", "/v1/auth/register", {"email": email, "password": password}
        )
        self.assertEqual(201, status, session)
        return email, password, session

    def test_health_readiness_and_runtime_openapi(self):
        for path in ("/health", "/ready"):
            self.assertEqual((200, {"status": "ok"}), self.request("GET", path))
        status, schema = self.request("GET", "/openapi.json")
        self.assertEqual(200, status)
        self.assertIn("/v1/profile", schema["paths"])

    def test_private_endpoint_requires_session(self):
        status, error = self.request("GET", "/v1/profile")
        self.assertEqual(401, status)
        self.assertEqual("UNAUTHENTICATED", error["code"])
        self.assertTrue(error["request_id"])

    def test_login_refresh_and_logout(self):
        email, password, _ = self.register()
        status, session = self.request(
            "POST", "/v1/auth/login", {"email": email, "password": password}
        )
        self.assertEqual(200, status, session)
        status, refreshed = self.request(
            "POST", "/v1/auth/refresh", {"refresh_token": session["refresh_token"]}
        )
        self.assertEqual(200, status, refreshed)
        token = refreshed["access_token"]
        status, account = self.request("GET", "/v1/me", token=token)
        self.assertEqual(200, status, account)
        self.assertEqual(email, account["email"])
        self.assertEqual((204, None), self.request("POST", "/v1/auth/logout", token=token))
        status, _ = self.request("GET", "/v1/me", token=token)
        self.assertEqual(401, status)

    def test_profile_crud_idempotency_and_account_isolation(self):
        _, _, session = self.register()
        token = session["access_token"]
        profile = {"id": str(uuid.uuid4()), "daily_kcal_target": 2200}
        operation = str(uuid.uuid4())
        created = self.request("POST", "/v1/profile", profile, token, operation)
        self.assertEqual(201, created[0], created[1])
        self.assertEqual(created, self.request("POST", "/v1/profile", profile, token, operation))
        self.assertEqual((200, created[1]), self.request("GET", "/v1/profile", token=token))

        _, _, other = self.register()
        status, _ = self.request("GET", "/v1/profile", token=other["access_token"])
        self.assertEqual(404, status)

        status, changed = self.request(
            "PATCH", "/v1/profile", {"version": 1, "daily_kcal_target": 2400},
            token, str(uuid.uuid4()),
        )
        self.assertEqual(200, status, changed)
        self.assertEqual(2, changed["version"])
        self.assertEqual(2400, changed["daily_kcal_target"])
        status, conflict = self.request(
            "PATCH", "/v1/profile", {"version": 1, "daily_kcal_target": 1800},
            token, str(uuid.uuid4()),
        )
        self.assertEqual(409, status)
        self.assertEqual("VERSION_CONFLICT", conflict["code"])
        self.assertEqual(
            (204, None),
            self.request("DELETE", "/v1/profile", {"version": 2}, token, str(uuid.uuid4())),
        )
        status, _ = self.request("GET", "/v1/profile", token=token)
        self.assertEqual(404, status)

    def test_stale_profile_id_cannot_mutate_a_recreated_profile(self):
        _, _, session = self.register()
        token = session["access_token"]
        old, new = str(uuid.uuid4()), str(uuid.uuid4())

        def create(profile_id, target):
            return self.request(
                "POST", "/v1/profile", {"id": profile_id, "daily_kcal_target": target},
                token, str(uuid.uuid4()),
            )

        self.assertEqual(201, create(old, 2100)[0])
        self.assertEqual(
            204, self.request("DELETE", f"/v1/profile?id={old}&version=1",
                              token=token, operation=str(uuid.uuid4()))[0],
        )
        self.assertEqual(201, create(new, 2400)[0])

        status, error = self.request(
            "PATCH", "/v1/profile", {"id": old, "version": 1, "daily_kcal_target": 1600},
            token, str(uuid.uuid4()),
        )
        self.assertEqual((409, "VERSION_CONFLICT"), (status, error["code"]))
        status, error = self.request(
            "DELETE", f"/v1/profile?id={old}&version=1", token=token, operation=str(uuid.uuid4()),
        )
        self.assertEqual((409, "VERSION_CONFLICT"), (status, error["code"]))
        status, profile = self.request("GET", "/v1/profile", token=token)
        self.assertEqual((200, new, 2400), (status, profile["id"], profile["daily_kcal_target"]))

    def test_daily_goals_preserve_offline_date_and_account_isolation(self):
        _, _, session = self.register()
        token = session["access_token"]
        profile = {
            "id": str(uuid.uuid4()),
            "daily_kcal_target": 2000,
            "goal_effective_from": "2024-05-12",
        }
        status, created = self.request("POST", "/v1/profile", profile, token, str(uuid.uuid4()))
        self.assertEqual(201, status, created)
        body = {"version": 1, "daily_kcal_target": 2200, "goal_effective_from": "2024-05-13"}
        operation = str(uuid.uuid4())
        changed = self.request("PATCH", "/v1/profile", body, token, operation)
        self.assertEqual(200, changed[0], changed[1])
        self.assertEqual(changed, self.request("PATCH", "/v1/profile", body, token, operation))
        _, _, other = self.register()
        for endpoint in ("/v1/plan", "/v1/diary"):
            for day, target in (("2024-05-11", None), ("2024-05-12", 2000), ("2024-05-13", 2200)):
                status, payload = self.request("GET", f"{endpoint}?date={day}", token=token)
                self.assertEqual(200, status, payload)
                actual = payload["goal"]
                self.assertEqual(target, actual and actual["daily_kcal_target"])
            status, payload = self.request("GET", f"{endpoint}?date=2024-05-13", token=other["access_token"])
            self.assertEqual(200, status, payload)
            self.assertIsNone(payload["goal"])
        body = {"version": 2, "daily_kcal_target": 1800, "goal_effective_from": "2024-05-12"}
        status, error = self.request("PATCH", "/v1/profile", body, token, str(uuid.uuid4()))
        self.assertEqual((409, "GOAL_DATE_CONFLICT"), (status, error["code"]))
        self.assertEqual((204, None), self.request("DELETE", "/v1/profile", {"version": 2}, token, str(uuid.uuid4())))
        status, payload = self.request("GET", "/v1/plan?date=2099-01-01", token=token)
        self.assertEqual(200, status, payload)
        self.assertIsNone(payload["goal"])
        status, payload = self.request("GET", "/v1/plan?date=2024-05-13", token=token)
        self.assertEqual(200, status, payload)
        self.assertEqual(2200, payload["goal"]["daily_kcal_target"])

    def test_diary_partial_totals_preserve_known_zero(self):
        _, _, session = self.register()
        token = session["access_token"]
        day = date.today().isoformat()
        for name, nutrition in (
            ("A", {"kcal": 120, "protein_g": 0, "fat_g": 5}),
            ("B", {"carbohydrate_g": 12, "fat_g": 3}),
        ):
            status, payload = self.request(
                "POST", "/v1/diary/entries",
                {"id": str(uuid.uuid4()), "date": day, "origin": "manual", "name": name,
                 "nutrition_snapshot": nutrition},
                token, str(uuid.uuid4()),
            )
            self.assertEqual(201, status, payload)
        status, payload = self.request("GET", f"/v1/diary?date={day}&limit=1", token=token)
        self.assertEqual(200, status, payload)
        self.assertEqual(1, len(payload["entries"]))
        totals = payload["totals"]
        self.assertEqual("partial", totals["completeness"])
        self.assertIsNone(totals["protein_g"])
        self.assertEqual(0, totals["known_totals"]["protein_g"])
        self.assertEqual(120, totals["known_totals"]["kcal"])
        self.assertEqual(12, totals["known_totals"]["carbohydrate_g"])
        self.assertEqual(8, totals["fat_g"])
        self.assertEqual({"kcal": 1, "protein_g": 1, "carbohydrate_g": 1, "fat_g": 0}, totals["missing_counts"])

    def test_delete_version_in_query_is_part_of_operation_identity(self):
        _, _, session = self.register()
        token = session["access_token"]
        status, result = self.request(
            "POST", "/v1/profile", {"id": str(uuid.uuid4()), "daily_kcal_target": 2000},
            token, str(uuid.uuid4()),
        )
        self.assertEqual(201, status, result)
        key = str(uuid.uuid4())
        for _ in range(2):
            self.assertEqual((204, None), self.request("DELETE", "/v1/profile?version=1", token=token, operation=key))
        status, result = self.request("DELETE", "/v1/profile?version=2", token=token, operation=key)
        self.assertEqual((409, "IDEMPOTENCY_CONFLICT"), (status, result["code"]))

    def test_search_uses_current_flutter_wire_fields(self):
        _, _, session = self.register()
        status, response = self.request(
            "POST", "/v1/recipe-searches",
            {"dish_name": "Test dish", "max_time_minutes": 30, "max_ingredient_count": 7,
             "kcal_per_serving": {"min": 200, "max": 500}, "protein_g_per_serving": {"min": 20},
             "vegetarian_only": True},
            session["access_token"], str(uuid.uuid4()),
        )
        self.assertEqual((202, "pending"), (status, response.get("status")), response)

    def test_sync_receipts_pagination_and_deletion_across_devices(self):
        email, password, session = self.register()
        token = session["access_token"]
        status, second = self.request("POST", "/v1/auth/login", {"email": email, "password": password})
        self.assertEqual(200, status, second)
        second_token = second["access_token"]
        _, _, stranger = self.register()
        stranger_token = stranger["access_token"]

        def sync(cursor=None, limit=1, account_token=second_token):
            params = {"limit": limit}
            if cursor is not None:
                params["cursor"] = cursor
            return self.request("GET", "/v1/sync/changes?" + urlencode(params), token=account_token)

        profile_id = str(uuid.uuid4())
        profile = {"id": profile_id, "daily_kcal_target": 2200}
        status, result = self.request("POST", "/v1/profile", profile, token, str(uuid.uuid4()))
        self.assertEqual(201, status, result)
        status, first_page = sync()
        self.assertEqual(200, status, first_page)
        self.assertEqual(("snapshot", "profile"), (first_page["mode"], first_page["items"][0]["resource_type"]))
        self.assertIsNone(first_page["sync_cursor"])
        self.assertTrue(first_page["next_cursor"])
        status, last_page = sync(first_page["next_cursor"])
        self.assertEqual(200, status, last_page)
        self.assertEqual("nutrition_goal", last_page["items"][0]["resource_type"])
        self.assertEqual(2200, last_page["items"][0]["resource"]["daily_kcal_target"])
        self.assertEqual(first_page["as_of"], last_page["as_of"])
        self.assertIsNone(last_page["next_cursor"])
        checkpoint = last_page["sync_cursor"]
        self.assertTrue(checkpoint)
        status, _ = sync(checkpoint, account_token=stranger_token)
        self.assertEqual(422, status)

        entry_id = str(uuid.uuid4())
        diary = {"id": entry_id, "date": date.today().isoformat(), "origin": "manual",
                 "name": "Sync fixture", "nutrition_snapshot": {"kcal": 120}}
        operation = str(uuid.uuid4())
        def same_write(_):
            return self.request("POST", "/v1/diary/entries", diary, token, operation)

        with ThreadPoolExecutor(max_workers=4) as executor:
            responses = list(executor.map(same_write, range(4)))
        self.assertEqual(201, responses[0][0], responses[0][1])
        self.assertEqual([responses[0]] * 4, responses)
        receipt_url = f"/v1/operations/{operation}"
        status, receipt = self.request("GET", receipt_url, token=second_token)
        self.assertEqual(200, status, receipt)
        self.assertEqual(("diary_entry", entry_id, "create", 1),
                         (receipt["resource_type"], receipt["resource_id"], receipt["action"], receipt["result_version"]))
        self.assertEqual(404, self.request("GET", receipt_url, token=stranger_token)[0])
        entry_url = f"/v1/diary/entries/{entry_id}"
        self.assertEqual((200, responses[0][1]), self.request("GET", entry_url, token=second_token))
        self.assertEqual(404, self.request("GET", entry_url, token=stranger_token)[0])
        status, delta = sync(checkpoint)
        self.assertEqual(200, status, delta)
        self.assertEqual("delta", delta["mode"])
        self.assertEqual([entry_id], [item["resource_id"] for item in delta["items"]])
        self.assertIsNone(delta["next_cursor"])

        delete_operation = str(uuid.uuid4())
        self.assertEqual(
            (204, None),
            self.request("DELETE", entry_url + "?version=1", token=token, operation=delete_operation),
        )
        status, deleted = sync(delta["sync_cursor"])
        self.assertEqual(200, status, deleted)
        tombstone, = deleted["items"]
        self.assertEqual(("delete", entry_id, 2), (tombstone["action"], tombstone["resource_id"], tombstone["version"]))
        self.assertTrue(tombstone["deleted_at"])
        self.assertNotIn("resource", tombstone)
        status, from_before_create = sync(checkpoint)
        self.assertEqual(200, status, from_before_create)
        self.assertEqual([tombstone], from_before_create["items"])
        self.assertEqual(404, self.request("GET", entry_url, token=second_token)[0])
        for retry_key in (operation, str(uuid.uuid4())):
            status, conflict = self.request("POST", "/v1/diary/entries", diary, token, retry_key)
            self.assertEqual((409, "RESOURCE_DELETED"), (status, conflict["code"]))
        self.assertEqual((200, receipt), self.request("GET", receipt_url, token=second_token))


if __name__ == "__main__":
    unittest.main(verbosity=2)
