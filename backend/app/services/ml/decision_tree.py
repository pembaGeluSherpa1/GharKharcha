import numpy as np

class Node:
    def __init__(
        self,
        feature=None,
        threshold=None,
        left=None,
        right=None,
        *,
        value=None,
    ):
        self.feature   = feature
        self.threshold = threshold
        self.left      = left
        self.right     = right
        self.value     = value  

    def is_leaf(self):
        return self.value is not None

def _mse(y):
    if len(y) == 0:
        return 0.0
    return float(np.mean((y - np.mean(y)) ** 2))


def _variance_reduction(parent, left, right):
    n = len(parent)
    weighted_child_mse = (len(left) / n) * _mse(left) + (len(right) / n) * _mse(right)
    return _mse(parent) - weighted_child_mse

class DecisionTreeRegressor:
    def __init__(self, max_depth=10, min_samples_split=2, max_features=None):
        self.max_depth        = max_depth
        self.min_samples_split = min_samples_split
        # max_features: how many features to consider at each split.
        # Used by RandomForest to inject randomness (feature bagging).
        self.max_features     = max_features
        self.root             = None

    # ── Training ──────────────────────────────────────────────────────────────

    def fit(self, X, y):
        X = np.array(X, dtype=float)
        y = np.array(y, dtype=float)
        self.root = self._build(X, y, depth=0)

    def _build(self, X, y, depth):
        if depth >= self.max_depth or len(y) < self.min_samples_split or len(np.unique(y)) == 1:
            return Node(value=float(np.mean(y)))

        feature_idx, threshold = self._best_split(X, y)

        # No beneficial split found
        if feature_idx is None:
            return Node(value=float(np.mean(y)))

        # ── Partition and recurse ─────────────────────────────────────────────
        left_mask  = X[:, feature_idx] <= threshold
        right_mask = ~left_mask

        if left_mask.sum() == 0 or right_mask.sum() == 0:
            return Node(value=float(np.mean(y)))

        left  = self._build(X[left_mask],  y[left_mask],  depth + 1)
        right = self._build(X[right_mask], y[right_mask], depth + 1)

        return Node(feature=feature_idx, threshold=threshold, left=left, right=right)

    # ── Best Split ────────────────────────────────────────────────────────────
    # Scan every candidate threshold for each (sampled) feature.
    # Pick the one with the highest variance reduction.

    def _best_split(self, X, y):
        n_features = X.shape[1]

        # Feature sampling — when max_features < n_features this is the
        # randomness that makes each tree in the forest different.
        if self.max_features and self.max_features < n_features:
            features = np.random.choice(n_features, self.max_features, replace=False)
        else:
            features = range(n_features)

        best_gain      = -np.inf
        best_feature   = None
        best_threshold = None

        for f in features:
            thresholds = np.unique(X[:, f])
            for t in thresholds:
                left  = y[X[:, f] <= t]
                right = y[X[:, f] >  t]
                if len(left) == 0 or len(right) == 0:
                    continue

                gain = _variance_reduction(y, left, right)
                if gain > best_gain:
                    best_gain      = gain
                    best_feature   = f
                    best_threshold = float(t)

        return best_feature, best_threshold

    # ── Prediction ────────────────────────────────────────────────────────────

    def predict(self, X):
        X = np.array(X, dtype=float)
        return np.array([self._traverse(self.root, row) for row in X])

    def _traverse(self, node, row):
        if node.is_leaf():
            return node.value
        if row[node.feature] <= node.threshold:
            return self._traverse(node.left, row)
        return self._traverse(node.right, row)
