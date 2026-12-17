from dataclasses import dataclass
from functools import lru_cache
from threading import Lock

import firebase_admin
from firebase_admin import auth, exceptions
from google.auth.exceptions import GoogleAuthError


@dataclass(frozen=True)
class FirebaseIdentity:
    subject: str
    email: str
    auth_time: int | None = None
    google_subject: str | None = None


class FirebaseTokenError(Exception):
    def __init__(self, status: int, code: str, message: str):
        super().__init__(message)
        self.status = status
        self.code = code


_firebase_init_lock = Lock()


@lru_cache
def _firebase_app(project_id: str):
    with _firebase_init_lock:
        try:
            return firebase_admin.get_app(name=project_id)
        except ValueError:
            return firebase_admin.initialize_app(options={"projectId": project_id}, name=project_id)


def verify_identity(project_id: str, token: str) -> FirebaseIdentity:
    try:
        claims = auth.verify_id_token(token, app=_firebase_app(project_id), check_revoked=True)
    except (auth.RevokedIdTokenError, auth.UserDisabledError, auth.UserNotFoundError) as exc:
        raise FirebaseTokenError(401, "SESSION_REVOKED", "Sesja Firebase została odwołana.") from exc
    except auth.ExpiredIdTokenError as exc:
        raise FirebaseTokenError(401, "TOKEN_EXPIRED", "Token Firebase wymaga odnowienia.") from exc
    except (auth.CertificateFetchError, GoogleAuthError) as exc:
        raise FirebaseTokenError(503, "AUTH_UNAVAILABLE", "Weryfikacja Firebase jest chwilowo niedostępna.") from exc
    except (auth.InvalidIdTokenError, ValueError) as exc:
        raise FirebaseTokenError(401, "UNAUTHENTICATED", "Nieprawidłowe poświadczenie Firebase.") from exc
    except exceptions.FirebaseError as exc:
        raise FirebaseTokenError(503, "AUTH_UNAVAILABLE", "Weryfikacja Firebase jest chwilowo niedostępna.") from exc

    firebase = claims.get("firebase", {})
    provider = firebase.get("sign_in_provider")
    if provider not in {"password", "google.com"}:
        raise FirebaseTokenError(403, "AUTH_PROVIDER_UNSUPPORTED", "Użyj hasła albo logowania Google.")
    email = str(claims.get("email") or "").strip().lower()
    if not email or len(email) > 320 or claims.get("email_verified") is not True:
        raise FirebaseTokenError(403, "EMAIL_NOT_VERIFIED", "Najpierw potwierdź adres email.")
    google_subject = None
    if provider == "google.com":
        subjects = firebase.get("identities", {}).get("google.com") or []
        if isinstance(subjects, list) and len(subjects) == 1 and isinstance(subjects[0], str):
            google_subject = subjects[0]
    return FirebaseIdentity(
        subject=f"{project_id}/{claims['uid']}",
        email=email,
        auth_time=claims.get("auth_time"),
        google_subject=google_subject,
    )
