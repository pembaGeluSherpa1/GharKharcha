import numpy as np
from .decision_tree import DecisionTreeRegressor


class RandomForestRegressor:

    def __init__(
        self,
        n_estimators=100,
        max_depth=10,
        min_samples_split=2,
        max_features=None,
        random_state=None,
    ):
        self.n_estimators      = n_estimators
        self.max_depth         = max_depth
        self.min_samples_split = min_samples_split
        self.max_features      = max_features
        self.random_state      = random_state
        self.trees_            = []


    def fit(self, X, y):
        X = np.array(X, dtype=float)
        y = np.array(y, dtype=float)

        rng          = np.random.RandomState(self.random_state)
        n_samples    = X.shape[0]
        max_features = self.max_features or max(1, int(np.sqrt(X.shape[1])))

        self.trees_ = []

        for _ in range(self.n_estimators):
            idx    = rng.choice(n_samples, size=n_samples, replace=True)
            X_boot = X[idx]
            y_boot = y[idx]

            tree = DecisionTreeRegressor(
                max_depth=self.max_depth,
                min_samples_split=self.min_samples_split,
                max_features=max_features,
            )
            tree.fit(X_boot, y_boot)
            self.trees_.append(tree)

        return self


    def predict(self, X):
        if not self.trees_:
            raise RuntimeError("Call fit() before predict().")

        X = np.array(X, dtype=float)
        all_preds = np.array([tree.predict(X) for tree in self.trees_])
        return np.mean(all_preds, axis=0)
