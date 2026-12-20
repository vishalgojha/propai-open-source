"""Resolve FastAPI parameter defaults for the direct-call path.

A route function in this tree is not only reached over HTTP. Tests call it
directly, and so do a few internal helpers. Over HTTP, FastAPI resolves a
`Query(default=25)` into `25` before the function runs; called directly, the
function receives the `Query` object itself and any comparison, arithmetic or
slice against it raises `TypeError` at the moment that line runs.

That is a defect that only shows on the direct path, which is why tests caught
it and a user would not until it mattered. `@resolve_param_defaults` unwraps
those parameter objects to their declared defaults, so both paths behave the
same. A value the caller actually passed is left alone.

Reach: over HTTP, FastAPI always resolved these defaults, so no public request
ever hit this. The direct path is tests and, for `get_parsed`, the route's own
body, which calls the storage helper rather than itself - so none of the eleven
was reachable over HTTP. The one place it could have surfaced in production is a
route calling another route in-process, which this tree does not do; the sweep
was worth making anyway because the next such call would have raised TypeError
in a request handler.
"""

from __future__ import annotations

import inspect
from functools import wraps

from fastapi.params import Body, Param, Undefined


def _default_of(value: object):
    default = getattr(value, "default", Undefined)
    if default is Undefined:
        return None
    return default


def _is_param_object(value: object) -> bool:
    return isinstance(value, (Param, Body))


def resolve_param_defaults(func):
    """Unwrap FastAPI Query/Header/Path/Form/Body objects passed as arguments."""
    signature = inspect.signature(func)

    @wraps(func)
    async def wrapper(*args, **kwargs):
        bound = signature.bind_partial(*args, **kwargs)
        # Fill in what the caller left out: a default the function would
        # otherwise read as the FastAPI object itself.
        bound.apply_defaults()
        for name, value in list(bound.arguments.items()):
            if _is_param_object(value):
                bound.arguments[name] = _default_of(value)
        return await func(*bound.args, **bound.kwargs)

    wrapper.__resolves_param_defaults__ = True
    return wrapper


def resolve_defaults_now(func):
    """The same unwrapping for a synchronous function."""
    signature = inspect.signature(func)

    @wraps(func)
    def wrapper(*args, **kwargs):
        bound = signature.bind_partial(*args, **kwargs)
        # Fill in what the caller left out: a default the function would
        # otherwise read as the FastAPI object itself.
        bound.apply_defaults()
        for name, value in list(bound.arguments.items()):
            if _is_param_object(value):
                bound.arguments[name] = _default_of(value)
        return func(*bound.args, **bound.kwargs)

    wrapper.__resolves_param_defaults__ = True
    return wrapper
