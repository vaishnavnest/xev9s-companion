import pytest


@pytest.fixture(autouse=True)
def _isolated_simulator_state_dir(tmp_path, monkeypatch):
    """Isolate simulator state persistence per test."""
    monkeypatch.setenv("SIMULATOR_STATE_DIR", str(tmp_path / "sim_state"))
