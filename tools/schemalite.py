"""A small JSON Schema validator for the subset of draft 2020-12 the schema/ files use.

No third-party package needed, so the checker runs on any Python 3.9+. Supported keywords:
type, const, enum, pattern, minLength, maxLength, minimum, maximum, required, properties,
patternProperties, additionalProperties (false only), items, minItems, maxItems, $ref (local
"#/$defs/..." only), allOf, anyOf, if/then. Any other keyword raises, so a schema cannot silently
use something this validator would skip (tools/tests checks that).
"""
import re

SUPPORTED = {
    "$schema", "$id", "$comment", "title", "description", "examples", "$defs",
    "type", "const", "enum", "pattern", "minLength", "maxLength", "minimum", "maximum",
    "required", "properties", "patternProperties", "additionalProperties",
    "items", "minItems", "maxItems", "$ref", "allOf", "anyOf", "if", "then",
}

_TYPES = {
    "object": lambda v: isinstance(v, dict),
    "array": lambda v: isinstance(v, list),
    "string": lambda v: isinstance(v, str),
    "integer": lambda v: isinstance(v, int) and not isinstance(v, bool),
    "number": lambda v: isinstance(v, (int, float)) and not isinstance(v, bool),
    "boolean": lambda v: isinstance(v, bool),
}


def unsupported_keywords(schema, path="#"):
    """Every keyword in the schema this validator does not implement, as (path, keyword)."""
    out = []
    if isinstance(schema, dict):
        for k, v in schema.items():
            if k not in SUPPORTED:
                out.append((path, k))
            if k in ("properties", "patternProperties", "$defs"):
                for name, sub in v.items():
                    out += unsupported_keywords(sub, f"{path}/{k}/{name}")
            elif k in ("items", "if", "then"):
                out += unsupported_keywords(v, f"{path}/{k}")
            elif k in ("allOf", "anyOf"):
                for i, sub in enumerate(v):
                    out += unsupported_keywords(sub, f"{path}/{k}/{i}")
    return out


class Validator:
    def __init__(self, schema):
        bad = unsupported_keywords(schema)
        if bad:
            raise ValueError(f"schema uses keywords this validator does not support: {bad}")
        self.root = schema

    def _resolve(self, ref):
        if not ref.startswith("#/"):
            raise ValueError(f"only local $ref is supported: {ref}")
        node = self.root
        for part in ref[2:].split("/"):
            node = node[part]
        return node

    def errors(self, value):
        """A list of 'path: message' strings; empty means valid."""
        out = []
        self._check(value, self.root, "$", out)
        return out

    def _check(self, v, s, path, out):
        if "$ref" in s:
            self._check(v, self._resolve(s["$ref"]), path, out)
        if "type" in s and not _TYPES[s["type"]](v):
            out.append(f"{path}: expected {s['type']}")
            return
        if "const" in s and v != s["const"]:
            out.append(f"{path}: must be {s['const']!r}")
        if "enum" in s and v not in s["enum"]:
            out.append(f"{path}: {v!r} is not one of {s['enum']}")
        if isinstance(v, str):
            if "pattern" in s and not re.search(s["pattern"], v):
                out.append(f"{path}: {v[:40]!r} does not match {s['pattern']}")
            if "minLength" in s and len(v) < s["minLength"]:
                out.append(f"{path}: shorter than {s['minLength']}")
            if "maxLength" in s and len(v) > s["maxLength"]:
                out.append(f"{path}: longer than {s['maxLength']}")
        if _TYPES["number"](v):
            if "minimum" in s and v < s["minimum"]:
                out.append(f"{path}: below {s['minimum']}")
            if "maximum" in s and v > s["maximum"]:
                out.append(f"{path}: above {s['maximum']}")
        if isinstance(v, dict):
            for k in s.get("required", []):
                if k not in v:
                    out.append(f"{path}: missing '{k}'")
            props = s.get("properties", {})
            pprops = s.get("patternProperties", {})
            for k, sub in v.items():
                matched = False
                if k in props:
                    self._check(sub, props[k], f"{path}.{k}", out)
                    matched = True
                for pat, ps in pprops.items():
                    if re.search(pat, k):
                        self._check(sub, ps, f"{path}.{k}", out)
                        matched = True
                if not matched and s.get("additionalProperties") is False:
                    out.append(f"{path}: unexpected key '{k}'")
        if isinstance(v, list):
            if "minItems" in s and len(v) < s["minItems"]:
                out.append(f"{path}: fewer than {s['minItems']} items")
            if "maxItems" in s and len(v) > s["maxItems"]:
                out.append(f"{path}: more than {s['maxItems']} items")
            if "items" in s:
                for i, item in enumerate(v):
                    self._check(item, s["items"], f"{path}[{i}]", out)
        for sub in s.get("allOf", []):
            self._check(v, sub, path, out)
        if "anyOf" in s:
            if not any(not self._sub_errors(v, sub, path) for sub in s["anyOf"]):
                out.append(f"{path}: matches none of anyOf")
        if "if" in s and not self._sub_errors(v, s["if"], path) and "then" in s:
            self._check(v, s["then"], path, out)

    def _sub_errors(self, v, s, path):
        tmp = []
        self._check(v, s, path, tmp)
        return tmp
