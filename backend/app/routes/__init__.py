from backend.app.routes.analytics import router as analytics_router
from backend.app.routes.auth import router as auth_router
from backend.app.routes.charging import router as charging_router
from backend.app.routes.commands import router as commands_router
from backend.app.routes.history import router as history_router
from backend.app.routes.location import router as location_router
from backend.app.routes.notifications import router as notifications_router
from backend.app.routes.reports import router as reports_router
from backend.app.routes.telemetry import router as telemetry_router
from backend.app.routes.trips import router as trips_router
from backend.app.routes.users import router as users_router
from backend.app.routes.vehicle_states import router as vehicle_states_router
from backend.app.routes.vehicles import router as vehicles_router
from backend.app.routes.websocket import router as websocket_router

ALL_ROUTERS = (
    auth_router,
    users_router,
    vehicles_router,
    vehicle_states_router,
    commands_router,
    telemetry_router,
    charging_router,
    location_router,
    trips_router,
    analytics_router,
    notifications_router,
    history_router,
    reports_router,
    websocket_router,
)
