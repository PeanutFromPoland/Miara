import time
import unittest
import uuid
from unittest.mock import patch

from fastapi.testclient import TestClient
from firebase_admin import auth
from sqlalchemy import create_engine
from sqlalchemy.orm import sessionmaker
from sqlalchemy.pool import StaticPool

from app import firebase_identity, main
from app.db import Base, get_db
from app.models import Account, ExternalIdentity, NutritionProfile
from app.security import hash_password


class FirebaseVerificationTests(unittest.TestCase):
    def test_revocation_check_and_verified_email_are_required(self):
        claims = {"uid": "account-A", "email": "Person@example.org", "email_verified": True,
                  "firebase": {"sign_in_provider": "password"}}
        with (
            patch.object(firebase_identity, "_firebase_app", return_value="firebase-app"),
            patch.object(auth, "verify_id_token", return_value=claims) as verify,
        ):
            identity = firebase_identity.verify_identity("demo-miara", "token")
            self.assertEqual(("demo-miara/account-A", "person@example.org"), (identity.subject, identity.email))
            verify.assert_called_once_with("token", app="firebase-app", check_revoked=True)
            claims["email_verified"] = False
            with self.assertRaises(firebase_identity.FirebaseTokenError) as unverified:
                firebase_identity.verify_identity("demo-miara", "token")
            self.assertEqual((403, "EMAIL_NOT_VERIFIED"), (unverified.exception.status, unverified.exception.code))
            verify.side_effect = auth.RevokedIdTokenError("fixture")
            with self.assertRaises(firebase_identity.FirebaseTokenError) as revoked:
                firebase_identity.verify_identity("demo-miara", "token")
            self.assertEqual((401, "SESSION_REVOKED"), (revoked.exception.status, revoked.exception.code))

    def test_firebase_uid_is_idempotent_and_email_does_not_link_existing_account(self):
        in_memory = create_engine("sqlite://", poolclass=StaticPool, connect_args={"check_same_thread": False})
        self.addCleanup(in_memory.dispose)
        Base.metadata.create_all(in_memory)
        factory = sessionmaker(bind=in_memory)
        with factory.begin() as db:
            db.add(Account(email="existing@example.org"))

        def db_override():
            with factory() as db:
                yield db

        def fake_identity(project_id, token):
            email = "existing@example.org" if token == "existing" else "new@example.org"
            return firebase_identity.FirebaseIdentity(f"{project_id}/{token}", email)

        main.app.dependency_overrides[get_db] = db_override
        self.addCleanup(main.app.dependency_overrides.pop, get_db)
        api = TestClient(main.app)
        self.addCleanup(api.close)
        with patch.object(main.settings, "firebase_project_id", "demo-miara"), patch.object(main, "verify_identity", side_effect=fake_identity):
            client_headers = {"Authorization": "Bearer new"}
            self.assertEqual(403, api.get("/v1/me", headers=client_headers).status_code)
            created = api.post("/v1/auth/firebase/session", headers=client_headers)
            self.assertEqual(200, created.status_code, created.text)
            self.assertEqual(created.json(), api.post("/v1/auth/firebase/session", headers=client_headers).json())
            self.assertEqual(created.json(), api.get("/v1/me", headers=client_headers).json())
            existing = api.post("/v1/auth/firebase/session", headers={"Authorization": "Bearer existing"})
            self.assertEqual((409, "ACCOUNT_LINK_REQUIRED"), (existing.status_code, existing.json()["code"]))
            self.assertEqual(404, api.post("/v1/auth/login", json={"email": "new@example.org", "password": "testpass"}).status_code)

    def test_link_requires_recent_sign_in_and_preserves_account_and_profile(self):
        in_memory = create_engine("sqlite://", poolclass=StaticPool, connect_args={"check_same_thread": False})
        self.addCleanup(in_memory.dispose)
        Base.metadata.create_all(in_memory)
        factory = sessionmaker(bind=in_memory)
        with factory.begin() as db:
            legacy = Account(email="legacy@example.org", password_hash=hash_password("existing-password"))
            google = Account(email="google@example.org")
            db.add_all((legacy, google))
            db.flush()
            legacy_id, google_id = legacy.id, google.id
            db.add(NutritionProfile(id=str(uuid.uuid4()), account_id=legacy.id, daily_kcal_target=2200, version=7))
            db.add(ExternalIdentity(account_id=google.id, provider="google", provider_subject="google-original"))

        def db_override():
            with factory() as db:
                yield db

        signed_in = int(time.time())

        def fake_identity(project_id, token):
            subject = f"{project_id}/{token}"
            if token == "stale":
                return firebase_identity.FirebaseIdentity(subject, "legacy@example.org", signed_in - 301)
            if token.startswith("google-"):
                return firebase_identity.FirebaseIdentity(subject, "google@example.org", signed_in, token)
            return firebase_identity.FirebaseIdentity(subject, "legacy@example.org", signed_in)

        main.app.dependency_overrides[get_db] = db_override
        self.addCleanup(main.app.dependency_overrides.pop, get_db)
        api = TestClient(main.app)
        self.addCleanup(api.close)

        def link(token, body):
            return api.post("/v1/auth/firebase/link", headers={"Authorization": f"Bearer {token}"}, json=body)

        with patch.object(main.settings, "firebase_project_id", "demo-miara"), patch.object(main, "verify_identity", side_effect=fake_identity):
            stale = link("stale", {"existing_password": "existing-password"})
            self.assertEqual((403, "RECENT_AUTH_REQUIRED"), (stale.status_code, stale.json()["code"]))
            rejected = link("legacy", {})
            self.assertEqual((403, "ACCOUNT_PROOF_REQUIRED"), (rejected.status_code, rejected.json()["code"]))
            linked = link("legacy", {"existing_password": "existing-password"})
            self.assertEqual((200, legacy_id), (linked.status_code, linked.json()["id"]))
            profile = api.get("/v1/profile", headers={"Authorization": "Bearer legacy"})
            self.assertEqual((200, 2200, 7), (profile.status_code, profile.json()["daily_kcal_target"], profile.json()["version"]))
            repeated = link("legacy", {})
            self.assertEqual((200, legacy_id), (repeated.status_code, repeated.json()["id"]))
            conflicting = link("another-uid", {"existing_password": "existing-password"})
            self.assertEqual((409, "ACCOUNT_LINK_CONFLICT"), (conflicting.status_code, conflicting.json()["code"]))
            google_mismatch = link("google-other", {})
            self.assertEqual((403, "ACCOUNT_PROOF_REQUIRED"), (google_mismatch.status_code, google_mismatch.json()["code"]))
            matched_google = link("google-original", {})
            self.assertEqual((200, google_id), (matched_google.status_code, matched_google.json()["id"]))
