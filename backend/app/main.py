from fastapi import FastAPI
from fastapi.middleware.cors import CORSMiddleware

from app.routers import auth, households, expenses, expenses_shared, insights

app = FastAPI(title="GharKharcha API", version="1.0.0")

app.add_middleware(
    CORSMiddleware,
    allow_origins=["*"],
    allow_methods=["*"],
    allow_headers=["*"],
)

app.include_router(auth.router)
app.include_router(households.router)
app.include_router(expenses.router)
app.include_router(expenses_shared.router)
app.include_router(insights.router)
