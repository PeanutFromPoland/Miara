import unittest
from datetime import timedelta
from unittest.mock import patch

from app import sync


class SyncCursorTests(unittest.TestCase):
    def test_cursor_rejects_a_different_account_and_expired_cursor_requires_snapshot(self):
        secret = "synthetic-cursor-credential-for-tests"
        cursor = sync.make_cursor(secret, "account-A", {"mode": "delta", "sequence": 37})
        self.assertEqual(37, sync.read_cursor(secret, "account-A", cursor)["sequence"])
        with self.assertRaises(ValueError):
            sync.read_cursor(secret, "account-B", cursor)
        with self.assertRaises(ValueError):
            sync.read_cursor(secret, "account-A", cursor[:-8])
        future = sync.now_utc() + timedelta(days=31)
        with patch.object(sync, "now_utc", return_value=future):
            with self.assertRaises(sync.CursorExpired):
                sync.read_cursor(secret, "account-A", cursor)
