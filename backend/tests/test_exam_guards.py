"""Guard checks for the exam routes.

They use empty tables and no stored records. They check that callers who are
not signed in cannot read or change exams, schedules or marks, and they check
the input rules that need no database.
"""
import pytest
import pytest_asyncio
from httpx import AsyncClient, ASGITransport

from main import app
from app.core.db import Base, engine
from app.api.exams import _valid_clock, _clock_minutes, _check_schedule_values, _check_dates
from datetime import date
from fastapi import HTTPException


@pytest_asyncio.fixture(autouse=True)
async def empty_tables():
    async with engine.begin() as conn:
        await conn.run_sync(Base.metadata.create_all)
    yield


ROUTES = [
    pytest.param("POST", "/api/exams", {"name": "x"}, id="create-exam"),
    pytest.param("PUT", "/api/exams/1", {"name": "x"}, id="edit-exam"),
    pytest.param("DELETE", "/api/exams/1", None, id="delete-exam"),
    pytest.param("GET", "/api/exams/1/schedules", None, id="list-schedules"),
    pytest.param("POST", "/api/exams/schedules", {"exam_id": 1}, id="create-schedule"),
    pytest.param("PUT", "/api/exams/schedules/1", {"max_marks": 10}, id="edit-schedule"),
    pytest.param("DELETE", "/api/exams/schedules/1", None, id="delete-schedule"),
    pytest.param("GET", "/api/exams/1/grades", None, id="list-grades"),
    pytest.param("POST", "/api/exams/grades/batch", {"exam_schedule_id": 1, "grades": []}, id="enter-grades"),
]


def _client():
    return AsyncClient(transport=ASGITransport(app=app), base_url="http://demo.localhost:8020")


@pytest.mark.asyncio
@pytest.mark.parametrize("method,path,body", ROUTES)
async def test_route_rejects_missing_token(method, path, body):
    async with _client() as ac:
        res = await ac.request(method, path, json=body)
    assert res.status_code in (401, 403)


@pytest.mark.asyncio
@pytest.mark.parametrize("method,path,body", ROUTES)
async def test_route_rejects_invalid_token(method, path, body):
    async with _client() as ac:
        res = await ac.request(method, path, json=body, headers={"Authorization": "Bearer not-a-real-token"})
    assert res.status_code == 401


@pytest.mark.parametrize("value,ok", [("08:30", True), ("8:05", True), ("23:59", True), ("24:00", False), ("12:60", False), ("ab:cd", False), ("", False), ("1230", False)])
def test_clock_format(value, ok):
    assert _valid_clock(value) is ok


def _422(fn, *args):
    with pytest.raises(HTTPException) as e:
        fn(*args)
    assert e.value.status_code == 422


def test_schedule_value_rules():
    _check_schedule_values("09:00", "10:30", 50, 20)
    _422(_check_schedule_values, "10:00", "10:00", 50, 20)
    _422(_check_schedule_values, "10:00", "09:00", 50, 20)
    _422(_check_schedule_values, "9", "10:00", 50, 20)
    _422(_check_schedule_values, "09:00", "10:00", 0, 0)
    _422(_check_schedule_values, "09:00", "10:00", 50, 60)
    _422(_check_schedule_values, "09:00", "10:00", 50, -1)


def test_date_rule():
    _check_dates(date(2030, 1, 1), date(2030, 1, 1))
    _422(_check_dates, date(2030, 1, 2), date(2030, 1, 1))
