import numpy as np
from .decision_tree import DecisionTreeRegressor


class RandomForestRegressor:

    def __init__(
        self,
        n_estimators=100,
        max_depth=10,
        min_samples_split=2,
        max_features=None,   # None → sqrt(n_features) at fit time
        random_state=None,
    ):
        self.n_estimators      = n_estimators
        self.max_depth         = max_depth
        self.min_samples_split = min_samples_split
        self.max_features      = max_features
        self.random_state      = random_state
        self.trees_            = []   # filled by fit()

    # ── Bagging ───────────────────────────────────────────────────────────────
    # Build n_estimators trees, each on an independent bootstrap sample.
    # A bootstrap sample draws n rows WITH replacement from the training set,
    # so ~63% of rows appear at least once and ~37% are out-of-bag (unused).

    def fit(self, X, y):
        X = np.array(X, dtype=float)
        y = np.array(y, dtype=float)

        rng          = np.random.RandomState(self.random_state)
        n_samples    = X.shape[0]
        max_features = self.max_features or max(1, int(np.sqrt(X.shape[1])))

        self.trees_ = []

        for _ in range(self.n_estimators):
            # ── Bootstrap sample ──────────────────────────────────────────────
            idx    = rng.choice(n_samples, size=n_samples, replace=True)
            X_boot = X[idx]
            y_boot = y[idx]

            # ── Grow one tree on that sample ──────────────────────────────────
            tree = DecisionTreeRegressor(
                max_depth=self.max_depth,
                min_samples_split=self.min_samples_split,
                max_features=max_features,  # feature bagging happens inside the tree
            )
            tree.fit(X_boot, y_boot)
            self.trees_.append(tree)

        return self

    # ── Aggregation ───────────────────────────────────────────────────────────
    # Each tree votes with its own prediction.
    # For regression the final answer is the mean across all trees.
    # Averaging reduces variance without increasing bias.

    def predict(self, X):
        if not self.trees_:
            raise RuntimeError("Call fit() before predict().")

        X = np.array(X, dtype=float)
        all_preds = np.array([tree.predict(X) for tree in self.trees_])
        return np.mean(all_preds, axis=0)
