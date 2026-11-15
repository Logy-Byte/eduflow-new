"""The faculty create request needs a typed first password. No stored records."""
import pytest
from pydantic import ValidationError

from app.schemas.schemas import TeacherCreate


def _body(**extra):
    return {"full_name": "A B", "email": "a@b.co", **extra}


def test_missing_password_is_refused():
    with pytest.raises(ValidationError):
        TeacherCreate(**_body())


def test_short_password_is_refused():
    with pytest.raises(ValidationError):
        TeacherCreate(**_body(password="1234567"))


def test_eight_character_password_is_accepted():
    assert TeacherCreate(**_body(password="12345678")).password == "12345678"
