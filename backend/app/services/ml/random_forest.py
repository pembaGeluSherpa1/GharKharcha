# ─────────────────────────────────────────────────────────────
# random_forest.py
#
# A scratch implementation of a Random Forest Regressor.
#
# Algorithm summary
# -----------------
# 1. Draw `n_estimators` bootstrap samples from the training data.
# 2. Fit one DecisionTreeRegressor on each bootstrap sample.
#    Each tree considers only `max_features` randomly chosen
#    features at every split (feature bagging).
# 3. Prediction = average of all tree predictions.
# ─────────────────────────────────────────────────────────────

from .decision_tree import DecisionTreeRegressor


class RandomForestRegressor:
    """
    Random Forest Regressor built from scratch.

    Parameters
    ----------
    n_estimators : int
        Number of trees in the forest.
    max_depth : int
        Maximum depth of each individual tree.
    min_samples_split : int
        Minimum samples required to split a node inside a tree.
    max_features : int | None
        Number of features to consider when looking for the best split.
        ``None`` defaults to int(sqrt(n_features)).
    random_state : int | None
        Seed for reproducibility.
    """

    def __init__(
        self,
        n_estimators: int      = 100,
        max_depth: int         = 10,
        min_samples_split: int = 2,
        max_features: int | None = None,
        random_state: int | None = None,
    ):
        self.n_estimators      = n_estimators
        self.max_depth         = max_depth
        self.min_samples_split = min_samples_split
        self.max_features      = max_features
        self.random_state      = random_state

        self._trees: list[tuple[DecisionTreeRegressor, list[int]]] = []
        # Each entry stores (fitted_tree, feature_indices_used)

    # ------------------------------------------------------------------
    # Public API
    # ------------------------------------------------------------------

    def fit(self, X, y):
        """
        Train the forest.

        Parameters
        ----------
        X : list[list[float]] or 2-D array-like, shape (n_samples, n_features)
        y : list[float] or 1-D array-like, shape (n_samples,)
        """
        import numpy as np

        rng = np.random.RandomState(self.random_state)
        X   = np.array(X, dtype=float)
        y   = np.array(y, dtype=float)

        n_samples, n_features = X.shape
        max_feat = self.max_features or max(1, int(np.sqrt(n_features)))

        self._trees = []

        for _ in range(self.n_estimators):
            # 1. Bootstrap sample (sample with replacement)
            indices = rng.choice(n_samples, size=n_samples, replace=True)
            X_boot  = X[indices]
            y_boot  = y[indices]

            # 2. Random feature subset
            feat_indices = rng.choice(n_features, size=max_feat, replace=False).tolist()
            X_boot_sub   = X_boot[:, feat_indices]

            # 3. Fit a tree on the bootstrap + feature-subset data
            tree = DecisionTreeRegressor(
                max_depth=self.max_depth,
                min_samples_split=self.min_samples_split,
            )
            tree.fit(X_boot_sub, y_boot)
            self._trees.append((tree, feat_indices))

        return self

    def predict(self, X):
        """
        Predict target values for X.

        Parameters
        ----------
        X : list[list[float]] or 2-D array-like, shape (n_samples, n_features)

        Returns
        -------
        predictions : list[float]
        """
        import numpy as np

        if not self._trees:
            raise RuntimeError("Call fit() before predict().")

        X = np.array(X, dtype=float)

        # Collect predictions from every tree and average them
        all_preds = []
        for tree, feat_indices in self._trees:
            X_sub   = X[:, feat_indices]
            preds   = tree.predict(X_sub)
            all_preds.append(preds)

        # all_preds shape: (n_estimators, n_samples) → mean across axis 0
        return list(np.mean(all_preds, axis=0))
