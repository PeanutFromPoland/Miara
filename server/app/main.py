import asyncio
import copy
import hashlib
import logging
import uuid
from datetime import date, timedelta
from urllib.parse import urlparse
from zoneinfo import ZoneInfo, ZoneInfoNotFoundError

import httpx
import jwt
from fastapi import Depends, FastAPI, Header, Query, Request
from fastapi.exceptions import RequestValidationError
from fastapi.responses import JSONResponse, Response
from fastapi.security import HTTPAuthorizationCredentials, HTTPBearer
from google.auth.transport import requests as google_requests
from google.oauth2 import id_token as google_id_token
from jwt import InvalidTokenError
from sqlalchemy import func, or_, select, text
from sqlalchemy.exc import IntegrityError, SQLAlchemyError
from sqlalchemy.orm import Session
from starlette.concurrency import run_in_threadpool
from starlette.middleware.base import BaseHTTPMiddleware

from app.config import get_settings
from app.ai import ModelUnavailable, extract_recipe, fallback_recipe_template
from app.db import SessionLocal, get_db
from app.firebase_identity import FirebaseIdentity, FirebaseTokenError, verify_identity
from app.models import (
    Account, AccountChange, DailyPlanEntry, DiaryEntry, ExternalIdentity, NutritionGoal, NutritionProfile,
    OperationReceipt, RecipeSource, RecipeVersion, SearchRequest, SessionRecord, now_utc,
)
from app.nutrition import estimate_recipe, summarize_day
from app.schemas import (
    AccountResponse, CancelSearchResponse, DailyDiaryResponse, DailyPlanResponse, DiaryEntryInput, DiaryEntryPatch,
    DiaryEntryResponse, FirebaseLinkRequest, GoogleAuthRequest, LoginRequest, MatchInput, OperationReceiptResponse,
    PlanEntryInput, PlanEntryPatch, PlanEntryResponse, ProfileInput, ProfilePatch, RecipeVariantInput,
    ErrorResponse, ProfileResponse, RecipeCardResponse, RegisterRequest, SearchCreatedResponse, SearchCriteria,
    SearchResponse, SessionResponse, SyncPageResponse, VersionInput, RefreshRequest,
)
from app.security import hash_password, hash_token, issue_access_token, new_refresh_token, verify_password
from app.source import discover_metadata, is_source_url, may_process_source_content
from app.sync import (
    Change, CursorExpired, delta_page, goal_id, journal_head, make_cursor, read_cursor,
    record_changes, snapshot_page, utc_timestamp, was_deleted,
)

logging.basicConfig(level=logging.INFO)
logger = logging.getLogger("miara.api")
settings = get_settings()
app = FastAPI(title="Miara API", version="1.0.0", description="API aplikacji Miara zgodne z kontraktem v1.", responses={
    401: {"model": ErrorResponse, "description": "Brak lub nieważna sesja"},
    404: {"model": ErrorResponse, "description": "Nie znaleziono zasobu"},
    409: {"model": ErrorResponse, "description": "Konflikt wersji lub idempotencji"},
    410: {"model": ErrorResponse, "description": "Wyniki wyszukiwania wygasły"},
    422: {"model": ErrorResponse, "description": "Błędne dane"},
    500: {"model": ErrorResponse, "description": "Błąd serwera"},
})
bearer_scheme = HTTPBearer(auto_error=False)
GOAL_FIELDS = ("daily_kcal_target", "protein_g_target", "carbohydrate_g_target", "fat_g_target")
ACTIVE_SEARCH_STATES = ("pending", "running", "cancelling")
SEARCH_CAPACITY = 4  # The running search and up to three waiting searches.
SEARCH_ADMISSION_LOCK = 0x4D494131
SEARCH_EXECUTION_LOCK = 0x4D494132
SEARCH_TIMEOUT_ERROR = {"code": "SEARCH_TIMEOUT", "message": "Przekroczono limit czasu wyszukiwania."}


class RequestIdMiddleware(BaseHTTPMiddleware):
    async def dispatch(self, request: Request, call_next):
        request.state.request_id = str(uuid.uuid4())
        response = await call_next(request)
        response.headers["X-Request-ID"] = request.state.request_id
        return response


app.add_middleware(RequestIdMiddleware)


@app.exception_handler(RequestValidationError)
async def validation_error_handler(request: Request, exc: RequestValidationError):
    fields = []
    for error in exc.errors():
        fields.append({"field": ".".join(str(x) for x in error["loc"] if x != "body"), "reason": error["msg"]})
    return JSONResponse({"code": "VALIDATION_ERROR", "message": "Sprawdź poprawność przesłanych danych.", "details": fields, "request_id": getattr(request.state, "request_id", None)}, status_code=422)


@app.exception_handler(IntegrityError)
async def integrity_error_handler(request: Request, exc: IntegrityError):
    logger.info("Constraint violation request_id=%s", getattr(request.state, "request_id", ""))
    return JSONResponse({"code": "CONFLICT", "message": "Operacja narusza ograniczenie danych.", "request_id": getattr(request.state, "request_id", None)}, status_code=409)


def fail(status: int, code: str, message: str, details=None, headers=None):
    from fastapi import HTTPException
    raise HTTPException(status_code=status, detail={"code": code, "message": message, "details": details}, headers=headers)


@app.exception_handler(Exception)
async def internal_error_handler(request: Request, exc: Exception):
    logger.error("Unhandled request error request_id=%s type=%s", getattr(request.state, "request_id", ""), type(exc).__name__)
    return JSONResponse({"code": "INTERNAL_ERROR", "message": "Wystąpił błąd serwera.", "request_id": getattr(request.state, "request_id", None)}, status_code=500)


from fastapi import HTTPException


@app.exception_handler(HTTPException)
async def http_error_handler(request: Request, exc: HTTPException):
    detail = exc.detail if isinstance(exc.detail, dict) else {"code": "HTTP_ERROR", "message": str(exc.detail)}
    return JSONResponse({**detail, "request_id": getattr(request.state, "request_id", None)},
                        status_code=exc.status_code, headers=exc.headers)


def profile_out(row: NutritionProfile):
    return {"id": row.id, "daily_kcal_target": row.daily_kcal_target, "protein_g_target": row.protein_g_target,
            "carbohydrate_g_target": row.carbohydrate_g_target, "fat_g_target": row.fat_g_target,
            "meals_per_day": row.meals_per_day, "preferences": row.preferences, "excluded_products": row.excluded_products,
            "allergens": row.allergens, "version": row.version, "created_at": row.created_at.isoformat(), "updated_at": row.updated_at.isoformat()}


def write_profile_goal(db: Session, account: Account, profile: NutritionProfile | None, effective_from: date | None = None):
    try:
        time_zone = ZoneInfo(account.time_zone)
    except ZoneInfoNotFoundError:
        time_zone = ZoneInfo("UTC")
    today = now_utc().astimezone(time_zone).date()
    effective_from = effective_from or today
    if effective_from > today:
        fail(422, "VALIDATION_ERROR", "Cel nie może obowiązywać od przyszłego dnia.")
    latest = db.scalar(
        select(NutritionGoal)
        .where(NutritionGoal.account_id == account.id)
        .order_by(NutritionGoal.effective_from.desc())
        .limit(1)
    )
    if latest is not None and effective_from < latest.effective_from:
        fail(409, "GOAL_DATE_CONFLICT", "Istnieje już nowsza zmiana celu.",
             {"latest_effective_from": latest.effective_from.isoformat()})
    if latest is None or latest.effective_from != effective_from:
        latest = NutritionGoal(account_id=account.id, effective_from=effective_from, version=1)
        db.add(latest)
    else:
        latest.version += 1
    for field in GOAL_FIELDS:
        setattr(latest, field, getattr(profile, field) if profile is not None else None)
    return latest


def goal_for_day(db: Session, account_id: str, day: date):
    goal = db.scalar(
        select(NutritionGoal)
        .where(NutritionGoal.account_id == account_id, NutritionGoal.effective_from <= day)
        .order_by(NutritionGoal.effective_from.desc())
        .limit(1)
    )
    if goal is None or goal.daily_kcal_target is None:
        return None
    return {"effective_from": goal.effective_from.isoformat(), **{field: getattr(goal, field) for field in GOAL_FIELDS}}


def goal_out(goal: NutritionGoal):
    return {"id": goal_id(goal.account_id, goal.effective_from), "effective_from": goal.effective_from.isoformat(),
            "version": goal.version, **{field: getattr(goal, field) for field in GOAL_FIELDS}}


def plan_out(row: DailyPlanEntry):
    return {"id": row.id, "date": row.local_date.isoformat(), "recipe_version_id": row.recipe_version_id,
            "servings": row.servings, "estimate_snapshot": row.estimate_snapshot, "version": row.version,
            "created_at": row.created_at.isoformat(), "updated_at": row.updated_at.isoformat()}


def diary_out(row: DiaryEntry):
    return {"id": row.id, "date": row.local_date.isoformat(), "origin": row.origin, "plan_entry_id": row.plan_entry_id,
            "recipe_version_id": row.recipe_version_id, "name": row.name, "quantity": row.quantity, "unit": row.unit,
            "nutrition_snapshot": row.nutrition_snapshot, "version": row.version,
            "created_at": row.created_at.isoformat(), "updated_at": row.updated_at.isoformat()}


def create_session(db: Session, account: Account):
    session_id = str(uuid.uuid4())
    refresh = new_refresh_token()
    access, expiry = issue_access_token(account.id, session_id)
    session = SessionRecord(id=session_id, account_id=account.id, refresh_token_hash=hash_token(refresh), access_expires_at=expiry)
    db.add(session)
    db.commit()
    return {"account_id": account.id, "session_id": session_id, "access_token": access,
            "access_expires_at": expiry.isoformat(), "refresh_token": refresh, "refresh_expires_at": None,
            "token_type": "Bearer"}


def require_local_auth():
    if settings.firebase_project_id:
        fail(404, "AUTH_MODE", "Dla tego serwera użyj uwierzytelniania Firebase.")


def firebase_identity(credentials: HTTPAuthorizationCredentials | None) -> FirebaseIdentity:
    if credentials is None or credentials.scheme.lower() != "bearer":
        fail(401, "UNAUTHENTICATED", "Wymagane jest zalogowanie.")
    try:
        return verify_identity(settings.firebase_project_id, credentials.credentials)
    except FirebaseTokenError as exc:
        fail(exc.status, exc.code, str(exc))


def firebase_account(db: Session, identity: FirebaseIdentity):
    return db.scalar(
        select(Account)
        .join(ExternalIdentity, ExternalIdentity.account_id == Account.id)
        .where(ExternalIdentity.provider == "firebase", ExternalIdentity.provider_subject == identity.subject)
    )


def account_out(account: Account):
    return {"id": account.id, "email": account.email,
            "created_at": account.created_at.isoformat(), "time_zone": account.time_zone}


def get_current_account(request: Request, credentials: HTTPAuthorizationCredentials | None = Depends(bearer_scheme), db: Session = Depends(get_db)) -> Account:
    if settings.firebase_project_id:
        account = firebase_account(db, firebase_identity(credentials))
        if account is None:
            fail(403, "ACCOUNT_SETUP_REQUIRED", "Najpierw dokończ konfigurację konta.")
        if account.status != "active":
            fail(401, "SESSION_REVOKED", "Sesja została unieważniona.")
        request.state.account_id = account.id
        return account
    if credentials is None or credentials.scheme.lower() != "bearer":
        fail(401, "UNAUTHENTICATED", "Wymagane jest zalogowanie.")
    token = credentials.credentials
    try:
        payload = jwt.decode(token, settings.jwt_secret, algorithms=["HS256"])
        account_id, session_id = payload["sub"], payload["sid"]
    except (InvalidTokenError, KeyError, TypeError):
        fail(401, "UNAUTHENTICATED", "Sesja jest nieważna lub wygasła.")
    session = db.get(SessionRecord, session_id)
    account = db.get(Account, account_id)
    if session is None or session.revoked_at is not None or session.account_id != account_id or account is None or account.status != "active":
        fail(401, "UNAUTHENTICATED", "Sesja została unieważniona.")
    request.state.account_id = account.id
    return account


async def idempotent(request: Request, db: Session, account: Account, key: str | None, operation):
    if not key:
        fail(422, "VALIDATION_ERROR", "Wymagany nagłówek Idempotency-Key.", [{"field": "Idempotency-Key", "reason": "UUID jest wymagane"}])
    try:
        operation_id = str(uuid.UUID(key))
    except ValueError:
        fail(422, "VALIDATION_ERROR", "Idempotency-Key musi być UUID.", [{"field": "Idempotency-Key", "reason": "Nieprawidłowy UUID"}])
    raw = await request.body()
    target = request.url.path
    if request.url.query:
        target += "?" + request.url.query
    fingerprint = hashlib.sha256((request.method + "\n" + target + "\n" + raw.decode("utf-8")).encode()).hexdigest()
    return await run_in_threadpool(store_operation, db, account.id, operation_id, fingerprint, operation)


def store_operation(db: Session, account_id: str, operation_id: str, fingerprint: str, operation):
    try:
        if db.scalar(select(Account.status).where(Account.id == account_id).with_for_update()) != "active":
            fail(401, "SESSION_REVOKED", "Sesja została unieważniona.")
        old = db.scalar(select(OperationReceipt).where(
            OperationReceipt.account_id == account_id, OperationReceipt.operation_id == operation_id,
        ))
        if old:
            if old.request_hash != fingerprint:
                fail(409, "IDEMPOTENCY_CONFLICT", "Ten klucz operacji został użyty z inną treścią.")
            if old.status_code == 204:
                return Response(status_code=204)
            if old.response_body is None:
                fail(409, "RESOURCE_DELETED", "Operacja została zapisana, ale zasób jest już usunięty.",
                     {"operation_id": operation_id})
            return JSONResponse(old.response_body, status_code=old.status_code)
        status_code, body, *changes = operation()
        db.add(OperationReceipt(account_id=account_id, operation_id=operation_id, request_hash=fingerprint,
                                status_code=status_code, response_body=body))
        record_changes(db, account_id, operation_id, changes)
        db.commit()
        return Response(status_code=204) if status_code == 204 else JSONResponse(body, status_code=status_code)
    finally:
        db.rollback()


def delete_version(version: int | None, body: VersionInput | None) -> int:
    if version is None:
        if body is None:
            fail(422, "VALIDATION_ERROR", "Usunięcie wymaga podania wersji zasobu.")
        return body.version
    if body is not None and body.version != version:
        fail(422, "VALIDATION_ERROR", "Wersje w adresie i treści żądania różnią się.")
    return version


def require_fresh_id(db: Session, account_id: str, resource_type: str, resource_id: str):
    if was_deleted(db, account_id, resource_type, resource_id):
        fail(409, "RESOURCE_DELETED", "Ten identyfikator należy do usuniętego zasobu.")


def resource_for_account(db: Session, model, resource_id: str, account_id: str):
    row = db.get(model, resource_id)
    if row is None or row.account_id != account_id:
        fail(404, "NOT_FOUND", "Nie znaleziono zasobu.")
    return row


def check_version(row, version: int):
    if row.version != version:
        fail(409, "VERSION_CONFLICT", "Zasób został zmieniony na serwerze.", {"current": row.version})


@app.get("/health", tags=["system"])
def health():
    return {"status": "ok"}


@app.get("/ready", tags=["system"], responses={503: {"description": "Baza danych jest niedostępna"}})
def ready():
    try:
        with SessionLocal() as db:
            db.execute(text("SELECT 1"))
    except SQLAlchemyError:
        return JSONResponse({"status": "unavailable"}, status_code=503)
    return {"status": "ok"}


@app.on_event("startup")
async def startup():
    timeout = httpx.Timeout(settings.ai_read_timeout_seconds, connect=settings.ai_connect_timeout_seconds)
    headers = {"Authorization": f"Bearer {settings.ai_api_key}"} if settings.ai_api_key else {}
    try:
        async with httpx.AsyncClient(timeout=timeout) as client:
            response = await client.get(settings.ai_base_url.rstrip("/") + "/models", headers=headers)
            response.raise_for_status()
            models = response.json().get("data", [])
            if settings.ai_model not in {item.get("id") for item in models}:
                raise RuntimeError("Skonfigurowany AI_MODEL nie jest dostępny u wybranego dostawcy.")
    except Exception as exc:
        logger.warning(
            "AI provider unavailable at startup provider=%s type=%s; recipe searches will use fallback templates",
            settings.ai_provider,
            type(exc).__name__,
        )
    app.state.search_wakeup = asyncio.Event()
    app.state.search_task = asyncio.create_task(search_queue_worker(app.state.search_wakeup))
    app.state.retention_task = asyncio.create_task(retention_worker())


@app.on_event("shutdown")
async def stop_workers():
    tasks = [task for name in ("search_task", "retention_task")
             if (task := getattr(app.state, name, None)) is not None]
    for task in tasks:
        task.cancel()
    await asyncio.gather(*tasks, return_exceptions=True)


async def search_queue_worker(wakeup: asyncio.Event):
    while True:
        wakeup.clear()
        try:
            if await asyncio.to_thread(process_next_search):
                continue
        except SQLAlchemyError as exc:
            logger.warning("Search queue database unavailable type=%s", type(exc).__name__)
        try:
            await asyncio.wait_for(wakeup.wait(), timeout=2)
        except TimeoutError:
            pass


def process_next_search() -> bool:
    with SessionLocal.begin() as guard:
        if guard.get_bind().dialect.name == "postgresql":
            if not guard.scalar(select(func.pg_try_advisory_xact_lock(SEARCH_EXECUTION_LOCK))):
                return False
        search_id = guard.scalar(
            select(SearchRequest.id).where(SearchRequest.status.in_(ACTIVE_SEARCH_STATES))
            .order_by(SearchRequest.created_at, SearchRequest.id).limit(1)
        )
        if search_id is None:
            return False
        run_search(search_id)
        return True


async def retention_worker():
    while True:
        try:
            await asyncio.to_thread(cleanup_expired_searches)
        except SQLAlchemyError as exc:
            logger.warning("Search retention database unavailable type=%s", type(exc).__name__)
        await asyncio.sleep(3600)


def cleanup_expired_searches():
    with SessionLocal() as db:
        expire_old_searches(db)


@app.post("/v1/auth/register", status_code=201, tags=["auth"], response_model=SessionResponse, dependencies=[Depends(require_local_auth)])
def register(body: RegisterRequest, db: Session = Depends(get_db)) -> SessionResponse:
    if db.scalar(select(Account).where(Account.email == body.email)):
        fail(409, "ACCOUNT_EXISTS", "Konto z tym adresem email już istnieje.")
    account = Account(email=body.email, password_hash=hash_password(body.password))
    db.add(account)
    db.flush()
    session_data = create_session(db, account)
    return JSONResponse(session_data, status_code=201)


@app.post("/v1/auth/login", tags=["auth"], response_model=SessionResponse, dependencies=[Depends(require_local_auth)])
def login(body: LoginRequest, db: Session = Depends(get_db)) -> SessionResponse:
    account = db.scalar(select(Account).where(Account.email == body.email))
    if account is None or account.password_hash is None or not verify_password(body.password, account.password_hash):
        fail(401, "UNAUTHENTICATED", "Nieprawidłowy email lub hasło.")
    return create_session(db, account)


@app.post("/v1/auth/google", tags=["auth"], response_model=SessionResponse, dependencies=[Depends(require_local_auth)])
def google_login(body: GoogleAuthRequest, db: Session = Depends(get_db)) -> SessionResponse:
    if not settings.google_client_id:
        fail(503, "GOOGLE_UNAVAILABLE", "Logowanie Google nie jest skonfigurowane.")
    try:
        claims = google_id_token.verify_oauth2_token(body.credential, google_requests.Request(), settings.google_client_id)
        subject, email = claims["sub"], claims["email"].strip().lower()
        if claims.get("email_verified") is not True:
            fail(401, "UNAUTHENTICATED", "Adres Google nie został zweryfikowany.")
    except HTTPException:
        raise
    except Exception:
        fail(401, "UNAUTHENTICATED", "Nie można zweryfikować poświadczenia Google.")
    identity = db.scalar(select(ExternalIdentity).where(ExternalIdentity.provider == "google", ExternalIdentity.provider_subject == subject))
    if identity:
        account = db.get(Account, identity.account_id)
    else:
        # Linking to a password account by email is deliberately avoided until the account-linking policy is decided.
        if db.scalar(select(Account).where(Account.email == email)):
            fail(409, "ACCOUNT_LINK_REQUIRED", "Adres jest już powiązany z kontem. Zaloguj się hasłem przed połączeniem.")
        account = Account(email=email)
        db.add(account)
        db.flush()
        db.add(ExternalIdentity(account_id=account.id, provider="google", provider_subject=subject))
        db.flush()
    return create_session(db, account)


@app.post("/v1/auth/refresh", tags=["auth"], response_model=SessionResponse, dependencies=[Depends(require_local_auth)])
def refresh(body: RefreshRequest, db: Session = Depends(get_db)) -> SessionResponse:
    record = db.scalar(select(SessionRecord).where(SessionRecord.refresh_token_hash == hash_token(body.refresh_token)))
    if record is None or record.revoked_at is not None:
        fail(401, "UNAUTHENTICATED", "Sesja została unieważniona.")
    account = db.get(Account, record.account_id)
    if account is None or account.status != "active":
        fail(401, "UNAUTHENTICATED", "Sesja została unieważniona.")
    rotated = new_refresh_token()
    record.refresh_token_hash = hash_token(rotated)
    access, expiry = issue_access_token(account.id, record.id)
    record.access_expires_at = expiry
    db.commit()
    return {"account_id": account.id, "session_id": record.id, "access_token": access, "access_expires_at": expiry.isoformat(),
            "refresh_token": rotated, "refresh_expires_at": None, "token_type": "Bearer"}


@app.post("/v1/auth/logout", status_code=204, tags=["auth"], dependencies=[Depends(require_local_auth)])
def logout(account: Account = Depends(get_current_account), credentials: HTTPAuthorizationCredentials = Depends(bearer_scheme), db: Session = Depends(get_db)):
    token = credentials.credentials
    payload = jwt.decode(token, settings.jwt_secret, algorithms=["HS256"])
    record = db.get(SessionRecord, payload["sid"])
    if record and record.account_id == account.id:
        record.revoked_at = now_utc()
        db.commit()
    return Response(status_code=204)


@app.post("/v1/auth/firebase/session", tags=["auth"], response_model=AccountResponse)
def open_firebase_session(
    credentials: HTTPAuthorizationCredentials | None = Depends(bearer_scheme),
    db: Session = Depends(get_db),
):
    if not settings.firebase_project_id:
        fail(404, "AUTH_MODE", "Firebase nie jest skonfigurowany dla tego serwera.")
    identity = firebase_identity(credentials)
    account = firebase_account(db, identity)
    if account is None:
        if db.scalar(select(Account.id).where(Account.email == identity.email)):
            fail(409, "ACCOUNT_LINK_REQUIRED", "Potwierdź dostęp do dotychczasowego konta przed połączeniem.")
        try:
            account = Account(email=identity.email)
            db.add(account)
            db.flush()
            db.add(ExternalIdentity(account_id=account.id, provider="firebase", provider_subject=identity.subject))
            db.commit()
        except IntegrityError:
            db.rollback()
            account = firebase_account(db, identity)
            if account is None:
                if db.scalar(select(Account.id).where(Account.email == identity.email)):
                    fail(409, "ACCOUNT_LINK_REQUIRED", "Potwierdź dostęp do dotychczasowego konta przed połączeniem.")
                raise
    if account.status != "active":
        fail(401, "SESSION_REVOKED", "Sesja została unieważniona.")
    return account_out(account)


@app.get("/v1/me", tags=["auth"], response_model=AccountResponse)
def me(account: Account = Depends(get_current_account)) -> AccountResponse:
    return account_out(account)


@app.post("/v1/auth/firebase/link", tags=["auth"], response_model=AccountResponse)
def link_firebase_account(
    body: FirebaseLinkRequest,
    credentials: HTTPAuthorizationCredentials | None = Depends(bearer_scheme),
    db: Session = Depends(get_db),
):
    if not settings.firebase_project_id:
        fail(404, "AUTH_MODE", "Firebase nie jest skonfigurowany dla tego serwera.")
    identity = firebase_identity(credentials)
    now = now_utc().timestamp()
    if not isinstance(identity.auth_time, int) or not now - 300 <= identity.auth_time <= now + 5:
        fail(403, "RECENT_AUTH_REQUIRED", "Zaloguj się ponownie w Firebase, aby połączyć konta.")

    account = db.scalar(select(Account).where(Account.email == identity.email).with_for_update())
    if account is None or account.status != "active":
        fail(403, "ACCOUNT_PROOF_REQUIRED", "Potwierdź dostęp do dotychczasowego konta.")
    linked = firebase_account(db, identity)
    if linked is not None:
        if linked.id != account.id:
            fail(409, "ACCOUNT_LINK_CONFLICT", "Tożsamość Firebase jest już powiązana.")
        return account_out(linked)

    if body.existing_password is not None:
        proves_access = bool(account.password_hash and verify_password(body.existing_password, account.password_hash))
    else:
        proves_access = identity.google_subject is not None and db.scalar(select(ExternalIdentity.id).where(
            ExternalIdentity.account_id == account.id, ExternalIdentity.provider == "google",
            ExternalIdentity.provider_subject == identity.google_subject,
        )) is not None
    if not proves_access:
        fail(403, "ACCOUNT_PROOF_REQUIRED", "Potwierdź dostęp do dotychczasowego konta.")
    if db.scalar(select(ExternalIdentity.id).where(
        ExternalIdentity.account_id == account.id, ExternalIdentity.provider == "firebase",
    )) is not None:
        fail(409, "ACCOUNT_LINK_CONFLICT", "Konto jest już powiązane z tożsamością Firebase.")

    db.add(ExternalIdentity(account_id=account.id, provider="firebase", provider_subject=identity.subject))
    db.commit()
    return account_out(account)


@app.post("/v1/profile", status_code=201, tags=["profile"], response_model=ProfileResponse)
async def create_profile(body: ProfileInput, request: Request, idempotency_key: str | None = Header(default=None, alias="Idempotency-Key"), account: Account = Depends(get_current_account), db: Session = Depends(get_db)):
    def op():
        if db.scalar(select(NutritionProfile).where(NutritionProfile.account_id == account.id)):
            fail(409, "PROFILE_EXISTS", "Profil dla tego konta już istnieje.")
        require_fresh_id(db, account.id, "profile", str(body.id))
        row = NutritionProfile(
            id=str(body.id), account_id=account.id,
            **body.model_dump(exclude={"id", "goal_effective_from"}),
        )
        db.add(row)
        goal = write_profile_goal(db, account, row, body.goal_effective_from)
        db.flush()
        result = profile_out(row)
        return 201, result, Change.saved("profile", "create", result), Change.saved("nutrition_goal", "update", goal_out(goal))
    return await idempotent(request, db, account, idempotency_key, op)


@app.get("/v1/profile", tags=["profile"], response_model=ProfileResponse)
def get_profile(account: Account = Depends(get_current_account), db: Session = Depends(get_db)) -> ProfileResponse:
    row = db.scalar(select(NutritionProfile).where(NutritionProfile.account_id == account.id))
    if row is None:
        fail(404, "NOT_FOUND", "Profil nie został utworzony.")
    return profile_out(row)


@app.patch("/v1/profile", tags=["profile"], response_model=ProfileResponse)
async def patch_profile(body: ProfilePatch, request: Request, idempotency_key: str | None = Header(default=None, alias="Idempotency-Key"), account: Account = Depends(get_current_account), db: Session = Depends(get_db)):
    def op():
        row = db.scalar(select(NutritionProfile).where(NutritionProfile.account_id == account.id))
        if row is None:
            fail(404, "NOT_FOUND", "Profil nie został utworzony.")
        if body.id is not None and row.id != str(body.id):
            fail(409, "VERSION_CONFLICT", "Profil został zastąpiony na serwerze.", {"current": row.version})
        check_version(row, body.version)
        updates = body.model_dump(exclude={"id", "version", "goal_effective_from"}, exclude_unset=True)
        changed_goal = any(field in updates and updates[field] != getattr(row, field) for field in GOAL_FIELDS)
        for key, value in updates.items():
            setattr(row, key, value)
        goal = write_profile_goal(db, account, row, body.goal_effective_from) if changed_goal else None
        row.version += 1
        row.updated_at = now_utc()
        db.flush()
        result = profile_out(row)
        changes = [Change.saved("profile", "update", result)]
        if goal is not None:
            changes.append(Change.saved("nutrition_goal", "update", goal_out(goal)))
        return 200, result, *changes
    return await idempotent(request, db, account, idempotency_key, op)


@app.delete("/v1/profile", status_code=204, tags=["profile"])
async def delete_profile(request: Request, body: VersionInput | None = None, version: int | None = Query(default=None, ge=1), idempotency_key: str | None = Header(default=None, alias="Idempotency-Key"), account: Account = Depends(get_current_account), db: Session = Depends(get_db), profile_id: uuid.UUID | None = Query(default=None, alias="id")):
    expected_version = delete_version(version, body)
    def op():
        row = db.scalar(select(NutritionProfile).where(NutritionProfile.account_id == account.id))
        if row is None:
            fail(404, "NOT_FOUND", "Profil nie został utworzony.")
        if profile_id is not None and row.id != str(profile_id):
            fail(409, "VERSION_CONFLICT", "Profil został zastąpiony na serwerze.", {"current": row.version})
        check_version(row, expected_version)
        goal = write_profile_goal(db, account, None)
        deletion = Change("profile", row.id, "delete", row.version + 1)
        db.delete(row)
        db.flush()
        return 204, None, deletion, Change.saved("nutrition_goal", "update", goal_out(goal))
    return await idempotent(request, db, account, idempotency_key, op)


def page_query(db: Session, query, cursor: str | None, limit: int):
    try:
        offset = max(0, int(cursor or "0"))
    except ValueError:
        fail(422, "VALIDATION_ERROR", "Nieprawidłowy kursor.", [{"field": "cursor", "reason": "oczekiwano kursora liczbowego"}])
    rows = db.scalars(query.offset(offset).limit(limit + 1)).all()
    more = len(rows) > limit
    rows = rows[:limit]
    return rows, (str(offset + limit) if more else None)


def visible_recipe(db: Session, recipe_id: str, account_id: str):
    row = db.get(RecipeVersion, recipe_id)
    if row is None or (row.visibility == "private" and row.created_by_account_id != account_id):
        fail(404, "NOT_FOUND", "Nie znaleziono przepisu.")
    return row


def plan_summary(rows):
    entries = []
    for row in rows:
        snapshot = row.estimate_snapshot or {}
        per_serving = snapshot.get("estimate_per_serving", snapshot)
        entries.append((row.id, per_serving if isinstance(per_serving, dict) else None, row.servings))
    return summarize_day(entries)


@app.get("/v1/plan", tags=["plan"], response_model=DailyPlanResponse)
def get_plan(date_value: date = Query(alias="date"), limit: int = 100, cursor: str | None = None,
             account: Account = Depends(get_current_account), db: Session = Depends(get_db)):
    if not 1 <= limit <= 100:
        fail(422, "VALIDATION_ERROR", "Limit musi być od 1 do 100.")
    base = select(DailyPlanEntry).where(DailyPlanEntry.account_id == account.id, DailyPlanEntry.local_date == date_value).order_by(DailyPlanEntry.created_at, DailyPlanEntry.id)
    rows, next_cursor = page_query(db, base, cursor, limit)
    all_rows = db.scalars(select(DailyPlanEntry).where(DailyPlanEntry.account_id == account.id, DailyPlanEntry.local_date == date_value)).all()
    return {"date": date_value.isoformat(), "entries": [plan_out(x) for x in rows],
            "totals": plan_summary(all_rows), "goal": goal_for_day(db, account.id, date_value), "next_cursor": next_cursor}


@app.post("/v1/plan/entries", status_code=201, tags=["plan"], response_model=PlanEntryResponse)
async def add_plan_entry(body: PlanEntryInput, request: Request, idempotency_key: str | None = Header(default=None, alias="Idempotency-Key"), account: Account = Depends(get_current_account), db: Session = Depends(get_db)):
    def op():
        require_fresh_id(db, account.id, "plan_entry", str(body.id))
        recipe = visible_recipe(db, body.recipe_version_id, account.id)
        if recipe.kind == "proposal":
            fail(422, "VALIDATION_ERROR", "Zatwierdź proponowaną wersję przed dodaniem jej do planu.")
        estimate = recipe.data.get("estimate_per_serving")
        snapshot = {"estimate_per_serving": estimate} if estimate else None
        row = DailyPlanEntry(id=str(body.id), account_id=account.id, local_date=body.date, recipe_version_id=recipe.id, servings=body.servings, estimate_snapshot=snapshot)
        db.add(row)
        db.flush()
        result = plan_out(row)
        return 201, result, Change.saved("plan_entry", "create", result)
    return await idempotent(request, db, account, idempotency_key, op)


@app.get("/v1/plan/entries/{entry_id}", tags=["plan"], response_model=PlanEntryResponse)
def get_plan_entry(entry_id: str, account: Account = Depends(get_current_account), db: Session = Depends(get_db)):
    return plan_out(resource_for_account(db, DailyPlanEntry, entry_id, account.id))


@app.patch("/v1/plan/entries/{entry_id}", tags=["plan"], response_model=PlanEntryResponse)
async def patch_plan_entry(entry_id: str, body: PlanEntryPatch, request: Request, idempotency_key: str | None = Header(default=None, alias="Idempotency-Key"), account: Account = Depends(get_current_account), db: Session = Depends(get_db)):
    def op():
        row = resource_for_account(db, DailyPlanEntry, entry_id, account.id)
        check_version(row, body.version)
        values = body.model_dump(exclude={"version"}, exclude_unset=True)
        if "recipe_version_id" in values:
            recipe = visible_recipe(db, values["recipe_version_id"], account.id)
            if recipe.kind == "proposal":
                fail(422, "VALIDATION_ERROR", "Zatwierdź proponowaną wersję przed dodaniem jej do planu.")
            values["recipe_version_id"] = recipe.id
            estimate = recipe.data.get("estimate_per_serving")
            row.estimate_snapshot = {"estimate_per_serving": estimate} if estimate else None
        for key, value in values.items():
            setattr(row, "local_date" if key == "date" else key, value)
        row.version += 1
        row.updated_at = now_utc()
        db.flush()
        result = plan_out(row)
        return 200, result, Change.saved("plan_entry", "update", result)
    return await idempotent(request, db, account, idempotency_key, op)


@app.delete("/v1/plan/entries/{entry_id}", status_code=204, tags=["plan"])
async def delete_plan_entry(entry_id: str, request: Request, body: VersionInput | None = None, version: int | None = Query(default=None, ge=1), idempotency_key: str | None = Header(default=None, alias="Idempotency-Key"), account: Account = Depends(get_current_account), db: Session = Depends(get_db)):
    expected_version = delete_version(version, body)
    def op():
        row = resource_for_account(db, DailyPlanEntry, entry_id, account.id)
        check_version(row, expected_version)
        deletion = Change("plan_entry", row.id, "delete", row.version + 1)
        db.delete(row)
        db.flush()
        return 204, None, deletion
    return await idempotent(request, db, account, idempotency_key, op)


@app.get("/v1/diary", tags=["diary"], response_model=DailyDiaryResponse)
def get_diary(date_value: date = Query(alias="date"), limit: int = 100, cursor: str | None = None,
              account: Account = Depends(get_current_account), db: Session = Depends(get_db)):
    if not 1 <= limit <= 100:
        fail(422, "VALIDATION_ERROR", "Limit musi być od 1 do 100.")
    base = select(DiaryEntry).where(DiaryEntry.account_id == account.id, DiaryEntry.local_date == date_value).order_by(DiaryEntry.created_at, DiaryEntry.id)
    rows, next_cursor = page_query(db, base, cursor, limit)
    all_rows = db.scalars(select(DiaryEntry).where(DiaryEntry.account_id == account.id, DiaryEntry.local_date == date_value)).all()
    totals = summarize_day((row.id, row.nutrition_snapshot, 1) for row in all_rows)
    return {"date": date_value.isoformat(), "entries": [diary_out(x) for x in rows],
            "totals": totals, "goal": goal_for_day(db, account.id, date_value), "next_cursor": next_cursor}


@app.post("/v1/diary/entries", status_code=201, tags=["diary"], response_model=DiaryEntryResponse)
async def add_diary_entry(body: DiaryEntryInput, request: Request, idempotency_key: str | None = Header(default=None, alias="Idempotency-Key"), account: Account = Depends(get_current_account), db: Session = Depends(get_db)):
    def op():
        require_fresh_id(db, account.id, "diary_entry", str(body.id))
        plan_id = str(body.plan_entry_id) if body.plan_entry_id else None
        recipe_id = body.recipe_version_id
        name, quantity, unit = body.name, body.quantity, body.unit
        if body.origin == "plan":
            plan = resource_for_account(db, DailyPlanEntry, plan_id, account.id)
            recipe_id = plan.recipe_version_id
            name = name or visible_recipe(db, recipe_id, account.id).data.get("title")
        if recipe_id:
            visible_recipe(db, recipe_id, account.id)
        row = DiaryEntry(id=str(body.id), account_id=account.id, local_date=body.date, origin=body.origin,
                         plan_entry_id=plan_id, recipe_version_id=recipe_id, name=name, quantity=quantity,
                         unit=unit, nutrition_snapshot=body.nutrition_snapshot.model_dump())
        db.add(row)
        db.flush()
        result = diary_out(row)
        return 201, result, Change.saved("diary_entry", "create", result)
    return await idempotent(request, db, account, idempotency_key, op)


@app.get("/v1/diary/entries/{entry_id}", tags=["diary"], response_model=DiaryEntryResponse)
def get_diary_entry(entry_id: str, account: Account = Depends(get_current_account), db: Session = Depends(get_db)):
    return diary_out(resource_for_account(db, DiaryEntry, entry_id, account.id))


@app.patch("/v1/diary/entries/{entry_id}", tags=["diary"], response_model=DiaryEntryResponse)
async def patch_diary_entry(entry_id: str, body: DiaryEntryPatch, request: Request, idempotency_key: str | None = Header(default=None, alias="Idempotency-Key"), account: Account = Depends(get_current_account), db: Session = Depends(get_db)):
    def op():
        row = resource_for_account(db, DiaryEntry, entry_id, account.id)
        check_version(row, body.version)
        for key, value in body.model_dump(exclude={"version"}, exclude_unset=True).items():
            if key == "nutrition_snapshot" and value is not None:
                value = value.model_dump() if hasattr(value, "model_dump") else value
            setattr(row, "local_date" if key == "date" else key, value)
        row.version += 1
        row.updated_at = now_utc()
        db.flush()
        result = diary_out(row)
        return 200, result, Change.saved("diary_entry", "update", result)
    return await idempotent(request, db, account, idempotency_key, op)


@app.delete("/v1/diary/entries/{entry_id}", status_code=204, tags=["diary"])
async def delete_diary_entry(entry_id: str, request: Request, body: VersionInput | None = None, version: int | None = Query(default=None, ge=1), idempotency_key: str | None = Header(default=None, alias="Idempotency-Key"), account: Account = Depends(get_current_account), db: Session = Depends(get_db)):
    expected_version = delete_version(version, body)
    def op():
        row = resource_for_account(db, DiaryEntry, entry_id, account.id)
        check_version(row, expected_version)
        deletion = Change("diary_entry", row.id, "delete", row.version + 1)
        db.delete(row)
        db.flush()
        return 204, None, deletion
    return await idempotent(request, db, account, idempotency_key, op)


@app.get("/v1/operations/{operation_id}", tags=["sync"], response_model=OperationReceiptResponse)
def operation_receipt(operation_id: uuid.UUID, account: Account = Depends(get_current_account), db: Session = Depends(get_db)):
    receipt = db.scalar(select(OperationReceipt).where(
        OperationReceipt.account_id == account.id, OperationReceipt.operation_id == str(operation_id),
    ))
    if receipt is None:
        fail(404, "NOT_FOUND", "Nie znaleziono potwierdzenia operacji.")
    change = db.scalar(select(AccountChange).where(
        AccountChange.account_id == account.id, AccountChange.operation_id == receipt.operation_id,
    ).order_by(AccountChange.sequence).limit(1))
    return {"operation_id": receipt.operation_id, "applied_at": utc_timestamp(receipt.created_at),
            "resource_type": change.resource_type if change else None,
            "resource_id": change.resource_id if change else None,
            "action": change.action if change else None,
            "result_version": change.version if change else None}


@app.get("/v1/sync/changes", tags=["sync"], response_model=SyncPageResponse)
def sync_account(
    cursor: str | None = Query(default=None, max_length=2048),
    limit: int = Query(default=100, ge=1, le=100),
    account: Account = Depends(get_current_account),
    db: Session = Depends(get_db),
):
    try:
        if db.scalar(select(Account.status).where(Account.id == account.id).with_for_update(read=True)) != "active":
            fail(401, "SESSION_REVOKED", "Sesja została unieważniona.")
        secret = settings.jwt_secret
        if cursor is None:
            state = {"mode": "snapshot", "sequence": journal_head(db, account.id)}
        else:
            try:
                state = read_cursor(secret, account.id, cursor)
            except CursorExpired:
                fail(410, "SYNC_CURSOR_EXPIRED", "Kursor synchronizacji wygasł. Pobierz aktualną migawkę konta.")
            except ValueError:
                fail(422, "VALIDATION_ERROR", "Nieprawidłowy kursor synchronizacji.")
        as_of = state.setdefault("as_of", utc_timestamp(now_utc()))
        mode = state["mode"]
        if mode == "snapshot":
            collections = (
                ("profile", NutritionProfile, NutritionProfile.id, profile_out),
                ("nutrition_goal", NutritionGoal, NutritionGoal.effective_from, goal_out),
                ("plan_entry", DailyPlanEntry, DailyPlanEntry.id, plan_out),
                ("diary_entry", DiaryEntry, DiaryEntry.id, diary_out),
            )
            items, continuation = snapshot_page(db, account.id, state, limit, collections)
            checkpoint = state["sequence"]
        else:
            items, continuation, checkpoint = delta_page(db, account.id, state, limit)
        next_cursor = make_cursor(secret, account.id, continuation) if continuation is not None else None
        sync_cursor = make_cursor(secret, account.id, {"mode": "delta", "sequence": checkpoint}) if continuation is None else None
        return {"mode": mode, "items": items, "next_cursor": next_cursor, "sync_cursor": sync_cursor, "as_of": as_of}
    finally:
        db.rollback()


def recipe_card(db: Session, version_id: str, account_id: str):
    version = visible_recipe(db, version_id, account_id)
    source = db.get(RecipeSource, version.source_id)
    data = version.data
    return {"recipe_version_id": version.id, "title": data.get("title") or (source.title if source else "Przepis"),
            "source": {"url": source.canonical_url, "domain": source.source_domain, "retrieved_at": source.retrieved_at.isoformat()} if source else None,
            "estimate_per_serving": data.get("estimate_per_serving"), "match": data.get("match", {"status": "unverified", "reasons": ["brak weryfikacji składu"]}),
            "model_status": data.get("model_status")}


@app.get("/v1/recipes/{version_id}", tags=["recipes"], response_model=dict)
def get_recipe(version_id: str, account: Account = Depends(get_current_account), db: Session = Depends(get_db)):
    row = visible_recipe(db, version_id, account.id)
    data = row.data
    return {**recipe_card(db, version_id, account.id),
            "ingredients": data.get("ingredients"), "instructions": data.get("instructions"),
            "servings": data.get("servings"), "total_mass_g": data.get("total_mass_g"),
            "prep_time_minutes": data.get("prep_time_minutes"), "cook_time_minutes": data.get("cook_time_minutes"),
            "declared_nutrition": data.get("declared_nutrition"), "estimate_total": data.get("estimate_total"),
            "estimate_per_serving": data.get("estimate_per_serving"), "missing": data.get("missing", []),
            "model_status": data.get("model_status"), "template_type": data.get("template_type"),
            "changes": data.get("changes", []), "match": data.get("match"),
            "provenance": {"parent_version_id": row.parent_version_id, "kind": row.kind}}


@app.post("/v1/recipes/{version_id}/variants", status_code=201, tags=["recipes"])
async def make_variant(version_id: str, body: RecipeVariantInput, request: Request, idempotency_key: str | None = Header(default=None, alias="Idempotency-Key"), account: Account = Depends(get_current_account), db: Session = Depends(get_db)):
    def op():
        parent = visible_recipe(db, version_id, account.id)
        data = copy.deepcopy(parent.data)
        data["changes"] = body.changes
        if body.servings is not None:
            data["servings"] = body.servings
        if body.ingredients is not None:
            prior = {str(x.get("id")): x for x in data.get("ingredients", []) if isinstance(x, dict) and x.get("id")}
            incoming = [item.model_dump(mode="json") for item in body.ingredients]
            for item in incoming:
                old_item = prior.get(str(item.get("id")))
                if old_item and old_item.get("name", "").casefold() == item["name"].casefold():
                    for key in ("nutrition_snapshot", "match"):
                        if key in old_item:
                            item[key] = old_item[key]
            data["ingredients"] = incoming
        data["variant_status"] = "approved" if body.approved else "proposed"
        if body.ingredients is not None:
            data.update(estimate_recipe(data["ingredients"], data.get("servings")))
        else:
            data["estimate_total"] = None
            data["estimate_per_serving"] = None
            data["missing"] = [{"field": "ingredients", "reason": "Zmiana wymaga ponownego podania składu do przeliczenia."}]
        row = RecipeVersion(source_id=parent.source_id, parent_version_id=parent.id, created_by_account_id=account.id,
                            visibility="private", kind="approved" if body.approved else "proposal", data=data)
        db.add(row)
        db.flush()
        return 201, {**recipe_card(db, row.id, account.id), **row.data}, Change("recipe_variant", row.id, "create")
    return await idempotent(request, db, account, idempotency_key, op)


@app.get("/v1/recipes/{version_id}/estimate", tags=["recipes"])
def recipe_estimate(version_id: str, account: Account = Depends(get_current_account), db: Session = Depends(get_db)):
    row = visible_recipe(db, version_id, account.id)
    estimate = row.data.get("estimate_per_serving")
    if estimate is None:
        return {"recipe_version_id": row.id, "estimate_total": None, "estimate_per_serving": None,
                "completeness": "partial", "missing": row.data.get("missing", [{"field": "estimate", "reason": "Brak skonfigurowanej bazy żywieniowej."}]),
                "calculated_at": None, "calculation_version": None, "sources": []}
    return {"recipe_version_id": row.id, "estimate_total": row.data.get("estimate_total"),
            "estimate_per_serving": estimate, "completeness": estimate.get("completeness", "partial"),
            "missing": row.data.get("missing", []), "calculated_at": row.data.get("calculated_at"),
            "calculation_version": row.data.get("calculation_version"), "sources": row.data.get("sources", [])}


@app.patch("/v1/recipes/{version_id}/ingredients/{ingredient_id}/match", tags=["recipes"])
async def update_match(version_id: str, ingredient_id: str, body: MatchInput, request: Request, idempotency_key: str | None = Header(default=None, alias="Idempotency-Key"), account: Account = Depends(get_current_account), db: Session = Depends(get_db)):
    def op():
        parent = visible_recipe(db, version_id, account.id)
        if parent.created_by_account_id != account.id:
            fail(404, "NOT_FOUND", "Nie znaleziono prywatnej wersji przepisu.")
        check_version(type("V", (), {"version": int(parent.data.get("version", 1))})(), body.version)
        data = copy.deepcopy(parent.data)
        ingredients = data.get("ingredients")
        if not isinstance(ingredients, list):
            fail(422, "INSUFFICIENT_DATA", "Brak składników do dopasowania.")
        ingredient = next((x for x in ingredients if x.get("id") == ingredient_id), None)
        if ingredient is None:
            fail(404, "NOT_FOUND", "Nie znaleziono składnika.")
        nutrition = ingredient.get("nutrition_snapshot")
        if body.product_id and (not isinstance(nutrition, dict) or nutrition.get("product_id") != body.product_id):
            ingredient.pop("nutrition_snapshot", None)
        ingredient.update({"match": {"product_id": body.product_id, "product_name": body.product_name, "status": "selected" if body.product_id else "unverified"},
                           "quantity": body.quantity if body.quantity is not None else ingredient.get("quantity"),
                           "unit": body.unit if body.unit is not None else ingredient.get("unit")})
        data.update({"ingredients": ingredients, "version": body.version + 1})
        data.update(estimate_recipe(ingredients, data.get("servings")))
        row = RecipeVersion(source_id=parent.source_id, parent_version_id=parent.id,
                            created_by_account_id=account.id, visibility="private", kind="approved", data=data)
        db.add(row)
        db.flush()
        return 200, {**recipe_card(db, row.id, account.id), **row.data}, Change("food_match", row.id, "update", data["version"])
    return await idempotent(request, db, account, idempotency_key, op)


@app.post("/v1/recipe-searches", status_code=202, tags=["search"], response_model=SearchCreatedResponse)
async def create_search(body: SearchCriteria, request: Request,
                        idempotency_key: str | None = Header(default=None, alias="Idempotency-Key"),
                        account: Account = Depends(get_current_account), db: Session = Depends(get_db)):
    def op():
        now = now_utc()
        if db.get_bind().dialect.name == "postgresql":
            db.execute(select(func.pg_advisory_xact_lock(SEARCH_ADMISSION_LOCK)))
        active_count = db.scalar(select(func.count()).select_from(SearchRequest).where(
            SearchRequest.status.in_(ACTIVE_SEARCH_STATES),
            or_(SearchRequest.status != "pending", SearchRequest.deadline_at > now),
        ))
        if active_count >= SEARCH_CAPACITY:
            fail(429, "SEARCH_QUEUE_FULL", "Kolejka wyszukiwania jest pełna. Spróbuj ponownie za chwilę.",
                 headers={"Retry-After": "3"})
        job = SearchRequest(account_id=account.id, criteria=body.model_dump(exclude_none=True), status="pending",
                            created_at=now, deadline_at=now + timedelta(seconds=settings.search_timeout_seconds))
        db.add(job)
        db.flush()
        response = {"search_id": job.id, "status": job.status, "created_at": now.isoformat(), "deadline_at": job.deadline_at.isoformat()}
        return 202, response, Change("recipe_search", job.id, "create")
    response = await idempotent(request, db, account, idempotency_key, op)
    if wakeup := getattr(request.app.state, "search_wakeup", None):
        wakeup.set()
    return response


def run_search(search_id: str):
    with SessionLocal() as db:
        job = db.get(SearchRequest, search_id, with_for_update=True)
        if job is None or job.status not in ACTIVE_SEARCH_STATES:
            return
        if job.cancel_requested or job.deadline_at <= now_utc():
            complete_search(job, "failed", error=SEARCH_TIMEOUT_ERROR)
            db.commit()
            return
        job.status = "running"
        criteria = dict(job.criteria)
        deadline = job.deadline_at
        seen_urls = set(db.scalars(
            select(RecipeSource.canonical_url).join(RecipeVersion, RecipeVersion.source_id == RecipeSource.id)
            .where(RecipeVersion.id.in_(job.result_ids or []))
        )) if job.result_ids else set()
        db.commit()
    remaining = (deadline - now_utc()).total_seconds()
    if remaining <= 0:
        finish_search(search_id, "failed", error=SEARCH_TIMEOUT_ERROR)
        return
    if not settings.recipe_source_terms_confirmed:
        finish_search(search_id, "failed", error={"code": "SOURCE_UNAVAILABLE", "message": "Przed użyciem źródła operator musi potwierdzić warunki serwisu."})
        return
    headers = {"Authorization": f"Bearer {settings.recipe_discovery_api_key}"} if settings.recipe_discovery_api_key else {}
    try:
        if settings.recipe_discovery_url:
            response = httpx.post(settings.recipe_discovery_url, json=criteria, headers=headers,
                                  timeout=httpx.Timeout(min(remaining, settings.ai_read_timeout_seconds), connect=min(remaining, settings.ai_connect_timeout_seconds)))
            response.raise_for_status()
            payload = response.json()
        else:
            payload = discover_metadata(criteria, remaining)
        candidates = payload.get("results", [])
        warnings = payload.get("warnings", [])
        for candidate in candidates[:criteria.get("limit", 20)]:
            if not search_can_continue(search_id):
                break
            if not isinstance(candidate, dict) or not isinstance(candidate.get("source"), dict):
                continue
            url = candidate["source"].get("url")
            if not isinstance(url, str) or not is_source_url(url) or url in seen_urls:
                continue
            seen_urls.add(url)
            extraction_input = candidate.pop("extraction_input", None)
            if extraction_input is not None and not may_process_source_content(
                candidate, settings.source_content_processing_allowed
            ):
                warnings = list(warnings) + ["SOURCE_CONTENT_RESTRICTED"]
                extraction_input = None
            if extraction_input is not None:
                remaining = (deadline - now_utc()).total_seconds()
                if remaining <= 0:
                    warnings = list(warnings) + ["SEARCH_TIMEOUT"]
                    break
                try:
                    extracted = extract_recipe(str(extraction_input), str(candidate.get("title", "")),
                                               min(remaining, settings.ai_read_timeout_seconds))
                    candidate = {**candidate, **extracted}
                except ModelUnavailable:
                    candidate = {**candidate, **fallback_recipe_template(str(candidate.get("title", "")))}
                    warnings = list(warnings) + ["MODEL_FALLBACK_TEMPLATE"]
            save_candidate(search_id, candidate)
        with SessionLocal() as db:
            job = db.get(SearchRequest, search_id, with_for_update=True)
            if job is None or job.status not in ACTIVE_SEARCH_STATES:
                return
            if now_utc() >= job.deadline_at:
                complete_search(job, "partial" if job.result_ids else "failed",
                                warnings=[*warnings, "SEARCH_TIMEOUT"], error=None if job.result_ids else SEARCH_TIMEOUT_ERROR)
            else:
                complete_search(job, "partial" if warnings else "completed", warnings=warnings)
            db.commit()
    except Exception as exc:
        logger.warning("Recipe discovery failed search_id=%s type=%s", search_id, type(exc).__name__)
        code = "SEARCH_TIMEOUT" if isinstance(exc, httpx.TimeoutException) else "SOURCE_UNAVAILABLE"
        finish_search(search_id, "partial" if search_has_results(search_id) else "failed",
                      warnings=[code], error=None if search_has_results(search_id) else {"code": code, "message": "Źródło przepisów jest niedostępne."})


def save_candidate(search_id: str, candidate: dict):
    # The configured adapter must observe the source allowlist, robots.txt, terms and content-use policy.
    try:
        title = str(candidate["title"]).strip()[:500]
        url = str(candidate["source"]["url"])
        parsed = urlparse(url)
        if not title or not is_source_url(url):
            return
        permitted = may_process_source_content(candidate, settings.source_content_processing_allowed)
        usage = candidate["usage_status"] if permitted else "metadata_only"
        domain = parsed.hostname
        with SessionLocal() as db:
            job = db.get(SearchRequest, search_id, with_for_update=True)
            if job is None or job.status != "running" or job.cancel_requested or job.deadline_at <= now_utc():
                return
            source = db.scalar(select(RecipeSource).where(RecipeSource.canonical_url == url))
            if source is None:
                source = RecipeSource(canonical_url=url, title=title[:500], source_domain=domain, retrieved_at=now_utc(), usage_status=usage)
                db.add(source)
                db.flush()
            else:
                source.title = title[:500]
                source.source_domain = domain
                source.retrieved_at = now_utc()
                source.usage_status = usage
            for prior_id in job.result_ids or []:
                prior = db.get(RecipeVersion, prior_id)
                if prior is not None and prior.source_id == source.id:
                    return
            # Only retain extracted content when the adapter explicitly attests to a permitted basis.
            data = {"title": title, "estimate_total": None, "estimate_per_serving": None,
                    "missing": [{"field": "ingredients", "reason": "Dane składników nie zostały trwale zachowane bez potwierdzonej podstawy użycia."}],
                    "match": {"status": "unverified", "reasons": ["niezweryfikowany skład"]}}
            if permitted:
                for key in ("ingredients", "servings", "total_mass_g", "prep_time_minutes", "cook_time_minutes",
                            "declared_nutrition", "changes", "model_status", "template_type"):
                    if key in candidate:
                        data[key] = candidate[key]
                if candidate.get("model_status") == "fallback_template":
                    data["missing"] = candidate.get("missing", data["missing"])
                calculation = estimate_recipe(data.get("ingredients"), data.get("servings"))
                data.update(calculation)
            profile = db.scalar(select(NutritionProfile).where(NutritionProfile.account_id == job.account_id))
            data["match"] = assess_match(data, profile, job.criteria)
            version = RecipeVersion(source_id=source.id, data=data, visibility="shared", kind="source")
            db.add(version)
            db.flush()
            ids = list(job.result_ids or [])
            if version.id not in ids:
                ids.append(version.id)
            job.result_ids = ids
            db.commit()
    except (KeyError, TypeError, ValueError):
        return


def assess_match(recipe_data: dict, profile: NutritionProfile | None, criteria: dict):
    ingredients = recipe_data.get("ingredients") or []
    names = [str(x.get("name", "")).casefold() for x in ingredients if isinstance(x, dict)]
    reasons = []
    if profile is None or not names:
        reasons.append("brak profilu lub niepełnej listy składników")
    exclusions = [*((profile.allergens or []) if profile else []), *((profile.excluded_products or []) if profile else [])]
    detected = sorted({term for term in exclusions if any(str(term).casefold() in name for name in names)})
    if detected:
        reasons.append("wykryto zadeklarowane wykluczenia")
    criteria_used = []
    criteria_not_met = []
    criteria_unverifiable = []
    if criteria.get("dish_name"):
        criteria_used.append("dish_name")
    if criteria.get("vegetarian_only"):
        criteria_unverifiable.append("vegetarian_only")
    maximum_time = criteria.get("max_time_minutes")
    if maximum_time is not None:
        prep, cook = recipe_data.get("prep_time_minutes"), recipe_data.get("cook_time_minutes")
        if prep is None or cook is None:
            criteria_unverifiable.append("max_time_minutes")
        elif (prep or 0) + (cook or 0) > maximum_time:
            criteria_not_met.append("max_time_minutes")
        else:
            criteria_used.append("max_time_minutes")
    maximum_ingredients = criteria.get("max_ingredient_count")
    if maximum_ingredients is not None:
        if not ingredients:
            criteria_unverifiable.append("max_ingredient_count")
        elif len(ingredients) > maximum_ingredients:
            criteria_not_met.append("max_ingredient_count")
        else:
            criteria_used.append("max_ingredient_count")
    estimate = recipe_data.get("estimate_per_serving") or {}
    for key in ("kcal", "protein_g", "carbohydrate_g", "fat_g"):
        bounds = criteria.get({"kcal": "kcal_per_serving", "protein_g": "protein_g_per_serving",
                              "carbohydrate_g": "carbohydrate_g_per_serving", "fat_g": "fat_g_per_serving"}[key])
        if bounds is None:
            continue
        value = estimate.get(key)
        if value is None:
            criteria_unverifiable.append(key)
        elif (("min" in bounds and value < bounds["min"]) or ("max" in bounds and value > bounds["max"])):
            criteria_not_met.append(key)
        else:
            criteria_used.append(key)
    if criteria_unverifiable:
        reasons.append("część kryteriów nie ma wystarczających danych")
    if not detected:
        reasons.append("brak potwierdzenia bezpieczeństwa alergicznego")
    return {"status": "incompatible" if detected else "unverified", "reasons": reasons,
            "detected": detected, "criteria_used": criteria_used,
            "criteria_not_met": criteria_not_met, "criteria_unverifiable": criteria_unverifiable}


def search_can_continue(search_id: str) -> bool:
    with SessionLocal() as db:
        return db.scalar(select(SearchRequest.id).where(
            SearchRequest.id == search_id,
            SearchRequest.status == "running",
            SearchRequest.cancel_requested.is_(False),
            SearchRequest.deadline_at > now_utc(),
        )) is not None


def search_has_results(search_id: str) -> bool:
    with SessionLocal() as db:
        job = db.get(SearchRequest, search_id)
        return bool(job and job.result_ids)


def complete_search(job: SearchRequest, status: str, warnings=None, error=None):
    job.status = "cancelled" if job.cancel_requested else status
    job.warnings = [] if job.cancel_requested else (warnings or [])
    job.error = None if job.cancel_requested else error
    job.finished_at = now_utc()
    job.expires_at = job.finished_at + timedelta(days=settings.search_retention_days)


def finish_search(search_id: str, status: str, warnings=None, error=None):
    with SessionLocal() as db:
        job = db.get(SearchRequest, search_id, with_for_update=True)
        if job is None or job.status not in ACTIVE_SEARCH_STATES:
            return
        complete_search(job, status, warnings, error)
        db.commit()


def search_result(db: Session, job: SearchRequest, account_id: str, cursor: str | None, limit: int):
    if job.status == "expired":
        fail(410, "SEARCH_EXPIRED", "Wyniki wyszukiwania wygasły.")
    if job.expires_at is not None and job.expires_at <= now_utc():
        fail(410, "SEARCH_EXPIRED", "Wyniki wyszukiwania wygasły.")
    try:
        offset = max(0, int(cursor or "0"))
    except ValueError:
        fail(422, "VALIDATION_ERROR", "Nieprawidłowy kursor.")
    ids = job.result_ids or []
    selected = ids[offset:offset + limit + 1]
    more = len(selected) > limit
    results = [recipe_card(db, rid, account_id) for rid in selected[:limit]]
    return {"search_id": job.id, "status": job.status, "results": results,
            "next_cursor": str(offset + limit) if more else None, "warnings": job.warnings or [], "error": job.error,
            "created_at": job.created_at.isoformat(), "deadline_at": job.deadline_at.isoformat(),
            "finished_at": job.finished_at.isoformat() if job.finished_at else None,
            "expires_at": job.expires_at.isoformat() if job.expires_at else None}


def expire_old_searches(db: Session):
    expired = db.scalars(select(SearchRequest).where(
        SearchRequest.expires_at.is_not(None), SearchRequest.expires_at <= now_utc(), SearchRequest.status != "expired"
    )).all()
    source_ids = set()
    for job in expired:
        for version_id in job.result_ids or []:
            version = db.get(RecipeVersion, version_id)
            if version is not None:
                source_ids.add(version.source_id)
        job.status = "expired"
        job.result_ids = []
        job.criteria = {}
        job.warnings = []
        job.error = None
    if expired:
        protected_ids = set()
        for active_job in db.scalars(select(SearchRequest).where(SearchRequest.status != "expired")).all():
            protected_ids.update(active_job.result_ids or [])
        protected_ids.update(db.scalars(select(DailyPlanEntry.recipe_version_id)).all())
        protected_ids.update(db.scalars(select(DiaryEntry.recipe_version_id).where(DiaryEntry.recipe_version_id.is_not(None))).all())
        for source_id in source_ids:
            versions = db.scalars(select(RecipeVersion).where(RecipeVersion.source_id == source_id)).all()
            if any(version.id in protected_ids for version in versions):
                continue
            for version in versions:
                db.delete(version)
            source = db.get(RecipeSource, source_id)
            if source is not None:
                db.delete(source)
    if expired:
        db.commit()


@app.get("/v1/recipe-searches/{search_id}", tags=["search"], response_model=SearchResponse)
def get_search(search_id: str, limit: int = 20, cursor: str | None = None, account: Account = Depends(get_current_account), db: Session = Depends(get_db)):
    if not 1 <= limit <= 100:
        fail(422, "VALIDATION_ERROR", "Limit musi być od 1 do 100.")
    job = db.get(SearchRequest, search_id, with_for_update=True)
    if job is None or job.account_id != account.id:
        fail(404, "NOT_FOUND", "Nie znaleziono zadania wyszukiwania.")
    if job.status == "expired" or (job.expires_at is not None and job.expires_at <= now_utc()):
        expire_old_searches(db)
        fail(410, "SEARCH_EXPIRED", "Wyniki wyszukiwania wygasły.")
    if job.status in ACTIVE_SEARCH_STATES and now_utc() >= job.deadline_at:
        complete_search(job, "partial" if job.result_ids else "failed",
                        warnings=[*(job.warnings or []), "SEARCH_TIMEOUT"], error=None if job.result_ids else SEARCH_TIMEOUT_ERROR)
        db.commit()
    return search_result(db, job, account.id, cursor, limit)


@app.post("/v1/recipe-searches/{search_id}/cancel", tags=["search"], response_model=CancelSearchResponse,
          responses={202: {"model": CancelSearchResponse, "description": "Anulowanie przyjęte"}})
async def cancel_search(search_id: str, request: Request, idempotency_key: str | None = Header(default=None, alias="Idempotency-Key"), account: Account = Depends(get_current_account), db: Session = Depends(get_db)):
    def op():
        job = db.get(SearchRequest, search_id, with_for_update=True)
        if job is None or job.account_id != account.id:
            fail(404, "NOT_FOUND", "Nie znaleziono zadania wyszukiwania.")
        if job.status == "expired":
            fail(410, "SEARCH_EXPIRED", "Wyniki wyszukiwania wygasły.")
        change = Change("recipe_search", job.id, "cancel")
        if job.status in {"completed", "partial", "failed", "cancelled"}:
            return 200, {"search_id": job.id, "status": job.status}, change
        job.cancel_requested = True
        if job.status == "pending":
            complete_search(job, "cancelled")
            return 200, {"search_id": job.id, "status": job.status}, change
        job.status = "cancelling"
        db.flush()
        return 202, {"search_id": job.id, "status": job.status}, change
    return await idempotent(request, db, account, idempotency_key, op)

