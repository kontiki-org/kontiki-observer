from kontiki_observer.brief import apply

# -----
# The result kontiki-ai must return, and the check before it is stored.
# -----

TRAITS = ("stable", "improved", "degraded", "mixed")

RESPONSE_SCHEMA = {
    "type": "object",
    "additionalProperties": False,
    "required": ["synthesis", "observations", "brief_edits", "trait"],
    "properties": {
        "synthesis": {"type": "string", "minLength": 1},
        "trait": {"enum": ["stable", "improved", "degraded", "mixed"]},
        "observations": {
            "type": "array",
            "items": {
                "type": "object",
                "additionalProperties": False,
                "required": ["kind", "service", "text"],
                "properties": {
                    "kind": {"type": "string", "minLength": 1},
                    "service": {"type": "string", "minLength": 1},
                    "text": {"type": "string", "minLength": 1},
                    "severity": {"type": ["string", "null"]},
                    "flow_id": {"type": ["string", "null"]},
                    "exception_id": {"type": ["string", "null"]},
                    "context_id": {"type": ["string", "null"]},
                },
            },
        },
        "brief_edits": {
            "type": "array",
            "items": {
                "type": "object",
                "additionalProperties": False,
                "required": ["op", "scope"],
                "properties": {
                    "op": {"enum": ["add", "confirm", "revise", "reopen", "retire"]},
                    "scope": {
                        "type": "object",
                        "additionalProperties": False,
                        "required": ["kind"],
                        "properties": {
                            "kind": {"enum": ["system", "group", "service"]},
                            "name": {"type": "string", "minLength": 1},
                        },
                    },
                    "id": {"type": "string", "minLength": 1},
                    "text": {"type": "string", "minLength": 1},
                    "question": {"type": "string", "minLength": 1},
                    "reason": {"type": "string", "minLength": 1},
                },
            },
        },
    },
}


def accept(result, origin, entries):
    if not isinstance(result, dict) or "synthesis" not in result:
        return "Synthesis is empty.", None
    synthesis = result["synthesis"]
    if not isinstance(synthesis, str) or synthesis == "":
        return "Synthesis is empty.", None
    trait = result["trait"] if "trait" in result else None
    if trait not in TRAITS:
        return "Trait is not one of stable, improved, degraded, mixed.", None
    observations, message = _observations(result)
    if message:
        return message, None
    if origin == "auto":
        raw = result["brief_edits"] if "brief_edits" in result else None
        edits, next_entries, message = apply(raw, entries)
        if message:
            return message, None
    else:
        edits = []
        next_entries = None
    return None, {
        "synthesis": synthesis,
        "observations": observations,
        "trait": trait,
        "brief_edits": edits,
        "entries": next_entries,
    }


# -----
# Internal
# -----


def _observations(result):
    raw = result["observations"] if "observations" in result else None
    if not isinstance(raw, list):
        return None, "Observation is incomplete."
    observations = []
    for item in raw:
        if not isinstance(item, dict):
            return None, "Observation is incomplete."
        kind = item["kind"] if "kind" in item else None
        service = item["service"] if "service" in item else None
        text = item["text"] if "text" in item else None
        if not _text(kind) or not _text(service) or not _text(text):
            return None, "Observation is incomplete."
        severity = item["severity"] if "severity" in item else None
        if severity is not None and kind != "anomaly":
            return None, "Severity belongs only to anomaly."
        observations.append(
            {
                "kind": kind,
                "service": service,
                "text": text,
                "severity": severity,
                "flow_id": item["flow_id"] if "flow_id" in item else None,
                "exception_id": (
                    item["exception_id"] if "exception_id" in item else None
                ),
                "context_id": item["context_id"] if "context_id" in item else None,
            }
        )
    return observations, None


def _text(value):
    return isinstance(value, str) and value != ""
