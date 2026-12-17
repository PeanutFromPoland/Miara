"""Probe contracts without starting background workers or external services."""

import json
import unittest
from unittest.mock import MagicMock, patch

from sqlalchemy.exc import OperationalError

from app.main import health, ready


class ReadinessTests(unittest.TestCase):
    @patch("app.main.SessionLocal")
    def test_liveness_does_not_require_database(self, session_factory):
        self.assertEqual({"status": "ok"}, health())
        session_factory.assert_not_called()

    @patch("app.main.SessionLocal")
    def test_readiness_reports_success_when_database_responds(self, session_factory):
        session_factory.return_value.__enter__.return_value = MagicMock()
        self.assertEqual({"status": "ok"}, ready())

    @patch("app.main.SessionLocal")
    def test_readiness_returns_503_without_leaking_connection_details(self, session_factory):
        db = session_factory.return_value.__enter__.return_value
        db.execute.side_effect = OperationalError("SELECT 1", {}, Exception("private-db-host"))
        response = ready()
        self.assertEqual(503, response.status_code)
        self.assertEqual({"status": "unavailable"}, json.loads(response.body))
        self.assertNotIn(b"private-db-host", response.body)


if __name__ == "__main__":
    unittest.main(verbosity=2)
