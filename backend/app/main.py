from fastapi import FastAPI
from app.core.config import settings
from app.routers import auth

app = FastAPI(
    title=settings.APP_NAME,
    docs_url="/docs",
    redoc_url="/redoc",
)

# Register routers
app.include_router(auth.router, prefix=settings.API_V1_PREFIX)


@app.get("/")
def health_check():
    return {"status": "ok", "app": settings.APP_NAME}