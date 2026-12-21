"""The server error alert must be narrow, grouped and testable without a real error."""
import asyncio
from types import SimpleNamespace

import pytest
from starlette.requests import Request

from app.core.observability import error_alerts


def _request(path="/api/students/10", pattern="/api/students/{student_id}", method="POST"):
    scope = {
        "type": "http",
        "method": method,
        "path": path,
        "headers": [],
        "query_string": b"",
    }
    if pattern is not None:
        scope["route"] = SimpleNamespace(path=pattern)
    return Request(scope)


class _FakeSession:
    async def __aenter__(self):
        return object()

    async def __aexit__(self, *exc):
        return False


@pytest.fixture(autouse=True)
def _clean_groups():
    error_alerts._groups.clear()
    yield
    error_alerts._groups.clear()


@pytest.fixture
def sent(monkeypatch):
    captured = {}

    async def fake_send(**kwargs):
        captured.update(kwargs)
        return {"ok": True}

    async def no_sleep(_seconds):
        return None

    monkeypatch.setattr(error_alerts.asyncio, "sleep", no_sleep)
    monkeypatch.setattr("app.core.db.AsyncSessionLocal", lambda: _FakeSession())
    monkeypatch.setattr(
        "app.core.notifications.comms_service.comms_service.send_categorized_email",
        fake_send,
    )
    return captured


def test_alert_payload_is_narrow_and_grouped(sent):
    request = _request()
    request.state.request_id = "req-abc123"
    request.state.org_name = "Instinct QA Academy"
    request.state.user_id = 4242

    first = error_alerts.record(request, ValueError("boom"))
    second = error_alerts.record(request, ValueError("boom again"))
    assert second["count"] == 2
    assert first["route"] == "/api/students/{student_id}"
    assert "traceback" not in first

    asyncio.run(error_alerts._flush_one(first["signature"]))

    message = sent["context"]["message"]
    assert "Route: /api/students/{student_id}" in message
    assert "Request id: req-abc123" in message
    assert "Error: ValueError" in message
    assert "Count: 2" in message
    assert "POST" in message
    # Nothing that can carry student data, secrets or identity leaves in the mail.
    assert "students/10" not in message
    assert "Traceback" not in message
    assert "Instinct QA Academy" not in message
    assert "4242" not in message
    assert "boom again" not in message
    assert sent["to_email"] == "easybillissue@logybyte.in"
    assert sent["template_key"] == "server_error_alert"


def test_missing_route_pattern_uses_fixed_marker(sent):
    request = _request(path="/api/something/secret-id", pattern=None)
    group = error_alerts.record(request, RuntimeError("x"))
    assert group["route"] == error_alerts.UNKNOWN_ROUTE

    asyncio.run(error_alerts._flush_one(group["signature"]))
    message = sent["context"]["message"]
    assert "unknown route" in message
    assert "secret-id" not in message


def test_returned_500_response_is_alerted(sent):
    request = _request()
    group = error_alerts.record_status(request, 500)
    assert group["exception"] == "HTTP 500 response"
    assert group["count"] == 1

    asyncio.run(error_alerts._flush_one(group["signature"]))
    message = sent["context"]["message"]
    assert "Error: HTTP 500 response" in message
    assert "Route: /api/students/{student_id}" in message
