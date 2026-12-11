import pytest

from simulator.vehicle.state import VehicleState


@pytest.mark.parametrize(
    ("latitude", "longitude"),
    [
        (float("nan"), 76.0),
        (8.0, float("inf")),
        (float("-inf"), 76.0),
    ],
)
def test_rejects_non_finite_coordinates(latitude, longitude):
    with pytest.raises(ValueError):
        VehicleState(
            vehicle_id="XEV012",
            latitude=latitude,
            longitude=longitude,
        )
