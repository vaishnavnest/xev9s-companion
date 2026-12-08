from unittest.mock import patch

from simulator import mqtt_main


def test_main_starts_simulator_with_default_arguments():
    with patch.object(mqtt_main, "run_mqtt_simulator") as mock_run:
        result = mqtt_main.main([])

    assert result == 0
    mock_run.assert_called_once_with(
        "XEV-001",
        5.0,
        None,
        latitude=mqtt_main.DEFAULT_LATITUDE,
        longitude=mqtt_main.DEFAULT_LONGITUDE,
    )


def test_main_starts_simulator_with_custom_arguments():
    with patch.object(mqtt_main, "run_mqtt_simulator") as mock_run:
        result = mqtt_main.main(
            [
                "--vehicle-id",
                "XEV-005",
                "--telemetry-interval",
                "10",
                "--lat",
                "13.0827",
                "--lon",
                "80.2707",
            ]
        )

    assert result == 0
    mock_run.assert_called_once_with(
        "XEV-005",
        10.0,
        None,
        latitude=13.0827,
        longitude=80.2707,
    )
