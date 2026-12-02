import importlib

import pytest

from backend.app.core import command_config, connectivity_config


def test_connectivity_config_reuses_command_timeout():
    assert (
        connectivity_config.CONNECTIVITY_TIMEOUT_SECONDS
        == command_config.VEHICLE_ONLINE_TIMEOUT_SECONDS
    )
    assert connectivity_config.CONNECTIVITY_MONITOR_INTERVAL_SECONDS > 0


def test_connectivity_config_rejects_non_positive_interval(monkeypatch):
    with monkeypatch.context() as env:
        env.setenv("CONNECTIVITY_MONITOR_INTERVAL_SECONDS", "0")

        with pytest.raises(
            ValueError,
            match="CONNECTIVITY_MONITOR_INTERVAL_SECONDS must be positive",
        ):
            importlib.reload(connectivity_config)

        env.setenv("CONNECTIVITY_MONITOR_INTERVAL_SECONDS", "-5")

        with pytest.raises(
            ValueError,
            match="CONNECTIVITY_MONITOR_INTERVAL_SECONDS must be positive",
        ):
            importlib.reload(connectivity_config)

    importlib.reload(connectivity_config)
