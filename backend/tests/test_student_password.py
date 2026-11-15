"""The student create request needs a typed first password. No stored records."""
import pytest
from pydantic import ValidationError

from app.schemas.schemas import StudentCreate


def _body(**extra):
    return {"full_name": "A B", "email": "a@b.co", "class_id": 1, **extra}


def test_missing_password_is_refused():
    with pytest.raises(ValidationError):
        StudentCreate(**_body())


def test_short_password_is_refused():
    with pytest.raises(ValidationError):
        StudentCreate(**_body(password="1234567"))


def test_eight_character_password_is_accepted():
    assert StudentCreate(**_body(password="12345678")).password == "12345678"
