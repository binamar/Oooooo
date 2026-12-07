"""FastAPI server exposing Robin OSINT workflows over authenticated HTTP."""

import logging
from typing import Literal, Optional
from fastapi import Depends, FastAPI, HTTPException, Query, status
from pydantic import BaseModel, Field

from auth import verify_auth_and_rate_limit
from robin_bridge import RobinService

# Suppress query/result logging across server loggers.
logging.basicConfig(level=logging.WARNING)
for _noisy in ("uvicorn.access", "httpx", "httpcore"):
    logging.getLogger(_noisy).setLevel(logging.WARNING)

app = FastAPI(
    title="Robin OSINT Server",
    version="1.0.0",
    docs_url=None,
    redoc_url=None,
    openapi_url=None,
)

# CORS intentionally omitted (browser cross-origin access disabled).
service = RobinService()


class CreateInvestigationRequest(BaseModel):
    query: str = Field(..., min_length=2, max_length=500)
    model: Optional[str] = Field(default=None, max_length=160)
    preset: Literal["threat_intel", "ransomware_malware", "breach_leak", "darkweb_marketplace"] = "threat_intel"
    custom_instructions: str = Field(default="", max_length=1000)
    engines: Optional[list[str]] = Field(default=None, max_length=25)
    depth: Literal["quick", "standard", "deep"] = "standard"
    time_limit_seconds: Optional[int] = Field(default=None, ge=30, le=1800)


class FollowupMessage(BaseModel):
    role: Literal["user", "assistant"]
    content: str = Field(..., min_length=1, max_length=8000)


class FollowupRequest(BaseModel):
    question: str = Field(..., min_length=1, max_length=2000)
    history: list[FollowupMessage] = Field(default_factory=list, max_length=20)
    model: Optional[str] = Field(default=None, max_length=160)


@app.get("/health", dependencies=[Depends(verify_auth_and_rate_limit)])
def get_health():
    return service.get_health()


@app.get("/models", dependencies=[Depends(verify_auth_and_rate_limit)])
def get_models(refresh: bool = Query(default=False)):
    return service.list_models(refresh=refresh)


@app.post(
    "/investigations",
    status_code=status.HTTP_202_ACCEPTED,
    dependencies=[Depends(verify_auth_and_rate_limit)],
)
def create_investigation(payload: CreateInvestigationRequest):
    try:
        return service.start_investigation(
            query=payload.query.strip(),
            model=payload.model,
            preset=payload.preset,
            custom_instructions=payload.custom_instructions.strip(),
            engines=payload.engines,
            depth=payload.depth,
            time_limit_seconds=payload.time_limit_seconds,
        )
    except ValueError as exc:
        raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail=str(exc)) from exc


@app.get("/investigations", dependencies=[Depends(verify_auth_and_rate_limit)])
def list_investigations():
    return {"investigations": service.list_investigations()}


@app.get("/investigations/{investigation_id}", dependencies=[Depends(verify_auth_and_rate_limit)])
def get_investigation(investigation_id: str):
    item = service.get_investigation(investigation_id)
    if item is None:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Investigation not found.")
    return item


@app.delete("/investigations/{investigation_id}", dependencies=[Depends(verify_auth_and_rate_limit)])
def delete_investigation(investigation_id: str):
    if not service.delete_investigation(investigation_id):
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Investigation not found.")
    return {"deleted": True, "id": investigation_id}


@app.post("/investigations/{investigation_id}/followup", dependencies=[Depends(verify_auth_and_rate_limit)])
def post_followup(investigation_id: str, payload: FollowupRequest):
    try:
        return service.ask_followup(
            raw_id=investigation_id,
            question=payload.question.strip(),
            history=[m.model_dump() for m in payload.history],
            model=payload.model,
        )
    except FileNotFoundError as exc:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail=str(exc)) from exc
    except ValueError as exc:
        raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail=str(exc)) from exc


@app.get("/pivots/{investigation_id}", dependencies=[Depends(verify_auth_and_rate_limit)])
def get_pivots(investigation_id: str):
    try:
        return service.get_pivots(investigation_id)
    except FileNotFoundError as exc:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail=str(exc)) from exc
