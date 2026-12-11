"""Measured results only: no estimates here. Input rows are plain dicts, so no Django is needed."""
import pandas as pd

LABELS = {"excellent": "Excellent Progress", "good": "Good Progress", "developing": "Developing",
          "support": "Needs Additional Support", "insufficient": "Not enough data yet"}
ACTIVITIES = {
    "grammar": "Revise the weak grammar points and do 10 practice sentences a day.",
    "vocabulary": "Learn five new words a day and use each in a sentence.",
    "reading": "Read one short passage daily and summarise it in three lines.",
    "writing": "Write one paragraph twice a week and ask the trainer for feedback.",
    "listening": "Listen to a short English clip daily and note the main points.",
    "speaking": "Practise a two-minute talk or guided conversation every day.",
    "pronunciation": "Repeat difficult sounds aloud, recording and comparing.",
    "communication": "Join a role-play or group discussion each week.",
    "confidence": "Start with short speaking turns in a small group.",
    "examination": "Attempt one timed mock paper each week.",
}


def analyse(results, attendance, activities, thresholds):
    """results: {date, skill, percent}; attendance: [status]; activities: {homework_done, participation}."""
    held = [a for a in attendance if a != "leave"]
    out = {
        "attendance_percent": round(100 * sum(a in ("present", "late") for a in held) / len(held), 1) if held else None,
        "homework_percent": round(100 * sum(a["homework_done"] for a in activities) / len(activities), 1) if activities else None,
        "participation_average": round(sum(a["participation"] for a in activities) / len(activities), 1) if activities else None,
        "assessments": len(results), "category": LABELS["insufficient"], "overall_percent": None,
        "criteria": (f"Average of the latest 6 results: {thresholds['excellent']}+ excellent, "
                     f"{thresholds['good']}+ good, {thresholds['developing']}+ developing, otherwise needs support. "
                     "Needs at least 3 results on 2 different dates."),
        "skills": [], "monthly": [], "strengths": [], "needs_practice": [], "recommendations": [], "trend": None,
        "consistency": None,
    }
    if results:
        frame = pd.DataFrame(results).sort_values("date", kind="stable")
        out["overall_percent"] = round(float(frame.percent.mean()), 1)
        if len(frame) >= 3 and frame.date.nunique() >= 2:
            recent = float(frame.percent.tail(6).mean())
            key = next((k for k in ("excellent", "good", "developing") if recent >= thresholds[k]), "support")
            out["category"] = LABELS[key]
            spread = float(frame.percent.std())
            out["consistency"] = "steady" if spread < 8 else "variable" if spread < 18 else "irregular"
        for skill, group in frame.groupby("skill", sort=True):
            values = list(group.percent)
            row = {"skill": skill, "average": round(float(group.percent.mean()), 1), "latest": round(values[-1], 1),
                   "previous": round(values[-2], 1) if len(values) > 1 else None,
                   "change_points": round(values[-1] - values[-2], 1) if len(values) > 1 else None, "count": len(values)}
            out["skills"].append(row)
        out["strengths"] = [s["skill"] for s in out["skills"] if s["latest"] >= thresholds["good"]]
        out["needs_practice"] = [s["skill"] for s in out["skills"] if s["latest"] < thresholds["good"]]
        months = frame.assign(month=[d.strftime("%Y-%m") for d in frame.date]).groupby("month").percent.mean()
        out["monthly"] = [{"month": m, "average": round(float(v), 1)} for m, v in months.items()]
        if len(out["monthly"]) > 1:
            change = out["monthly"][-1]["average"] - out["monthly"][-2]["average"]
            out["trend"] = "improving" if change >= 3 else "declining" if change <= -3 else "steady"
        out["recommendations"] = [ACTIVITIES[s] for s in out["needs_practice"] if s in ACTIVITIES]
    if out["homework_percent"] is not None and out["homework_percent"] < 60:
        out["recommendations"].append("Agree a small, fixed homework time each day with the trainer.")
    return out


def summary_text(facts):
    if facts["overall_percent"] is None:
        return "There are no assessment results yet, so progress cannot be summarised."
    parts = [f"Across {facts['assessments']} assessment(s) the average score is {facts['overall_percent']}%.",
             f"Progress category: {facts['category']}."]
    if facts["strengths"]:
        parts.append(f"Stronger areas: {', '.join(facts['strengths'])}.")
    if facts["needs_practice"]:
        parts.append(f"More practice is suggested in {', '.join(facts['needs_practice'])}.")
    if facts["attendance_percent"] is not None:
        parts.append(f"Attendance is {facts['attendance_percent']}%.")
    return " ".join(parts)
