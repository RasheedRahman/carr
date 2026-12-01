import inspect
from math import ceil
from typing import Any, Callable, Optional

MAX_LIMIT = 100
DEFAULT_LIMIT = 15


def page_window(page: Optional[int], limit: Optional[int]) -> tuple[int, int]:
    try:
        p = int(page or 1)
    except (TypeError, ValueError):
        p = 1
    try:
        lim = int(limit or DEFAULT_LIMIT)
    except (TypeError, ValueError):
        lim = DEFAULT_LIMIT
    p = max(p, 1)
    lim = min(max(lim, 1), MAX_LIMIT)
    return p, lim


async def paginated(
    query: Any,
    page: Optional[int],
    limit: Optional[int],
    serialize: Callable[[Any], Awaitable[Any]],
) -> dict:
    p, lim = page_window(page, limit)
    total = await query.count()
    docs = await query.skip((p - 1) * lim).limit(lim).to_list()
    items = []
    for doc in docs:
        result = serialize(doc)
        if inspect.isawaitable(result):
            result = await result
        items.append(result)
    return {
        "items": items,
        "total": total,
        "page": p,
        "pages": max(1, ceil(total / lim)) if total else 1,
    }
