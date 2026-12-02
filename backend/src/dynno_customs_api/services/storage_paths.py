from __future__ import annotations

from pathlib import Path

from dynno_customs_api.config import ROOT_DIR


def make_runtime_path_ref(path: Path, *, base_parent: Path) -> str:
    """Return a portable stored path relative to the repo or runtime data root."""
    resolved_path = _resolve_without_strict(path)
    candidate_bases = [ROOT_DIR, base_parent]

    for base in candidate_bases:
        try:
            return resolved_path.relative_to(_resolve_without_strict(base)).as_posix()
        except ValueError:
            continue

    return str(path)


def resolve_runtime_path_ref(path_ref: str, *, base_parents: list[Path]) -> Path:
    path = Path(path_ref)
    if path.is_absolute():
        return path

    candidate_bases = [*base_parents, ROOT_DIR]
    seen: set[Path] = set()
    candidates: list[Path] = []
    for base in candidate_bases:
        resolved_base = _resolve_without_strict(base)
        if resolved_base in seen:
            continue
        seen.add(resolved_base)
        candidates.append(resolved_base / path)

    for candidate in candidates:
        if candidate.exists():
            return candidate

    return candidates[0]


def _resolve_without_strict(path: Path) -> Path:
    return path.expanduser().resolve(strict=False)
