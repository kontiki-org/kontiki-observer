import uuid

from kontiki_observer.models import scope_payload

# -----
# Brief memory: the page of a scope, and the edits an auto run applies.
# -----

_UNKNOWN_ENTRY = "Brief edit targets an unknown entry."
_INCOMPLETE_EDIT = "Brief edit is incomplete."


def page(kind, name, entries):
    body = _body(kind, name, entries)
    body["scope"] = scope_payload(kind, name)
    return body


def body(kind, name, entries):
    return _body(kind, name, entries)


def pages(entries):
    scopes = []
    seen = set()
    for entry in entries:
        key = (entry["scope_kind"], entry["scope_name"])
        if key in seen:
            continue
        seen.add(key)
        scopes.append(key)
    briefs = []
    for kind, name in scopes:
        content = _body(kind, name, entries)
        if content["established"] or content["hypotheses"]:
            briefs.append(
                {
                    "scope": scope_payload(kind, name),
                    "established": content["established"],
                    "hypotheses": content["hypotheses"],
                }
            )
    return briefs


def apply(edits, entries):
    if not isinstance(edits, list):
        return None, None, _INCOMPLETE_EDIT
    original = {entry["id"]: entry for entry in entries}
    working = {entry["id"]: dict(entry) for entry in entries}
    order = [entry["id"] for entry in entries]
    next_position = 0
    for entry in entries:
        if entry["position"] > next_position:
            next_position = entry["position"]
    stored = []
    for edit in edits:
        message = _apply_edit(edit, original, working, order, stored)
        if message:
            return None, None, message
        if stored and stored[-1]["op"] == "add":
            next_position += 1
            working[stored[-1]["id"]]["position"] = next_position
    next_entries = [working[entry_id] for entry_id in order if entry_id in working]
    return stored, next_entries, None


# -----
# Internal
# -----


def _apply_edit(edit, original, working, order, stored):
    if not isinstance(edit, dict) or "op" not in edit:
        return _INCOMPLETE_EDIT
    op = edit["op"]
    scope = _edit_scope(edit)
    if scope is None:
        return _INCOMPLETE_EDIT
    kind, name = scope
    if op == "add":
        text = edit["text"] if "text" in edit else None
        question = edit["question"] if "question" in edit else None
        if not _text(text) or not _text(question):
            return _INCOMPLETE_EDIT
        entry_id = str(uuid.uuid4())
        working[entry_id] = {
            "id": entry_id,
            "scope_kind": kind,
            "scope_name": name,
            "status": "hypothesis",
            "text": text,
            "question": question,
            "position": 0,
        }
        order.append(entry_id)
        stored.append(
            {
                "op": "add",
                "scope": scope_payload(kind, name),
                "id": entry_id,
                "text": text,
                "question": question,
            }
        )
        return None
    entry_id = edit["id"] if "id" in edit else None
    if not _text(entry_id):
        return _UNKNOWN_ENTRY
    if op == "confirm":
        entry = _target(original, entry_id, kind, name, "hypothesis")
        if entry is None or entry_id not in working:
            return _UNKNOWN_ENTRY
        working[entry_id]["status"] = "established"
        stored.append(
            {"op": "confirm", "scope": scope_payload(kind, name), "id": entry_id}
        )
        return None
    if op == "revise":
        if entry_id not in working or not _same_scope(working[entry_id], kind, name):
            return _UNKNOWN_ENTRY
        text = working[entry_id]["text"]
        question = working[entry_id]["question"]
        published = {"op": "revise", "scope": scope_payload(kind, name), "id": entry_id}
        if "text" in edit:
            if not _text(edit["text"]):
                return _INCOMPLETE_EDIT
            text = edit["text"]
            published["text"] = text
        if "question" in edit:
            if not _text(edit["question"]):
                return _INCOMPLETE_EDIT
            question = edit["question"]
            published["question"] = question
        working[entry_id]["text"] = text
        working[entry_id]["question"] = question
        stored.append(published)
        return None
    if op == "reopen":
        entry = _target(original, entry_id, kind, name, "established")
        question = edit["question"] if "question" in edit else None
        if entry is None or entry_id not in working or not _text(question):
            if not _text(question) and entry is not None:
                return _INCOMPLETE_EDIT
            return _UNKNOWN_ENTRY
        working[entry_id]["status"] = "hypothesis"
        working[entry_id]["question"] = question
        stored.append(
            {
                "op": "reopen",
                "scope": scope_payload(kind, name),
                "id": entry_id,
                "question": question,
            }
        )
        return None
    if op == "retire":
        if entry_id not in working or not _same_scope(working[entry_id], kind, name):
            return _UNKNOWN_ENTRY
        reason = edit["reason"] if "reason" in edit else None
        if not _text(reason):
            return _INCOMPLETE_EDIT
        del working[entry_id]
        stored.append(
            {
                "op": "retire",
                "scope": scope_payload(kind, name),
                "id": entry_id,
                "reason": reason,
            }
        )
        return None
    return _INCOMPLETE_EDIT


def _target(original, entry_id, kind, name, status):
    if entry_id not in original:
        return None
    entry = original[entry_id]
    if entry["status"] != status or not _same_scope(entry, kind, name):
        return None
    return entry


def _same_scope(entry, kind, name):
    return entry["scope_kind"] == kind and entry["scope_name"] == name


def _edit_scope(edit):
    if "scope" not in edit or not isinstance(edit["scope"], dict):
        return None
    scope = edit["scope"]
    if "kind" not in scope:
        return None
    kind = scope["kind"]
    name = scope["name"] if "name" in scope else None
    if kind == "system":
        if name is not None:
            return None
        return kind, None
    if kind in ("group", "service") and _text(name):
        return kind, name
    return None


def _text(value):
    return isinstance(value, str) and value != ""


def _body(kind, name, entries):
    established = []
    hypotheses = []
    for entry in entries:
        if not _same_scope(entry, kind, name):
            continue
        if entry["status"] == "established":
            established.append({"id": entry["id"], "text": entry["text"]})
        else:
            hypotheses.append(
                {
                    "id": entry["id"],
                    "text": entry["text"],
                    "question": entry["question"],
                }
            )
    return {"established": established, "hypotheses": hypotheses}
