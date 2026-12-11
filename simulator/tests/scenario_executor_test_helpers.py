from simulator.scenarios.executor import ScenarioExecutor
from simulator.scenarios.manager import ScenarioManager
from simulator.scenarios.models import ScenarioConfig, ScenarioType
from simulator.vehicle.simulation_engine import SimulationEngine
from simulator.vehicle.state import VehicleState


def create_executor(
    scenario: ScenarioType,
    config: ScenarioConfig | None = None,
) -> ScenarioExecutor:
    state = VehicleState(vehicle_id="XEV-001")
    manager = ScenarioManager(state)
    manager.select_scenario(scenario, config)
    return ScenarioExecutor(manager, SimulationEngine(state))
