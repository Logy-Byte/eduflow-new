import pytest
import pytest_asyncio
from httpx import AsyncClient, ASGITransport
from main import app
from app.core.db import Base, engine
from app.seed import seed_data


@pytest_asyncio.fixture(autouse=True)
async def setup_database():
    async with engine.begin() as conn:
        await conn.run_sync(Base.metadata.create_all)
    await seed_data()
    yield


@pytest.mark.asyncio
async def test_root_and_health():
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as ac:
        res = await ac.get("/health")
        assert res.status_code == 200
        assert res.json() == {"status": "ok"}

        res_root = await ac.get("/")
        assert res_root.status_code == 200
        assert "EduFlow" in res_root.json()["service"]


@pytest.mark.asyncio
async def test_demo_school_login():
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://demo.localhost:8020") as ac:
        res = await ac.post("/api/auth/login", json={"email": "admin@eduflow.com", "password": "admin123"})
        assert res.status_code == 200
        data = res.json()
        assert "access_token" in data
        assert data["user"]["full_name"] == "Dr. Vikramaditya Rao"
        assert data["organization"]["name"] == "Greenwood International Academy"
        assert len(data["campuses"]) >= 1


@pytest.mark.asyncio
async def test_find_school():
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://localhost:8020") as ac:
        res = await ac.get("/api/auth/find-school", params={"q": "demo"})
        assert res.status_code == 200
        data = res.json()
        assert data["found"] is True
        assert data["institutions"][0]["slug"] == "demo"


@pytest.mark.asyncio
async def test_dashboard_overview():
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://demo.localhost:8020") as ac:
        login_res = await ac.post("/api/auth/login", json={"email": "admin@eduflow.com", "password": "admin123"})
        token = login_res.json()["access_token"]
        headers = {"Authorization": f"Bearer {token}"}

        res = await ac.get("/api/dashboard/overview", headers=headers)
        assert res.status_code == 200
        kpis = res.json()["kpis"]
        assert kpis["total_students"] >= 1
        assert kpis["total_teachers"] >= 1
        assert "today_attendance_percent" in kpis
        assert "fee_collection_percent" in kpis


@pytest.mark.asyncio
async def test_students_and_classes():
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://demo.localhost:8020") as ac:
        login_res = await ac.post("/api/auth/login", json={"email": "admin@eduflow.com", "password": "admin123"})
        token = login_res.json()["access_token"]
        headers = {"Authorization": f"Bearer {token}"}

        # List classes
        res_classes = await ac.get("/api/classes", headers=headers)
        assert res_classes.status_code == 200
        classes = res_classes.json()
        assert len(classes) >= 1
        c10_id = classes[0]["id"]

        # List students
        res_students = await ac.get("/api/students", headers=headers)
        assert res_students.status_code == 200
        students = res_students.json()
        assert len(students) >= 1
        assert students[0]["full_name"] == "Alex Rivera"

        # Admit new student
        new_student = {
            "full_name": "Oliver Twist",
            "email": "oliver.twist@example.com",
            "password": "student123",
            "class_id": c10_id,
            "roll_number": "10A-99",
            "dob": "2010-01-01",
            "gender": "male",
            "parent_name": "Mr. Brownlow",
        }
        res_admit = await ac.post("/api/students", json=new_student, headers=headers)
        assert res_admit.status_code == 200
        assert res_admit.json()["full_name"] == "Oliver Twist"


@pytest.mark.asyncio
async def test_fees_and_payments():
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://demo.localhost:8020") as ac:
        login_res = await ac.post("/api/auth/login", json={"email": "accountant@eduflow.com", "password": "accountant123"})
        token = login_res.json()["access_token"]
        headers = {"Authorization": f"Bearer {token}"}

        # Invoices
        res_inv = await ac.get("/api/fees/invoices", headers=headers)
        assert res_inv.status_code == 200
        invoices = res_inv.json()
        assert len(invoices) >= 1

        # Summary
        res_sum = await ac.get("/api/fees/summary", headers=headers)
        assert res_sum.status_code == 200
        assert "total_billed" in res_sum.json()
