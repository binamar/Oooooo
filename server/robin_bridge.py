"""Thin wrapper importing Robin's unmodified OSINT modules."""

from __future__ import annotations

import logging
import os
import sys
import threading
import time
import uuid
from concurrent.futures import ThreadPoolExecutor, as_completed
from datetime import datetime, timezone
from pathlib import Path
from typing import Any, Optional

ROBIN_PATH = Path(os.environ.get("ROBIN_PATH", "/opt/robin")).resolve()
if str(ROBIN_PATH) not in sys.path:
    sys.path.insert(0, str(ROBIN_PATH))

import config as robin_config  # noqa: E402
import health as robin_health  # noqa: E402
import llm as robin_llm  # noqa: E402
import llm_utils as robin_llm_utils  # noqa: E402
import model_registry as robin_model_registry  # noqa: E402
import pipeline as robin_pipeline  # noqa: E402
import search as robin_search  # noqa: E402
import store as robin_store  # noqa: E402
from langchain_core.messages import AIMessage, HumanMessage  # noqa: E402

logger = logging.getLogger("robin_server")

STAGE_LABELS = {
    "queued": "Queued",
    "load_llm": "Preparing AI model",
    "refine": "Refining search query",
    "search": "Searching dark web engines",
    "filter": "Filtering relevant leads",
    "scrape": "Reading onion pages over Tor",
    "summarize": "Drafting intelligence report",
    "pivots": "Generating suggested follow-ups",
    "save": "Saving report",
    "completed": "Completed",
    "failed": "Failed",
}

DEPTH_PRESETS = {
    "quick": {"max_results": 25, "max_scrape": 5, "content_chars": 5000, "threads": 5},
    "standard": {
        "max_results": robin_config.DEFAULT_MAX_RESULTS,
        "max_scrape": robin_config.DEFAULT_MAX_SCRAPE,
        "content_chars": robin_config.DEFAULT_CONTENT_CHARS,
        "threads": robin_config.DEFAULT_THREADS,
    },
    "deep": {"max_results": 75, "max_scrape": 16, "content_chars": 10000, "threads": 8},
}


class JobDeadlineExceeded(RuntimeError):
    """Raised when an investigation exceeds the user-configured time limit."""


class RobinService:
    """Coordinates background Robin jobs, saved investigations, follow-ups, and pivots."""

    def __init__(self, max_workers: int = 3) -> None:
        self._executor = ThreadPoolExecutor(max_workers=max_workers, thread_name_prefix="robin-job")
        self._lock = threading.Lock()
        self._jobs: dict[str, dict[str, Any]] = {}
        self._alias_to_job: dict[str, str] = {}
        self._scraped_cache: dict[str, dict[str, str]] = {}

    def _cfg(self) -> robin_config.RobinConfig:
        return robin_config.RobinConfig.from_env()

    def _investigations_dir(self, cfg: robin_config.RobinConfig) -> Path:
        return robin_store.resolve_dir(cfg=cfg).resolve()

    def _normalize_id(self, raw_id: str) -> str:
        clean = raw_id.strip()
        if clean.endswith(".json"):
            clean = clean[:-5]
        return clean

    def _safe_filename(self, raw_id: str) -> Optional[str]:
        base = self._normalize_id(raw_id)
        candidate = f"{base}.json"
        if robin_store.FILENAME_RE.match(candidate):
            return candidate
        return None

    def available_engines(self) -> list[str]:
        return [e["name"] for e in robin_search.SEARCH_ENGINES]

    def get_health(self) -> dict[str, Any]:
        tor = robin_health.check_tor_proxy()
        cfg = self._cfg()
        try:
            models = robin_llm_utils.get_model_choices(cfg)
        except Exception:
            models = []
        return {
            "status": "ok",
            "tor": tor,
            "configured_providers": robin_model_registry.configured_providers(cfg),
            "models_available": len(models),
            "engines": self.available_engines(),
        }

    def list_models(self, refresh: bool = False) -> dict[str, Any]:
        cfg = self._cfg()
        if refresh:
            robin_model_registry.refresh(cfg, verbose=False)
        choices = robin_llm_utils.get_model_choices(cfg)
        display = robin_llm_utils.get_model_display_names(choices, cfg)
        entries_by_key = {
            e["key"]: e["provider"] for e in robin_model_registry.get_entries(cfg)
        }
        default_model = (
            cfg.robin_model
            if cfg.robin_model and robin_llm_utils.resolve_model_config(cfg.robin_model, cfg)
            else robin_llm_utils.default_model(choices)
        )
        items = [
            {
                "id": key,
                "label": display.get(key, key),
                "provider": entries_by_key.get(key) or _infer_provider(display.get(key, "")),
            }
            for key in choices
        ]
        return {
            "default_model": default_model,
            "providers": robin_model_registry.configured_providers(cfg),
            "models": items,
        }

    def _filtered_search_fn(self, engine_names: list[str]):
        wanted = {name.strip().lower() for name in engine_names if name.strip()}
        selected = [
            e["url"]
            for e in robin_search.SEARCH_ENGINES
            if e["name"].lower() in wanted or e["url"].lower() in wanted
        ]
        if not selected:
            raise ValueError("None of the requested search engines matched Robin's engine list.")

        def _search(refined_query: str, threads: int) -> dict[str, Any]:
            encoded = robin_search.encode_query(refined_query)
            order = {endpoint: idx for idx, endpoint in enumerate(selected)}
            records = []
            raw = []
            with ThreadPoolExecutor(max_workers=max(1, min(threads, len(selected)))) as pool:
                futures = {
                    pool.submit(robin_search.fetch_search_results_detailed, ep, encoded): ep
                    for ep in selected
                }
                for future in as_completed(futures):
                    ep = futures[future]
                    try:
                        rec = future.result()
                    except Exception as exc:
                        rec = robin_search._engine_record(ep, robin_search.ENGINE_FAILED, error=str(exc)[:200])
                    records.append((order.get(ep, len(order)), rec))
                    raw.extend(rec["links"])

            clean = [
                dict(r, title=robin_search._trim_title(r["title"]))
                for r in raw
                if not robin_search.is_abuse_material(r)
            ]
            deduped = robin_search._deduplicate(clean)
            kept = robin_search._cap_per_host(deduped, robin_search.MAX_RESULTS_PER_HOST)
            engines_sorted = [rec for _, rec in sorted(records, key=lambda pair: pair[0])]

            def count(st: str) -> int:
                return sum(1 for rec in engines_sorted if rec["status"] == st)

            return {
                "results": kept,
                "stats": {
                    "engines_queried": len(selected),
                    "engines_answered": count(robin_search.ENGINE_OK),
                    "engines_empty": count(robin_search.ENGINE_EMPTY),
                    "engines_failed": count(robin_search.ENGINE_FAILED),
                    "results_raw": len(raw),
                    "results_dropped_abuse": len(raw) - len(clean),
                    "results_after_dedup": len(deduped),
                    "results_kept": len(kept),
                    "distinct_hosts": len({robin_search._result_host(r.get("link")) for r in kept}),
                    "per_host_limit": robin_search.MAX_RESULTS_PER_HOST,
                    "engines": [{k: v for k, v in rec.items() if k != "links"} for rec in engines_sorted],
                },
            }

        return _search

    def start_investigation(
        self,
        query: str,
        model: Optional[str] = None,
        preset: str = "threat_intel",
        custom_instructions: str = "",
        engines: Optional[list[str]] = None,
        depth: str = "standard",
        time_limit_seconds: Optional[int] = None,
    ) -> dict[str, Any]:
        cfg = self._cfg()
        choices = robin_llm_utils.get_model_choices(cfg)
        if not choices:
            raise ValueError("No LLM models are available. Configure a provider key in .env.")

        chosen_model = (model or "").strip() or cfg.robin_model or robin_llm_utils.default_model(choices)
        if robin_llm_utils.resolve_model_config(chosen_model, cfg) is None:
            raise ValueError(f"Unsupported or unconfigured model: {chosen_model}")

        depth_cfg = DEPTH_PRESETS.get(depth, DEPTH_PRESETS["standard"])
        job_id = str(uuid.uuid4())
        now_iso = datetime.now(timezone.utc).isoformat()
        deadline = (
            time.monotonic() + max(30, int(time_limit_seconds))
            if time_limit_seconds
            else None
        )

        search_fn = self._filtered_search_fn(engines) if engines else None

        job = {
            "id": job_id,
            "status": "queued",
            "stage": "queued",
            "stage_label": STAGE_LABELS["queued"],
            "query": query,
            "model": chosen_model,
            "preset": preset,
            "engines": engines or [],
            "depth": depth,
            "created_at": now_iso,
            "updated_at": now_iso,
            "finished_at": None,
            "saved_as": None,
            "error": None,
            "result": None,
        }
        with self._lock:
            self._jobs[job_id] = job

        def _worker() -> None:
            def _on_stage(stage_name: str, _inv: robin_pipeline.Investigation) -> None:
                if deadline is not None and time.monotonic() > deadline:
                    raise JobDeadlineExceeded("Investigation exceeded configured time limit.")
                with self._lock:
                    entry = self._jobs[job_id]
                    entry["status"] = "running"
                    entry["stage"] = stage_name
                    entry["stage_label"] = STAGE_LABELS.get(stage_name, stage_name)
                    entry["updated_at"] = datetime.now(timezone.utc).isoformat()

            try:
                inv = robin_pipeline.run_investigation(
                    cfg=cfg,
                    query=query,
                    model=chosen_model,
                    preset=preset,
                    custom_instructions=custom_instructions,
                    max_results=depth_cfg["max_results"],
                    max_scrape=depth_cfg["max_scrape"],
                    content_chars=depth_cfg["content_chars"],
                    threads=depth_cfg["threads"],
                    on_stage=_on_stage,
                    search_fn=search_fn,
                    save=True,
                )
                record = inv.to_record()
                saved_name = inv.saved_as
                canonical_id = self._normalize_id(saved_name) if saved_name else job_id
                record["id"] = canonical_id
                record["job_id"] = job_id
                record["saved_as"] = saved_name

                with self._lock:
                    if inv.scraped:
                        self._scraped_cache[canonical_id] = dict(inv.scraped)
                        self._scraped_cache[job_id] = dict(inv.scraped)
                    if saved_name:
                        self._alias_to_job[canonical_id] = job_id
                        self._alias_to_job[saved_name] = job_id
                    entry = self._jobs[job_id]
                    entry["status"] = "completed" if inv.status == robin_pipeline.STATUS_OK else "failed"
                    entry["stage"] = "completed" if inv.status == robin_pipeline.STATUS_OK else "failed"
                    entry["stage_label"] = (
                        STAGE_LABELS["completed"]
                        if inv.status == robin_pipeline.STATUS_OK
                        else _status_error_message(inv.status, inv.search_stats)
                    )
                    entry["finished_at"] = datetime.now(timezone.utc).isoformat()
                    entry["updated_at"] = entry["finished_at"]
                    entry["saved_as"] = saved_name
                    entry["result"] = record
                    if inv.status != robin_pipeline.STATUS_OK:
                        entry["error"] = entry["stage_label"]
            except Exception as exc:
                safe_err = robin_config.redact_secrets(exc, cfg)
                with self._lock:
                    entry = self._jobs[job_id]
                    entry["status"] = "failed"
                    entry["stage"] = "failed"
                    entry["stage_label"] = "Failed"
                    entry["error"] = safe_err[:400]
                    entry["finished_at"] = datetime.now(timezone.utc).isoformat()
                    entry["updated_at"] = entry["finished_at"]

        self._executor.submit(_worker)
        return dict(job)

    def _find_saved_record(self, raw_id: str) -> Optional[dict[str, Any]]:
        cfg = self._cfg()
        target_file = self._safe_filename(raw_id)
        for item in robin_store.load_investigations(cfg=cfg):
            fname = item.get("_filename", "")
            if target_file and fname == target_file:
                return item
            if self._normalize_id(fname) == self._normalize_id(raw_id):
                return item
        return None

    def get_investigation(self, raw_id: str) -> Optional[dict[str, Any]]:
        with self._lock:
            resolved_job_id = self._alias_to_job.get(raw_id) or self._alias_to_job.get(self._normalize_id(raw_id)) or raw_id
            job = self._jobs.get(resolved_job_id)
            if job is not None:
                return dict(job)

        saved = self._find_saved_record(raw_id)
        if saved is None:
            return None
        norm_id = self._normalize_id(saved.get("_filename", raw_id))
        saved_copy = dict(saved)
        saved_copy["id"] = norm_id
        saved_copy["saved_as"] = saved.get("_filename")
        return {
            "id": norm_id,
            "status": "completed" if saved.get("status", "ok") == "ok" else "failed",
            "stage": "completed",
            "stage_label": STAGE_LABELS["completed"],
            "query": saved.get("query", ""),
            "model": saved.get("model", ""),
            "preset": saved.get("preset_key", saved.get("preset", "threat_intel")),
            "created_at": saved.get("timestamp", ""),
            "updated_at": saved.get("finished_at") or saved.get("timestamp", ""),
            "finished_at": saved.get("finished_at") or saved.get("timestamp", ""),
            "saved_as": saved.get("_filename"),
            "error": None,
            "result": saved_copy,
        }

    def list_investigations(self) -> list[dict[str, Any]]:
        cfg = self._cfg()
        records = robin_store.load_investigations(cfg=cfg)
        out = []
        for rec in records:
            fname = rec.get("_filename", "")
            norm_id = self._normalize_id(fname)
            out.append(
                {
                    "id": norm_id,
                    "saved_as": fname,
                    "query": rec.get("query", ""),
                    "refined_query": rec.get("refined_query", ""),
                    "model": rec.get("model", ""),
                    "preset": rec.get("preset", ""),
                    "status": rec.get("status", "ok"),
                    "timestamp": rec.get("timestamp", ""),
                    "finished_at": rec.get("finished_at", ""),
                    "sources_count": len(rec.get("sources") or []),
                    "pivots": rec.get("pivots") or [],
                }
            )
        return out

    def delete_investigation(self, raw_id: str) -> bool:
        cfg = self._cfg()
        deleted = False
        safe_name = self._safe_filename(raw_id)
        if safe_name:
            base_dir = self._investigations_dir(cfg)
            target = (base_dir / safe_name).resolve()
            if str(target).startswith(str(base_dir) + os.sep) and target.is_file():
                target.unlink()
                deleted = True

        with self._lock:
            norm = self._normalize_id(raw_id)
            job_id = self._alias_to_job.pop(raw_id, None) or self._alias_to_job.pop(norm, None)
            if safe_name:
                self._alias_to_job.pop(safe_name, None)
            self._scraped_cache.pop(raw_id, None)
            self._scraped_cache.pop(norm, None)
            if job_id:
                self._scraped_cache.pop(job_id, None)
                if job_id in self._jobs:
                    self._jobs.pop(job_id, None)
                    deleted = True
            elif raw_id in self._jobs:
                self._jobs.pop(raw_id, None)
                deleted = True

        return deleted

    def ask_followup(
        self,
        raw_id: str,
        question: str,
        history: Optional[list[dict[str, str]]] = None,
        model: Optional[str] = None,
    ) -> dict[str, Any]:
        inv_payload = self.get_investigation(raw_id)
        if not inv_payload or not inv_payload.get("result"):
            raise FileNotFoundError("Investigation not found or not yet completed.")

        rec = inv_payload["result"]
        cfg = self._cfg()
        choices = robin_llm_utils.get_model_choices(cfg)
        fallback = (model or "").strip() or cfg.robin_model or robin_llm_utils.default_model(choices)
        chosen_model = robin_pipeline.followup_model(
            rec.get("model"),
            fallback,
            lambda name: robin_llm_utils.resolve_model_config(name, cfg) is not None,
        )
        llm_client = robin_llm.get_llm(chosen_model, cfg)
        scraped = self._scraped_cache.get(raw_id) or self._scraped_cache.get(rec.get("id", "")) or {}
        context = robin_llm.build_followup_context(
            query=rec.get("query", ""),
            refined=rec.get("refined_query", ""),
            sources=rec.get("sources") or [],
            scraped=scraped,
            summary=rec.get("summary", ""),
        )
        lc_history = []
        for turn in (history or [])[-12:]:
            role = (turn.get("role") or "").lower()
            content = (turn.get("content") or "").strip()
            if not content:
                continue
            if role == "assistant":
                lc_history.append(AIMessage(content=content))
            else:
                lc_history.append(HumanMessage(content=content))

        answer = robin_llm.answer_followup(
            llm_client,
            question=question,
            context=context,
            history=lc_history,
            preset=rec.get("preset_key") or "threat_intel",
            custom_instructions=rec.get("custom_instructions") or "",
        )
        return {"answer": answer, "model": chosen_model}

    def get_pivots(self, raw_id: str) -> dict[str, Any]:
        inv_payload = self.get_investigation(raw_id)
        if not inv_payload or not inv_payload.get("result"):
            raise FileNotFoundError("Investigation not found or not yet completed.")

        rec = inv_payload["result"]
        pivots = list(rec.get("pivots") or [])
        if not pivots:
            cfg = self._cfg()
            choices = robin_llm_utils.get_model_choices(cfg)
            fallback = cfg.robin_model or robin_llm_utils.default_model(choices)
            chosen_model = robin_pipeline.followup_model(
                rec.get("model"),
                fallback,
                lambda name: robin_llm_utils.resolve_model_config(name, cfg) is not None,
            )
            if chosen_model:
                llm_client = robin_llm.get_llm(chosen_model, cfg)
                scraped = self._scraped_cache.get(raw_id) or rec.get("summary") or ""
                pivots = list(
                    robin_llm.suggest_pivots(
                        llm_client,
                        rec.get("query", ""),
                        scraped,
                        preset=rec.get("preset_key") or "threat_intel",
                    )
                    or []
                )
        return {"id": rec.get("id", raw_id), "pivots": pivots}


def _infer_provider(label: str) -> str:
    if label.startswith("[") and "]" in label:
        return label[1 : label.index("]")]
    return "unknown"


def _status_error_message(status_code: str, stats: dict[str, Any]) -> str:
    if status_code == robin_pipeline.STATUS_ENGINES_UNREACHABLE:
        failed = stats.get("engines_failed", 0)
        queried = stats.get("engines_queried", 0)
        return f"Dark web search engines unreachable ({failed}/{queried} failed). Check Tor connectivity."
    if status_code == robin_pipeline.STATUS_NO_RESULTS:
        return "No dark web results found for this query."
    if status_code == robin_pipeline.STATUS_NOTHING_RELEVANT:
        return "Search results were not relevant to the query."
    if status_code == robin_pipeline.STATUS_NOTHING_READABLE:
        return "Matching onion pages could not be reached over Tor."
    return f"Investigation ended with status: {status_code}"
