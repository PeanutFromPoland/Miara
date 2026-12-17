import base64
import hashlib
import json
import uuid
from dataclasses import dataclass
from datetime import date, datetime, timedelta, timezone

from cryptography.fernet import Fernet, InvalidToken
from sqlalchemy import func, null, or_, select, update
from sqlalchemy.orm import Session

from app.models import AccountChange, OperationReceipt, now_utc


SYNC_TYPES = ("profile", "nutrition_goal", "plan_entry", "diary_entry")
DELETE_MARKERS = {"profile": "daily_kcal_target", "plan_entry": "servings", "diary_entry": "origin"}
CURSOR_TTL = int(timedelta(days=30).total_seconds())


@dataclass(frozen=True)
class Change:
    resource_type: str
    resource_id: str
    action: str
    version: int | None = None
    resource: dict | None = None

    @classmethod
    def saved(cls, resource_type: str, action: str, resource: dict):
        return cls(resource_type, resource["id"], action, resource["version"], resource)


class CursorExpired(ValueError):
    pass


def goal_id(account_id: str, effective_from: date) -> str:
    return str(uuid.uuid5(uuid.NAMESPACE_URL, f"miara:{account_id}:goal:{effective_from.isoformat()}"))


def utc_timestamp(value: datetime) -> str:
    if value.tzinfo is None:
        value = value.replace(tzinfo=timezone.utc)
    return value.astimezone(timezone.utc).isoformat().replace("+00:00", "Z")


def was_deleted(db: Session, account_id: str, resource_type: str, resource_id: str) -> bool:
    return db.scalar(select(AccountChange.sequence).where(
        AccountChange.account_id == account_id,
        AccountChange.resource_type == resource_type,
        AccountChange.resource_id == resource_id,
        AccountChange.action == "delete",
    ).limit(1)) is not None


def record_changes(db: Session, account_id: str, operation_id: str, changes):
    for change in changes:
        if change.action == "delete" and change.resource_type in DELETE_MARKERS:
            same_resource = (
                AccountChange.account_id == account_id,
                AccountChange.resource_type == change.resource_type,
                AccountChange.resource_id == change.resource_id,
            )
            matching_operations = select(AccountChange.operation_id).where(*same_resource)
            db.execute(update(OperationReceipt).where(
                OperationReceipt.account_id == account_id,
                or_(
                    OperationReceipt.operation_id.in_(matching_operations),
                    (
                        OperationReceipt.response_body["id"].as_string() == change.resource_id
                    ) & OperationReceipt.response_body[DELETE_MARKERS[change.resource_type]].as_string().is_not(None),
                ),
            ).values(response_body=null()))
            db.execute(update(AccountChange).where(*same_resource).values(resource=null()))
        db.add(AccountChange(
            account_id=account_id, operation_id=operation_id, resource_type=change.resource_type,
            resource_id=change.resource_id, action=change.action, version=change.version,
            resource=change.resource,
        ))


def _codec(secret: str) -> Fernet:
    key = hashlib.sha256(b"miara sync cursor\0" + secret.encode()).digest()
    return Fernet(base64.urlsafe_b64encode(key))


def make_cursor(secret: str, account_id: str, state: dict) -> str:
    data = {"v": 1, "account": account_id, **state}
    return _codec(secret).encrypt(json.dumps(data, separators=(",", ":")).encode()).decode()


def read_cursor(secret: str, account_id: str, token: str) -> dict:
    if len(token) > 2048:
        raise ValueError("Invalid sync cursor")
    codec = _codec(secret)
    try:
        data = json.loads(codec.decrypt(token.encode()))
        issued_at = codec.extract_timestamp(token)
    except (InvalidToken, ValueError, TypeError) as exc:
        raise ValueError("Invalid sync cursor") from exc
    if not isinstance(data, dict) or data.get("v") != 1 or data.get("account") != account_id:
        raise ValueError("Invalid sync cursor")
    if now_utc().timestamp() - issued_at > CURSOR_TTL:
        raise CursorExpired("Expired sync cursor")
    if (data.get("mode") not in {"snapshot", "delta"}
            or not isinstance(data.get("sequence"), int) or data["sequence"] < 0):
        raise ValueError("Invalid sync cursor")
    return data


def journal_head(db: Session, account_id: str) -> int:
    return db.scalar(select(func.max(AccountChange.sequence)).where(AccountChange.account_id == account_id)) or 0


def _upsert(resource_type, resource_id, version, resource):
    return {"action": "upsert", "resource_type": resource_type, "resource_id": resource_id,
            "version": version, "resource": resource}


def snapshot_page(db: Session, account_id: str, state: dict, limit: int, collections: tuple):
    phase = state.get("phase", 0)
    last_key = state.get("key")
    items = []
    # The anchor marks changes committed before the snapshot. Changes during
    # pagination are checked again in the delta after the final page.
    for index in range(phase, len(collections)):
        kind, model, key, serialize = collections[index]
        query = select(model).where(model.account_id == account_id).order_by(key).limit(limit + 1 - len(items))
        if index == phase and last_key is not None:
            bound = date.fromisoformat(last_key) if kind == "nutrition_goal" else last_key
            query = query.where(key > bound)
        for row in db.scalars(query):
            data = serialize(row)
            item = _upsert(kind, data["id"], data["version"], data)
            items.append((index, str(getattr(row, key.key)), item))
        if len(items) > limit:
            break
    if len(items) > limit:
        phase, last_key, _ = items[limit - 1]
        continuation = {**state, "phase": phase, "key": last_key}
    else:
        continuation = None
    return [item for _, _, item in items[:limit]], continuation


def delta_page(db: Session, account_id: str, state: dict, limit: int):
    until = state["until"] if "until" in state else journal_head(db, account_id)
    changes = list(db.scalars(select(AccountChange).where(
        AccountChange.account_id == account_id,
        AccountChange.sequence > state["sequence"],
        AccountChange.sequence <= until,
        AccountChange.resource_type.in_(SYNC_TYPES),
        or_(AccountChange.action == "delete", AccountChange.resource.is_not(None)),
    ).order_by(AccountChange.sequence).limit(limit + 1)))
    items = []
    for change in changes[:limit]:
        if change.action == "delete":
            items.append({"action": "delete", "resource_type": change.resource_type,
                          "resource_id": change.resource_id, "version": change.version,
                          "deleted_at": utc_timestamp(change.created_at)})
        else:
            items.append(_upsert(change.resource_type, change.resource_id, change.version, change.resource))
    continuation = {**state, "until": until, "sequence": changes[limit - 1].sequence} if len(changes) > limit else None
    return items, continuation, until
