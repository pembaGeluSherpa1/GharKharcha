import numpy as np

## the "node" data structure & math behind spliting (MSE / varience reduction)
class Node:
    def __init__(self, feature = None, threshold = None, left = None, right = None, *, value = None):
        self.feature = feature
        self.threshold = threshold
        self.left = left
        self.right = right
        self.value = value
    
    def is_leafe_node(self):
        return self.value is not None
    
    def calculate_mse(y):
    if len(y) == 0:
        return 0.0
    return np.mean((y - np.mean(y)) ** 2)

    def variance_reduction(parent, left_child, right_child):
        n = len(parent)
        n_l, n_r = len(left_child), len(right_child)
        
        weighted_mse = (n_l / n) * calculate_mse(left_child) + (n_r / n) * calculate_mse(right_child)
        
        return calculate_mse(parent) - weighted_mse 
    
    