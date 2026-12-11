"""Estimate the next score in a skill. A model is used only if it beats 'same as last time'."""
import numpy as np
import pandas as pd
from sklearn.ensemble import GradientBoostingRegressor, RandomForestRegressor
from sklearn.linear_model import LinearRegression
from sklearn.metrics import mean_absolute_error, root_mean_squared_error

FEATURES = ["last", "mean3", "spread", "count"]
MIN_ROWS = 200
MIN_HISTORY = 3


def features(history):
    recent = history[-3:]
    return [history[-1], float(np.mean(recent)), float(np.std(recent)), len(history)]


def dataset(results):
    """results: {student, skill, date, percent}. Each row uses only strictly earlier dates (no leakage)."""
    rows = []
    frame = pd.DataFrame(results)
    if frame.empty:
        return pd.DataFrame(columns=["date", "target", *FEATURES])
    for _, group in frame.sort_values("date", kind="stable").groupby(["student", "skill"]):
        for record in group.itertuples():
            history = list(group[group.date < record.date].percent)
            if len(history) >= MIN_HISTORY:
                rows.append([record.date, record.percent, *features(history)])
    return pd.DataFrame(rows, columns=["date", "target", *FEATURES])


def train(results, min_rows=MIN_ROWS):
    data = dataset(results)
    if len(data) < min_rows:
        return {"trained": False, "reason": f"Need {min_rows} usable rows, have {len(data)}.", "rows": len(data)}
    data = data.sort_values("date", kind="stable")
    cutoff = data.date.iloc[int(len(data) * 0.8)]
    past, future = data[data.date < cutoff], data[data.date >= cutoff]
    if past.empty or future.empty:
        return {"trained": False, "reason": "Results must span several dates.", "rows": len(data)}
    scores = {"baseline_last_score": _score(future.target, future["last"])}
    models = {"linear_regression": LinearRegression(),
              "random_forest": RandomForestRegressor(n_estimators=100, min_samples_leaf=5, random_state=0),
              "gradient_boosting": GradientBoostingRegressor(random_state=0)}
    for name, model in models.items():
        model.fit(past[FEATURES], past.target)
        scores[name] = _score(future.target, model.predict(future[FEATURES]))
    best = min(models, key=lambda n: scores[n]["mae"])
    if scores[best]["mae"] >= scores["baseline_last_score"]["mae"]:
        return {"trained": False, "reason": "No model beat the simple baseline.", "rows": len(data), "metrics": scores}
    return {"trained": True, "algorithm": best, "model": models[best], "metrics": scores, "rows": len(data)}


def _score(actual, predicted):
    return {"mae": round(float(mean_absolute_error(actual, predicted)), 2),
            "rmse": round(float(root_mean_squared_error(actual, predicted)), 2)}


def predict(model, history):
    if len(history) < MIN_HISTORY:
        return None
    value = model.predict(pd.DataFrame([features(history)], columns=FEATURES))[0]
    return round(float(min(100, max(0, value))), 1)
