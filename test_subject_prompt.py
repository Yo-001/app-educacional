import os
import sys

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "backend"))
import app  # noqa: E402


def test_build_system_ingles():
    prompt = app.build_system("ingles")
    assert "English" in prompt
    assert "EN GALEGO" not in prompt
    assert "Verdadeiro" in prompt and "Falso" in prompt


def test_build_system_default():
    prompt = app.build_system("")
    assert "galego" in prompt
    assert app.SYSTEM == prompt
