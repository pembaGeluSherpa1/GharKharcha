# ML sub-package
# Exposes the top-level predictor so other parts of the app can do:
#   from app.services.ml import ExpenditurePredictor
from .predictor import ExpenditurePredictor

__all__ = ["ExpenditurePredictor"]
