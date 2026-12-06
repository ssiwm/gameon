"""Small, standard-library client for the Meshy API v2 task endpoints."""

from __future__ import annotations

import base64
import http.client
import json
import os
import re
import shutil
import sys
import tempfile
import time
import urllib.error
import urllib.parse
import urllib.request
from pathlib import Path
from typing import NamedTuple

API = "https://api.meshy.ai/openapi/v2"
TRANSIENT_HTTP = {429, 500, 502, 503, 504}
UNAVAILABLE_INPUT = {"input_task_expired", "input_task_not_found", "task_not_found"}


class MeshyError(RuntimeError):
    def __init__(self, status: int, message: str, code: str | None = None):
        super().__init__(f"HTTP {status}: {message}" if status else message)
        self.status = status
        self.code = code


class Submission(NamedTuple):
    id: str
    retry_after: float


def normalize_key(value: str) -> str:
    value = re.sub(r"^(?:export\s+)?(?:MESHY_API_KEY|MESHY_KEY|API_KEY)\s*=\s*", "", value.strip(), flags=re.I)
    return value.strip('"\'').strip()


def resolve_key(cli_key: str | None = None, key_files: tuple[Path, ...] = ()) -> str:
    key = normalize_key(cli_key or "") or normalize_key(os.environ.get("MESHY_API_KEY", ""))
    if key:
        return key
    for path in key_files:
        if path.is_file():
            for line in path.read_text(encoding="utf-8-sig").splitlines():
                if line.strip() and not line.lstrip().startswith("#"):
                    return normalize_key(line)
    return ""


def data_uri(path: Path, mime: str, max_bytes: int) -> str:
    if path.stat().st_size > max_bytes:
        raise MeshyError(0, f"Plik {path.name} przekracza limit {max_bytes // (1024 * 1024)} MB.")
    return f"data:{mime};base64," + base64.b64encode(path.read_bytes()).decode("ascii")


def _retry_after(headers, default: float) -> float:
    value = headers.get("Retry-After", "")
    return float(value) if value.isascii() and value.isdecimal() else default


def _request(method: str, path: str, key: str, payload: dict | None = None, timeout: float = 60):
    data = json.dumps(payload, allow_nan=False).encode("utf-8") if payload is not None else None
    headers = {"Authorization": f"Bearer {key}", "Accept": "application/json"}
    if data is not None:
        headers["Content-Type"] = "application/json"
    request = urllib.request.Request(API + path, data=data, headers=headers, method=method)

    for attempt in range(4):
        delay = 2.0 ** (attempt + 1)
        try:
            with urllib.request.urlopen(request, timeout=timeout) as response:
                body = json.load(response)
                if not isinstance(body, dict):
                    raise MeshyError(0, "Meshy zwróciło nieoczekiwany format odpowiedzi.")
                return body, response.headers
        except urllib.error.HTTPError as error:
            with error:
                try:
                    detail = json.load(error)
                except ValueError:
                    detail = {}
            detail = detail if isinstance(detail, dict) else {}
            code = detail.get("code")
            retryable = method == "GET" and error.code in TRANSIENT_HTTP
            retryable = retryable or (error.code == 429 and code == "rate_limit_exceeded")
            if not retryable or attempt == 3:
                raise MeshyError(error.code, detail.get("message") or str(error.reason), code) from None
            delay = _retry_after(error.headers, delay)
        except (OSError, http.client.HTTPException, ValueError):
            if method != "GET" or attempt == 3:
                message = "Błąd połączenia lub odpowiedzi Meshy."
                if method == "POST":
                    message += " Sprawdź w Meshy, czy zadanie powstało, przed ponowieniem."
                raise MeshyError(0, message) from None
        # Retry only a read or an explicit rate-limit rejection. A lost POST response may hide a charged task.
        time.sleep(delay)


def api_request(method: str, path: str, key: str, payload: dict | None = None) -> dict:
    return _request(method, path, key, payload)[0]


def create_task(endpoint: str, payload: dict, key: str) -> Submission:
    body, headers = _request("POST", f"/{endpoint}", key, payload)
    task_id = body.get("id")
    if not isinstance(task_id, str) or not task_id:
        raise MeshyError(0, "Brak id w odpowiedzi Meshy. Sprawdź listę zadań przed ponowieniem.")
    return Submission(task_id, _retry_after(headers, 5))


def create_from_glb(
    endpoint: str, payload: dict, key: str, source_task_id: str | None, source_glb: Path,
) -> tuple[Submission, str | None]:
    if source_task_id:
        try:
            return create_task(endpoint, {**payload, "input_task_id": source_task_id}, key), source_task_id
        except MeshyError as error:
            if error.status not in {400, 404} or error.code not in UNAVAILABLE_INPUT:
                raise
    print(f"  Zadanie źródłowe niedostępne. Wysyłam lokalny plik {source_glb.name}.", flush=True)
    model = data_uri(source_glb, "model/gltf-binary", 100 * 1024 * 1024)
    return create_task(endpoint, {**payload, "model_url": model}, key), None


def _task_path(task_id: str) -> str:
    return f"/tasks/{urllib.parse.quote(task_id, safe='')}"


def get_task(task_id: str, key: str) -> dict:
    return api_request("GET", _task_path(task_id), key)


def poll_task(task: Submission, key: str, label: str, interval: float = 5.0, timeout_min: float = 25.0) -> dict:
    deadline = time.monotonic() + timeout_min * 60
    next_poll = task.retry_after
    last_status = None
    while time.monotonic() + next_poll < deadline:
        time.sleep(next_poll)
        body, headers = _request("GET", _task_path(task.id), key, timeout=min(60, max(1, deadline - time.monotonic())))
        status = body.get("status")
        if sys.stdout.isatty() or status != last_status:
            print(f"  {label}: {status} ({body.get('progress', 0)}%)", flush=True)
        if status == "SUCCEEDED":
            return body
        if status not in {"PENDING", "IN_PROGRESS"}:
            error = body.get("task_error") or {}
            raise MeshyError(0, f"{label} {task.id}: {error.get('message') or status or 'nieznany status'}", error.get("code"))
        last_status = status
        next_poll = max(interval, _retry_after(headers, 5))
    raise MeshyError(0, f"{label} {task.id}: upłynął limit {timeout_min:g} min oczekiwania.")


def task_output(task: dict) -> dict:
    output = task.get("output")
    if not isinstance(output, dict):
        raise MeshyError(0, f"Meshy: brak output dla zadania {task.get('id', '?')}.")
    return output


def glb_url(task: dict) -> str:
    url = (task_output(task).get("model_urls") or {}).get("glb")
    if not url:
        raise MeshyError(0, f"Meshy: brak GLB dla zadania {task.get('id', '?')}.")
    return url


def download(url: str, dest: Path) -> Path:
    dest.parent.mkdir(parents=True, exist_ok=True)
    for attempt in range(3):
        with tempfile.NamedTemporaryFile(dir=dest.parent, suffix=".part", delete=False) as file:
            temp = Path(file.name)
        try:
            with urllib.request.urlopen(url, timeout=300) as response, temp.open("wb") as file:
                shutil.copyfileobj(response, file, 256 * 1024)
                length = response.headers.get("Content-Length")
                if not file.tell() or (length and file.tell() != int(length)):
                    raise http.client.IncompleteRead(b"")
            temp.replace(dest)
            return dest
        except urllib.error.HTTPError as error:
            error.close()
            if error.code not in TRANSIENT_HTTP or attempt == 2:
                raise MeshyError(error.code, f"Pobieranie {dest.name}: {error.reason}") from None
        except (urllib.error.URLError, TimeoutError, http.client.HTTPException):
            if attempt == 2:
                raise MeshyError(0, f"Nie udało się pobrać kompletnego pliku {dest.name}.") from None
        finally:
            temp.unlink(missing_ok=True)
        time.sleep(2 ** attempt)
