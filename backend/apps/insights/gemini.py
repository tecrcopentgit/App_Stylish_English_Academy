import requests

from apps.core.integrations import ProviderError, config


def generate(system, turns):
    """turns: [(role, text)]. The model receives only the text we build; it has no database access."""
    key, model = config("GEMINI_API_KEY", "GEMINI_MODEL")
    try:
        response = requests.post(
            f"https://generativelanguage.googleapis.com/v1beta/models/{model}:generateContent",
            headers={"x-goog-api-key": key}, timeout=45,
            json={"systemInstruction": {"parts": [{"text": system}]},
                  "contents": [{"role": r, "parts": [{"text": t}]} for r, t in turns]})
        response.raise_for_status()
        return "".join(p.get("text", "") for p in response.json()["candidates"][0]["content"]["parts"]).strip()
    except (requests.RequestException, KeyError, IndexError, ValueError):
        raise ProviderError("The AI service could not answer. Try again later.")
