import asyncio
from contextlib import asynccontextmanager, suppress

from fastapi import FastAPI
from app.core.config import settings
from app.routers import auth, tasks, categories, tags, sync
from app.services.account_purge import run_purge_loop


@asynccontextmanager
async def lifespan(app: FastAPI):
    # Purges expired deleted accounts at startup and then on a timer.
    purge_task = asyncio.create_task(run_purge_loop(), name="account-purge")
    try:
        yield
    finally:
        purge_task.cancel()
        with suppress(asyncio.CancelledError):
            await purge_task


app = FastAPI(
    title=settings.APP_NAME,
    docs_url="/docs",
    redoc_url="/redoc",
    lifespan=lifespan,
)

# Register routers
app.include_router(auth.router,       prefix=settings.API_V1_PREFIX)
app.include_router(tasks.router,      prefix=settings.API_V1_PREFIX)
app.include_router(categories.router, prefix=settings.API_V1_PREFIX)
app.include_router(tags.router,       prefix=settings.API_V1_PREFIX)
app.include_router(sync.router,       prefix=settings.API_V1_PREFIX)

@app.get("/")
def health_check():
    return {"status": "ok", "app": settings.APP_NAME}